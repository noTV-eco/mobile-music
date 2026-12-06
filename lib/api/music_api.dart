import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/sso_client.dart';
import '../models/music_models.dart';

class UnauthorizedException implements Exception {
  const UnauthorizedException();
}

class MusicApi {
  MusicApi({required SsoClient sso, http.Client? httpClient})
      : this._(sso, httpClient ?? http.Client());

  MusicApi._(this._sso, this._http);

  final SsoClient _sso;
  final http.Client _http;

  Map<String, String> get authHeaders => _sso.authHeaders();

  Future<Map<String, dynamic>> _getJson(String path) async {
    final uri = Uri.parse(path.startsWith('http') ? path : '$kMediaOrigin$path');
    final r = await _http.get(uri, headers: _sso.authHeaders());
    if (r.statusCode == 401) throw const UnauthorizedException();
    if (r.statusCode >= 400) throw Exception('HTTP ${r.statusCode}: ${r.body}');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _postJson(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse(path.startsWith('http') ? path : '$kMediaOrigin$path');
    final r = await _http.post(
      uri,
      headers: _sso.authHeaders({'Content-Type': 'application/json'}),
      body: jsonEncode(body),
    );
    if (r.statusCode == 401) throw const UnauthorizedException();
    if (r.statusCode >= 400) throw Exception('HTTP ${r.statusCode}: ${r.body}');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<AppleState> getAppleState() async {
    final d = await _getJson('/app/api/apple/state');
    return AppleState.fromJson(d);
  }

  Future<Map<String, dynamic>> appleOp(String operation, [Map<String, dynamic> payload = const {}]) {
    return _postJson('/app/api/apple', {'operation': operation, 'payload': payload});
  }

  Future<List<MusicTrack>> charts() async {
    final d = await appleOp('charts');
    final list = (d['items'] ?? d['songs'] ?? d['charts'] ?? const []) as List;
    return list.whereType<Map<String, dynamic>>().map(MusicTrack.fromJson).toList();
  }

  Future<List<MusicTrack>> library(String kind, {int offset = 0}) async {
    final d = await appleOp('library', {'kind': kind, 'offset': offset});
    final list = (d['items'] ?? d['songs'] ?? d['playlists'] ?? d['albums'] ?? const []) as List;
    return list.whereType<Map<String, dynamic>>().map(MusicTrack.fromJson).toList();
  }

  Future<({String title, List<MusicTrack> tracks})> collection(String kind, String id, {bool library = false}) async {
    final d = await appleOp('collection', {'kind': kind, 'id': id, 'library': library});
    final raw = (d['tracks'] ?? d['items'] ?? const []) as List;
    return (
      title: (d['title'] ?? d['name'] ?? 'Collection').toString(),
      tracks: raw.whereType<Map<String, dynamic>>().map(MusicTrack.fromJson).toList(),
    );
  }

  Future<List<MusicTrack>> search(String query) async {
    final d = await _getJson('/app/api/apple/search?q=${Uri.encodeQueryComponent(query.trim())}');
    final out = <MusicTrack>[];
    for (final key in const ['songs', 'albums', 'playlists', 'items']) {
      final list = d[key];
      if (list is List) {
        out.addAll(list.whereType<Map<String, dynamic>>().map(MusicTrack.fromJson));
      }
    }
    return out;
  }

  Future<void> playIds(List<String> ids, {int index = 0}) => appleOp('play', {'ids': ids, 'index': index});

  Future<void> playCollection(String kind, String id) => appleOp('play', {'kind': kind, 'id': id});

  Future<void> togglePlay() => appleOp('toggle');

  Future<void> pause() => appleOp('pause');

  Future<void> skip(int delta) => appleOp('skip', {'delta': delta});

  Future<void> seek(double positionSec) => appleOp('seek', {'position': positionSec});

  Future<void> jumpToIndex(int index) => appleOp('index', {'index': index});

  Future<void> setVolume(double value) => appleOp('volume', {'value': value.clamp(0.0, 1.0)});

  Future<void> setShuffle(bool enabled) => appleOp('shuffle', {'value': enabled ? 1 : 0});

  Future<void> setRepeat(int mode) => appleOp('repeat', {'value': mode.clamp(0, 2)});

  Future<void> queueNext(MusicTrack track) {
    final payload = track.isCollection ? {'kind': track.kind, 'id': track.id} : {'ids': [track.id]};
    return appleOp('queueNext', payload);
  }

  Future<List<LyricLine>> lyrics() async {
    final d = await appleOp('lyrics');
    final list = (d['lines'] ?? d['lyrics'] ?? const []) as List;
    return list.whereType<Map<String, dynamic>>().map(LyricLine.fromJson).toList();
  }

  Future<void> seekLyricLine(int index) => appleOp('lyricSeek', {'index': index});

  Future<void> addToLibrary(String id) => appleOp('addToLibrary', {'id': id});

  Future<List<ContinuitySession>> continuitySessions() async {
    final d = await _getJson('/app/api/continuity/sessions');
    return (d['sessions'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ContinuitySession.fromJson)
        .toList();
  }

  Future<void> handoffTo(String deviceId) => _postJson('/app/api/continuity/handoff', {'targetDeviceId': deviceId});
}
