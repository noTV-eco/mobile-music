import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'home_tab.dart' show Shelf;
import 'library_tab.dart' show PinnedBar, pillBarExtent;
import 'music_widgets.dart';
import 'state_views.dart';

/// Search: pinned field with live results, recent searches, a top result,
/// and results grouped by kind with filter pills.
class SearchView extends StatefulWidget {
  const SearchView({
    super.key,
    required this.strings,
    required this.controller,
    required this.results,
    required this.query,
    required this.searching,
    required this.error,
    required this.recent,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onClearRecent,
    required this.onOpen,
    required this.onMenu,
    required this.onRefresh,
  });

  final AppStrings strings;
  final TextEditingController controller;
  final SearchResults? results;
  final String query;
  final bool searching;
  final String? error;
  final List<String> recent;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onClearRecent;
  final ValueChanged<MusicTrack> onOpen;
  final ValueChanged<MusicTrack> onMenu;
  final Future<void> Function() onRefresh;

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  String _filter = 'all';

  AppStrings get s => widget.strings;

  @override
  void didUpdateWidget(covariant SearchView old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _filter = 'all';
  }

  List<MusicTrack> _of(String kind) {
    final r = widget.results;
    if (r == null) return const [];
    return switch (kind) {
      'songs' => r.songs,
      'artists' => r.artists,
      'albums' => r.albums,
      'playlists' => r.playlists,
      _ => r.all,
    };
  }

  /// Best single match: an artist whose name equals the query, else the
  /// first song, else the first of anything.
  MusicTrack? _topResult() {
    final r = widget.results;
    if (r == null || r.isEmpty) return null;
    final q = widget.query.toLowerCase();
    for (final a in r.artists) {
      if (a.title.toLowerCase() == q) return a;
    }
    if (r.songs.isNotEmpty) return r.songs.first;
    return r.all.first;
  }

