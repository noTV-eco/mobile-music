import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'music_widgets.dart';
import 'state_views.dart';
import 'track_menu_sheet.dart';

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({
    super.key,
    required this.api,
    required this.track,
    required this.strings,
    required this.onPlay,
  });
  final MusicApi api;
  final MusicTrack track;
  final AppStrings strings;
  final Future<void> Function(MusicTrack) onPlay;
  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  late Future<CollectionDetail> _detail = _load();
  AppStrings get s => widget.strings;

  Future<CollectionDetail> _load() => widget.api.collection(
    widget.track.normalizedKind,
    widget.track.id,
    library: widget.track.inLibrary,
    fallback: widget.track,
  );

  Future<void> _reload() {
    final next = _load();
    setState(() => _detail = next);
    return next.then((_) {}, onError: (_) {});
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _open(MusicTrack track) {
    tapHaptic();
    if (track.isCollection) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CollectionScreen(
            api: widget.api,
            track: track,
            strings: widget.strings,
            onPlay: widget.onPlay,
          ),
        ),
      );
    } else {
      widget.onPlay(track);
    }
  }

  void _menu(MusicTrack track) {
    HapticFeedback.mediumImpact();
    showTrackMenuSheet(
      context: context,
      api: widget.api,
      strings: s,
      track: track,
      onPlayNow: () => widget.onPlay(track),
      onToast: _toast,
    );
  }

  Future<void> _shuffle() async {
    HapticFeedback.lightImpact();
    try {
      await widget.api.setShuffle(true);
    } catch (_) {
      // Shuffle is best effort; playback still starts.
    }
    await widget.onPlay(widget.track);
  }

  Widget _header(CollectionDetail? detail) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = widget.track;
    final art = detail?.sizedArtwork(600).isNotEmpty == true
        ? detail!.sizedArtwork(600)
        : t.sizedArtwork(600);
    final title = (detail?.title.isNotEmpty ?? false) ? detail!.title : t.title;
    final artist = (detail?.artist.isNotEmpty ?? false)
        ? detail!.artist
        : t.artist;
    final tracks = detail?.tracks ?? const <MusicTrack>[];
    final totalMin = (tracks.fold<double>(0, (a, x) => a + x.durationSec) / 60)
        .round();
    final summary = [
      s.tr('kind_${t.normalizedKind}'),
      if (tracks.isNotEmpty)
        t.isArtist
            ? s.tr('albums_summary', {'count': tracks.length})
            : totalMin > 0
            ? s.tr('tracks_summary', {'count': tracks.length, 'min': totalMin})
            : s.tr('track_count', {'count': tracks.length}),
    ].join(', ');
    final canPlay = detail != null && tracks.isNotEmpty;
    final playLabel = s.tr(switch (t.normalizedKind) {
      'album' => 'play_album',
      'playlist' => 'play_playlist',
      _ => 'play_all',
    });
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final size = wide ? 220.0 : 128.0;
        final info = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: wide
                  ? theme.textTheme.headlineLarge
                  : theme.textTheme.headlineSmall,
            ),
            if (artist.isNotEmpty && !t.isArtist) ...[
              const SizedBox(height: Space.xs),
              Text(
                artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge,
              ),
            ],
            const SizedBox(height: Space.xs),
            Text(
              summary,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        );
        final actions = t.isArtist
            ? const SizedBox.shrink()
            : Wrap(
                spacing: Space.md,
                runSpacing: Space.sm,
                children: [
                  FilledButton.icon(
                    onPressed: canPlay
                        ? () {
                            HapticFeedback.lightImpact();
                            widget.onPlay(widget.track);
                          }
                        : null,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(playLabel),
                  ),
                  OutlinedButton.icon(
                    onPressed: canPlay ? _shuffle : null,
                    icon: const Icon(Icons.shuffle_rounded, size: 20),
                    label: Text(s.tr('play_shuffled')),
                  ),
                ],
              );
        final cover = ArtworkImage(
          url: art,
          width: size,
          height: size,
          circular: t.isArtist,
          fallbackIcon: t.isArtist ? Icons.person_rounded : Icons.album_rounded,
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.lg,
            Space.lg,
          ),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    cover,
                    const SizedBox(width: Space.xl),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          info,
                          const SizedBox(height: Space.lg),
                          actions,
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        cover,
                        const SizedBox(width: Space.lg),
                        Expanded(child: info),
                      ],
                    ),
                    const SizedBox(height: Space.lg),
                    actions,
                  ],
                ),
        );
      },
    );
  }

  Widget _row(MusicTrack track, int index, bool numbered, String albumArtist) {
    final number = track.trackNumber > 0 ? track.trackNumber : index + 1;
    return TrackRow(
      key: ValueKey('${track.id}:$index'),
      track: track,
      strings: s,
      number: numbered ? number : null,
      // On an album, only name the artist when it differs from the album's.
      subtitle: numbered && track.artist == albumArtist ? '' : null,
      onTap: () => _open(track),
      onMenu: () => _menu(track),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<CollectionDetail>(
        future: _detail,
        builder: (context, snapshot) {
          final Widget child;
          if (snapshot.hasError) {
            child = StatusView.error(
              key: const ValueKey('error'),
              strings: s,
              message: friendlyError(s, snapshot.error!),
              onRetry: _reload,
            );
          } else if (!snapshot.hasData) {
            child = ListView(
              key: const ValueKey('loading'),
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _header(null),
                const SkeletonList(count: 6, shrinkWrap: true),
              ],
            );
          } else {
            final detail = snapshot.data!;
            // Albums are numbered; playlists and artist pages show artwork.
            final numbered = t.normalizedKind == 'album';
            child = CustomScrollView(
              key: const ValueKey('detail'),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: _header(detail)),
                if (detail.tracks.isEmpty)
                  SliverToBoxAdapter(
                    child: StatusView(
                      scrollable: false,
                      icon: Icons.music_off_rounded,
                      title: s.tr('collection_empty_title'),
                      message: s.tr(
                        t.isArtist ? 'artist_no_albums' : 'collection_empty',
                      ),
                      compact: true,
                    ),
                  )
                else
                  SliverSafeArea(
                    top: false,
                    sliver: SliverList.builder(
                      itemCount: detail.tracks.length,
                      itemBuilder: (_, i) => _row(
                        detail.tracks[i],
                        i,
                        numbered,
                        detail.artist.isNotEmpty ? detail.artist : t.artist,
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
              ],
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: AnimatedSwitcher(duration: Motion.fast, child: child),
          );
        },
      ),
    );
  }
}
