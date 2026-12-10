import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'music_widgets.dart';
import 'state_views.dart';

const libraryKinds = ['songs', 'playlists', 'albums', 'artists'];

/// Index letter for a title: A-Z (accents folded), otherwise '#'.
String indexLetter(String title) {
  final t = title.trim();
  if (t.isEmpty) return '#';
  var c = t[0].toUpperCase();
  const folded = {
    'Ä': 'A',
    'Á': 'A',
    'À': 'A',
    'Â': 'A',
    'Å': 'A',
    'Ã': 'A',
    'Ö': 'O',
    'Ó': 'O',
    'Ò': 'O',
    'Ô': 'O',
    'Ø': 'O',
    'Õ': 'O',
    'Ü': 'U',
    'Ú': 'U',
    'Ù': 'U',
    'Û': 'U',
    'É': 'E',
    'È': 'E',
    'Ê': 'E',
    'Ë': 'E',
    'Í': 'I',
    'Ì': 'I',
    'Î': 'I',
    'Ï': 'I',
    'Ç': 'C',
    'Ñ': 'N',
    'ß': 'S',
  };
  c = folded[c] ?? c;
  final code = c.codeUnitAt(0);
  return code >= 65 && code <= 90 ? c : '#';
}

/// First position of each index letter in [items], in list order.
Map<String, int> letterPositions(List<MusicTrack> items) {
  final out = <String, int>{};
  for (var i = 0; i < items.length; i++) {
    out.putIfAbsent(indexLetter(items[i].title), () => i);
  }
  return out;
}

/// Library: kind tabs, songs/artists as rows, albums/playlists as a cover
/// grid, and an A-Z index on the right edge for long lists. Loads the next
/// page automatically near the end of the list.
class LibraryView extends StatefulWidget {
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
    this.onDownloads,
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
  final VoidCallback? onDownloads;

  /// Lists shorter than this get no index.
  static const int indexThreshold = 24;

  /// Max grid tile width in the library (denser than elsewhere).
  static const double gridTile = 136;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  final _scroll = ScrollController();

  bool get _grid => widget.kind == 'albums' || widget.kind == 'playlists';

