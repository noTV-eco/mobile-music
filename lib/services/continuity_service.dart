import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/music_api.dart';
import '../models/music_models.dart';
import 'sse_client.dart';

class ContinuityService {
  ContinuityService({
    required this.api,
    required this.onIncomingHandoff,
    required this.onPauseHandoff,
    this.onSessionsChanged,
    this.onHandoffFinished,
    this.onPlaybackChanged,
    this.enableSse = true,
  });

  final MusicApi api;
  final Future<bool> Function(PlaybackSnapshot snapshot, String handoffId)
  onIncomingHandoff;
  final Future<void> Function(String targetDeviceName, bool keepWorker)
  onPauseHandoff;
  final void Function()? onSessionsChanged;
  final Future<void> Function(bool accepted)? onHandoffFinished;
  final void Function(PlaybackSnapshot? song)? onPlaybackChanged;
  final bool enableSse;

  static const _prefKey = 'noemt_continuity_device_id';
  static final _deviceRe = RegExp(r'^[A-Za-z0-9_-]{6,64}$');

  String _deviceId = '';
  String _deviceName = 'noTV Mobile';
  double _serverOffsetSec = 0.0;
  Timer? _heartbeatTimer;
  SseSubscription? _sse;
  final Set<String> _handledIds = {};
  bool _disposed = false;
  bool _receiving = false;
  bool _polling = false;
  int _revision = 0;
  int? _claimRevision;
  bool Function()? _localAudio;
  AppleState Function()? _state;

  String get deviceId => _deviceId;
  int get outputRevision => _revision;
  String get deviceName => _deviceName;
  double get serverNowSec =>
      DateTime.now().millisecondsSinceEpoch / 1000.0 + _serverOffsetSec;

  Future<void> init({bool isTablet = false, String? userKey}) async {
    final key = userKey == null || userKey.isEmpty
        ? _prefKey
        : '${_prefKey}_$userKey';
    _deviceName = _detectDeviceName(isTablet);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(key) ?? '';
      if (_deviceRe.hasMatch(saved)) {
        _deviceId = saved;
      } else {
        _deviceId = _generateDeviceId();
        await prefs.setString(key, _deviceId);
      }
    } catch (_) {
      _deviceId = _generateDeviceId();
    }
    if (_disposed) return;

