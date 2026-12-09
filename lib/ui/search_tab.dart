import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'home_tab.dart' show Shelf;
import 'music_widgets.dart';
import 'state_views.dart';

/// Search: field with live results, recent searches, a top result, and
/// results grouped by kind with text filters.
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.xs,
        Space.lg,
        Space.sm,
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) => TextField(
          controller: widget.controller,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          decoration: InputDecoration(
            hintText: s.tr('search_hint'),
            prefixIcon: widget.searching
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : const Icon(Icons.search_rounded),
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

  List<Widget> _recentSlivers() {
    if (widget.recent.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: StatusView(
            scrollable: false,
            icon: Icons.search_rounded,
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
            Space.md,
            Space.xs,
            Space.xs,
          ),
        ),
      ),
      SliverList.builder(
        itemCount: widget.recent.length,
        itemBuilder: (_, i) {
          final q = widget.recent[i];
          return ListTile(
            leading: const Icon(Icons.history_rounded),
            title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () {
              widget.controller.text = q;
              widget.onSubmitted(q);
            },
          );
        },
      ),
    ];
  }

  List<Widget> _resultSlivers() {
    final scaler = MediaQuery.textScalerOf(context);
    final kinds = [
      'all',
      for (final k in const ['songs', 'artists', 'albums', 'playlists'])
        if (_of(k).isNotEmpty) k,
    ];
    final filter = kinds.contains(_filter) ? _filter : 'all';
    final tabs = SliverToBoxAdapter(
      child: TextTabs<String>(
        values: kinds,
        selected: filter,
        labelOf: (k) => s.tr(k == 'all' ? 'filter_all' : k),
        onSelected: (k) => setState(() => _filter = k),
      ),
    );

    if (filter != 'all') {
      final items = _of(filter);
      return [
        tabs,
        if (filter == 'songs')
          SliverList.builder(
            itemCount: items.length,
            itemBuilder: (_, i) => TrackRow(
              track: items[i],
              strings: s,
              onTap: () => widget.onOpen(items[i]),
              onMenu: () => widget.onMenu(items[i]),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.all(Space.lg),
            sliver: SliverGrid.builder(
              gridDelegate: trackGridDelegate(scaler),
              itemCount: items.length,
              itemBuilder: (_, i) => TrackCard(
                track: items[i],
                strings: s,
                onTap: () => widget.onOpen(items[i]),
                onLongPress: () => widget.onMenu(items[i]),
              ),
            ),
          ),
      ];
    }

    final top = _topResult();
    final songs = _of('songs');
    SliverToBoxAdapter header(String kind) => SliverToBoxAdapter(
      child: SectionHeader(
        title: s.tr(kind),
        actionLabel: s.tr('see_all'),
        onAction: () => setState(() => _filter = kind),
      ),
    );
    return [
      tabs,
      if (top != null) ...[
        SliverToBoxAdapter(
          child: SectionHeader(
            title: s.tr('top_result'),
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.xs,
              Space.xs,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: RecordRow(
            track: top,
            strings: s,
            coverSize: 80,
            subtitle: [
              s.tr('kind_${top.normalizedKind}'),
              if (top.artist.isNotEmpty && !top.isArtist) top.artist,
            ].join(', '),
            onTap: () => widget.onOpen(top),
            onMenu: () => widget.onMenu(top),
          ),
        ),
      ],
      if (songs.isNotEmpty) ...[
        header('songs'),
        SliverList.builder(
          itemCount: songs.length < 5 ? songs.length : 5,
          itemBuilder: (_, i) => TrackRow(
            track: songs[i],
            strings: s,
            onTap: () => widget.onOpen(songs[i]),
            onMenu: () => widget.onMenu(songs[i]),
          ),
        ),
      ],
      for (final k in const ['artists', 'albums', 'playlists'])
        if (_of(k).isNotEmpty) ...[
          header(k),
          SliverToBoxAdapter(
            child: Shelf(
              tracks: _of(k),
              strings: s,
              onOpen: widget.onOpen,
              onMenu: widget.onMenu,
            ),
          ),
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
      body = _recentSlivers();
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
      body = _resultSlivers();
    }

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LargeTitle(title: s.tr('tab_search')),
          _field(theme),
          Expanded(
            child: RefreshIndicator(
              onRefresh: widget.onRefresh,
              notificationPredicate: (n) => !noQuery && n.depth == 0,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  ...body,
                  SliverToBoxAdapter(
                    child: SizedBox(height: media.padding.bottom + Space.lg),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
