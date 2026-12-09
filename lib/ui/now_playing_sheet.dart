import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../services/music_audio_handler.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'artwork_palette.dart';
import 'playback_clock.dart';
import 'state_views.dart';

/// Hero tag shared by the mini player artwork and the now-playing artwork.
const String kNowPlayingArtHero = 'now-playing-artwork';

/// Slide-up route used to open the player from the mini player.
Route<void> nowPlayingRoute(WidgetBuilder builder) => PageRouteBuilder<void>(
  transitionDuration: Motion.slow,
  reverseTransitionDuration: Motion.medium,
  pageBuilder: (context, _, _) => builder(context),
  transitionsBuilder: (context, animation, _, child) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Motion.curve,
      reverseCurve: Curves.easeInCubic,
    );
    return SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.12),
        end: Offset.zero,
      ).animate(curved),
      child: FadeTransition(opacity: curved, child: child),
    );
  },
);

class NowPlayingView extends StatefulWidget {
  const NowPlayingView({
    super.key,
    required this.api,
    this.liveState,
    this.strings = const AppStrings('en'),
    required this.state,
    required this.localAudio,
    required this.onToggleAudioStream,
    this.embedded = false,
  });

  final MusicApi api;
  final ValueListenable<AppleState>? liveState;
  final AppStrings strings;
  final AppleState state;
  final bool localAudio;
  final VoidCallback onToggleAudioStream;

  /// True when shown as a side panel (tablet) instead of a pushed route.
  final bool embedded;

  @override
  State<NowPlayingView> createState() => _NowPlayingViewState();
}

class _NowPlayingViewState extends State<NowPlayingView> {
  List<LyricLine> _lyrics = const [];
  String _lastSongId = '';
  late AppleState _state = widget.liveState?.value ?? widget.state;
  late final PlaybackClock _clock = PlaybackClock(initial: _state);
  bool _busy = false;
  bool _loadingLyrics = false;
  double? _dragPosition;
  int _lyricsGeneration = 0;

  /// The immersive player theme. Helpers that build with the State's own
  /// context (which sits above the Theme override) must read this instead.
  ThemeData _theme = NoemtTheme.player(null);

  String tr(String key, [Map<String, Object?> p = const {}]) =>
      widget.strings.tr(key, p);

