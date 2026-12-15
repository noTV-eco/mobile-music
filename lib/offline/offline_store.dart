import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Saved music on this phone.
///
/// Only tracks listed by `GET /app/api/offline/library` can be saved: the
/// account's own audio uploads. Apple Music plays as a live, copy-protected
/// capture and is never saved (server: `offline_library.py`).
///
/// Layout: `<dir>/<id>.audio` per track, `<id>.part` while downloading
/// (resumed with `Range` + `If-Range` on the next try), and `index.json`
/// (written atomically). The files are the source of truth: [load] drops
/// index rows whose file is gone and files nobody indexes.
///
/// pinned = saved on demand (never evicted automatically); not pinned =
/// cached automatically after playing (least recently used goes first when
/// the size limit is reached).

const int _mb = 1024 * 1024;
const List<int> offlineLimitSteps = [
  256 * _mb,
  512 * _mb,
  1024 * _mb,
  2048 * _mb,
  4096 * _mb,
  8192 * _mb,
  16384 * _mb,
];

class OfflineTrack {
  const OfflineTrack({
    required this.id,
    required this.title,
    this.artist = '',
    this.mime = '',
    this.sizeBytes = 0,
    this.etag = '',
    this.audioUrl = '',
  });

  final String id;
  final String title;
  final String artist;
  final String mime;
  final int sizeBytes;
  final String etag;
  final String audioUrl;

  static final RegExp _id = RegExp(r'^[A-Za-z0-9._-]{1,160}$');

  static OfflineTrack? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}';
    if (!_id.hasMatch(id) || raw['saveable'] == false) return null;
    return OfflineTrack(
      id: id,
      title: '${raw['title'] ?? ''}',
      artist: '${raw['artist'] ?? ''}',
      mime: '${raw['mime'] ?? ''}',
      sizeBytes: (raw['sizeBytes'] as num?)?.toInt() ?? 0,
      etag: '${raw['etag'] ?? ''}',
      audioUrl: '${raw['audioUrl'] ?? ''}',
    );
  }
}

class OfflineEntry {
  const OfflineEntry({
    required this.id,
    required this.title,
    required this.artist,
    required this.mime,
    required this.size,
    required this.etag,
    required this.pinned,
    required this.addedAt,
    required this.lastUsed,
  });

  final String id;
  final String title;
  final String artist;
  final String mime;
  final int size;
  final String etag;
  final bool pinned;
  final int addedAt;
  final int lastUsed;

  OfflineEntry copyWith({bool? pinned, int? lastUsed}) => OfflineEntry(
    id: id,
    title: title,
    artist: artist,
    mime: mime,
    size: size,
    etag: etag,
    pinned: pinned ?? this.pinned,
    addedAt: addedAt,
    lastUsed: lastUsed ?? this.lastUsed,
  );

  OfflineTrack get track => OfflineTrack(
    id: id,
    title: title,
    artist: artist,
    mime: mime,
    sizeBytes: size,
    etag: etag,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'mime': mime,
    'size': size,
    'etag': etag,
    'pinned': pinned,
    'addedAt': addedAt,
    'lastUsed': lastUsed,
  };

  static OfflineEntry? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String) return null;
    return OfflineEntry(
      id: raw['id'] as String,
      title: '${raw['title'] ?? ''}',
      artist: '${raw['artist'] ?? ''}',
      mime: '${raw['mime'] ?? ''}',
      size: (raw['size'] as num?)?.toInt() ?? 0,
      etag: '${raw['etag'] ?? ''}',
      pinned: raw['pinned'] == true,
      addedAt: (raw['addedAt'] as num?)?.toInt() ?? 0,
      lastUsed: (raw['lastUsed'] as num?)?.toInt() ?? 0,
    );
  }
}

class OfflineSettings {
  const OfflineSettings({
    this.autoCache = true,
    this.wifiOnly = true,
    this.limitBytes = 2048 * _mb,
  });