    if (enableSse && _deviceId.isNotEmpty) {
      _sse = SseSubscription(
        uriProvider: () => api.continuityEventsUri(
          deviceId: _deviceId,
          deviceName: _deviceName,
          kind: 'phone',
        ),
        headersProvider: () => api.authHeaders,
        onEvent: handleEvent,
      )..start();
    }
  }

  static String _generateDeviceId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rand = Random();
    final buf = StringBuffer('mob_');
    for (int i = 0; i < 12; i++) {
      buf.write(chars[rand.nextInt(chars.length)]);
    }
    return buf.toString();
  }

  static String _detectDeviceName(bool isTablet) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return isTablet ? 'iPad' : 'iPhone';
      case TargetPlatform.android:
        return isTablet ? 'Android Tablet' : 'Android Phone';
      default:
        return 'noTV Mobile';
    }
  }

  bool _once(String id) {
    if (id.isEmpty) return false;
    if (_handledIds.contains(id)) return false;
    _handledIds.add(id);
    if (_handledIds.length > 64) {
      _handledIds.remove(_handledIds.first);
    }
    return true;
  }

  Future<void> handleEvent(SseEvent ev) async {
    if (_disposed) return;
    try {
      final data = jsonDecode(ev.data);
      if (data is! Map<String, dynamic>) return;
      if (ev.event == 'HANDOFF') {
        final handoffId = (data['handoffId'] ?? '').toString();
        final snapMap = data['snapshot'];
        if (_receiving ||
            snapMap is! Map<String, dynamic> ||
            snapMap['mediaType'] != 'music' ||
            !_once(handoffId)) {
          return;
        }
        final snap = PlaybackSnapshot.fromJson(snapMap);
        _receiving = true;
        _revision++;
        var accepted = false;
        try {
          if (!await onIncomingHandoff(snap, handoffId) || _disposed) return;
          await api.continuityAck(handoffId: handoffId, deviceId: _deviceId);
          accepted = true;
        } finally {
          _receiving = false;
          _revision++;
          await onHandoffFinished?.call(accepted && !_disposed);
        }
      } else if (ev.event == 'PAUSE_HANDOFF') {
        if (data['mediaType'] != null && data['mediaType'] != 'music') return;
        final handoffId = (data['handoffId'] ?? '').toString();
        if (handoffId.isEmpty ||
            !_once('pause:$handoffId') ||
            _receiving ||
            _claimRevision == _revision) {
          return;
        }
        // A replay can arrive after this phone has reclaimed the output.
        // Check a fresh snapshot even if a pre-transfer poll is in flight.
        final revision = _revision;
        final current = await api.continuitySessions(deviceId: _deviceId);
        if (_disposed ||
            revision != _revision ||
            current.ownerId.isEmpty ||
            current.ownerId == _deviceId) {
          return;
        }
        _revision++;
        final targetName = (data['targetDeviceName'] ?? '').toString();
        // A displaced receiver must never pause the account worker.
        await onPauseHandoff(targetName, true);
      } else if (ev.event == 'QUEUE_UPDATED') {
        onSessionsChanged?.call();
      }
    } catch (_) {}
  }

  void _syncClock(double? serverTime) {
    if (serverTime != null && serverTime > 0) {
      _serverOffsetSec =
          serverTime - DateTime.now().millisecondsSinceEpoch / 1000.0;
    }
  }

  Future<void> sendHeartbeat(
    AppleState state, {
    required bool localAudioActive,
    bool stopped = false,
  }) async {
    if (_disposed || _deviceId.isEmpty || _receiving) return;
    final snap = localAudioActive
        ? PlaybackSnapshot.fromAppleState(
            state,
            sourceDeviceId: _deviceId,
            sourceDeviceName: _deviceName,
          )
        : null;
    // Loading, a partial live message or an invalid ID is never a release.
    if (localAudioActive && snap == null) return;
    if (!localAudioActive) _revision++;
    try {
      final rev = _revision;
      final reply = await api.continuityHeartbeat(
        deviceId: _deviceId,
        deviceName: _deviceName,
        snapshot: snap,
        stopped: stopped && !localAudioActive,
      );
      _syncClock(reply.serverTime);
      if (!_disposed &&
          rev == _revision &&
          localAudioActive &&
          reply.displaced) {
        await onPauseHandoff('', true);
      }
    } catch (_) {}
  }

  void startHeartbeatLoop(
    AppleState Function() stateProvider,
    bool Function() localAudioProvider,
  ) {
    if (_disposed) return;
    _state = stateProvider;
    _localAudio = localAudioProvider;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_disposed || _receiving) return;
      if (localAudioProvider()) {
        unawaited(sendHeartbeat(stateProvider(), localAudioActive: true));
      }
      unawaited(_poll());
    });
    unawaited(_poll());
  }

  Future<MusicSessions> _sessions() async {
    final res = await api.continuitySessions(deviceId: _deviceId);
    _syncClock(res.serverTime);
    return res;
  }

  Future<void> _poll() async {
    if (_polling || _receiving || _disposed) return;
    _polling = true;
    final rev = _revision;
    try {
      final res = await _sessions();
      if (_disposed || rev != _revision || _receiving) return;
      // Recover even when the source missed its PAUSE_HANDOFF event.
      final owner = res.ownerId;
      final cleared = res.hasPlayback && res.music == null && owner.isEmpty;
      if (_localAudio?.call() == true &&
          (cleared || (owner.isNotEmpty && owner != _deviceId))) {
        await onPauseHandoff(res.music?.sourceDeviceName ?? '', true);
      }
      if (!_disposed &&
          res.hasPlayback &&
          _localAudio?.call() != true &&
          (res.music != null || res.outputId.isEmpty)) {
        onPlaybackChanged?.call(res.music);
      }
    } catch (_) {
      // Keep the last confirmed state while disconnected.
    } finally {
      _polling = false;
    }
  }

  Future<List<ContinuitySession>> fetchOtherSessions() async {
    final res = await _sessions();
    return res.sessions
        .where((s) => !s.isSelf && s.deviceId != _deviceId)
        .toList();
  }

  PlaybackSnapshot? _source(MusicSessions res, AppleState fallback) {
    final song = res.music;
    final now = serverNowSec;
    if (song != null) {
      return song.copyWith(
        positionSec: song.livePositionSec(now),
        updatedAt: now,
      );
    }
    if (res.hasPlayback && _localAudio?.call() != true) return null;
    return PlaybackSnapshot.fromAppleState(
      fallback,
      sourceDeviceId: res.outputId.isEmpty ? _deviceId : res.outputId,
      sourceDeviceName: _deviceName,
    );
  }

  /// A normal play command changes the shared worker. Only the server can
  /// authorize a second step that starts output on this phone.
  Future<bool> claimLocalOutput({bool pullHere = false}) async {
    if (_disposed || _receiving || _deviceId.isEmpty) return false;
    final revision = ++_revision;
    _claimRevision = revision;
    try {
      final res = await _sessions();
      if (_disposed || revision != _revision) return false;
      final song = _source(res, _state?.call() ?? const AppleState());
      final source = song?.sourceDeviceId ?? res.outputId;
      if (source.isNotEmpty && source != _deviceId) {
        if (!pullHere || song == null) return false;
        // This device receives HANDOFF over SSE. Only that path opens audio.
        await api.handoffTo(_deviceId, song);
        return false;
      }
      final granted = await api.claimOutput(_deviceId);
      if (_disposed || revision != _revision || !granted) return false;
      _revision++;
      return true;
    } finally {
      if (_claimRevision == revision) _claimRevision = null;
    }
  }

  Future<Map<String, dynamic>> handoffToDevice(
    ContinuitySession target,
    AppleState state,
  ) async {
    final res = await _sessions();
    final snap = _source(res, state);
    if (_disposed || snap == null || snap.sourceDeviceId == target.deviceId) {
      throw const ApiException(409, 'No transferable song');
    }
    // Ownership checks silence only the local stream after a transfer.
    return api.handoffTo(target.deviceId, snap);
  }

  Future<PlaybackSnapshot?> takeOverFrom(ContinuitySession remote) async {
    if (_disposed || _deviceId.isEmpty) return null;
    final res = await _sessions();
    final snap = res.hasPlayback ? res.music : remote.snapshot;
    if (_disposed || snap == null || snap.mediaType != 'music') return null;
    final source = snap.sourceDeviceId.isEmpty
        ? remote.deviceId
        : snap.sourceDeviceId;
    if (source == _deviceId) return null;
    final now = serverNowSec;
    final adjusted = snap.copyWith(
      positionSec: snap.livePositionSec(now),
      sourceDeviceId: source,
      updatedAt: now,
    );
    await api.handoffTo(_deviceId, adjusted);
    return adjusted;
  }

  void dispose() {
    _disposed = true;
    _heartbeatTimer?.cancel();
    _sse?.dispose();
  }
}
