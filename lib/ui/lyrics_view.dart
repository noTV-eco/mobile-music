import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'playback_clock.dart';
import 'state_views.dart';

/// Manual lyric timing correction in seconds (positive = lyrics sooner), like the TV's sync offset and the
/// iOS app's lyric offset. Kept on the device.
class LyricOffset extends ValueNotifier<double> {
  LyricOffset._() : super(0) {
    _load();
  }

  static final LyricOffset instance = LyricOffset._();
  static const _key = 'lyric_offset_sec';
  static const double step = 0.1;
  static const double limit = 5;

  Future<void> _load() async {
    try {
      final v = (await SharedPreferences.getInstance()).getDouble(_key);
      if (v != null) value = v.clamp(-limit, limit);
    } catch (_) {}
  }

  void nudge(double delta) => set(value + delta);

  void set(double v) {
    final next = ((v.clamp(-limit, limit)) * 100).roundToDouble() / 100;
    if (next == value) return;
    value = next;
    SharedPreferences.getInstance().then((p) => p.setDouble(_key, next)).catchError((_) => false);
  }
}

/// The position whose audio is audible now: server position minus the stream latency plus the offset.
double lyricPosition({required double serverPosition, required double latency, required double offset}) =>
    (serverPosition - latency + offset).clamp(0.0, double.infinity).toDouble();

/// One sung piece of a line (syllable or word).
@immutable
class LyricPiece {
  const LyricPiece(this.text, this.start, this.end);
  final String text;
  final double? start;
  final double? end;

  /// 0..1: how much of this piece has been sung at [pos].
  double progress(double pos) {
    final s = start;
    if (s == null) return 1;
    final e = end;
    if (e == null || e <= s) return pos >= s ? 1 : 0;
    return ((pos - s) / (e - s).clamp(0.01, double.infinity)).clamp(0.0, 1.0);
  }
}

/// Words made of syllables (same rule as the TV and iOS apps): a piece with trailing / leading whitespace ends /
/// starts a word; when no piece carries whitespace (the server sent whole words) every piece is its own word.
List<List<LyricPiece>> lyricWords(LyricLine line) {
  final raw = line.words;
  final carriesSpaces = raw.any((w) => w.text.contains(RegExp(r'\s')));
  final words = <List<LyricPiece>>[];
  var current = <LyricPiece>[];
  for (final w in raw) {
    final trimmed = w.text.trim();
    final startsWord = w.text.isNotEmpty && w.text[0].trim().isEmpty;
    if (startsWord && current.isNotEmpty) {
      words.add(current);
      current = [];
    }
    if (trimmed.isNotEmpty) current.add(LyricPiece(trimmed, w.startSec, w.endSec));
    final endsWord = !carriesSpaces || (w.text.isNotEmpty && w.text[w.text.length - 1].trim().isEmpty);
    if (endsWord && current.isNotEmpty) {
      words.add(current);
      current = [];
    }
  }
  if (current.isNotEmpty) words.add(current);
  return words;
}

