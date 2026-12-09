import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'music_widgets.dart';
import 'state_views.dart';

/// Greeting key for the local time of day.
String greetingKey(DateTime now) {
  final h = now.hour;
  if (h >= 5 && h < 12) return 'greeting_morning';
  if (h >= 12 && h < 18) return 'greeting_afternoon';
  if (h >= 18 && h < 23) return 'greeting_evening';
  return 'greeting_night';
}

/// Ambient glow behind the top of a tab, tinted by the current artwork.
class AmbientGlow extends StatelessWidget {
  const AmbientGlow({super.key, required this.tint, this.height = 420});
  final ValueListenable<Color?> tint;
  final double height;

  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;
    return IgnorePointer(
      child: ValueListenableBuilder<Color?>(
        valueListenable: tint,
        builder: (context, color, _) => TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: NoemtTheme.washFrom(color, b)),
          duration: Motion.ambient,
          builder: (context, wash, _) => Container(
            height: height,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  wash!.withValues(alpha: b == Brightness.dark ? 0.55 : 0.7),
                  wash.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Home: greeting header and horizontal shelves built from the charts.
class HomeFeed extends StatelessWidget {
  const HomeFeed({
    super.key,
    required this.strings,
    required this.songs,
    required this.albums,
    required this.playlists,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onOpen,
    required this.onMenu,
    required this.tint,
    required this.accountLabel,
    required this.onAccount,
    required this.onSeeAll,
    this.now,
  });

  final AppStrings strings;
  final List<MusicTrack> songs;
  final List<MusicTrack> albums;
  final List<MusicTrack> playlists;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final ValueChanged<MusicTrack> onOpen;
  final ValueChanged<MusicTrack> onMenu;
  final ValueListenable<Color?> tint;
  final String accountLabel;
  final VoidCallback onAccount;
  final void Function(String title, List<MusicTrack> items) onSeeAll;
  final DateTime? now;

  bool get _empty => songs.isEmpty && albums.isEmpty && playlists.isEmpty;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final s = strings;
    final header = LargeTitle(
      subtitle: s.tr('app_name'),
      title: s.tr(greetingKey(now ?? DateTime.now())),
      padding: EdgeInsets.fromLTRB(
        Space.lg,
        top + Space.lg,
        Space.sm,
        Space.xs,
      ),
      trailing: IconButton(
        tooltip: s.tr('tab_account'),
        onPressed: onAccount,
        icon: Monogram(text: accountLabel, size: 40),
      ),
    );

    final List<Widget> body;
    if (loading && _empty) {
      body = const [
        SliverToBoxAdapter(key: ValueKey('loading'), child: SkeletonShelves()),
      ];
    } else if (error != null && _empty) {
      body = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView.error(
            key: const ValueKey('error'),
            strings: s,
            message: error,
            onRetry: onRefresh,
            scrollable: false,
          ),
        ),
      ];
    } else if (_empty) {
      body = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView(
            key: const ValueKey('empty'),
            scrollable: false,
            icon: Icons.explore_outlined,
            title: s.tr('browse_empty_title'),
            message: s.tr('browse_empty'),
            actionLabel: s.tr('refresh'),
            actionIcon: Icons.refresh_rounded,
            onAction: onRefresh,
          ),
        ),
      ];
    } else {
      var shelf = 0;
      body = [
        if (songs.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              eyebrow: s.tr('shelf_charts'),
              title: s.tr('top_songs'),
              actionLabel: s.tr('see_all'),
              onAction: () => onSeeAll(s.tr('top_songs'), songs),
            ),
          ),
          SliverToBoxAdapter(
            child: FadeSlideIn(
              index: shelf++,
              child: QuickPicks(
                tracks: songs,
                strings: s,
                onOpen: onOpen,
                onMenu: onMenu,
              ),
            ),
          ),
        ],
        if (albums.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: s.tr('top_albums'),
              actionLabel: s.tr('see_all'),
              onAction: () => onSeeAll(s.tr('top_albums'), albums),
            ),
          ),
          SliverToBoxAdapter(
            child: FadeSlideIn(
              index: shelf++,
              child: Shelf(
                tracks: albums,
                strings: s,
                onOpen: onOpen,
                onMenu: onMenu,
              ),
            ),
          ),
        ],
        if (playlists.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: s.tr('featured_playlists'),
              actionLabel: s.tr('see_all'),
              onAction: () => onSeeAll(s.tr('featured_playlists'), playlists),
            ),
          ),
          SliverToBoxAdapter(
            child: FadeSlideIn(
              index: shelf++,
              child: Shelf(
                tracks: playlists,
                strings: s,
                onOpen: onOpen,
                onMenu: onMenu,
                cardWidth: 200,
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(child: SizedBox(height: Space.xl + bottom)),
      ];
    }

    return Stack(
      children: [
        Positioned(top: 0, left: 0, right: 0, child: AmbientGlow(tint: tint)),
        RefreshIndicator(
          onRefresh: onRefresh,
          edgeOffset: top,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: header),
              ...body,
            ],
          ),
        ),
      ],
    );
  }
}

