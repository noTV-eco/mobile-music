const String kMediaOrigin = 'https://media.noemt.dev';
const String kAccountOrigin = 'https://account.noemt.dev';
const String kMediaWsOrigin = 'wss://media.noemt.dev';

double _toDouble(dynamic value, [double fallback = 0.0]) {
  if (value is num) {
    final d = value.toDouble();
    return d.isFinite ? d : fallback;
  }
  if (value is String) {
    final parsed = double.tryParse(value);
    if (parsed != null && parsed.isFinite) return parsed;
  }
  return fallback;
}

double? _toNullableDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) {
    final d = value.toDouble();
    return d.isFinite ? d : null;
  }
  if (value is String) {
    final parsed = double.tryParse(value);
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }
  return null;
}

int _toInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

String _formatArtworkUrl(String raw, int size) {
  if (raw.isEmpty) return '';
  return raw
      .replaceAll('{w}', '$size')
      .replaceAll('{h}', '$size')
      .replaceAll('{f}', 'jpg')
      .replaceAll('/600x600', '/${size}x$size');
}

/// Formats seconds as m:ss, or h:mm:ss for an hour or more.
String formatDuration(double seconds) {
  final total = seconds.isFinite && seconds > 0 ? seconds.floor() : 0;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

class MusicTrack {
  const MusicTrack({
    required this.id,
    this.playId = '',
    required this.title,
    this.artist = '',
    this.album = '',
    this.artwork = '',
    this.durationSec = 0,
    this.kind = 'song',
    this.inLibrary = false,
    this.explicit = false,
    this.trackNumber = 0,
    this.reason = '',
    this.source = 'apple',
  });

  final String id;
  final String playId;
  final String title;
  final String artist;
  final String album;
  final String artwork;
  final double durationSec;
  final String kind;
  final bool inLibrary;
  final bool explicit;
  final int trackNumber;
  final String reason;
  final String source;

  /// Canonical playable identifier (matches web `pid(t)` and TV `bestId`).
  String get bestId => playId.isNotEmpty ? playId : id;

  String get normalizedKind {
    switch (kind.toLowerCase()) {
      case 'album':
      case 'albums':
      case 'library-albums':
        return 'album';
      case 'playlist':
      case 'playlists':
      case 'library-playlists':
        return 'playlist';
      case 'artist':
      case 'artists':
      case 'library-artists':
        return 'artist';
      case 'station':
      case 'stations':
        return 'station';
      default:
        return 'song';
    }
  }

  bool get isCollection {
    final k = normalizedKind;
    return k == 'album' || k == 'playlist' || k == 'artist' || k == 'station';
  }

  bool get isArtist => normalizedKind == 'artist';
  bool get isStation => normalizedKind == 'station';

  String sizedArtwork([int size = 400]) => _formatArtworkUrl(artwork, size);

  factory MusicTrack.fromJson(Map<String, dynamic> j) {
    final attrs = j['attributes'] is Map<String, dynamic>
        ? j['attributes'] as Map<String, dynamic>
        : null;
    final rawArt = j['artwork'] ?? j['thumbnail'] ?? attrs?['artwork'];
    String artUrl = '';
    if (rawArt is String) {
      artUrl = rawArt;
    } else if (rawArt is Map<String, dynamic>) {
      artUrl = (rawArt['url'] ?? '').toString();
    }
    final durMs = _toNullableDouble(
      j['durationInMillis'] ?? attrs?['durationInMillis'],
    );
    final durSec = _toNullableDouble(j['durationSec'] ?? j['duration']);
    final rawId = (j['id'] ?? j['catalogId'] ?? '').toString();
    final rawPlayId = (j['playId'] ?? '').toString();
    final isLib =
        j['library'] == true ||
        j['inLibrary'] == true ||
        rawId.startsWith('l.') ||
        rawId.startsWith('p.') ||
        rawId.startsWith('i.');
    return MusicTrack(
      id: rawId,
      playId: rawPlayId,
      title: (j['title'] ?? j['name'] ?? attrs?['name'] ?? '').toString(),
      artist:
          (j['artist'] ??
                  j['artistName'] ??
                  attrs?['artistName'] ??
                  attrs?['curatorName'] ??
                  '')
              .toString(),
      album: (j['album'] ?? j['albumName'] ?? attrs?['albumName'] ?? '')
          .toString(),
      artwork: artUrl,
      durationSec: durSec ?? (durMs != null ? durMs / 1000.0 : 0.0),
      kind: (j['kind'] ?? j['type'] ?? 'song').toString(),
      inLibrary: isLib,
      explicit: j['explicit'] == true,
      trackNumber: _toInt(j['trackNumber'] ?? attrs?['trackNumber']),
      reason: (j['reason'] ?? '').toString(),
      source: (j['source'] ?? 'apple').toString(),
    );
  }
}

class AppleState {
  const AppleState({
    this.ready = false,
    this.authorized = false,
    this.playing = false,
    this.playbackState = 0,
    this.transportPending = false,
    this.stopped = false,
    this.title = '',
    this.artist = '',
    this.album = '',
    this.artwork = '',
    this.positionSec = 0,
    this.durationSec = 0,
    this.volume = 1.0,
    this.shuffle = false,
    this.repeat = 0,
    this.queueIndex = 0,
    this.queue = const [],
    this.songId = '',
    this.playId = '',
    this.song,
    this.crossfading = false,
    this.error,
  });

  final bool ready;
  final bool authorized;
  final bool playing;
  final int playbackState;
  final bool transportPending;
  final bool stopped;
  final String title;
  final String artist;
  final String album;
  final String artwork;
  final double positionSec;
  final double durationSec;
  final double volume;
  final bool shuffle;
  final int repeat;
  final int queueIndex;
  final List<MusicTrack> queue;
  final String songId;
  final String playId;
  final MusicTrack? song;
  final bool crossfading;
  final String? error;

  bool get hasSong =>
      title.isNotEmpty || songId.isNotEmpty || playId.isNotEmpty;

  String get bestSongId => playId.isNotEmpty ? playId : songId;

  String sizedArtwork([int size = 512]) => _formatArtworkUrl(artwork, size);

  AppleState copyWith({
    bool? ready,
    bool? authorized,
    bool? playing,
    int? playbackState,
    String? title,
    String? artist,
    String? album,
    String? artwork,
    double? positionSec,
    double? durationSec,
    double? volume,
    bool? shuffle,
    int? repeat,
    int? queueIndex,
    List<MusicTrack>? queue,
    String? songId,
    String? playId,
    MusicTrack? song,
    bool? crossfading,
    String? error,
  }) {
    return AppleState(
      ready: ready ?? this.ready,
      authorized: authorized ?? this.authorized,
      playing: playing ?? this.playing,
      playbackState: playbackState ?? this.playbackState,
      transportPending: transportPending,
      stopped: stopped,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      artwork: artwork ?? this.artwork,
      positionSec: positionSec ?? this.positionSec,
      durationSec: durationSec ?? this.durationSec,
      volume: volume ?? this.volume,
      shuffle: shuffle ?? this.shuffle,
      repeat: repeat ?? this.repeat,
      queueIndex: queueIndex ?? this.queueIndex,
      queue: queue ?? this.queue,
      songId: songId ?? this.songId,
      playId: playId ?? this.playId,
      song: song ?? this.song,
      crossfading: crossfading ?? this.crossfading,
      error: error ?? this.error,
    );
  }

  factory AppleState.fromJson(Map<String, dynamic> j) {
    // Worker returns `song: {...}` (and `index`); also support legacy `nowPlaying` / `queueIndex`.
    final songMap = j['song'] is Map<String, dynamic>
        ? j['song'] as Map<String, dynamic>
        : (j['nowPlaying'] is Map<String, dynamic>
              ? j['nowPlaying'] as Map<String, dynamic>
              : null);
    final parsedSong = songMap != null ? MusicTrack.fromJson(songMap) : null;
    final meta = songMap ?? j;
    final rawQ = (j['queue'] as List?) ?? const [];
    final rawArt = meta['artwork'] ?? j['artwork'];
    String artUrl = '';
    if (rawArt is String) {
      artUrl = rawArt;
    } else if (rawArt is Map<String, dynamic>) {
      artUrl = (rawArt['url'] ?? '').toString();
    }
    final duration = _toDouble(j['duration'] ?? meta['duration']);
    final position = _toDouble(j['position'] ?? meta['position']);
    final songId = (meta['id'] ?? meta['catalogId'] ?? j['id'] ?? '')
        .toString();
    final playId = (meta['playId'] ?? j['playId'] ?? '').toString();
    return AppleState(
      ready: j['ready'] == true,
      authorized: j['authorized'] == true,
      playing:
          j['playing'] == true ||
          j['isPlaying'] == true ||
          meta['playing'] == true,
      playbackState: _toInt(j['playbackState']),
      transportPending: j['buffering'] == true ||
          (j['transport'] is Map && j['transport']['pending'] == true),
      stopped: j['stopped'] == true && j['stopSkipped'] != true,
      title: (meta['title'] ?? j['title'] ?? '').toString(),
      artist: (meta['artist'] ?? j['artist'] ?? '').toString(),
      album: (meta['album'] ?? j['album'] ?? '').toString(),
      artwork: artUrl,
      positionSec: position < 0 ? 0 : position,
      durationSec: duration < 0 ? 0 : duration,
      volume: _toDouble(j['volume'], 1.0).clamp(0.0, 1.0),
      shuffle: j['shuffle'] == 1 || j['shuffle'] == true,
      repeat: _toInt(j['repeat']).clamp(0, 2),
      queueIndex: _toInt(j['index'] ?? j['queueIndex']),
      queue: rawQ
          .whereType<Map<String, dynamic>>()
          .map(MusicTrack.fromJson)
          .toList(),
      songId: songId,
      playId: playId,
      song: parsedSong,
      crossfading: j['crossfading'] == true,
      error: j['error'] is String && (j['error'] as String).isNotEmpty
          ? j['error'] as String
          : null,
    );
  }
}

class ChartsData {
  const ChartsData({
    this.songs = const [],
    this.albums = const [],
    this.playlists = const [],
  });

  final List<MusicTrack> songs;
  final List<MusicTrack> albums;
  final List<MusicTrack> playlists;

  bool get isEmpty => songs.isEmpty && albums.isEmpty && playlists.isEmpty;

  factory ChartsData.fromJson(Map<String, dynamic> j) {
    List<MusicTrack> parseList(dynamic raw, String defaultKind) {
      if (raw is! List) return const [];
      return raw.whereType<Map<String, dynamic>>().map((item) {
        if (!item.containsKey('kind') && !item.containsKey('type')) {
          return MusicTrack.fromJson({...item, 'kind': defaultKind});
        }
        return MusicTrack.fromJson(item);
      }).toList();
    }

    final songs = parseList(j['songs'] ?? j['items'] ?? j['charts'], 'song');
    final albums = parseList(j['albums'], 'album');
    final playlists = parseList(j['playlists'], 'playlist');
    return ChartsData(songs: songs, albums: albums, playlists: playlists);
  }
}

class LibraryPage {
  const LibraryPage({this.items = const [], this.hasMore = false});

  final List<MusicTrack> items;
  final bool hasMore;

  factory LibraryPage.fromJson(Map<String, dynamic> j, {String kind = 'songs'}) {
    final raw =
        (j['items'] ?? j['songs'] ?? j['playlists'] ?? j['albums'] ?? const [])
            as List;
    return LibraryPage(
      items: raw.whereType<Map<String, dynamic>>().map((item) => MusicTrack.fromJson({
        'kind': kind, 'inLibrary': true, ...item,
      })).toList(),
      hasMore: j['hasMore'] == true,
    );
  }
}

class CollectionDetail {
  const CollectionDetail({
    this.item,
    required this.title,
    this.artist = '',
    this.artwork = '',
    this.kind = 'album',
    this.tracks = const [],
  });

  final MusicTrack? item;
  final String title;
  final String artist;
  final String artwork;
  final String kind;
  final List<MusicTrack> tracks;

  String sizedArtwork([int size = 600]) => _formatArtworkUrl(artwork, size);

  factory CollectionDetail.fromJson(
    Map<String, dynamic> j, {
    MusicTrack? fallback,
  }) {
    final itemMap = j['item'] is Map<String, dynamic>
        ? j['item'] as Map<String, dynamic>
        : null;
    final parsedItem = itemMap != null
        ? MusicTrack.fromJson(itemMap)
        : fallback;
    final rawTracks = (j['tracks'] ?? j['items'] ?? j['albums'] ?? const []) as List;
    return CollectionDetail(
      item: parsedItem,
      title:
          (parsedItem?.title.isNotEmpty == true
                  ? parsedItem!.title
                  : (j['title'] ??
                        j['name'] ??
                        fallback?.title ??
                        'Collection'))
              .toString(),
      artist:
          (parsedItem?.artist.isNotEmpty == true
                  ? parsedItem!.artist
                  : (j['artist'] ?? fallback?.artist ?? ''))
              .toString(),
      artwork:
          (parsedItem?.artwork.isNotEmpty == true
                  ? parsedItem!.artwork
                  : (j['artwork'] ?? fallback?.artwork ?? ''))
              .toString(),
      kind: parsedItem?.normalizedKind ?? fallback?.normalizedKind ?? 'album',
      tracks: rawTracks.whereType<Map<String, dynamic>>().map((item) => MusicTrack.fromJson({
        if (j['albums'] != null) 'kind': 'album', ...item,
      })).toList(),
    );
  }
}

class SearchResults {
  const SearchResults({
    this.songs = const [],
    this.albums = const [],
    this.artists = const [],
    this.playlists = const [],
  });

  final List<MusicTrack> songs;
  final List<MusicTrack> albums;
  final List<MusicTrack> artists;
  final List<MusicTrack> playlists;

  bool get isEmpty =>
      songs.isEmpty && albums.isEmpty && artists.isEmpty && playlists.isEmpty;

  List<MusicTrack> get all => [...songs, ...artists, ...albums, ...playlists];

  factory SearchResults.fromJson(Map<String, dynamic> j) {
    List<MusicTrack> parseList(dynamic raw, String defaultKind) {
      if (raw is! List) return const [];
      return raw.whereType<Map<String, dynamic>>().map((item) {
        if (!item.containsKey('kind') && !item.containsKey('type')) {
          return MusicTrack.fromJson({...item, 'kind': defaultKind});
        }
        return MusicTrack.fromJson(item);
      }).toList();
    }

    return SearchResults(
      songs: parseList(j['songs'] ?? j['items'], 'song'),
      albums: parseList(j['albums'], 'album'),
      artists: parseList(j['artists'], 'artist'),
      playlists: parseList(j['playlists'], 'playlist'),
    );
  }
}

class LyricWord {
  const LyricWord({required this.text, this.startSec, this.endSec});

  final String text;
  final double? startSec;
  final double? endSec;

  factory LyricWord.fromJson(Map<String, dynamic> j) {
    return LyricWord(
      text: (j['text'] ?? '').toString(),
      startSec: _toNullableDouble(j['start']),
      endSec: _toNullableDouble(j['end']),
    );
  }
}

class LyricLine {
  const LyricLine({
    this.index = 0,
    required this.text,
    this.startSec,
    this.endSec,
    this.translation = '',
    this.active = false,
    this.words = const [],
  });

  final int index;
  final double? startSec;
  final double? endSec;
  final String text;
  final String translation;
  final bool active;
  final List<LyricWord> words;

  factory LyricLine.fromJson(Map<String, dynamic> j, [int fallbackIndex = 0]) {
    double? start = _toNullableDouble(j['start'] ?? j['startSec'] ?? j['time']);
    double? end = _toNullableDouble(j['end'] ?? j['endSec']);
    if (start == null && (j['startMs'] != null || j['startTimeMs'] != null)) {
      final ms = _toNullableDouble(j['startMs'] ?? j['startTimeMs']);
      if (ms != null) start = ms / 1000.0;
    }
    if (end == null && (j['endMs'] != null || j['endTimeMs'] != null)) {
      final ms = _toNullableDouble(j['endMs'] ?? j['endTimeMs']);
      if (ms != null) end = ms / 1000.0;
    }
    final rawWords = (j['words'] as List?) ?? const [];
    return LyricLine(
      index: _toInt(j['index'], fallbackIndex),
      startSec: start,
      endSec: end,
      text: (j['text'] ?? j['line'] ?? '').toString(),
      translation: (j['translation'] ?? '').toString(),
      active: j['active'] == true,
      words: rawWords
          .whereType<Map<String, dynamic>>()
          .map(LyricWord.fromJson)
          .toList(),
    );
  }

  /// Finds the primary active lyric line index for [posSec], supporting both
  /// timed lyrics (using start/end or next line's start) and untimed lyrics.
  static int activeIndex(List<LyricLine> lines, double posSec) {
    if (lines.isEmpty) return -1;
    final hasTimed = lines.any((l) => l.startSec != null);
    if (!hasTimed) {
      return lines.indexWhere((l) => l.active);
    }
    final t = posSec + 0.12;
    int lastStarted = -1;
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final start = line.startSec;
      if (start == null) continue;
      double? nextStart;
      for (int j = i + 1; j < lines.length; j++) {
        final ns = lines[j].startSec;
        if (ns != null && ns > start) {
          nextStart = ns;
          break;
        }
      }
      final limit = line.endSec ?? nextStart ?? double.infinity;
      if (t >= start && t < limit) {
        return i;
      }
      if (t >= start) {
        lastStarted = i;
      }
    }
    return lastStarted;
  }
}

