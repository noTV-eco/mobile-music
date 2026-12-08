import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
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
    final summary = tracks.isEmpty
        ? s.tr('kind_${t.normalizedKind}')
        : t.isArtist
        ? s.tr('albums_summary', {'count': tracks.length})
        : totalMin > 0
        ? s.tr('tracks_summary', {'count': tracks.length, 'min': totalMin})
        : s.tr('track_count', {'count': tracks.length});
    return LayoutBuilder(
      builder: (context, c) {
        final size = (c.maxWidth * 0.55).clamp(140.0, 240.0);
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.lg,
            Space.lg,
          ),
          child: Column(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: t.isArtist ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: t.isArtist
                      ? null
                      : BorderRadius.circular(Radii.lg),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ArtworkImage(
                  url: art,
                  width: size,
                  height: size,
                  borderRadius: Radii.lg,
                  circular: t.isArtist,
                  fallbackIcon: t.isArtist
                      ? Icons.person_rounded
                      : Icons.album_rounded,
                ),
              ),
              const SizedBox(height: Space.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall,
              ),
              if (artist.isNotEmpty && !t.isArtist) ...[
                const SizedBox(height: Space.xs),
                Text(
                  artist,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: cs.primary,
                  ),
                ),
              ],
              const SizedBox(height: Space.xs),
              Text(
                summary,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (!t.isArtist) ...[
                const SizedBox(height: Space.lg),
                FilledButton.icon(
                  onPressed: detail == null || tracks.isEmpty
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          widget.onPlay(widget.track);
                        },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(s.tr('play_all')),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _row(MusicTrack track, int index, bool numbered) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final number = track.trackNumber > 0 ? track.trackNumber : index + 1;
    return ListTile(
      key: ValueKey('${track.id}:$index'),
      onTap: () => _open(track),
      onLongPress: () => _menu(track),
      leading: numbered
          ? SizedBox(
              width: 32,
              child: Text(
                '$number',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            )
          : ArtworkImage(
              url: track.sizedArtwork(96),
              width: 48,
              height: 48,
              borderRadius: Radii.xs,
              circular: track.isArtist,
            ),
      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: track.artist.isEmpty
          ? null
          : Text(track.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (track.durationSec > 0)
            Text(
              formatDuration(track.durationSec),
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          IconButton(
            tooltip: s.tr('more_options'),
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => _menu(track),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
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
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _header(null),
              const ExcludeSemantics(
                child: SkeletonList(count: 6, shrinkWrap: true),
              ),
            ],
          );
        } else {
          final detail = snapshot.data!;
          // Albums are numbered; playlists and artist pages show artwork.
          final numbered = widget.track.normalizedKind == 'album';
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
                      widget.track.isArtist
                          ? 'artist_no_albums'
                          : 'collection_empty',
                    ),
                    compact: true,
                  ),
                )
              else
                SliverSafeArea(
                  top: false,
                  sliver: SliverList.builder(
                    itemCount: detail.tracks.length,
                    itemBuilder: (_, i) => _row(detail.tracks[i], i, numbered),
                  ),
                ),
            ],
          );
        }
        return RefreshIndicator(
          onRefresh: _reload,
          child: AnimatedSwitcher(duration: Motion.medium, child: child),
        );
      },
    ),
  );
}