  final bool autoCache;
  final bool wifiOnly;
  final int limitBytes;

  OfflineSettings copyWith({bool? autoCache, bool? wifiOnly, int? limitBytes}) {
    return OfflineSettings.sanitize({
      'autoCache': autoCache ?? this.autoCache,
      'wifiOnly': wifiOnly ?? this.wifiOnly,
      'limitBytes': limitBytes ?? this.limitBytes,
    });
  }

  Map<String, Object?> toJson() => {
    'autoCache': autoCache,
    'wifiOnly': wifiOnly,
    'limitBytes': limitBytes,
  };

  static OfflineSettings sanitize(Object? raw) {
    const d = OfflineSettings();
    if (raw is! Map) return d;
    final limit = (raw['limitBytes'] as num?)?.toInt();
    return OfflineSettings(
      autoCache: raw['autoCache'] is bool
          ? raw['autoCache'] as bool
          : d.autoCache,
      wifiOnly: raw['wifiOnly'] is bool ? raw['wifiOnly'] as bool : d.wifiOnly,
      limitBytes: offlineLimitSteps.contains(limit) ? limit! : d.limitBytes,
    );
  }
}

/// Network kind, as far as the app can tell.
enum NetworkKind { none, wifi, mobile, other, unknown }

class OfflineUsage {
  const OfflineUsage(this.saved, this.cached, this.count);
  final int saved;
  final int cached;
  final int count;
  int get total => saved + cached;
}

OfflineUsage offlineUsage(Iterable<OfflineEntry> entries) {
  var saved = 0, cached = 0, count = 0;
  for (final e in entries) {
    count++;
    if (e.pinned) {
      saved += e.size;
    } else {
      cached += e.size;
    }
  }
  return OfflineUsage(saved, cached, count);
}

/// Cached (not pinned) tracks to drop, least recently used first, so that
/// [incoming] more bytes fit under [limit]. `fits` is false when even
/// dropping every cached track is not enough.
({List<String> evict, bool fits}) planEviction(
  Iterable<OfflineEntry> entries,
  int limit, {
  int incoming = 0,
  String? keepId,
}) {
  final list = entries.where((e) => e.id != keepId).toList();
  var total = list.fold<int>(0, (n, e) => n + e.size) + incoming;
  final candidates = list.where((e) => !e.pinned).toList()
    ..sort((a, b) => a.lastUsed.compareTo(b.lastUsed));
  final evict = <String>[];
  for (final e in candidates) {
    if (total <= limit) break;
    evict.add(e.id);
    total -= e.size;
  }
  return (evict: evict, fits: total <= limit);
}

bool autoCacheAllowed(OfflineSettings s, NetworkKind net) {
  if (!s.autoCache || net == NetworkKind.none) return false;
  if (!s.wifiOnly) return true;
  return net == NetworkKind.wifi || net == NetworkKind.other;
}

class OfflineException implements Exception {
  const OfflineException(this.code);

  /// `full`, `download_failed`, `changed`, `unauthorized`, `offline`.
  final String code;

  @override
  String toString() => 'OfflineException($code)';
}

class OfflineStore extends ChangeNotifier {
  OfflineStore({
    required this.directory,
    required this.client,
    required this.origin,
    required this.headers,
    this.network,
    int Function()? now,
  }) : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final Directory directory;
  final http.Client client;
  final String origin;
  final Map<String, String> Function() headers;

  /// Current network kind; null means unknown (treated as allowed for
  /// automatic caching only when "Wi-Fi only" is off).
  final Future<NetworkKind> Function()? network;
  final int Function() _now;

  final Map<String, OfflineEntry> _entries = {};
  OfflineSettings _settings = const OfflineSettings();

  /// Download progress 0..1 per track id while a download runs.
  final ValueNotifier<Map<String, double>> progress = ValueNotifier(const {});
  final Map<String, Future<OfflineEntry?>> _jobs = {};
  Future<void> _queue = Future.value();
  bool _loaded = false;