class LyricsData {
  const LyricsData({
    this.trackId = '',
    this.source = '',
    this.timing = 'none',
    this.lines = const [],
    this.alignmentStatus = '',
    this.alignmentStage = '',
  });

  final String trackId;
  final String source;
  final String timing;
  final List<LyricLine> lines;
  final String alignmentStatus;
  final String alignmentStage;

  bool get isTimed => lines.any((l) => l.startSec != null);

  bool matchesSong(AppleState state) {
    if (trackId.isEmpty) return true;
    return trackId == state.songId || trackId == state.playId;
  }

  factory LyricsData.fromJson(Map<String, dynamic> j) {
    final raw = (j['lines'] ?? j['lyrics'] ?? const []) as List;
    final lines = <LyricLine>[];
    for (int i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is Map<String, dynamic>) {
        lines.add(LyricLine.fromJson(item, i));
      }
    }
    return LyricsData(
      trackId: (j['trackId'] ?? '').toString(),
      source: (j['source'] ?? '').toString(),
      timing: (j['timing'] ?? 'none').toString(),
      lines: lines,
      alignmentStatus: (j['alignmentStatus'] ?? '').toString(),
      alignmentStage: (j['alignmentStage'] ?? '').toString(),
    );
  }
}

class StreamerSettings {
  const StreamerSettings({
    this.crossfade = true,
    this.crossfadeSeconds = 5,
    this.autoSkipEnabled = true,
    this.autoSkipSeconds = 3.0,
    this.autoLoopPlaylist = true,
    this.autoPlayPlaylist = true,
  });

