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
    this.enableSse = true,
  });

  final MusicApi api;
  final Future<bool> Function(PlaybackSnapshot snapshot, String handoffId)
  onIncomingHandoff;
  final Future<void> Function(String targetDeviceName, bool keepWorker)
  onPauseHandoff;
  final void Function()? onSessionsChanged;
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

  String get deviceId => _deviceId;
  String get deviceName => _deviceName;
  double get serverNowSec =>
      DateTime.now().millisecondsSinceEpoch / 1000.0 + _serverOffsetSec;

  Future<void> init({bool isTablet = false}) async {
    _deviceName = _detectDeviceName(isTablet);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey) ?? '';
      if (_deviceRe.hasMatch(saved)) {
        _deviceId = saved;
      } else {
        _deviceId = _generateDeviceId();
        await prefs.setString(_prefKey, _deviceId);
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
        onEvent: _onSseEvent,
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
    if (id.isEmpty) return true;
    if (_handledIds.contains(id)) return false;
    _handledIds.add(id);
    if (_handledIds.length > 64) {
      _handledIds.remove(_handledIds.first);
    }
    return true;
  }

  void _onSseEvent(SseEvent ev) async {
    if (_disposed) return;
    try {
      final data = jsonDecode(ev.data);
      if (data is! Map<String, dynamic>) return;
      if (ev.event == 'HANDOFF') {
        final handoffId = (data['handoffId'] ?? '').toString();
        final snapMap = data['snapshot'];
        if (!_once(handoffId) || snapMap is! Map<String, dynamic>) return;
        final snap = PlaybackSnapshot.fromJson(snapMap);
        final ok = await onIncomingHandoff(snap, handoffId);
        if (ok && handoffId.isNotEmpty && _deviceId.isNotEmpty) {
          await api.continuityAck(handoffId: handoffId, deviceId: _deviceId);
        }
      } else if (ev.event == 'PAUSE_HANDOFF') {
        final handoffId = (data['handoffId'] ?? '').toString();
        if (!_once('pause:$handoffId')) return;
        final targetName = (data['targetDeviceName'] ?? '').toString();
        final keepWorker = data['keepWorker'] == true;
        await onPauseHandoff(targetName, keepWorker);
      } else if (ev.event == 'QUEUE_UPDATED') {
        onSessionsChanged?.call();
      }
    } catch (_) {}
  }

  Future<void> sendHeartbeat(
    AppleState state, {
    required bool localAudioActive,
  }) async {
    if (_disposed || _deviceId.isEmpty) return;
    final snap = localAudioActive
        ? PlaybackSnapshot.fromAppleState(
            state,
            sourceDeviceId: _deviceId,
            sourceDeviceName: _deviceName,
          )
        : null;
    try {
      final serverTime = await api.continuityHeartbeat(
        deviceId: _deviceId,
        deviceName: _deviceName,
        kind: 'phone',
        snapshot: snap,
      );
      if (serverTime != null) {
        _serverOffsetSec =
            serverTime - DateTime.now().millisecondsSinceEpoch / 1000.0;
      }
    } catch (_) {}
  }

  void startHeartbeatLoop(
    AppleState Function() stateProvider,
    bool Function() localAudioProvider,
  ) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_disposed) return;
      if (localAudioProvider()) {
        sendHeartbeat(stateProvider(), localAudioActive: true);
      }
    });
  }

  Future<List<ContinuitySession>> fetchOtherSessions() async {
    final res = await api.continuitySessions(deviceId: _deviceId);
    if (res.serverTime != null) {
      _serverOffsetSec =
          res.serverTime! - DateTime.now().millisecondsSinceEpoch / 1000.0;
    }
    return res.sessions
        .where((s) => !s.isSelf && s.deviceId != _deviceId)
        .toList();
  }

  Future<Map<String, dynamic>> handoffToDevice(
    ContinuitySession target,
    AppleState state,
  ) async {
    final snap = PlaybackSnapshot.fromAppleState(
      state,
      sourceDeviceId: _deviceId,
      sourceDeviceName: _deviceName,
    );
    if (snap == null) {
      throw const ApiException(400, 'Nothing playing');
    }
    final res = await api.handoffTo(target.deviceId, snap);
    final handoffId = (res['handoffId'] ?? '').toString();
    if (handoffId.isNotEmpty) {
      _once('pause:$handoffId');
    }
    return res;
  }

  Future<PlaybackSnapshot?> takeOverFrom(ContinuitySession remote) async {
    final snap = remote.snapshot;
    if (snap == null || _deviceId.isEmpty) return null;
    final adjusted = snap.copyWith(
      positionSec: snap.livePositionSec(serverNowSec),
      sourceDeviceId: remote.deviceId,
      sourceDeviceName: remote.deviceName,
      updatedAt: DateTime.now().millisecondsSinceEpoch / 1000.0,
    );
    final res = await api.handoffTo(_deviceId, adjusted);
    final handoffId = (res['handoffId'] ?? '').toString();
    if (handoffId.isNotEmpty) {
      _once(handoffId);
    }
    final outSnap = res['snapshot'];
    return outSnap is Map<String, dynamic>
        ? PlaybackSnapshot.fromJson(outSnap)
        : adjusted;
  }

  void dispose() {
    _disposed = true;
    _heartbeatTimer?.cancel();
    _sse?.dispose();
  }
}
