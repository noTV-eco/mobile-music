const String kMediaOrigin = 'https://media.noemt.dev';
const String kAccountOrigin = 'https://account.noemt.dev';
const String kMediaWsOrigin = 'wss://media.noemt.dev';

class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.title,
    this.artist = '',
    this.album = '',
    this.artwork = '',
    this.durationSec = 0,
    this.kind = 'songs',
    this.inLibrary = false,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final String artwork;
  final double durationSec;
  final String kind;
  final bool inLibrary;

  bool get isCollection => kind == 'playlists' || kind == 'albums' || kind == 'library-playlists' || kind == 'library-albums';

  String sizedArtwork([int size = 400]) {
    if (artwork.isEmpty) return '';
    return artwork.replaceAll('{w}', '$size').replaceAll('{h}', '$size');
  }

  factory MusicTrack.fromJson(Map<String, dynamic> j) {
    final attrs = j['attributes'] as Map<String, dynamic>?;
    final rawArt = j['artwork'] ?? attrs?['artwork'];
    String artUrl = '';
    if (rawArt is String) {
      artUrl = rawArt;
    } else if (rawArt is Map<String, dynamic>) {
      artUrl = (rawArt['url'] ?? '').toString();
    }
    final durMs = (j['durationInMillis'] ?? attrs?['durationInMillis']) as num?;
    final durSec = (j['durationSec'] ?? j['duration']) as num?;
    return MusicTrack(
      id: (j['id'] ?? j['catalogId'] ?? '').toString(),
      title: (j['title'] ?? attrs?['name'] ?? '').toString(),
      artist: (j['artist'] ?? j['artistName'] ?? attrs?['artistName'] ?? attrs?['curatorName'] ?? '').toString(),
      album: (j['album'] ?? j['albumName'] ?? attrs?['albumName'] ?? '').toString(),
      artwork: artUrl,
      durationSec: durSec?.toDouble() ?? (durMs != null ? durMs.toDouble() / 1000.0 : 0.0),
      kind: (j['kind'] ?? j['type'] ?? 'songs').toString(),
      inLibrary: j['library'] == true || j['inLibrary'] == true,
    );
  }
}

class AppleState {
  const AppleState({
    this.playing = false,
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
  });

  final bool playing;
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

  String sizedArtwork([int size = 512]) {
    if (artwork.isEmpty) return '';
    return artwork.replaceAll('{w}', '$size').replaceAll('{h}', '$size');
  }

  factory AppleState.fromJson(Map<String, dynamic> j) {
    final nowPlaying = (j['nowPlaying'] is Map<String, dynamic>) ? j['nowPlaying'] as Map<String, dynamic> : j;
    final rawQ = (j['queue'] as List?) ?? const [];
    return AppleState(
      playing: j['playing'] == true || j['isPlaying'] == true || nowPlaying['playing'] == true,
      title: (nowPlaying['title'] ?? j['title'] ?? '').toString(),
      artist: (nowPlaying['artist'] ?? j['artist'] ?? '').toString(),
      album: (nowPlaying['album'] ?? j['album'] ?? '').toString(),
      artwork: (nowPlaying['artwork'] ?? j['artwork'] ?? '').toString(),
      positionSec: (nowPlaying['position'] ?? j['position'] ?? 0 as num).toDouble(),
      durationSec: (nowPlaying['duration'] ?? j['duration'] ?? 0 as num).toDouble(),
      volume: (j['volume'] as num?)?.toDouble() ?? 1.0,
      shuffle: j['shuffle'] == 1 || j['shuffle'] == true,
      repeat: (j['repeat'] as num?)?.toInt() ?? 0,
      queueIndex: (j['queueIndex'] as num?)?.toInt() ?? 0,
      queue: rawQ.whereType<Map<String, dynamic>>().map(MusicTrack.fromJson).toList(),
      songId: (nowPlaying['id'] ?? nowPlaying['catalogId'] ?? j['id'] ?? '').toString(),
    );
  }
}

class LyricLine {
  const LyricLine({required this.startSec, required this.text, this.endSec});

  final double startSec;
  final double? endSec;
  final String text;

  factory LyricLine.fromJson(Map<String, dynamic> j) {
    final start = (j['start'] ?? j['startSec'] ?? j['time'] ?? 0 as num).toDouble();
    final end = (j['end'] ?? j['endSec']) as num?;
    return LyricLine(
      startSec: start > 1000 ? start / 1000.0 : start,
      endSec: end != null ? (end > 1000 ? end.toDouble() / 1000.0 : end.toDouble()) : null,
      text: (j['text'] ?? j['line'] ?? '').toString(),
    );
  }

  static int activeIndex(List<LyricLine> lines, double posSec) {
    int active = -1;
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].startSec <= posSec + 0.15) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }
}

class ContinuitySession {
  const ContinuitySession({
    required this.deviceId,
    required this.deviceName,
    required this.title,
    this.artist = '',
  });

  final String deviceId;
  final String deviceName;
  final String title;
  final String artist;

  factory ContinuitySession.fromJson(Map<String, dynamic> j) {
    return ContinuitySession(
      deviceId: (j['deviceId'] ?? j['id'] ?? '').toString(),
      deviceName: (j['deviceName'] ?? j['name'] ?? 'Device').toString(),
      title: (j['title'] ?? '').toString(),
      artist: (j['artist'] ?? '').toString(),
    );
  }
}
