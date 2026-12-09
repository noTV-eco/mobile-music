import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'music_widgets.dart';
import 'now_playing_sheet.dart' show kNowPlayingArtHero;
import 'playback_clock.dart';

/// Flat player bar docked above the navigation, with a thin progress line on
/// its top edge. Only the line rebuilds per clock tick. Tap or swipe up to
/// open the full player.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.state,
    required this.clock,
    required this.strings,
    required this.onOpen,
    required this.onTogglePlay,
    required this.onNext,
  });
  final AppleState state;
  final PlaybackClock clock;
  final AppStrings strings;
  final VoidCallback onOpen;
  final VoidCallback onTogglePlay;
  final VoidCallback onNext;

  /// Height of the player for a text scale (used to reserve space).
  static double extent(TextScaler scaler) {
    final text = scaler.scale(15) * 1.3 + scaler.scale(13) * 1.35;
    return (text > 48 ? text : 48) + Space.sm * 2 + 2;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final st = state;
    return GestureDetector(
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -200) onOpen();
      },
      child: Material(
        color: NoemtTheme.raised(theme.brightness),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: ValueListenableBuilder<double>(
                valueListenable: clock,
                builder: (_, _, _) => LinearProgressIndicator(
                  value: clock.fraction,
                  minHeight: 2,
                  color: cs.primary,
                  backgroundColor: cs.outlineVariant,
                ),
              ),
            ),
            InkWell(
              onTap: onOpen,
              child: Semantics(
                container: true,
                label: strings.tr('open_player'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.md,
                    Space.sm,
                    Space.xs,
                    Space.sm,
                  ),
                  child: Row(
                    children: [
                      Hero(
                        tag: kNowPlayingArtHero,
                        child: ArtworkImage(
                          url: st.sizedArtwork(120),
                          width: 44,
                          height: 44,
                          borderRadius: Radii.thumb,
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              st.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 15,
                              ),
                            ),
                            if (st.artist.isNotEmpty)
                              Text(
                                st.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 13,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: strings.tr(st.playing ? 'pause' : 'play'),
                        iconSize: 30,
                        onPressed: onTogglePlay,
                        icon: Icon(
                          st.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: strings.tr('next_track'),
                        iconSize: 28,
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: onNext,
                      ),
                    ],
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

/// Phone navigation: a flat, full-width bar of text labels. The selected
/// destination is darker, semibold and marked by an accent rule on top.
class MusicTabBar extends StatelessWidget {
  const MusicTabBar({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: TextTab(
                  label: labels[i],
                  selected: i == selected,
                  ruleOnTop: true,
                  onTap: () => onSelect(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tablet navigation: the same text destinations stacked in a column, the
/// selected one marked by an accent rule on its left.
class MusicSideNav extends StatelessWidget {
  const MusicSideNav({
    super.key,
    required this.title,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final String title;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      width: 200,
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(right: BorderSide(color: cs.outlineVariant)),
      ),
      child: SafeArea(
        right: false,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: Space.lg),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg + 2,
                Space.sm,
                Space.lg,
                Space.lg,
              ),
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (var i = 0; i < labels.length; i++)
              Semantics(
                selected: i == selected,
                button: true,
                child: InkWell(
                  onTap: () => onSelect(i),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.only(left: Space.lg),
                    decoration: BoxDecoration(
                      border: Border(
                        left: BorderSide(
                          color: i == selected
                              ? cs.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      labels[i],
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: i == selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: i == selected
                            ? cs.onSurface
                            : cs.onSurfaceVariant,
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