  final bool crossfade;
  final int crossfadeSeconds;
  final bool autoSkipEnabled;
  final double autoSkipSeconds;
  final bool autoLoopPlaylist;
  final bool autoPlayPlaylist;

  StreamerSettings copyWith({
    bool? crossfade,
    int? crossfadeSeconds,
    bool? autoSkipEnabled,
    double? autoSkipSeconds,
    bool? autoLoopPlaylist,
    bool? autoPlayPlaylist,
  }) {
    return StreamerSettings(
      crossfade: crossfade ?? this.crossfade,
      crossfadeSeconds: crossfadeSeconds ?? this.crossfadeSeconds,
      autoSkipEnabled: autoSkipEnabled ?? this.autoSkipEnabled,
      autoSkipSeconds: autoSkipSeconds ?? this.autoSkipSeconds,
      autoLoopPlaylist: autoLoopPlaylist ?? this.autoLoopPlaylist,
      autoPlayPlaylist: autoPlayPlaylist ?? this.autoPlayPlaylist,
    );
  }

  factory StreamerSettings.fromJson(Map<String, dynamic> j) {
    final target = j['settings'] is Map<String, dynamic>
        ? j['settings'] as Map<String, dynamic>
        : j;
    return StreamerSettings(
      crossfade: target['crossfade'] != false,
      crossfadeSeconds: _toInt(target['crossfadeSeconds'], 5).clamp(1, 12),
      autoSkipEnabled: target['autoSkipEnabled'] != false,
      autoSkipSeconds: _toDouble(
        target['autoSkipSeconds'],
        3.0,
      ).clamp(0.5, 10.0),
      autoLoopPlaylist: target['autoLoopPlaylist'] != false,
      autoPlayPlaylist: target['autoPlayPlaylist'] != false,
    );
  }
}

