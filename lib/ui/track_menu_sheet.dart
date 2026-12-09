import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'state_views.dart';

Future<void> showTrackMenuSheet({
  required BuildContext context,
  required MusicApi api,
  required AppStrings strings,
  required MusicTrack track,
  required VoidCallback onPlayNow,
  required void Function(String message) onToast,
  List<ContinuitySession> onlineTvs = const [],
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _TrackMenuSheet(
      api: api,
      strings: strings,
      track: track,
      onPlayNow: onPlayNow,
      onToast: onToast,
      onlineTvs: onlineTvs,
    ),
  );
}

class _TrackMenuSheet extends StatefulWidget {
  const _TrackMenuSheet({
    required this.api,
    required this.strings,
    required this.track,
    required this.onPlayNow,
    required this.onToast,
    required this.onlineTvs,
  });

  final MusicApi api;
  final AppStrings strings;
  final MusicTrack track;
  final VoidCallback onPlayNow;
  final void Function(String message) onToast;
  final List<ContinuitySession> onlineTvs;

  @override
  State<_TrackMenuSheet> createState() => _TrackMenuSheetState();
}

class _TrackMenuSheetState extends State<_TrackMenuSheet> {
  bool _pickingPlaylist = false;
  bool _loadingPlaylists = false;
  List<MusicTrack> _playlists = const [];

  Future<void> _openPlaylistPicker() async {
    setState(() {
      _pickingPlaylist = true;
      _loadingPlaylists = true;
    });
    try {
      final page = await widget.api.library('playlists');
      if (mounted) {
        setState(() {
          _playlists = page.items
              .where((p) => p.inLibrary || p.id.startsWith('p.'))
              .toList();
          if (_playlists.isEmpty) _playlists = page.items;
        });
      }
    } catch (e) {
      if (mounted) {
        widget.onToast(friendlyError(widget.strings, e));
      }
    } finally {
      if (mounted) setState(() => _loadingPlaylists = false);
    }
  }

  Future<void> _runAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    tapHaptic();
    Navigator.of(context).pop();
    try {
      await action();
      widget.onToast(successMessage);
    } catch (e) {
      widget.onToast(friendlyError(widget.strings, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final t = widget.track;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.md,
              ),
              child: Row(
                children: [
                  ArtworkImage(
                    url: t.sizedArtwork(120),
                    width: 56,
                    height: 56,
                    borderRadius: Radii.thumb,
                    circular: t.isArtist,
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (t.artist.isNotEmpty)
                          Text(
                            t.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (!_pickingPlaylist)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.play_arrow_rounded),
                      title: Text(s.tr('play_now')),
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onPlayNow();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.queue_play_next_rounded),
                      title: Text(s.tr('play_next')),
                      onTap: () => _runAction(
                        () => widget.api.queueNext(t),
                        s.tr('toast_playing_next'),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.playlist_add_rounded),
                      title: Text(s.tr('play_later')),
                      onTap: () => _runAction(
                        () => widget.api.queueLater(t),
                        s.tr('toast_added_queue'),
                      ),
                    ),
                    if (!t.inLibrary && !t.isCollection)
                      ListTile(
                        leading: const Icon(Icons.library_add_rounded),
                        title: Text(s.tr('add_to_library')),
                        onTap: () => _runAction(
                          () => widget.api.addToLibrary(
                            t.id,
                            kind: t.normalizedKind,
                          ),
                          s.tr('toast_added_library'),
                        ),
                      ),
                    if (!t.isCollection)
                      ListTile(
                        leading: const Icon(Icons.playlist_add_circle_outlined),
                        title: Text(s.tr('add_to_playlist')),
                        onTap: _openPlaylistPicker,
                      ),
                    if (!t.isCollection)
                      for (final tv in widget.onlineTvs)
                        ListTile(
                          leading: const Icon(Icons.tv_rounded),
                          title: Text(
                            s.tr('add_to_tv_queue', {'device': tv.deviceName}),
                          ),
                          onTap: () => _runAction(
                            () => widget.api.continuityQueueAdd(
                              targetDeviceId: tv.deviceId,
                              track: t,
                              mode: 'later',
                            ),
                            s.tr('toast_added_tv_queue', {
                              'device': tv.deviceName,
                            }),
                          ),
                        ),
                  ],
                ),
              )
            else
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.arrow_back_rounded),
                      title: Text(
                        s.tr('choose_playlist'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      onTap: () => setState(() => _pickingPlaylist = false),
                    ),
                    const Divider(height: 1),
                    if (_loadingPlaylists)
                      const Flexible(
                        child: ExcludeSemantics(
                          child: SkeletonList(count: 4, shrinkWrap: true),
                        ),
                      )
                    else if (_playlists.isEmpty)
                      StatusView(
                        icon: Icons.queue_music_rounded,
                        title: s.tr('no_playlists_available'),
                        compact: true,
                        scrollable: false,
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: _playlists.length,
                          itemBuilder: (_, i) {
                            final p = _playlists[i];
                            return ListTile(
                              leading: ArtworkImage(
                                url: p.sizedArtwork(96),
                                width: 44,
                                height: 44,
                                borderRadius: Radii.thumb,
                              ),
                              title: Text(
                                p.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => _runAction(
                                () => widget.api.addToPlaylist(p.id, t.id),
                                s.tr('toast_added_playlist', {'name': p.title}),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
