import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/sso_client.dart';
import '../models/music_models.dart';
import '../offline/offline_store.dart';

class UnauthorizedException implements Exception {
  const UnauthorizedException();

  @override
  String toString() => 'Unauthorized';
}

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class MusicApi {
  MusicApi({required SsoClient sso, http.Client? httpClient})
    : this._(sso, httpClient ?? http.Client());

  MusicApi._(this._sso, this._http);

  final SsoClient _sso;
  final http.Client _http;
  Future<void> Function()? onAudioDiscontinuity;
  int _lastSentAt = 0;

  Map<String, String> get authHeaders => _sso.authHeaders();
  http.Client get httpClient => _http;

  static String _extractError(String body, int statusCode) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.trim().isNotEmpty) return detail.trim();
        final err = decoded['error'];
        if (err is String && err.trim().isNotEmpty) return err.trim();
      }
    } catch (_) {}
    return 'HTTP $statusCode';
  }

  Future<Map<String, dynamic>> _getJson(String path) async {
    final uri = Uri.parse(
      path.startsWith('http') ? path : '$kMediaOrigin$path',
    );
    final r = await _http.get(uri, headers: _sso.authHeaders()).timeout(const Duration(seconds: 20));
    if (r.statusCode == 401) throw const UnauthorizedException();
    if (r.statusCode >= 400) {
      throw ApiException(r.statusCode, _extractError(r.body, r.statusCode));
    }
    final decoded = jsonDecode(r.body);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final uri = Uri.parse(
      path.startsWith('http') ? path : '$kMediaOrigin$path',
    );
    final r = await _http.post(
      uri,
      headers: _sso.authHeaders({'Content-Type': 'application/json'}),
      body: jsonEncode(body),
    ).timeout(timeout);
    if (r.statusCode == 401) throw const UnauthorizedException();
    if (r.statusCode >= 400) {
      throw ApiException(r.statusCode, _extractError(r.body, r.statusCode));
    }
    if (r.body.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(r.body);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  }

  AppleState? _parseNullableState(Map<String, dynamic> d) {
    if (!d.containsKey('playing') &&
        !d.containsKey('queue') &&
        !d.containsKey('song')) {
      return null;
    }
    return AppleState.fromJson(d);
  }

  Uri audioStreamUri({int burst = 14, bool fresh = true, int? tag}) {
    final params = <String, String>{
      'burst': '${burst.clamp(0, 120)}',
      'fresh': fresh ? '1' : '0',
      if (tag != null) 't': '$tag',
    };
    return Uri.parse('$kMediaOrigin/app/api/audio')
        .replace(queryParameters: params);
  }

  Uri continuityEventsUri({
    required String deviceId,
    required String deviceName,
    String kind = 'phone',
  }) {
    return Uri.parse('$kMediaOrigin/app/api/continuity/events').replace(
      queryParameters: {'deviceId': deviceId, 'kind': kind, 'name': deviceName},
    );
  }

  Uri auxStreamUri() => Uri.parse('$kMediaOrigin/app/api/aux/tv/stream');

  // --- Saved music (own uploads only; Apple Music is never saveable) ---

  Future<List<OfflineTrack>> offlineLibrary() async {
    final d = await _getJson('/app/api/offline/library');
    final raw = d['tracks'];
    if (raw is! List) return const [];
    return raw.map(OfflineTrack.fromJson).whereType<OfflineTrack>().toList();
  }

  Uri offlineAudioUri(String id) => Uri.parse(
    '$kMediaOrigin/app/api/offline/tracks/${Uri.encodeComponent(id)}/audio',
  );

  // --- Apple Music player & catalog ---

  Future<AppleState> getAppleState() async {
    final d = await _getJson('/app/api/apple/state');
    return AppleState.fromJson(d);
  }

  Future<Map<String, dynamic>> appleOp(
    String operation, [
    Map<String, dynamic> payload = const {},
  ]) async {
    final d = await _postJson('/app/api/apple', {
      'operation': operation,
      'payload': payload,
    });
    final err = d['error'];
    if (err is String && err.trim().isNotEmpty) {
      throw ApiException(502, err.trim());
    }
    if (const {'seek', 'skip', 'index', 'play', 'lyricSeek'}.contains(operation)) {
      await onAudioDiscontinuity?.call();
    }
    return d;
  }

  Future<ChartsData> charts() async {
    final d = await appleOp('charts');
    return ChartsData.fromJson(d);
  }

  Future<LibraryPage> library(String kind, {int offset = 0}) async {
    final d = await appleOp('library', {'kind': kind, 'offset': offset});
    return LibraryPage.fromJson(d, kind: kind);
  }

  Future<CollectionDetail> collection(
    String kind,
    String id, {
    bool library = false,
    MusicTrack? fallback,
  }) async {
    final d = await appleOp('collection', {
      'kind': kind,
      'id': id,
      'library': library,
    });
    return CollectionDetail.fromJson(d, fallback: fallback);
  }

  Future<SearchResults> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const SearchResults();
    final safe = trimmed.length > 300 ? trimmed.substring(0, 300) : trimmed;
    final d = await _getJson(
      '/app/api/apple/search?q=${Uri.encodeQueryComponent(safe)}',
    );
    return SearchResults.fromJson(d);
  }

  Future<AppleState?> playIds(List<String> ids, {int index = 0}) async {
    final d = await appleOp('play', {'ids': ids, 'index': index});
    return _parseNullableState(d);
  }

  Future<AppleState?> playCollection(
    String kind,
    String id, {
    bool library = false,
  }) async {
    final d = await appleOp('play', {
      'kind': kind,
      'id': id,
      'library': library,
    });
    return _parseNullableState(d);
  }

  Future<AppleState?> togglePlay() async =>
      _parseNullableState(await appleOp('toggle'));

  Future<AppleState?> pause() async =>
      _parseNullableState(await appleOp('pause'));

  /// Only the explicit account-wide Stop control should issue this command.
  Future<AppleState> stop() async {
    final result = await appleOp('stop');
    if (result['stopSkipped'] == true || result['ok'] == false) {
      throw const ApiException(409, 'Playback changed');
    }
    return const AppleState(stopped: true);
  }

  Future<AppleState?> skip(int delta) async =>
      _parseNullableState(await appleOp('skip', {'delta': delta}));

  Future<AppleState?> seek(double positionSec) async => _parseNullableState(
    await appleOp('seek', {'position': positionSec < 0 ? 0.0 : positionSec}),
  );

  Future<AppleState?> jumpToIndex(int index) async =>
      _parseNullableState(await appleOp('index', {'index': index}));

  Future<AppleState?> setVolume(double value) async => _parseNullableState(
    await appleOp('volume', {'value': value.clamp(0.0, 1.0)}),
  );

  Future<AppleState?> setShuffle(bool enabled) async =>
      _parseNullableState(await appleOp('shuffle', {'value': enabled ? 1 : 0}));

  Future<AppleState?> setRepeat(int mode) async =>
      _parseNullableState(await appleOp('repeat', {'value': mode.clamp(0, 2)}));

  Future<void> queueNext(MusicTrack track) async {
    final payload = track.isCollection
        ? {'kind': track.normalizedKind, 'id': track.id}
        : {
            'ids': [track.bestId],
          };
    await appleOp('queueNext', payload);
  }

  Future<void> queueLater(MusicTrack track) async {
    final payload = track.isCollection
        ? {'kind': track.normalizedKind, 'id': track.id}
        : {
            'ids': [track.bestId],
          };
    await appleOp('queueLater', payload);
  }

  Future<LyricsData> lyrics() async {
    final d = await appleOp('lyrics');
    return LyricsData.fromJson(d);
  }

  Future<void> seekLyricLine(int index) async {
    await appleOp('lyricSeek', {'index': index});
  }

  Future<void> addToLibrary(String id, {String kind = 'song'}) async {
    await appleOp('addToLibrary', {
      'id': id,
      if (kind.isNotEmpty) 'kind': kind,
    });
  }

  Future<void> addToPlaylist(String playlistId, String songId) async {
    await appleOp('addToPlaylist', {
      'playlistId': playlistId,
      'songId': songId,
    });
  }

  Future<void> createPlaylist(String name) async {
    await appleOp('createPlaylist', {'name': name.trim()});
  }

  Future<StreamerSettings> getStreamerSettings() async {
    final d = await appleOp('settings');
    return StreamerSettings.fromJson(d);
  }

  Future<StreamerSettings> updateStreamerSettings({
    bool? crossfade,
    int? crossfadeSeconds,
    bool? autoSkipEnabled,
    double? autoSkipSeconds,
    bool? autoLoopPlaylist,
    bool? autoPlayPlaylist,
  }) async {
    final patch = <String, dynamic>{
      'crossfade': ?crossfade,
      if (crossfadeSeconds != null)
        'crossfadeSeconds': crossfadeSeconds.clamp(1, 12),
      'autoSkipEnabled': ?autoSkipEnabled,
      if (autoSkipSeconds != null)
        'autoSkipSeconds': autoSkipSeconds.clamp(0.5, 10.0),
      'autoLoopPlaylist': ?autoLoopPlaylist,
      'autoPlayPlaylist': ?autoPlayPlaylist,
    };
    final d = await appleOp('settings', patch);
    return StreamerSettings.fromJson(d);
  }

  // --- Continuity / Device Handoff ---

  Future<({double? serverTime, bool displaced})> continuityHeartbeat({
    required String deviceId,
    required String deviceName,
    String kind = 'phone',
    PlaybackSnapshot? snapshot,
    bool stopped = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastSentAt = now > _lastSentAt ? now : _lastSentAt + 1;
    final d = await _postJson('/app/api/continuity/heartbeat', {
      'mediaType': 'music',
      if (stopped && snapshot == null) 'stopped': true,
      'sentAt': _lastSentAt,
      'deviceId': deviceId,
      'deviceName': deviceName,
      'kind': kind,
      'snapshot': snapshot?.toJson(),
    });
    final st = d['serverTime'];
    final output = d['output'];
    final elsewhere = output is Map && output['deviceId'] != deviceId;
    return (
      serverTime: st is num ? st.toDouble() : null,
      displaced: d['pending'] != true &&
          d['stale'] != true &&
          (d['granted'] == false || elsewhere),
    );
  }

  Future<MusicSessions> continuitySessions({String deviceId = ''}) async {
    final qs = deviceId.isNotEmpty
        ? '?deviceId=${Uri.encodeQueryComponent(deviceId)}'
        : '';
    final d = await _getJson('/app/api/continuity/sessions$qs');
    return MusicSessions.fromJson(d);
  }

  Future<bool> claimOutput(String deviceId) async {
    final d = await _postJson('/app/api/continuity/claim-output', {
      'deviceId': deviceId,
      'commandId': 'music_${DateTime.now().microsecondsSinceEpoch}',
    });
    final output = d['output'];
    return d['granted'] == true &&
        d['pending'] != true &&
        output is Map &&
        output['deviceId'] == deviceId;
  }

  Future<Map<String, dynamic>> handoffTo(
    String targetDeviceId,
    PlaybackSnapshot snapshot,
  ) async {
    // The target has 25 seconds to prepare playback and acknowledge it.
    final result = await _postJson('/app/api/continuity/handoff', {
      'targetDeviceId': targetDeviceId,
      'snapshot': snapshot.toJson(),
    }, timeout: const Duration(seconds: 32));
    if (result['ok'] != true) throw const ApiException(409, 'Handoff failed');
    return result;
  }

  Future<void> continuityAck({
    required String handoffId,
    required String deviceId,
  }) async {
    final result = await _postJson('/app/api/continuity/ack', {
      'handoffId': handoffId,
      'deviceId': deviceId,
    });
    if (result['ok'] != true) throw const ApiException(409, 'Handoff expired');
  }

  Future<void> continuityQueueAdd({
    required String targetDeviceId,
    required MusicTrack track,
    String mode = 'later',
  }) async {
    final art = track.sizedArtwork(400);
    await _postJson('/app/api/continuity/queue/add', {
      'targetDeviceId': targetDeviceId,
      'mode': mode == 'next' ? 'next' : 'later',
      'item': {
        'mediaType': 'music',
        'itemId': track.bestId,
        'title': track.title,
        'subtitle': track.artist,
        'artworkUrl': (art.startsWith('https://') || art.startsWith('/'))
            ? art
            : '',
      },
    });
  }

  // --- Pass the Aux Host Controls ---

  Future<AuxSession?> getAuxSession() async {
    final d = await _getJson('/app/api/aux/session');
    if (d['active'] != true || d['session'] is! Map<String, dynamic>) {
      return null;
    }
    return AuxSession.fromJson(d['session'] as Map<String, dynamic>);
  }

  Future<AuxSession?> startAuxSession({
    int ttlMinutes = 240,
    int skipThreshold = 2,
    bool rotate = false,
  }) async {
    final d = await _postJson('/app/api/aux/session', {
      'ttlMinutes': ttlMinutes,
      'skipThreshold': skipThreshold,
      if (rotate) 'rotate': true,
    });
    if (d['active'] != true || d['session'] is! Map<String, dynamic>) {
      return null;
    }
    return AuxSession.fromJson(d['session'] as Map<String, dynamic>);
  }

  Future<AuxSession?> controlAuxSession(
    String action, [
    Map<String, dynamic> extra = const {},
  ]) async {
    final d = await _postJson('/app/api/aux/session/control', {
      'action': action,
      ...extra,
    });
    if (d['active'] != true || d['session'] is! Map<String, dynamic>) {
      return null;
    }
    return AuxSession.fromJson(d['session'] as Map<String, dynamic>);
  }

  Future<AuxSession?> pauseAux() => controlAuxSession('pause');
  Future<AuxSession?> resumeAux() => controlAuxSession('resume');
  Future<AuxSession?> closeAux() => controlAuxSession('close');
  Future<AuxSession?> extendAux([int ttlMinutes = 60]) =>
      controlAuxSession('extend', {'ttlMinutes': ttlMinutes});
  Future<AuxSession?> kickAuxGuest(
    String guestId, {
    bool removeTracks = true,
  }) => controlAuxSession('kick', {
    'guestId': guestId,
    'removeTracks': removeTracks,
  });
  Future<AuxSession?> removeAuxTrack(String queueItemId) =>
      controlAuxSession('remove', {'queueItemId': queueItemId});
  Future<AuxSession?> approveAuxTrack([String queueItemId = '']) =>
      controlAuxSession('play_next', {
        if (queueItemId.isNotEmpty) 'queueItemId': queueItemId,
      });
  Future<AuxSession?> skipAuxTrack() => controlAuxSession('skip');
}
