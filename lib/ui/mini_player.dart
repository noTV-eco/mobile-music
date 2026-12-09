import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'music_widgets.dart';
import 'now_playing_sheet.dart' show kNowPlayingArtHero;
import 'playback_clock.dart';

/// Floating player above the dock, tinted with the artwork's colour. The play
/// button carries a progress ring; only the ring rebuilds per clock tick.
/// Swipe up (or tap) to open the full player.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.state,
    required this.clock,
    required this.strings,
    required this.onOpen,
    required this.onTogglePlay,
    required this.onNext,
    this.tint,
  });
  final AppleState state;
  final PlaybackClock clock;
  final AppStrings strings;
  final VoidCallback onOpen;
  final VoidCallback onTogglePlay;
  final VoidCallback onNext;
  final Color? tint;

  /// Height of the player for a text scale (used to reserve space).
  static double extent(TextScaler scaler) {
    final text = scaler.scale(14) * 1.43 + scaler.scale(12) * 1.33;
    return (text > 48 ? text : 48) + Space.md * 2;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final st = state;
    final accent = tint == null
        ? cs.primary
        : (theme.brightness == Brightness.dark
              ? NoemtTheme.playerAccent(tint!)
              : NoemtTheme.backdropFrom(tint, lightness: 0.42));
    return GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) onOpen();
      },
      child: GlassPanel(
        radius: Radii.lg,
        tint: tint,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onOpen,
            child: Semantics(
              container: true,
              label: strings.tr('open_player'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.sm,
                  Space.md,
                  Space.xs,
                  Space.md,
                ),
                child: Row(
                  children: [
                    Hero(
                      tag: kNowPlayingArtHero,
                      child: ArtworkImage(
                        url: st.sizedArtwork(120),
                        seed: st.title,
                        width: 48,
                        height: 48,
                        borderRadius: Radii.sm,
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: Motion.medium,
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(0, 0.25),
                              end: Offset.zero,
                            ).animate(a),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, ?current],
                        ),
                        child: Column(
                          key: ValueKey('${st.title}|${st.artist}'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              st.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (st.artist.isNotEmpty)
                              Text(
                                st.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _RingPlayButton(
                      playing: st.playing,
                      clock: clock,
                      color: accent,
                      tooltip: strings.tr(st.playing ? 'pause' : 'play'),
                      onPressed: onTogglePlay,
                    ),
                    IconButton(
                      tooltip: strings.tr('next_track'),
                      iconSize: 30,
                      icon: const Icon(Icons.skip_next_rounded),
                      onPressed: onNext,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPlayButton extends StatelessWidget {
  const _RingPlayButton({
    required this.playing,
    required this.clock,
    required this.color,
    required this.tooltip,
    required this.onPressed,
  });

  final bool playing;
  final PlaybackClock clock;
  final Color color;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      icon: SizedBox.square(
        dimension: 42,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ExcludeSemantics(
              child: ValueListenableBuilder<double>(
                valueListenable: clock,
                builder: (_, _, _) => CircularProgressIndicator(
                  value: clock.fraction,
                  strokeWidth: 3,
                  strokeCap: StrokeCap.round,
                  color: color,
                  backgroundColor: cs.onSurface.withValues(alpha: 0.12),
                ),
              ),
            ),
            AnimatedSwitcher(
              duration: Motion.fast,
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                key: ValueKey(playing),
                size: 26,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One destination in the dock / rail.
class NavItem {
  const NavItem(this.icon, this.selectedIcon, this.label);
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// Phone navigation: a floating frosted pill. The selected destination
/// expands into a gradient capsule with its label; others show icons only.
class MusicDock extends StatelessWidget {
  const MusicDock({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return GlassPanel(
      radius: Radii.pill,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                flex: i == selected ? 5 : 3,
                // The tooltip doubles as the accessible name.
                child: Tooltip(
                  message: items[i].label,
                  child: Semantics(
                    selected: i == selected,
                    button: true,
                    excludeSemantics: true,
                    child: Pressable(
                      onTap: () => onSelect(i),
                      scale: 0.92,
                      borderRadius: BorderRadius.circular(Radii.pill),
                      child: AnimatedContainer(
                        duration: Motion.medium,
                        curve: Motion.curve,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: i == selected ? Ember.gradient : null,
                          borderRadius: BorderRadius.circular(Radii.pill),
                          boxShadow: i == selected
                              ? [
                                  BoxShadow(
                                    color: Ember.flame.withValues(alpha: 0.28),
                                    blurRadius: 16,
                                    spreadRadius: -4,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : null,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              i == selected
                                  ? items[i].selectedIcon
                                  : items[i].icon,
                              size: 24,
                              color: i == selected
                                  ? Colors.white
                                  : cs.onSurfaceVariant,
                            ),
                            if (i == selected) ...[
                              const SizedBox(width: Space.xs + 2),
                              Flexible(
                                child: Text(
                                  items[i].label,
                                  maxLines: 1,
                                  overflow: TextOverflow.fade,
                                  softWrap: false,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tablet navigation: slim rail with the brand mark and labelled capsules.
class MusicRail extends StatelessWidget {
  const MusicRail({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    this.leading,
  });

  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      width: 96,
      color: cs.surfaceContainerLow,
      child: SafeArea(
        right: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: Space.lg),
          child: Column(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(height: Space.xl),
              ],
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: Semantics(
                    label: items[i].label,
                    selected: i == selected,
                    button: true,
                    excludeSemantics: true,
                    child: Pressable(
                      onTap: () => onSelect(i),
                      borderRadius: BorderRadius.circular(Radii.md),
                      child: SizedBox(
                        width: 80,
                        child: Column(
                          children: [
                            AnimatedContainer(
                              duration: Motion.medium,
                              curve: Motion.curve,
                              width: 60,
                              height: 36,
                              decoration: BoxDecoration(
                                gradient: i == selected ? Ember.gradient : null,
                                borderRadius: BorderRadius.circular(Radii.pill),
                              ),
                              child: Icon(
                                i == selected
                                    ? items[i].selectedIcon
                                    : items[i].icon,
                                color: i == selected
                                    ? Colors.white
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: Space.xs),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                items[i].label,
                                maxLines: 1,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: i == selected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: i == selected
                                      ? cs.onSurface
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                            const SizedBox(height: Space.xs),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
