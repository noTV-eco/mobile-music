import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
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
        color: NoemtTheme.raised(theme.colorScheme),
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

/// Icons per destination (home, library, search, account), outlined / filled when selected.
const List<(IconData, IconData)> kMusicNavIcons = [
  (Icons.home_outlined, Icons.home_rounded),
  (Icons.library_music_outlined, Icons.library_music_rounded),
  (Icons.search_rounded, Icons.saved_search_rounded),
  (Icons.account_circle_outlined, Icons.account_circle_rounded),
];

(IconData, IconData) _navIcon(int i) => i < kMusicNavIcons.length ? kMusicNavIcons[i] : (Icons.circle_outlined, Icons.circle);

/// Phone navigation: the M3E navigation bar (tonal pill indicator, icon + label).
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
    return NavigationBar(
      selectedIndex: selected,
      onDestinationSelected: onSelect,
      destinations: [
        for (var i = 0; i < labels.length; i++)
          NavigationDestination(
            icon: Icon(_navIcon(i).$1),
            selectedIcon: Icon(_navIcon(i).$2),
            label: labels[i],
          ),
      ],
    );
  }
}

/// Tablet navigation: an M3E navigation rail, labelled and extended on wide screens.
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
    final extended = MediaQuery.sizeOf(context).width >= 840;
    final theme = Theme.of(context);
    return SafeArea(
      right: false,
      child: NavigationRail(
        extended: extended,
        minExtendedWidth: 200,
        labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
        leading: extended
            ? Padding(
                padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.lg, Space.lg),
                child: Text(title, style: theme.textTheme.titleLarge),
              )
            : const SizedBox(height: Space.sm),
        selectedIndex: selected,
        onDestinationSelected: onSelect,
        destinations: [
          for (var i = 0; i < labels.length; i++)
            NavigationRailDestination(
              icon: Icon(_navIcon(i).$1),
              selectedIcon: Icon(_navIcon(i).$2),
              label: Text(labels[i]),
            ),
        ],
      ),
    );
  }
}
