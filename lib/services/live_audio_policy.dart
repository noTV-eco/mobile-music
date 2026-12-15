/// The server's live MP3 response has one fixed bit rate. Reduce only on a
/// fresh connection, and never interrupt a healthy stream to probe upwards.
enum LiveAudioAction { keep, reduce, reconnect }

class LiveAudioPolicy {
  int? _waitingSince;
  int? _previousWait;
  bool _played = false;
  bool _saver = false;
  int _saverUntil = 0;

  bool open(int nowMs) {
    _waitingSince = null;
    _previousWait = null;
    _played = false;
    _saver = nowMs < _saverUntil;
    return _saver;
  }

  /// Times are monotonic milliseconds. Idle, paused and interrupted audio
  /// must not be interpreted as a slow connection.
  LiveAudioAction sample(int nowMs, {required bool waiting, required bool playing}) {
    if (!waiting) {
      final start = _waitingSince;
      if (_played && playing && start != null && nowMs - start >= 500) {
        _previousWait = nowMs;
      }
      _waitingSince = null;
      _played = _played || playing;
      return LiveAudioAction.keep;
    }
    _waitingSince ??= nowMs;
    final elapsed = nowMs - _waitingSince!;
    final repeated = _previousWait != null && nowMs - _previousWait! < 30000;
    final limit = !_played ? 4500 : repeated ? 750 : 2000;
    if (!_saver && elapsed >= limit) {
      _saver = true;
      _saverUntil = nowMs + 180000;
      _waitingSince = null;
      return LiveAudioAction.reduce;
    }
    if (_saver && elapsed >= 9000) {
      _saverUntil = nowMs + 180000;
      _waitingSince = null;
      return LiveAudioAction.reconnect;
    }
    return LiveAudioAction.keep;
  }

  static Uri probeUrl(Uri stream) =>
      stream.replace(queryParameters: {...stream.queryParameters, 'probe': '1'});

  static double? preRoll(Map<String, String> headers) {
    for (final name in ['x-audio-preroll-sec', 'x-audio-burst-sec']) {
      final value = double.tryParse(headers[name] ?? '');
      if (value != null && value.isFinite && value >= 0 && value <= 31) return value;
    }
    return null;
  }
}