/// Columns of four song rows that page horizontally ("quick picks").
class QuickPicks extends StatelessWidget {
  const QuickPicks({
    super.key,
    required this.tracks,
    required this.strings,
    required this.onOpen,
    required this.onMenu,
    this.rows = 4,
  });

  final List<MusicTrack> tracks;
  final AppStrings strings;
  final ValueChanged<MusicTrack> onOpen;
  final ValueChanged<MusicTrack> onMenu;
  final int rows;

  static double rowExtent(TextScaler scaler) {
    final text = scaler.scale(15) * 1.45 + scaler.scale(12) * 1.4;
    return (text > 52 ? text : 52) + Space.sm * 2 + 2;
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final rowH = rowExtent(scaler);
    final pages = (tracks.length / rows).ceil();
    return LayoutBuilder(
      builder: (context, c) {
        final width = c.maxWidth;
        // One column on phones (peeking the next), more on tablets.
        final columnWidth = width < 600
            ? width * 0.88
            : (width - Space.lg) / (width ~/ 380).clamp(2, 4);
        return SizedBox(
          height: rowH * (tracks.length < rows ? tracks.length : rows),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const PageScrollPhysics(parent: BouncingScrollPhysics()),
            itemCount: pages,
            itemExtent: columnWidth,
            itemBuilder: (context, p) => Column(
              children: [
                for (var r = 0; r < rows; r++)
                  if (p * rows + r < tracks.length)
                    SizedBox(
                      height: rowH,
                      child: TrackRow(
                        key: ValueKey('qp${p * rows + r}'),
                        track: tracks[p * rows + r],
                        strings: strings,
                        showDuration: false,
                        onTap: () => onOpen(tracks[p * rows + r]),
                        onMenu: () => onMenu(tracks[p * rows + r]),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Horizontal shelf of artwork cards.
class Shelf extends StatelessWidget {
  const Shelf({
    super.key,
    required this.tracks,
    required this.strings,
    required this.onOpen,
    required this.onMenu,
    this.cardWidth = 156,
    this.showKind = false,
  });

  final List<MusicTrack> tracks;
  final AppStrings strings;
  final ValueChanged<MusicTrack> onOpen;
  final ValueChanged<MusicTrack> onMenu;
  final double cardWidth;
  final bool showKind;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final height = cardWidth + cardLabelExtent(scaler) + Space.md * 2;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md,
        ),
        itemCount: tracks.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.lg),
        itemBuilder: (_, i) {
          final t = tracks[i];
          return SizedBox(
            width: cardWidth,
            child: TrackCard(
              key: ValueKey('${t.normalizedKind}:${t.id}:$i'),
              track: t,
              strings: strings,
              showKind: showKind,
              onTap: () => onOpen(t),
              onLongPress: () => onMenu(t),
            ),
          );
        },
      ),
    );
  }
}

/// Full list behind a shelf's "See all": songs as rows, the rest as a grid.
class ShelfScreen extends StatelessWidget {
  const ShelfScreen({
    super.key,
    required this.title,
    required this.items,
    required this.strings,
    required this.onOpen,
    required this.onMenu,
  });

  final String title;
  final List<MusicTrack> items;
  final AppStrings strings;
  final ValueChanged<MusicTrack> onOpen;
  final ValueChanged<MusicTrack> onMenu;

  @override
  Widget build(BuildContext context) {
    final songs = items.every((t) => !t.isCollection);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.medium(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (songs)
            SliverList.builder(
              itemCount: items.length,
              itemBuilder: (_, i) => FadeSlideIn(
                index: i,
                child: TrackRow(
                  track: items[i],
                  strings: strings,
                  number: i + 1,
                  onTap: () => onOpen(items[i]),
                  onMenu: () => onMenu(items[i]),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(Space.lg),
              sliver: SliverGrid.builder(
                gridDelegate: trackGridDelegate(
                  MediaQuery.textScalerOf(context),
                ),
                itemCount: items.length,
                itemBuilder: (_, i) => FadeSlideIn(
                  index: i,
                  child: TrackCard(
                    track: items[i],
                    strings: strings,
                    onTap: () => onOpen(items[i]),
                    onLongPress: () => onMenu(items[i]),
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(child: SizedBox(height: Space.xl + bottom)),
        ],
      ),
    );
  }
}