  void _update() {
    if (!mounted) return;
    final next = widget.liveState!.value;
    _clock.update(next);
    setState(() => _state = next);
    if (next.bestSongId != _lastSongId) {
      _lastSongId = next.bestSongId;
      _loadLyrics();
    }
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(friendlyError(widget.strings, e))),
          );
      }
    } finally {
      _busy = false;
    }
  }

  @override
  void initState() {
    super.initState();
    widget.liveState?.addListener(_update);
    _lastSongId = _state.bestSongId;
    if (_lastSongId.isNotEmpty) _loadLyrics();
  }

  @override
  void didUpdateWidget(covariant NowPlayingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.liveState != oldWidget.liveState) {
      oldWidget.liveState?.removeListener(_update);
      widget.liveState?.addListener(_update);
    }
    if (widget.liveState == null && widget.state != oldWidget.state) {
      _state = widget.state;
      _clock.update(_state);
      if (_state.bestSongId != _lastSongId) {
        _lastSongId = _state.bestSongId;
        _loadLyrics();
      }
    }
  }

  @override
  void dispose() {
    widget.liveState?.removeListener(_update);
    _clock.dispose();
    super.dispose();
  }

  Future<void> _loadLyrics() async {
    final generation = ++_lyricsGeneration;
    try {
      final song = _lastSongId;
      setState(() {
        _loadingLyrics = true;
        _lyrics = [];
      });
      final data = await widget.api.lyrics();
      if (mounted && song == _lastSongId && data.matchesSong(_state)) {
        setState(() => _lyrics = data.lines);
      }
    } catch (_) {
    } finally {
      if (mounted && generation == _lyricsGeneration) {
        setState(() => _loadingLyrics = false);
      }
    }
  }

  // ---------------------------------------------------------------- controls

  Widget _artwork(double size) {
    final st = _state;
    final glow = _theme.colorScheme.primary;
    return Hero(
      tag: kNowPlayingArtHero,
      child: AnimatedScale(
        scale: st.playing || !st.hasSong ? 1 : 0.86,
        duration: Motion.slow,
        curve: Motion.emphasized,
        child: AnimatedContainer(
          duration: Motion.slow,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.xl),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 40,
                offset: const Offset(0, 22),
              ),
              BoxShadow(
                color: glow.withValues(alpha: st.playing ? 0.28 : 0.1),
                blurRadius: 60,
                spreadRadius: -6,
              ),
            ],
          ),
          child: AnimatedSwitcher(
            duration: Motion.slow,
            child: ArtworkImage(
              key: ValueKey(st.artwork),
              url: st.sizedArtwork(600),
              seed: st.title,
              width: size,
              height: size,
              borderRadius: Radii.xl,
            ),
          ),
        ),
      ),
    );
  }

  Widget _titles(ThemeData theme) {
    final st = _state;
    final sub = [st.artist, st.album].where((x) => x.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: AnimatedSwitcher(
        duration: Motion.medium,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0.05, 0),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        ),
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerLeft,
          children: [...previous, ?current],
        ),
        child: SizedBox(
          key: ValueKey('${st.title}|$sub'),
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                st.title.isNotEmpty ? st.title : tr('nothing_playing'),
                style: theme.textTheme.headlineSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: Space.xs),
                Text(
                  sub,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _seekBar(ThemeData theme) {
    final st = _state;
    final maxDur = st.durationSec > 0 ? st.durationSec : 1.0;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ValueListenableBuilder<double>(
      valueListenable: _clock,
      builder: (context, pos, _) {
        final shown = (_dragPosition ?? pos).clamp(0.0, maxDur);
        final remaining = st.durationSec > 0 ? st.durationSec - shown : 0.0;
        return Column(
          children: [
            Semantics(
              label: tr('seek_position'),
              child: Slider(
                value: shown,
                max: maxDur,
                semanticFormatterCallback: (v) => formatDuration(v),
                onChanged: st.durationSec > 0
                    ? (v) => setState(() => _dragPosition = v)
                    : null,
                onChangeEnd: (v) {
                  setState(() => _dragPosition = null);
                  tapHaptic();
                  _run(() => widget.api.seek(v));
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Scale down instead of overflowing with large text.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(formatDuration(shown), style: labelStyle),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        st.durationSec > 0
                            ? '-${formatDuration(remaining)}'
                            : '',
                        style: labelStyle,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _transport(ThemeData theme) {
    final st = _state;
    final cs = theme.colorScheme;
    final repeatLabel = tr(switch (st.repeat) {
      1 => 'repeat_all',
      2 => 'repeat_one',
      _ => 'repeat_off',
    });
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: tr(st.shuffle ? 'shuffle_on' : 'shuffle_off'),
            isSelected: st.shuffle,
            icon: const Icon(Icons.shuffle_rounded),
            color: st.shuffle ? cs.primary : cs.onSurfaceVariant,
            style: st.shuffle
                ? IconButton.styleFrom(
                    backgroundColor: cs.primary.withValues(alpha: 0.16),
                  )
                : null,
            onPressed: () {
              tapHaptic();
              _run(() => widget.api.setShuffle(!st.shuffle));
            },
          ),
          const SizedBox(width: Space.sm),
          IconButton(
            tooltip: tr('previous_track'),
            iconSize: 44,
            icon: const Icon(Icons.skip_previous_rounded),
            onPressed: () {
              tapHaptic();
              _run(() => widget.api.skip(-1));
            },
          ),
          const SizedBox(width: Space.md),
          _PlayPauseButton(
            playing: st.playing,
            tooltip: tr(st.playing ? 'pause' : 'play'),
            onPressed: () {
              primaryHaptic();
              _run(widget.api.togglePlay);
            },
          ),
          const SizedBox(width: Space.md),
          IconButton(
            tooltip: tr('next_track'),
            iconSize: 44,
            icon: const Icon(Icons.skip_next_rounded),
            onPressed: () {
              tapHaptic();
              _run(() => widget.api.skip(1));
            },
          ),
          const SizedBox(width: Space.sm),
          IconButton(
            tooltip: repeatLabel,
            isSelected: st.repeat > 0,
            icon: Icon(
              st.repeat == 2 ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            ),
            color: st.repeat > 0 ? cs.primary : cs.onSurfaceVariant,
            style: st.repeat > 0
                ? IconButton.styleFrom(
                    backgroundColor: cs.primary.withValues(alpha: 0.16),
                  )
                : null,
            onPressed: () {
              tapHaptic();
              _run(() => widget.api.setRepeat((st.repeat + 1) % 3));
            },
          ),
        ],
      ),
    );
  }

  Widget _audioButton() {
    final handler = MusicNotifications.instance.audioHandler;
    if (handler == null) return const SizedBox.shrink();
    return ValueListenableBuilder<AudioStreamState>(
      valueListenable: handler.streamState,
      builder: (context, audio, _) {
        final busy =
            audio.status == AudioStreamStatus.connecting ||
            audio.status == AudioStreamStatus.reconnecting;
        final error = audio.status == AudioStreamStatus.error;
        final label = tr(switch (audio.status) {
          AudioStreamStatus.connecting => 'connecting_audio',
          AudioStreamStatus.reconnecting => 'reconnecting_audio',
          AudioStreamStatus.error => 'audio_error',
          _ => audio.active ? 'listening_here' : 'listen_here',
        });
        final icon = busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                error
                    ? Icons.error_outline_rounded
                    : audio.active
                    ? Icons.volume_up_rounded
                    : Icons.headphones_rounded,
              );
        void onPressed() {
          tapHaptic();
          if (error) {
            handler.refreshAfterDiscontinuity();
          } else {
            widget.onToggleAudioStream();
          }
        }

        final cs = Theme.of(context).colorScheme;
        return AnimatedSwitcher(
          duration: Motion.medium,
          child: audio.active && !error
              ? FilledButton.tonalIcon(
                  key: const ValueKey('active'),
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.primary.withValues(alpha: 0.2),
                    foregroundColor: cs.primary,
                    minimumSize: const Size(64, 44),
                  ),
                  icon: icon,
                  label: Text(label),
                  onPressed: onPressed,
                )
              : OutlinedButton.icon(
                  key: ValueKey(audio.status),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: cs.onSurface.withValues(alpha: 0.24),
                    ),
                  ),
                  icon: icon,
                  label: Text(label),
                  onPressed: onPressed,
                ),
        );
      },
    );
  }

  Widget _controlsColumn(BoxConstraints c) {
    final theme = _theme;
    final controls = <Widget>[
      _titles(theme),
      const SizedBox(height: Space.lg),
      _seekBar(theme),
      const SizedBox(height: Space.sm),
      _transport(theme),
      const SizedBox(height: Space.lg),
      _audioButton(),
    ];
    // Landscape phone: artwork left, controls right, so nothing scrolls away.
    final landscape =
        c.maxHeight.isFinite && c.maxHeight < 480 && c.maxWidth >= 560;
    if (landscape) {
      final artSize = (c.maxHeight - Space.xl * 2).clamp(120.0, 320.0);
      return Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Row(
          children: [
            _artwork(artSize),
            const SizedBox(width: Space.xl),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, children: controls),
            ),
          ],
        ),
      );
    }
    // Artwork shrinks on short screens so the controls stay visible.
    final artSize = [
      c.maxWidth - Space.xl * 2,
      c.maxHeight.isFinite ? c.maxHeight * 0.48 : 440.0,
      440.0,
    ].reduce((a, b) => a < b ? a : b).clamp(120.0, 440.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.xl,
        Space.lg,
        Space.xl,
        Space.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _artwork(artSize),
          const SizedBox(height: Space.xl),
          ...controls,
        ],
      ),
    );
  }

  Widget _playerPane() => LayoutBuilder(
    builder: (context, c) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: c.maxHeight),
        child: Center(child: _controlsColumn(c)),
      ),
    ),
  );

  Widget _lyricsPane() {
    if (_loadingLyrics) {
      return const ExcludeSemantics(child: SkeletonList(count: 10));
    }
    if (_lyrics.isEmpty) {
      return StatusView(
        icon: Icons.lyrics_outlined,
        title: tr('lyrics_unavailable_title'),
        message: tr('no_lyrics'),
        compact: true,
      );
    }
    return LyricsView(
      key: ValueKey(_lastSongId),
      lines: _lyrics,
      clock: _clock,
      strings: widget.strings,
      onSeekLine: (line) => _run(() => widget.api.seekLyricLine(line.index)),
    );
  }

  Widget _queuePane() {
    final queue = _state.queue;
    if (queue.isEmpty) {
      return StatusView(
        icon: Icons.queue_music_rounded,
        title: tr('queue_empty_title'),
        message: tr('queue_empty_sub'),
        compact: true,
      );
    }
    return _QueueList(
      queue: queue,
      currentIndex: _state.queueIndex,
      onTap: (i) {
        tapHaptic();
        _run(() => widget.api.jumpToIndex(i));
      },
    );
  }

  /// Full-bleed backdrop: artwork colour gradient with a heavily blurred
  /// copy of the cover on top, fading into a deep tone at the bottom.
  Widget _backdrop(Color? tint) {
    final url = _state.sizedArtwork(120);
    final top = NoemtTheme.backdropFrom(tint, lightness: 0.3);
    final bottom = NoemtTheme.backdropFrom(tint, lightness: 0.07);
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedContainer(
              duration: Motion.ambient,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [top, bottom],
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: Motion.ambient,
              child: url.isEmpty
                  ? const SizedBox.expand()
                  : Opacity(
                      key: ValueKey(url),
                      opacity: 0.45,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
                        child: ArtworkImage(url: url, borderRadius: 0),
                      ),
                    ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.05),
                    bottom.withValues(alpha: 0.55),
                    bottom.withValues(alpha: 0.92),
                  ],
                  stops: const [0, 0.55, 1],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ArtworkColorBuilder(
      url: _state.sizedArtwork(120),
      builder: (context, tint) => Theme(
        data: NoemtTheme.player(tint),
        child: Builder(builder: (context) => _buildThemed(context, tint)),
      ),
    );
  }

  Widget _buildThemed(BuildContext context, Color? tint) {
    final theme = Theme.of(context);
    _theme = theme;
    final cs = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final isWide = c.maxWidth >= 820;
        final tabs = isWide
            ? [Tab(text: tr('tab_lyrics')), Tab(text: tr('tab_up_next'))]
            : [
                Tab(text: tr('tab_player')),
                Tab(text: tr('tab_lyrics')),
                Tab(text: tr('tab_up_next')),
              ];
        final panes = isWide
            ? [_lyricsPane(), _queuePane()]
            : [_playerPane(), _lyricsPane(), _queuePane()];
        final tabBar = Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg,
            vertical: Space.xs,
          ),
          child: Container(
            padding: const EdgeInsets.all(Space.xs),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: TabBar(tabs: tabs, isScrollable: false),
          ),
        );
        final tabbed = Column(
          children: [
            tabBar,
            Expanded(child: TabBarView(children: panes)),
          ],
        );
        final body = isWide
            ? Row(
                children: [
                  Expanded(child: _playerPane()),
                  Expanded(child: tabbed),
                ],
              )
            : tabbed;

        return DefaultTabController(
          length: tabs.length,
          child: Scaffold(
            backgroundColor: widget.embedded
                ? NoemtTheme.backdropFrom(tint, lightness: 0.1)
                : Ember.night,
            appBar: widget.embedded
                ? null
                : AppBar(
                    backgroundColor: Colors.transparent,
                    scrolledUnderElevation: 0,
                    leading: IconButton(
                      tooltip: tr('close_player'),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      iconSize: 32,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    centerTitle: true,
                    title: Text(
                      tr('now_playing').toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
            extendBodyBehindAppBar: !widget.embedded,
            body: Stack(
              children: [
                _backdrop(tint),
                SafeArea(child: body),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PlayPauseButton extends StatelessWidget {
  const _PlayPauseButton({
    required this.playing,
    required this.tooltip,
    required this.onPressed,
  });
  final bool playing;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 8,
          shadowColor: cs.primary.withValues(alpha: 0.6),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox.square(
              dimension: 78,
              child: AnimatedSwitcher(
                duration: Motion.fast,
                transitionBuilder: (child, a) =>
                    ScaleTransition(scale: a, child: child),
                child: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey(playing),
                  size: 44,
                  color: NoemtTheme.backdropFrom(cs.primary, lightness: 0.18),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QueueList extends StatefulWidget {
  const _QueueList({
    required this.queue,
    required this.currentIndex,
    required this.onTap,
  });
  final List<MusicTrack> queue;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  State<_QueueList> createState() => _QueueListState();
}

class _QueueListState extends State<_QueueList> {
  static const double _rowExtent = 64;
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: (widget.currentIndex * _rowExtent).toDouble(),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListView.builder(
      controller: _scroll,
      itemExtent: _rowExtent,
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      itemCount: widget.queue.length,
      itemBuilder: (_, i) {
        final q = widget.queue[i];
        final current = i == widget.currentIndex;
        final past = i < widget.currentIndex;
        return Opacity(
          opacity: past ? 0.55 : 1,
          child: ListTile(
            key: ValueKey('q$i-${q.bestId}'),
            selected: current,
            leading: Stack(
              alignment: Alignment.center,
              children: [
                ArtworkImage(
                  url: q.sizedArtwork(96),
                  width: 44,
                  height: 44,
                  borderRadius: Radii.xs,
                ),
                if (current)
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(Radii.xs),
                    ),
                    child: const Icon(
                      Icons.graphic_eq_rounded,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
            title: Text(
              q.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: current
                  ? TextStyle(fontWeight: FontWeight.w700, color: cs.primary)
                  : null,
            ),
            subtitle: Text(
              q.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => widget.onTap(i),
          ),
        );
      },
    );
  }
}

/// Synced lyrics: active line emphasised, smooth auto-follow, tap to seek.
/// Scrolling by hand pauses auto-follow until "Follow lyrics" is tapped.
class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.lines,
    required this.clock,
    required this.strings,
    required this.onSeekLine,
  });
  final List<LyricLine> lines;
  final ValueListenable<double> clock;
  final AppStrings strings;
  final ValueChanged<LyricLine> onSeekLine;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  final _scroll = ScrollController();
  final _activeKey = GlobalKey();
  int _active = -1;
  bool _follow = true;
  bool _programmatic = false;

  @override
  void initState() {
    super.initState();
    _active = LyricLine.activeIndex(widget.lines, widget.clock.value);
    widget.clock.addListener(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToActive(false));
  }

  @override
  void didUpdateWidget(covariant LyricsView old) {
    super.didUpdateWidget(old);
    if (old.clock != widget.clock) {
      old.clock.removeListener(_onTick);
      widget.clock.addListener(_onTick);
    }
  }

  @override
  void dispose() {
    widget.clock.removeListener(_onTick);
    _scroll.dispose();
    super.dispose();
  }

  void _onTick() {
    final next = LyricLine.activeIndex(widget.lines, widget.clock.value);
    if (next == _active) return; // rebuild only when the line changes
    setState(() => _active = next);
    if (_follow) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToActive(true),
      );
    }
  }

  Future<void> _scrollToActive(bool animate) async {
    if (!mounted || _active < 0 || !_scroll.hasClients) return;
    var ctx = _activeKey.currentContext;
    if (ctx == null) {
      // Active line not built yet (far away): jump near it first.
      final pos = _scroll.position;
      final estimate =
          (pos.maxScrollExtent + pos.viewportDimension) /
          widget.lines.length *
          _active;
      _scroll.jumpTo(
        (estimate - pos.viewportDimension * 0.35).clamp(
          0.0,
          pos.maxScrollExtent,
        ),
      );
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
        duration: animate ? Motion.slow : Duration.zero,
        curve: Curves.easeInOutCubic,
      );
    } finally {
      _programmatic = false;
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n is UserScrollNotification && !_programmatic && _follow) {
      if (n.direction != ScrollDirection.idle) {
        setState(() => _follow = false);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final base = theme.textTheme.headlineSmall!.copyWith(
      height: 1.25,
      letterSpacing: -0.4,
    );
    final timed = widget.lines.any((l) => l.startSec != null);
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x00000000),
                Color(0xFF000000),
                Color(0xFF000000),
                Color(0x00000000),
              ],
              stops: [0, 0.08, 0.86, 1],
            ).createShader(rect),
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(
                Space.xl,
                Space.xl,
                Space.xl,
                160,
              ),
              itemCount: widget.lines.length,
              itemBuilder: (_, i) {
                final line = widget.lines[i];
                final active = i == _active;
                final color = !timed || _active < 0
                    ? cs.onSurface.withValues(alpha: 0.85)
                    : active
                    ? cs.onSurface
                    : cs.onSurface.withValues(alpha: i < _active ? 0.32 : 0.45);
                return InkWell(
                  key: active ? _activeKey : null,
                  borderRadius: BorderRadius.circular(Radii.sm),
                  onTap: () {
                    tapHaptic();
                    setState(() => _follow = true);
                    widget.onSeekLine(line);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: Space.sm,
                      horizontal: Space.xs,
                    ),
                    child: AnimatedScale(
                      scale: active ? 1.0 : 0.94,
                      alignment: Alignment.centerLeft,
                      duration: Motion.medium,
                      curve: Motion.curve,
                      child: AnimatedDefaultTextStyle(
                        duration: Motion.medium,
                        style: base.copyWith(
                          color: color,
                          fontWeight: active
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(line.text.isEmpty ? '♪' : line.text),
                            if (line.translation.isNotEmpty)
                              Text(
                                line.translation,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: color.withValues(alpha: color.a * 0.8),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: Space.lg,
          child: Center(
            child: AnimatedSwitcher(
              duration: Motion.medium,
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: a, child: child),
              ),
              child: !_follow && timed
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
          ),
        ),
      ],
    );
  }
}