  Widget _field(ThemeData theme) {
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) => TextField(
          controller: widget.controller,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: s.tr('search_hint'),
            filled: true,
            fillColor: cs.surfaceContainerHigh,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.pill),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.pill),
              borderSide: BorderSide(color: cs.primary, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: Space.lg,
              vertical: Space.md + 2,
            ),
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: Space.xs),
              child: AnimatedSwitcher(
                duration: Motion.fast,
                child: widget.searching
                    ? const Padding(
                        key: ValueKey('busy'),
                        padding: EdgeInsets.all(14),
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      )
                    : const Icon(Icons.search_rounded, key: ValueKey('idle')),
              ),
            ),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: s.tr('clear_search'),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: widget.onClear,
                  ),
          ),
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
        ),
      ),
    );
  }

  double _fieldExtent(TextScaler scaler) {
    final text = scaler.scale(16) * 1.5 + (Space.md + 2) * 2;
    return (text > 52 ? text : 52) + Space.md * 2;
  }

  List<Widget> _recentSlivers(ThemeData theme) {
    if (widget.recent.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView(
            scrollable: false,
            icon: Icons.manage_search_rounded,
            title: s.tr('search_prompt'),
            message: s.tr('search_prompt_sub'),
          ),
        ),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: SectionHeader(
          title: s.tr('recent_searches'),
          actionLabel: s.tr('clear'),
          onAction: widget.onClearRecent,
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.lg,
            Space.sm,
            Space.xs,
          ),
        ),
      ),
      SliverList.builder(
        itemCount: widget.recent.length,
        itemBuilder: (_, i) {
          final q = widget.recent[i];
          return FadeSlideIn(
            index: i,
            child: ListTile(
              leading: const Icon(Icons.history_rounded),
              title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.north_west_rounded, size: 18),
              onTap: () {
                widget.controller.text = q;
                widget.onSubmitted(q);
              },
            ),
          );
        },
      ),
    ];
  }

  Widget _topCard(ThemeData theme, MusicTrack t) {
    final cs = theme.colorScheme;
    final kindLabel = s.tr('kind_${t.normalizedKind}');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      child: Pressable(
        onTap: () => widget.onOpen(t),
        onLongPress: () => widget.onMenu(t),
        longPressHint: s.tr('more_options'),
        borderRadius: BorderRadius.circular(Radii.lg),
        child: Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: Row(
            children: [
              ArtworkImage(
                url: t.sizedArtwork(240),
                seed: t.title,
                width: 88,
                height: 88,
                borderRadius: Radii.md,
                circular: t.isArtist,
                fallbackIcon: kindIcon(t.normalizedKind),
              ),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      [
                        kindLabel,
                        if (t.artist.isNotEmpty && !t.isArtist) t.artist,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: Ember.gradient,
                ),
                child: Icon(
                  t.isCollection && !t.isStation
                      ? Icons.arrow_forward_rounded
                      : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _resultSlivers(ThemeData theme) {
    final scaler = MediaQuery.textScalerOf(context);
    final kinds = [
      'all',
      for (final k in const ['songs', 'artists', 'albums', 'playlists'])
        if (_of(k).isNotEmpty) k,
    ];
    final filter = kinds.contains(_filter) ? _filter : 'all';
    final pills = SliverToBoxAdapter(
      child: SizedBox(
        height: pillBarExtent(scaler),
        child: Align(
          alignment: Alignment.centerLeft,
          child: PillSegments<String>(
            values: kinds,
            selected: filter,
            labelOf: (k) => s.tr(k == 'all' ? 'filter_all' : k),
            onSelected: (k) => setState(() => _filter = k),
          ),
        ),
      ),
    );

    if (filter != 'all') {
      final items = _of(filter);
      return [
        pills,
        if (filter == 'songs')
          SliverList.builder(
            itemCount: items.length,
            itemBuilder: (_, i) => FadeSlideIn(
              index: i,
              child: TrackRow(
                track: items[i],
                strings: s,
                onTap: () => widget.onOpen(items[i]),
                onMenu: () => widget.onMenu(items[i]),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.all(Space.lg),
            sliver: SliverGrid.builder(
              gridDelegate: trackGridDelegate(scaler),
              itemCount: items.length,
              itemBuilder: (_, i) => FadeSlideIn(
                index: i,
                child: TrackCard(
                  track: items[i],
                  strings: s,
                  showKind: false,
                  onTap: () => widget.onOpen(items[i]),
                  onLongPress: () => widget.onMenu(items[i]),
                ),
              ),
            ),
          ),
      ];
    }

    final top = _topResult();
    final songs = _of('songs');
    Widget shelf(String kind) => Shelf(
      tracks: _of(kind),
      strings: s,
      onOpen: widget.onOpen,
      onMenu: widget.onMenu,
      cardWidth: 140,
    );
    SliverToBoxAdapter header(String kind) => SliverToBoxAdapter(
      child: SectionHeader(
        title: s.tr(kind),
        actionLabel: s.tr('see_all'),
        onAction: () => setState(() => _filter = kind),
      ),
    );
    return [
      pills,
      if (top != null) ...[
        SliverToBoxAdapter(
          child: SectionHeader(
            title: s.tr('top_result'),
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.sm,
              Space.sm,
              Space.sm,
            ),
          ),
        ),
        SliverToBoxAdapter(child: FadeSlideIn(child: _topCard(theme, top))),
      ],
      if (songs.isNotEmpty) ...[
        header('songs'),
        SliverList.builder(
          itemCount: songs.length < 5 ? songs.length : 5,
          itemBuilder: (_, i) => FadeSlideIn(
            index: i + 1,
            child: TrackRow(
              track: songs[i],
              strings: s,
              onTap: () => widget.onOpen(songs[i]),
              onMenu: () => widget.onMenu(songs[i]),
            ),
          ),
        ),
      ],
      for (final k in const ['artists', 'albums', 'playlists'])
        if (_of(k).isNotEmpty) ...[
          header(k),
          SliverToBoxAdapter(child: FadeSlideIn(index: 2, child: shelf(k))),
        ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final noQuery = widget.query.isEmpty;
    final results = widget.results;
    final List<Widget> body;
    if (noQuery) {
      body = _recentSlivers(theme);
    } else if (widget.error != null && (results == null || results.isEmpty)) {
      body = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView.error(
            strings: s,
            message: widget.error,
            onRetry: widget.onRefresh,
            scrollable: false,
          ),
        ),
      ];
    } else if (widget.searching && (results == null || results.isEmpty)) {
      body = const [
        SliverToBoxAdapter(child: SkeletonList(count: 8, shrinkWrap: true)),
      ];
    } else if (results == null || results.isEmpty) {
      body = [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView(
            scrollable: false,
            icon: Icons.search_off_rounded,
            title: s.tr('search_no_results_title'),
            message: s.tr('search_no_results', {'query': widget.query}),
          ),
        ),
      ];
    } else {
      body = _resultSlivers(theme);
    }

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        notificationPredicate: (n) => !noQuery && n.depth == 0,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(child: LargeTitle(title: s.tr('tab_search'))),
            SliverPersistentHeader(
              pinned: true,
              delegate: PinnedBar(
                extent: _fieldExtent(media.textScaler),
                child: _field(theme),
              ),
            ),
            ...body,
            SliverToBoxAdapter(
              child: SizedBox(height: media.padding.bottom + Space.lg),
            ),
          ],
        ),
      ),
    );
  }
}
