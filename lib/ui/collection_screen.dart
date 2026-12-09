import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'artwork_palette.dart';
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

  Widget _header(CollectionDetail? detail, Color? tint) {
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
    ].join(' · ');
    final canPlay = detail != null && tracks.isNotEmpty;
    final wash = NoemtTheme.washFrom(tint, theme.brightness);
    final top = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 720;
        final size = wide ? 240.0 : (c.maxWidth * 0.62).clamp(160.0, 280.0);
        final artwork = DecoratedBox(
          decoration: BoxDecoration(
            shape: t.isArtist ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: t.isArtist ? null : BorderRadius.circular(Radii.xl),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 36,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: ArtworkImage(
            url: art,
            seed: title,
            width: size,
            height: size,
            borderRadius: Radii.xl,
            circular: t.isArtist,
            fallbackIcon: t.isArtist
                ? Icons.person_rounded
                : Icons.album_rounded,
          ),
        );
        final align = wide
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center;
        final textAlign = wide ? TextAlign.start : TextAlign.center;
        final info = Column(
          crossAxisAlignment: align,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: textAlign,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineMedium,
            ),
            if (artist.isNotEmpty && !t.isArtist) ...[
              const SizedBox(height: Space.xs),
              Text(
                artist,
                textAlign: textAlign,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(color: cs.primary),
              ),
            ],
            const SizedBox(height: Space.xs),
            Text(
              summary,
              textAlign: textAlign,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            if (!t.isArtist) ...[
              const SizedBox(height: Space.lg),
              Wrap(
                alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                spacing: Space.md,
                runSpacing: Space.sm,
                children: [
                  GradientButton(
                    label: s.tr('play_all'),
                    icon: Icons.play_arrow_rounded,
                    onPressed: canPlay
                        ? () {
                            HapticFeedback.lightImpact();
                            widget.onPlay(widget.track);
                          }
                        : null,
                  ),
                  SizedBox(
                    height: 54,
                    child: OutlinedButton.icon(
                      onPressed: canPlay ? _shuffle : null,
                      icon: const Icon(Icons.shuffle_rounded),
                      label: Text(s.tr('play_shuffled')),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
        return AnimatedContainer(
          duration: Motion.ambient,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [wash.withValues(alpha: 0.85), wash.withValues(alpha: 0)],
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            Space.xl,
            top + kToolbarHeight,
            Space.xl,
            Space.lg,
          ),
          child: wide
              ? Row(
                  children: [
                    artwork,
                    const SizedBox(width: Space.xxl),
                    Expanded(child: info),
                  ],
                )
              : Column(
                  children: [
                    artwork,
                    const SizedBox(height: Space.xl),
                    info,
                  ],
                ),
        );
      },
    );
  }

  Widget _row(MusicTrack track, int index, bool numbered) {
    final number = track.trackNumber > 0 ? track.trackNumber : index + 1;
    return FadeSlideIn(
      key: ValueKey('${track.id}:$index'),
      index: index,
      child: TrackRow(
        track: track,
        strings: s,
        number: numbered ? number : null,
        onTap: () => _open(track),
        onMenu: () => _menu(track),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    return ArtworkColorBuilder(
      url: t.sizedArtwork(120),
      builder: (context, tint) => Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const SizedBox.shrink(),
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
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _header(null, tint),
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
                  SliverToBoxAdapter(child: _header(detail, tint)),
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
                        itemBuilder: (_, i) =>
                            _row(detail.tracks[i], i, numbered),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
                ],
              );
            }
            return RefreshIndicator(
              onRefresh: _reload,
              edgeOffset: MediaQuery.paddingOf(context).top,
              child: AnimatedSwitcher(duration: Motion.medium, child: child),
            );
          },
        ),
      ),
    );
  }
}