  @override
  void didUpdateWidget(covariant LibraryView old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind && _scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _jumpTo(int index, double width) {
    if (!_scroll.hasClients) return;
    final scaler = MediaQuery.textScalerOf(context);
    final double offset;
    if (_grid) {
      final m = coverGridMetrics(
        width - Space.lg * 2,
        scaler,
        maxTileWidth: LibraryView.gridTile,
      );
      offset = Space.sm + (index ~/ m.columns) * m.stride;
    } else {
      offset = index * TrackRow.extent(scaler);
    }
    _scroll.jumpTo(offset.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final items = widget.items;
    final media = MediaQuery.of(context);
    final scaler = media.textScaler;
    final showIndex =
        items.length >= LibraryView.indexThreshold && !widget.loading;
    final rightInset = showIndex ? AlphabetIndex.width : 0.0;

    final List<Widget> content;
    if (widget.loading && items.isEmpty) {
      content = [
        SliverToBoxAdapter(
          child: _grid
              ? const SkeletonGrid(count: 6, shrinkWrap: true)
              : const SkeletonList(count: 8, shrinkWrap: true),
        ),
      ];
    } else if (widget.error != null && items.isEmpty) {
      content = [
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
            onAction: widget.onBrowse,
          ),
        ),
      ];
    } else if (!_grid) {
      content = [
        SliverFixedExtentList.builder(
          itemExtent: TrackRow.extent(scaler),
          itemCount: items.length,
          itemBuilder: (_, i) {
            final t = items[i];
            return Padding(
              padding: EdgeInsets.only(right: rightInset),
              child: TrackRow(
                key: ValueKey('${widget.kind}:${t.id}:$i'),
                track: t,
                strings: s,
                showDuration: !t.isArtist,
                onTap: () => widget.onOpen(t),
                onMenu: () => widget.onMenu(t),
              ),
            );
          },
        ),
      ];
    } else {
      content = [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.lg + rightInset,
            Space.lg,
          ),
          sliver: SliverGrid.builder(
            gridDelegate: trackGridDelegate(
              scaler,
              maxTileWidth: LibraryView.gridTile,
            ),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final t = items[i];
              return TrackCard(
                key: ValueKey('${widget.kind}:${t.id}:$i'),
                track: t,
                strings: s,
                onTap: () => widget.onOpen(t),
                onLongPress: () => widget.onMenu(t),
              );
            },
          ),
        ),
      ];
    }

    final footer = widget.hasMore && items.isNotEmpty
        ? Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xl),
            child: Center(
              child: widget.loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(Space.md),
                      child: SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : OutlinedButton(
                      onPressed: widget.onLoadMore,
                      child: Text(s.tr('load_more')),
                    ),
            ),
          )
        : null;

    final list = NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (widget.hasMore &&
            !widget.loadingMore &&
            !widget.loading &&
            n.metrics.axis == Axis.vertical &&
            n.metrics.extentAfter < 600) {
          widget.onLoadMore();
        }
        return false;
      },
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ...content,
            if (footer != null) SliverToBoxAdapter(child: footer),
            SliverToBoxAdapter(
              child: SizedBox(height: media.padding.bottom + Space.lg),
            ),
          ],
        ),
      ),
    );

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LargeTitle(
            title: s.tr('tab_library'),
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.xs, 0),
            trailing: widget.onDownloads == null
                ? null
                : IconButton(
                    tooltip: s.tr('dl_title'),
                    icon: const Icon(Icons.download_for_offline_outlined),
                    onPressed: widget.onDownloads,
                  ),
          ),
          TextTabs<String>(
            values: libraryKinds,
            selected: widget.kind,
            labelOf: (k) => s.tr('lib_$k'),
            onSelected: widget.onKind,
          ),
          const Divider(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) => Stack(
                children: [
                  list,
                  if (showIndex)
                    Positioned(
                      right: 0,
                      top: 0,
                      bottom: media.padding.bottom,
                      child: AlphabetIndex(
                        positions: letterPositions(items),
                        strings: s,
                        onLetter: (i) => _jumpTo(i, c.maxWidth),
                      ),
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

/// A quiet A-Z column on the right edge. Shows only letters that exist in
/// the loaded items; tap or drag to jump.
class AlphabetIndex extends StatefulWidget {
  const AlphabetIndex({
    super.key,
    required this.positions,
    required this.strings,
    required this.onLetter,
  });

  static const double width = 28;

  final Map<String, int> positions;
  final AppStrings strings;
  final ValueChanged<int> onLetter;

  @override
  State<AlphabetIndex> createState() => _AlphabetIndexState();
}

class _AlphabetIndexState extends State<AlphabetIndex> {
  String? _active;

  List<String> get _letters {
    final l = widget.positions.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });
    return l;
  }

  void _pick(double dy, double height, List<String> letters) {
    if (letters.isEmpty || height <= 0) return;
    final i = (dy / height * letters.length).floor().clamp(
      0,
      letters.length - 1,
    );
    final letter = letters[i];
    if (letter == _active) return;
    HapticFeedback.selectionClick();
    setState(() => _active = letter);
    widget.onLetter(widget.positions[letter]!);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final letters = _letters;
    const rowH = 17.0;
    return Semantics(
      label: widget.strings.tr('az_index'),
      container: true,
      child: SizedBox(
        width: AlphabetIndex.width,
        child: LayoutBuilder(
          builder: (context, c) {
            final height = (rowH * letters.length).clamp(0.0, c.maxHeight);
            return Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: (d) =>
                    _pick(d.localPosition.dy, height, letters),
                onVerticalDragUpdate: (d) =>
                    _pick(d.localPosition.dy, height, letters),
                onVerticalDragEnd: (_) => setState(() => _active = null),
                onTapDown: (d) => _pick(d.localPosition.dy, height, letters),
                onTapUp: (_) => setState(() => _active = null),
                child: SizedBox(
                  height: height,
                  width: AlphabetIndex.width,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final l in letters)
                        Semantics(
                          button: true,
                          label: widget.strings.tr('az_letter', {'letter': l}),
                          onTap: () => widget.onLetter(widget.positions[l]!),
                          excludeSemantics: true,
                          child: Text(
                            l,
                            textScaler: TextScaler.noScaling,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: l == _active
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