/// Synced lyrics: TV-style syllable wipe on the active line, stable layout (active and inactive lines have the
/// same size, so nothing reflows), smooth auto-follow, tap a line to seek, and a timing offset.
class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.lines,
    required this.clock,
    required this.strings,
    required this.onSeekLine,
    this.latency,
    this.offset,
  });

  final List<LyricLine> lines;
  final PlaybackClock clock;
  final AppStrings strings;
  final ValueChanged<LyricLine> onSeekLine;

  /// Seconds the audible audio lags the server position (stream latency model). Null = 0.
  final double Function()? latency;

  /// Defaults to [LyricOffset.instance].
  final ValueNotifier<double>? offset;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  final _activeKey = GlobalKey();
  final ValueNotifier<double> _pos = ValueNotifier(0);
  late final Ticker _ticker = createTicker((_) => _tick());
  late final ValueNotifier<double> _offset = widget.offset ?? LyricOffset.instance;
  int _active = -1;
  bool _follow = true;
  bool _programmatic = false;
  late bool _timed = widget.lines.any((l) => l.startSec != null);
  late bool _hasWords = widget.lines.any((l) => l.words.any((w) => w.startSec != null));

  double _position() => lyricPosition(
    serverPosition: widget.clock.compute(),
    latency: widget.latency?.call() ?? 0,
    offset: _offset.value,
  );

  @override
  void initState() {
    super.initState();
    _pos.value = _position();
    _active = LyricLine.activeIndex(widget.lines, _pos.value);
    widget.clock.addListener(_onClock);
    _offset.addListener(_tick);
    _onClock();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToActive(false));
  }

  @override
  void didUpdateWidget(covariant LyricsView old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(_onClock);
      widget.clock.addListener(_onClock);
    }
    if (old.lines != widget.lines) {
      _timed = widget.lines.any((l) => l.startSec != null);
      _hasWords = widget.lines.any((l) => l.words.any((w) => w.startSec != null));
    }
  }

  @override
  void dispose() {
    widget.clock.removeListener(_onClock);
    _offset.removeListener(_tick);
    _ticker.dispose();
    _pos.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Per frame while playing (the wipe needs it), otherwise only on clock / offset changes.
  void _onClock() {
    final playing = widget.clock.state.playing && _timed;
    if (playing && !_ticker.isActive) {
      _ticker.start();
    } else if (!playing && _ticker.isActive) {
      _ticker.stop();
    }
    _tick();
  }

  void _tick() {
    if (!mounted) return;
    final p = _position();
    if (_hasWords || (p - _pos.value).abs() > 0.05) _pos.value = p;
    final next = LyricLine.activeIndex(widget.lines, p);
    if (next == _active) return; // rebuild the list only when the line changes
    setState(() => _active = next);
    if (_follow) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToActive(true));
    }
  }

  Future<void> _scrollToActive(bool animate) async {
    if (!mounted || _active < 0 || !_scroll.hasClients) return;
    var ctx = _activeKey.currentContext;
    if (ctx == null) {
      // Active line not built yet (far away): jump near it first.
      final pos = _scroll.position;
      final estimate = (pos.maxScrollExtent + pos.viewportDimension) / widget.lines.length * _active;
      _scroll.jumpTo((estimate - pos.viewportDimension * 0.35).clamp(0.0, pos.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      ctx = _activeKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
    }
    _programmatic = true;
    try {
      await Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: animate && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) ? Motion.slow : Duration.zero,
        curve: Curves.easeInOutCubic,
      );
    } finally {
      _programmatic = false;
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n is UserScrollNotification && !_programmatic && _follow && n.direction != ScrollDirection.idle) {
      setState(() => _follow = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    // One weight for every line: emphasis comes from colour and the wipe, so the layout never reflows.
    final base = theme.textTheme.headlineSmall!.copyWith(height: 1.3, fontWeight: FontWeight.w700);
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(Space.page, Space.xl, Space.page, 160),
            itemCount: widget.lines.length,
            itemBuilder: (_, i) {
              final line = widget.lines[i];
              final active = i == _active;
              final dim = cs.onSurface.withValues(alpha: 0.32);
              final color = !_timed || _active < 0
                  ? cs.onSurface.withValues(alpha: 0.85)
                  : active
                  ? cs.onSurface
                  : cs.onSurface.withValues(alpha: i < _active ? 0.4 : 0.55);
              final words = line.words.any((w) => w.startSec != null) ? lyricWords(line) : null;
              Widget text;
              if (words != null && words.isNotEmpty) {
                text = active
                    ? ValueListenableBuilder<double>(
                        valueListenable: _pos,
                        builder: (_, pos, _) => SyllableLine(words: words, style: base, done: cs.onSurface, todo: dim, position: pos),
                      )
                    : SyllableLine(words: words, style: base, done: color, todo: color, position: double.infinity);
              } else {
                text = Text(line.text.isEmpty ? '♪' : line.text, style: base.copyWith(color: color));
              }
              return Semantics(
                button: true,
                label: line.text,
                excludeSemantics: true,
                child: InkWell(
                  key: active ? _activeKey : null,
                  borderRadius: BorderRadius.circular(Radii.control),
                  onTap: line.startSec == null && _timed
                      ? null
                      : () {
                          tapHaptic();
                          setState(() => _follow = true);
                          widget.onSeekLine(line);
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm, horizontal: Space.xs),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        text,
                        if (line.translation.isNotEmpty)
                          Text(
                            line.translation,
                            style: theme.textTheme.bodyMedium?.copyWith(color: color.withValues(alpha: color.a * 0.8)),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Positioned(
          left: Space.page,
          right: Space.page,
          bottom: Space.lg,
          child: Row(
            children: [
              if (_timed) _OffsetControl(offset: _offset, strings: widget.strings),
              const Spacer(),
              AnimatedSwitcher(
                duration: Motion.medium,
                child: !_follow && _timed
                    ? FilledButton.tonalIcon(
                        key: const ValueKey('follow'),
                        onPressed: () {
                          tapHaptic();
                          setState(() => _follow = true);
                          _scrollToActive(true);
                        },
                        icon: const Icon(Icons.my_location_rounded),
                        label: Text(widget.strings.tr('follow_lyrics')),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A line of words; every syllable is a dim base with a bright copy wiped in from the left while it is sung.
/// Syllables of a word stay together; lines wrap only between words.
class SyllableLine extends StatelessWidget {
  const SyllableLine({
    super.key,
    required this.words,
    required this.style,
    required this.done,
    required this.todo,
    required this.position,
  });

  final List<List<LyricPiece>> words;
  final TextStyle style;
  final Color done;
  final Color todo;
  final double position;

  @override
  Widget build(BuildContext context) {
    final same = done == todo;
    return Wrap(
      spacing: (style.fontSize ?? 24) * 0.33,
      runSpacing: 2,
      children: [
        for (final word in words)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final piece in word)
                same
                    ? Text(piece.text, style: style.copyWith(color: done))
                    : _SyllableCell(text: piece.text, style: style, done: done, todo: todo, progress: piece.progress(position)),
            ],
          ),
      ],
    );
  }
}

class _SyllableCell extends StatelessWidget {
  const _SyllableCell({required this.text, required this.style, required this.done, required this.todo, required this.progress});
  final String text;
  final TextStyle style;
  final Color done;
  final Color todo;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final base = Text(text, style: style.copyWith(color: todo));
    if (progress <= 0.004) return base;
    if (progress >= 0.996) return Text(text, style: style.copyWith(color: done));
    return Stack(
      children: [
        base,
        Positioned.fill(
          child: ClipRect(
            clipper: _LeftClipper(progress),
            child: Text(text, style: style.copyWith(color: done), softWrap: false),
          ),
        ),
      ],
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  const _LeftClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftClipper old) => old.fraction != fraction;
}

/// "− 0.2 s +": nudges the lyric timing in 0.1 s steps; long-press the value to reset.
class _OffsetControl extends StatelessWidget {
  const _OffsetControl({required this.offset, required this.strings});
  final ValueNotifier<double> offset;
  final AppStrings strings;

  void _nudge(double d) {
    tapHaptic();
    final o = offset;
    if (o is LyricOffset) {
      o.nudge(d);
    } else {
      o.value = ((o.value + d).clamp(-LyricOffset.limit, LyricOffset.limit) * 100).roundToDouble() / 100;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      shape: const StadiumBorder(),
      child: ValueListenableBuilder<double>(
        valueListenable: offset,
        builder: (context, v, _) {
          final label = '${v > 0 ? '+' : ''}${v.toStringAsFixed(1)}';
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: strings.tr('lyrics_later'),
                icon: const Icon(Icons.remove_rounded),
                onPressed: () => _nudge(-LyricOffset.step),
              ),
              Semantics(
                label: strings.tr('lyrics_sync'),
                value: strings.tr('lyrics_offset_value', {'value': label}),
                child: GestureDetector(
                  onLongPress: () {
                    tapHaptic();
                    final o = offset;
                    o is LyricOffset ? o.set(0) : o.value = 0;
                  },
                  child: Tooltip(
                    message: strings.tr('lyrics_offset_reset'),
                    child: Text(
                      strings.tr('lyrics_offset_value', {'value': label}),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: strings.tr('lyrics_sooner'),
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _nudge(LyricOffset.step),
              ),
            ],
          );
        },
      ),
    );
  }
}