  OfflineSettings get settings => _settings;
  Iterable<OfflineEntry> get entries => _entries.values;
  OfflineUsage get usage => offlineUsage(_entries.values);
  bool has(String id) => _entries.containsKey(id);
  bool isPinned(String id) => _entries[id]?.pinned ?? false;
  OfflineEntry? entry(String id) => _entries[id];

  File _audio(String id) => File('${directory.path}/$id.audio');
  File _part(String id) => File('${directory.path}/$id.part');
  File get _index => File('${directory.path}/index.json');

  /// Local file for [id], or null when this phone has no complete copy.
  File? fileFor(String id) {
    if (!_entries.containsKey(id)) return null;
    final f = _audio(id);
    return f.existsSync() ? f : null;
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    await directory.create(recursive: true);
    try {
      final raw = jsonDecode(await _index.readAsString());
      if (raw is Map) {
        _settings = OfflineSettings.sanitize(raw['settings']);
        final list = raw['entries'];
        if (list is List) {
          for (final r in list) {
            final e = OfflineEntry.fromJson(r);
            if (e != null) _entries[e.id] = e;
          }
        }
      }
    } catch (_) {
      // No index yet or unreadable: start empty, files below get cleaned up.
    }
    // Reconcile with the files on disk.
    _entries.removeWhere((id, _) => !_audio(id).existsSync());
    await for (final f in directory.list()) {
      if (f is! File) continue;
      final name = f.uri.pathSegments.last;
      if (name.endsWith('.audio') &&
          !_entries.containsKey(name.substring(0, name.length - 6))) {
        await f.delete().catchError((_) => f);
      }
    }
    await _persist();
  }