class PlaybackSnapshot {
  const PlaybackSnapshot({
    this.mediaType = 'music',
    required this.itemId,
    required this.title,
    this.subtitle = '',
    this.artworkUrl = '',
    this.positionSec = 0.0,
    this.durationSec = 0.0,
    this.paused = false,
    this.userKey = '',
    this.sourceDeviceId = '',
    this.sourceDeviceName = '',
    this.updatedAt = 0.0,
  });

  final String mediaType;
  final String itemId;
  final String title;
  final String subtitle;
  final String artworkUrl;
  final double positionSec;
  final double durationSec;
  final bool paused;
  final String userKey;
  final String sourceDeviceId;
  final String sourceDeviceName;
  final double updatedAt;

  double livePositionSec(double serverNowSec) {
    if (paused || updatedAt <= 0 || serverNowSec <= 0) return positionSec;
    final elapsed = (serverNowSec - updatedAt).clamp(0.0, 3600.0);
    final pos = positionSec + elapsed;
    if (durationSec > 1.0) return pos.clamp(0.0, durationSec - 1.0);
    return pos;
  }

  PlaybackSnapshot copyWith({
    double? positionSec,
    bool? paused,
    String? sourceDeviceId,
    String? sourceDeviceName,
    double? updatedAt,
  }) {
    return PlaybackSnapshot(
      mediaType: mediaType,
      itemId: itemId,
      title: title,
      subtitle: subtitle,
      artworkUrl: artworkUrl,
      positionSec: positionSec ?? this.positionSec,
      durationSec: durationSec,
      paused: paused ?? this.paused,
      userKey: userKey,
      sourceDeviceId: sourceDeviceId ?? this.sourceDeviceId,
      sourceDeviceName: sourceDeviceName ?? this.sourceDeviceName,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    final safeArt =
        (artworkUrl.startsWith('https://') || artworkUrl.startsWith('/'))
        ? (artworkUrl.length > 1000
              ? artworkUrl.substring(0, 1000)
              : artworkUrl)
        : '';
    return {
      'mediaType': mediaType,
      'itemId': itemId,
      'title': title.length > 300 ? title.substring(0, 300) : title,
      'subtitle': subtitle.length > 300 ? subtitle.substring(0, 300) : subtitle,
      'artworkUrl': safeArt,
      'positionSec': positionSec.clamp(0.0, 86400.0),
      'durationSec': durationSec.clamp(0.0, 86400.0),
      'paused': paused,
      'userKey': userKey,
      'sourceDeviceId': sourceDeviceId,
      'sourceDeviceName': sourceDeviceName,
      'updatedAt': updatedAt,
    };
  }

  factory PlaybackSnapshot.fromJson(Map<String, dynamic> j) {
    return PlaybackSnapshot(
      mediaType: (j['mediaType'] ?? 'music').toString(),
      itemId: (j['itemId'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      subtitle: (j['subtitle'] ?? j['artist'] ?? '').toString(),
      artworkUrl: (j['artworkUrl'] ?? '').toString(),
      positionSec: _toDouble(j['positionSec']),
      durationSec: _toDouble(j['durationSec']),
      paused: j['paused'] == true,
      userKey: (j['userKey'] ?? '').toString(),
      sourceDeviceId: (j['sourceDeviceId'] ?? '').toString(),
      sourceDeviceName: (j['sourceDeviceName'] ?? '').toString(),
      updatedAt: _toDouble(j['updatedAt']),
    );
  }

  static PlaybackSnapshot? fromAppleState(
    AppleState st, {
    required String sourceDeviceId,
    required String sourceDeviceName,
  }) {
    if (st.transportPending || st.stopped) return null;
    final id = st.bestSongId;
    if (id.isEmpty || !RegExp(r'^[A-Za-z0-9._:-]{1,64}$').hasMatch(id)) {
      return null;
    }
    final art = st.sizedArtwork(400);
    return PlaybackSnapshot(
      mediaType: 'music',
      itemId: id,
      title: st.title.isNotEmpty ? st.title : 'noTV Music',
      subtitle: st.artist,
      artworkUrl: art,
      positionSec: st.positionSec,
      durationSec: st.durationSec,
      paused: !st.playing,
      sourceDeviceId: sourceDeviceId,
      sourceDeviceName: sourceDeviceName,
      updatedAt: DateTime.now().millisecondsSinceEpoch / 1000.0,
    );
  }
}

/// Account playback is authoritative. A previous output can still have a
/// paused device snapshot, which must never become a second takeover option.
class MusicSessions {
  const MusicSessions({
    required this.sessions,
    required this.serverTime,
    required this.outputId,
    required this.hasPlayback,
    this.music,
  });

  final List<ContinuitySession> sessions;
  final double? serverTime;
  final String outputId;
  final bool hasPlayback;
  final PlaybackSnapshot? music;

  String get ownerId =>
      outputId.isNotEmpty ? outputId : music?.sourceDeviceId ?? '';

  factory MusicSessions.fromJson(Map<String, dynamic> data) {
    final output = data['output'];
    final playback = data['playback'];
    final hasPlayback = playback is Map && playback.containsKey('music');
    final raw = hasPlayback ? playback['music'] : null;
    final song = raw is Map<String, dynamic> && raw['mediaType'] == 'music'
        ? PlaybackSnapshot.fromJson(raw)
        : null;
    final outputId = output is Map
        ? (output['deviceId'] ?? '').toString()
        : '';
    final sessions = [
      for (final row in (data['sessions'] as List? ?? const [])
          .whereType<Map<String, dynamic>>())
        ContinuitySession.fromJson({
          ...row,
          if (hasPlayback)
            'snapshot': row['deviceId'] == song?.sourceDeviceId
                ? song?.toJson()
                : null,
        }),
    ];
    return MusicSessions(
      sessions: sessions,
      serverTime: _toNullableDouble(data['serverTime']),
      outputId: outputId,
      hasPlayback: hasPlayback,
      music: song,
    );
  }
}

class ContinuitySession {
  const ContinuitySession({
    required this.deviceId,
    required this.deviceName,
    this.kind = 'web',
    this.displayName = '',
    this.online = true,
    this.isSelf = false,
    this.lastSeenSec,
    this.queueLength = 0,
    this.snapshot,
    this.fallbackTitle = '',
    this.fallbackArtist = '',
  });

  final String deviceId;
  final String deviceName;
  final String kind;
  final String displayName;
  final bool online;
  final bool isSelf;
  final double? lastSeenSec;
  final int queueLength;
  final PlaybackSnapshot? snapshot;
  final String fallbackTitle;
  final String fallbackArtist;

  String get title =>
      snapshot?.title.isNotEmpty == true ? snapshot!.title : fallbackTitle;
  String get artist => snapshot?.subtitle.isNotEmpty == true
      ? snapshot!.subtitle
      : fallbackArtist;
  bool get isTv => kind == 'tv';
  bool get isPlaying => online && snapshot != null && !snapshot!.paused;

  factory ContinuitySession.fromJson(Map<String, dynamic> j) {
    final snapMap = j['snapshot'] is Map<String, dynamic>
        ? j['snapshot'] as Map<String, dynamic>
        : null;
    return ContinuitySession(
      deviceId: (j['deviceId'] ?? j['id'] ?? '').toString(),
      deviceName: (j['deviceName'] ?? j['name'] ?? 'Device').toString(),
      kind: (j['kind'] ?? 'web').toString(),
      displayName: (j['displayName'] ?? '').toString(),
      online: j['online'] != false,
      isSelf: j['self'] == true,
      lastSeenSec: _toNullableDouble(j['lastSeenSec']),
      queueLength: _toInt(j['queueLength']),
      snapshot: snapMap != null ? PlaybackSnapshot.fromJson(snapMap) : null,
      fallbackTitle: (j['title'] ?? '').toString(),
      fallbackArtist: (j['artist'] ?? '').toString(),
    );
  }
}

class AuxGuest {
  const AuxGuest({
    required this.guestId,
    required this.nickname,
    this.joinedAt = 0,
    this.kicked = false,
  });

  final String guestId;
  final String nickname;
  final double joinedAt;
  final bool kicked;

  factory AuxGuest.fromJson(Map<String, dynamic> j) {
    return AuxGuest(
      guestId: (j['guestId'] ?? '').toString(),
      nickname: (j['nickname'] ?? 'Guest').toString(),
      joinedAt: _toDouble(j['joinedAt']),
      kicked: j['kicked'] == true,
    );
  }
}

class AuxQueueItem {
  const AuxQueueItem({
    required this.id,
    required this.trackId,
    required this.title,
    this.artist = '',
    this.album = '',
    this.artwork = '',
    this.addedByName = '',
    this.addedAt = 0,
    this.votes = 0,
  });

  final String id;
  final String trackId;
  final String title;
  final String artist;
  final String album;
  final String artwork;
  final String addedByName;
  final double addedAt;
  final int votes;

  String sizedArtwork([int size = 120]) => _formatArtworkUrl(artwork, size);

  factory AuxQueueItem.fromJson(Map<String, dynamic> j) {
    return AuxQueueItem(
      id: (j['id'] ?? '').toString(),
      trackId: (j['trackId'] ?? '').toString(),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
      album: (j['album'] ?? '').toString(),
      artwork: (j['artwork'] ?? '').toString(),
      addedByName: (j['addedByName'] ?? '').toString(),
      addedAt: _toDouble(j['addedAt']),
      votes: _toInt(j['votes']),
    );
  }
}

class AuxReaction {
  const AuxReaction({
    required this.id,
    this.emoji = '',
    this.text = '',
    this.guestName = '',
    this.ts = 0,
  });

  final String id;
  final String emoji;
  final String text;
  final String guestName;
  final double ts;

  factory AuxReaction.fromJson(Map<String, dynamic> j) {
    return AuxReaction(
      id: (j['id'] ?? '${j['ts'] ?? ''}-${j['guestName'] ?? ''}').toString(),
      emoji: (j['emoji'] ?? '').toString(),
      text: (j['text'] ?? '').toString(),
      guestName: (j['guestName'] ?? '').toString(),
      ts: _toDouble(j['ts']),
    );
  }
}

class AuxSession {
  const AuxSession({
    required this.sessionId,
    required this.pin,
    this.hostName = '',
    this.status = 'active',
    this.joinUrl = '',
    this.shortUrl = '',
    this.displayUrl = '',
    this.token = '',
    this.expiresAt = 0,
    this.skipThreshold = 2,
    this.guestsCount = 0,
    this.guests = const [],
    this.queue = const [],
    this.recentReactions = const [],
  });

  final String sessionId;
  final String pin;
  final String hostName;
  final String status;
  final String joinUrl;
  final String shortUrl;
  final String displayUrl;
  final String token;
  final double expiresAt;
  final int skipThreshold;
  final int guestsCount;
  final List<AuxGuest> guests;
  final List<AuxQueueItem> queue;
  final List<AuxReaction> recentReactions;

  bool get isPaused => status == 'paused';
  bool get isClosed => status == 'closed';

  String get shareUrl {
    if (shortUrl.isNotEmpty) return shortUrl;
    if (displayUrl.isNotEmpty) return displayUrl;
    return joinUrl;
  }

  List<AuxGuest> get activeGuests => guests.where((g) => !g.kicked).toList();

  int remainingMinutes([DateTime? now]) {
    if (expiresAt <= 0) return 0;
    final nowSec = (now ?? DateTime.now()).millisecondsSinceEpoch / 1000.0;
    final diff = expiresAt - nowSec;
    if (diff <= 0) return 0;
    return (diff / 60.0).ceil();
  }

  AuxSession copyWith({
    String? status,
    List<AuxQueueItem>? queue,
    List<AuxReaction>? recentReactions,
  }) {
    return AuxSession(
      sessionId: sessionId,
      pin: pin,
      hostName: hostName,
      status: status ?? this.status,
      joinUrl: joinUrl,
      shortUrl: shortUrl,
      displayUrl: displayUrl,
      token: token,
      expiresAt: expiresAt,
      skipThreshold: skipThreshold,
      guestsCount: guestsCount,
      guests: guests,
      queue: queue ?? this.queue,
      recentReactions: recentReactions ?? this.recentReactions,
    );
  }

  factory AuxSession.fromJson(Map<String, dynamic> j) {
    final rawGuests = (j['guests'] as List?) ?? const [];
    final rawQueue = (j['queue'] as List?) ?? const [];
    final rawReactions = (j['recentReactions'] as List?) ?? const [];
    final sortedQueue =
        rawQueue
            .whereType<Map<String, dynamic>>()
            .map(AuxQueueItem.fromJson)
            .toList()
          ..sort((a, b) {
            final dv = b.votes.compareTo(a.votes);
            return dv != 0 ? dv : a.addedAt.compareTo(b.addedAt);
          });
    return AuxSession(
      sessionId: (j['sessionId'] ?? '').toString(),
      pin: (j['pin'] ?? '').toString(),
      hostName: (j['hostName'] ?? '').toString(),
      status: (j['status'] ?? 'active').toString(),
      joinUrl: (j['joinUrl'] ?? '').toString(),
      shortUrl: (j['shortUrl'] ?? '').toString(),
      displayUrl: (j['displayUrl'] ?? '').toString(),
      token: (j['token'] ?? '').toString(),
      expiresAt: _toDouble(j['expiresAt']),
      skipThreshold: _toInt(j['skipThreshold'], 2),
      guestsCount: _toInt(j['guestsCount']),
      guests: rawGuests
          .whereType<Map<String, dynamic>>()
          .map(AuxGuest.fromJson)
          .toList(),
      queue: sortedQueue,
      recentReactions: rawReactions
          .whereType<Map<String, dynamic>>()
          .map(AuxReaction.fromJson)
          .toList(),
    );
  }
}
