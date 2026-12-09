import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'music_widgets.dart';
import 'state_views.dart';

const libraryKinds = ['songs', 'playlists', 'albums', 'artists'];

IconData libraryKindIcon(String kind) => switch (kind) {
  'playlists' => Icons.queue_music_rounded,
  'albums' => Icons.album_rounded,
  'artists' => Icons.person_rounded,
  _ => Icons.music_note_rounded,
};

/// Pinned sliver header with a fixed extent (pills, search field).
class PinnedBar extends SliverPersistentHeaderDelegate {
  PinnedBar({required this.extent, required this.child});
  final double extent;
  final Widget child;

  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final theme = Theme.of(context);
    return AnimatedContainer(
      duration: Motion.fast,
      decoration: BoxDecoration(
        color: overlaps
            ? theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.96)
            : theme.scaffoldBackgroundColor.withValues(alpha: 0),
        border: Border(
          bottom: BorderSide(
            color: overlaps
                ? theme.colorScheme.outlineVariant
                : Colors.transparent,
          ),
        ),
      ),
      alignment: Alignment.centerLeft,
      child: child,
    );
  }

  @override
  bool shouldRebuild(PinnedBar old) => true;
}

/// Height of a [PillSegments] row for the given text scale.
double pillBarExtent(TextScaler scaler) {
  final pill = scaler.scale(14) * 1.43 + Space.sm * 2;
  return (pill > 40 ? pill : 40) + Space.md * 2;
}

/// Library: kind pills (pinned), songs as rows, other kinds as a grid.
/// Loads the next page automatically near the end of the list.
class LibraryView extends StatelessWidget {
  const LibraryView({
    super.key,
    required this.strings,
    required this.kind,
    required this.onKind,
    required this.items,
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.loadingMore,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onOpen,
    required this.onMenu,
    required this.onBrowse,
  });

  final AppStrings strings;
  final String kind;
  final ValueChanged<String> onKind;
  final List<MusicTrack> items;
  final bool loading;
  final String? error;
  final bool hasMore;
  final bool loadingMore;
  final Future<void> Function() onRefresh;
  final VoidCallback onLoadMore;
  final ValueChanged<MusicTrack> onOpen;
  final ValueChanged<MusicTrack> onMenu;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final media = MediaQuery.of(context);
    final scaler = media.textScaler;
    final List<Widget> content;
    if (loading && items.isEmpty) {
      content = [
        SliverToBoxAdapter(
          child: kind == 'songs'
              ? const SkeletonList(count: 8, shrinkWrap: true)
              : const SkeletonGrid(count: 6, shrinkWrap: true),
        ),
      ];
    } else if (error != null && items.isEmpty) {
      content = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView.error(
            strings: s,
            message: error,
            onRetry: onRefresh,
            scrollable: false,
          ),
        ),
      ];
    } else if (items.isEmpty) {
      content = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView(
            scrollable: false,
            icon: Icons.library_music_outlined,
            title: s.tr('library_empty_title'),
            message: s.tr('library_empty'),
            actionLabel: s.tr('library_empty_action'),
            actionIcon: Icons.explore_rounded,
            onAction: onBrowse,
          ),
        ),
      ];
    } else if (kind == 'songs') {
      content = [
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (_, i) {
            final t = items[i];
            return FadeSlideIn(
              key: ValueKey('$kind:${t.id}:$i'),
              index: i,
              child: TrackRow(
                track: t,
                strings: s,
                onTap: () => onOpen(t),
                onMenu: () => onMenu(t),
              ),
            );
          },
        ),
      ];
    } else {
      content = [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.lg,
            Space.lg,
          ),
          sliver: SliverGrid.builder(
            gridDelegate: trackGridDelegate(scaler),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final t = items[i];
              return FadeSlideIn(
                key: ValueKey('$kind:${t.id}:$i'),
                index: i,
                child: TrackCard(
                  track: t,
                  strings: s,
                  showKind: false,
                  onTap: () => onOpen(t),
                  onLongPress: () => onMenu(t),
                ),
              );
            },
          ),
        ),
      ];
    }

    final footer = hasMore && items.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
            child: Center(
              child: AnimatedSwitcher(
                duration: Motion.fast,
                child: loadingMore
                    ? const Padding(
                        padding: EdgeInsets.all(Space.md),
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      )
                    : OutlinedButton.icon(
                        onPressed: onLoadMore,
                        icon: const Icon(Icons.expand_more_rounded),
                        label: Text(s.tr('load_more')),
                      ),
              ),
            ),
          )
        : null;

    return SafeArea(
      bottom: false,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (hasMore &&
              !loadingMore &&
              !loading &&
              n.metrics.axis == Axis.vertical &&
              n.metrics.extentAfter < 600) {
            onLoadMore();
          }
          return false;
        },
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: LargeTitle(
                  title: s.tr('tab_library'),
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.lg,
                    Space.sm,
                    Space.xs,
                  ),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: PinnedBar(
                  extent: pillBarExtent(scaler),
                  child: PillSegments<String>(
                    values: libraryKinds,
                    selected: kind,
                    labelOf: (k) => s.tr('lib_$k'),
                    iconOf: libraryKindIcon,
                    onSelected: onKind,
                  ),
                ),
              ),
              ...content,
              if (footer != null) SliverToBoxAdapter(child: footer),
              SliverToBoxAdapter(
                child: SizedBox(height: media.padding.bottom + Space.lg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