  Future<void> _persist() async {
    final tmp = File('${_index.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'settings': _settings.toJson(),
        'entries': _entries.values.map((e) => e.toJson()).toList(),
      }),
      flush: true,
    );
    await tmp.rename(_index.path);
    notifyListeners();
  }

  Future<void> updateSettings(OfflineSettings next) async {
    _settings = next;
    await _trim();
    await _persist();
  }

  Future<void> _trim() async {
    final plan = planEviction(_entries.values, _settings.limitBytes);
    for (final id in plan.evict) {
      await _drop(id);
    }
  }

  Future<void> _drop(String id) async {
    _entries.remove(id);
    for (final f in [_audio(id), _part(id)]) {
      if (await f.exists()) await f.delete().catchError((_) => f);
    }
  }

  Future<void> remove(String id) async {
    await _drop(id);
    await _persist();
  }

  /// Empty the automatic cache; with [onlyCached] false also remove saved songs.
  Future<void> clear({bool onlyCached = true}) async {
    for (final e in _entries.values.toList()) {
      if (!onlyCached || !e.pinned) await _drop(e.id);
    }
    await _persist();
  }

  Future<void> touch(String id) async {
    final e = _entries[id];
    if (e == null) return;
    _entries[id] = e.copyWith(lastUsed: _now());
    await _persist();
  }

  /// Save a track. [pinned] true: the user asked for it; false: automatic
  /// cache after playing (skipped when the settings or network say no).
  /// Downloads run one at a time.
  Future<OfflineEntry?> save(OfflineTrack t, {bool pinned = true}) async {
    await load();
    final existing = _entries[t.id];
    if (existing != null) {
      if (pinned && !existing.pinned) {
        _entries[t.id] = existing.copyWith(pinned: true);
        await _persist();
      }
      return _entries[t.id];
    }
    if (!pinned) {
      final net = await (network?.call() ?? Future.value(NetworkKind.unknown));
      if (!autoCacheAllowed(_settings, net)) return null;
    }
    final running = _jobs[t.id];
    if (running != null) return running;
    final job = _enqueue(() => _download(t, pinned));
    _jobs[t.id] = job;
    try {
      return await job;
    } finally {
      _jobs.remove(t.id);
    }
  }

  Future<T> _enqueue<T>(Future<T> Function() task) {
    final c = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        c.complete(await task());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  void _setProgress(String id, double? value) {
    final next = Map<String, double>.from(progress.value);
    if (value == null) {
      next.remove(id);
    } else {
      next[id] = value;
    }
    progress.value = next;
  }

  Future<OfflineEntry?> _download(OfflineTrack t, bool pinned) async {
    final plan = planEviction(
      _entries.values,
      _settings.limitBytes,
      incoming: t.sizeBytes,
      keepId: t.id,
    );
    if (!plan.fits) throw const OfflineException('full');
    final part = _part(t.id);
    var have = await part.exists() ? await part.length() : 0;
    final uri = Uri.parse(
      '$origin/app/api/offline/tracks/${Uri.encodeComponent(t.id)}/audio',
    );
    final req = http.Request('GET', uri)..headers.addAll(headers());
    if (have > 0 && t.etag.isNotEmpty) {
      req.headers['Range'] = 'bytes=$have-';
      req.headers['If-Range'] = t.etag;
    }
    _setProgress(t.id, t.sizeBytes > 0 ? have / t.sizeBytes : 0);
    try {
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode == 401) throw const OfflineException('unauthorized');
      if (res.statusCode == 409) throw const OfflineException('changed');
      if (res.statusCode != 200 && res.statusCode != 206) {
        throw const OfflineException('download_failed');
      }
      final etag = res.headers['etag'] ?? t.etag;
      if (res.statusCode == 200) have = 0; // whole file (changed or no resume)
      final sink = part.openWrite(
        mode: have > 0 ? FileMode.append : FileMode.write,
      );
      var got = have;
      try {
        await for (final chunk in res.stream.timeout(
          const Duration(seconds: 60),
        )) {
          sink.add(chunk);
          got += chunk.length;
          if (t.sizeBytes > 0) _setProgress(t.id, got / t.sizeBytes);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (t.sizeBytes > 0 && got != t.sizeBytes) {
        await part.delete().catchError((_) => part);
        throw const OfflineException('download_failed');
      }
      for (final id in plan.evict) {
        await _drop(id);
      }
      await part.rename(_audio(t.id).path);
      final now = _now();
      final e = OfflineEntry(
        id: t.id,
        title: t.title,
        artist: t.artist,
        mime: t.mime,
        size: got,
        etag: etag,
        pinned: pinned,
        addedAt: now,
        lastUsed: now,
      );
      _entries[t.id] = e;
      await _persist();
      return e;
    } on OfflineException {
      rethrow;
    } on SocketException {
      // Keep the .part file: the next attempt resumes from there.
      throw const OfflineException('offline');
    } on TimeoutException {
      throw const OfflineException('offline');
    } on http.ClientException {
      throw const OfflineException('offline');
    } finally {
      _setProgress(t.id, null);
    }
  }

  @override
  void dispose() {
    progress.dispose();
    super.dispose();
  }
}

/// Short human size: 1.5 GB / 1,5 GB.
String formatBytes(int bytes, {bool de = false, bool ru = false}) {
  final units = ru
      ? const ['Б', 'КБ', 'МБ', 'ГБ', 'ТБ']
      : const ['B', 'KB', 'MB', 'GB', 'TB'];
  var x = bytes.toDouble().clamp(0, double.infinity);
  var i = 0;
  while (x >= 1024 && i < units.length - 1) {
    x /= 1024;
    i++;
  }
  final digits = (i == 0 || x >= 100) ? 0 : 1;
  var s = x.toStringAsFixed(digits);
  if (digits == 1 && s.endsWith('.0')) s = s.substring(0, s.length - 2);
  if (de || ru) s = s.replaceAll('.', ',');
  return '$s ${units[i]}';
}
