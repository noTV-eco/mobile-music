import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'music_widgets.dart';
import 'state_views.dart';

/// Home: the charts as three plain lists of different density: ranked
/// songs, larger album rows and a small grid of playlists.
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
    required this.onSeeAll,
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
  final void Function(String title, List<MusicTrack> items) onSeeAll;

  static const int songCount = 5;
  static const int albumCount = 4;

  bool get _empty => songs.isEmpty && albums.isEmpty && playlists.isEmpty;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final s = strings;
    final wide = media.size.width >= 600;

    var firstSection = true;
    SliverToBoxAdapter header(String key, List<MusicTrack> items, int shown) {
      final first = firstSection;
      firstSection = false;
      return SliverToBoxAdapter(
        child: SectionHeader(
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            first ? Space.sm : Space.xl,
            Space.xs,
            Space.xs,
          ),
          title: s.tr(key),
          actionLabel: items.length > shown ? s.tr('see_all') : null,
          onAction: () => onSeeAll(s.tr(key), items),
        ),
      );
    }

    final List<Widget> body;
    if (loading && _empty) {
      body = const [
        SliverToBoxAdapter(
          key: ValueKey('loading'),
          child: SkeletonList(count: 8, shrinkWrap: true),
        ),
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
            icon: Icons.album_outlined,
            title: s.tr('browse_empty_title'),
            message: s.tr('browse_empty'),
            actionLabel: s.tr('refresh'),
            onAction: onRefresh,
          ),
        ),
      ];
    } else {
      final songsShown = songs.take(songCount).toList();
      final albumsShown = albums.take(albumCount).toList();
      final playlistsShown = playlists.take(wide ? 6 : 4).toList();
      body = [
        if (songs.isNotEmpty) ...[
          header('top_songs', songs, songCount),
          SliverList.builder(
            itemCount: songsShown.length,
            itemBuilder: (_, i) => TrackRow(
              key: ValueKey('song:${songsShown[i].id}:$i'),
              track: songsShown[i],
              strings: s,
              rank: i + 1,
              showDuration: false,
              onTap: () => onOpen(songsShown[i]),
              onMenu: () => onMenu(songsShown[i]),
            ),
          ),
        ],
        if (albums.isNotEmpty) ...[
          header('top_albums', albums, albumCount),
          SliverList.builder(
            itemCount: albumsShown.length,
            itemBuilder: (_, i) => RecordRow(
              key: ValueKey('album:${albumsShown[i].id}:$i'),
              track: albumsShown[i],
              strings: s,
              onTap: () => onOpen(albumsShown[i]),
              onMenu: () => onMenu(albumsShown[i]),
            ),
          ),
        ],
        if (playlists.isNotEmpty) ...[
          header('featured_playlists', playlists, playlistsShown.length),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
            sliver: SliverGrid.builder(
              gridDelegate: trackGridDelegate(media.textScaler),
              itemCount: playlistsShown.length,
              itemBuilder: (_, i) => TrackCard(
                key: ValueKey('pl:${playlistsShown[i].id}:$i'),
                track: playlistsShown[i],
                strings: s,
                onTap: () => onOpen(playlistsShown[i]),
                onLongPress: () => onMenu(playlistsShown[i]),
              ),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: SizedBox(height: Space.xl + media.padding.bottom),
        ),
      ];
    }

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: LargeTitle(title: s.tr('tab_home'))),
            ...body,
          ],
        ),
      ),
    );
  }
}

/// Horizontal strip of covers (search results for artists and albums).
class Shelf extends StatelessWidget {
  const Shelf({
    super.key,
    required this.tracks,
    required this.strings,
    required this.onOpen,
    required this.onMenu,
    this.cardWidth = 140,
  });

  final List<MusicTrack> tracks;
  final AppStrings strings;
  final ValueChanged<MusicTrack> onOpen;
  final ValueChanged<MusicTrack> onMenu;
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final height = cardWidth + coverLabelExtent(scaler) + Space.sm * 2;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.sm,
        ),
        itemCount: tracks.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.md),
        itemBuilder: (_, i) {
          final t = tracks[i];
          return SizedBox(
            width: cardWidth,
            child: TrackCard(
              key: ValueKey('${t.normalizedKind}:${t.id}:$i'),
              track: t,
              strings: strings,
              onTap: () => onOpen(t),
              onLongPress: () => onMenu(t),
            ),
          );
        },
      ),
    );
  }
}

/// Full list behind "Show all": songs as ranked rows, the rest as a grid.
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
      appBar: AppBar(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: CustomScrollView(
        slivers: [
          if (songs)
            SliverList.builder(
              itemCount: items.length,
              itemBuilder: (_, i) => TrackRow(
                track: items[i],
                strings: strings,
                rank: i + 1,
                onTap: () => onOpen(items[i]),
                onMenu: () => onMenu(items[i]),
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
                itemBuilder: (_, i) => TrackCard(
                  track: items[i],
                  strings: strings,
                  onTap: () => onOpen(items[i]),
                  onLongPress: () => onMenu(items[i]),
                ),
              ),
            ),
          SliverToBoxAdapter(child: SizedBox(height: Space.xl + bottom)),
        ],
      ),
    );
  }
}
