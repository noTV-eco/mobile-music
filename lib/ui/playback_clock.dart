import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/music_models.dart';

/// Extrapolates the playback position between live state updates.
///
/// Only widgets listening to this notifier rebuild per tick (progress bars,
/// time labels, lyric highlight), not whole screens. Ticks only while playing.
class PlaybackClock extends ValueNotifier<double> {
  PlaybackClock({
    AppleState initial = const AppleState(),
    this.tick = const Duration(milliseconds: 250),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(0) {
    update(initial);
  }

  final Duration tick;
  final DateTime Function() _now;
  AppleState _state = const AppleState();
  late DateTime _receivedAt = _now();
  Timer? _timer;
  bool _disposed = false;

  AppleState get state => _state;

  double get duration => _state.durationSec;

  /// 0..1 progress, 0 when the duration is unknown.
  double get fraction =>
      duration > 0 ? (value / duration).clamp(0.0, 1.0) : 0.0;

  void update(AppleState st) {
    if (_disposed) return;
    _state = st;
    _receivedAt = _now();
    _recompute();
    if (st.playing && st.durationSec > 0) {
      _timer ??= Timer.periodic(tick, (_) => _recompute());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  double compute() {
    final elapsed = _state.playing
        ? _now().difference(_receivedAt).inMilliseconds / 1000.0
        : 0.0;
    final pos = _state.positionSec + elapsed;
    final max = _state.durationSec > 0 ? _state.durationSec : double.infinity;
    return pos.clamp(0.0, max).toDouble();
  }

  void _recompute() {
    if (!_disposed) value = compute();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
