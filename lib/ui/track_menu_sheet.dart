import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import 'artwork_image.dart';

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
        widget.onToast(
          widget.strings.tr('error_generic', {'error': e.toString()}),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingPlaylists = false);
    }
  }

  Future<void> _runAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    Navigator.of(context).pop();
    try {
      await action();
      widget.onToast(successMessage);
    } catch (e) {
      widget.onToast(
        widget.strings.tr('error_generic', {'error': e.toString()}),
      );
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  ArtworkImage(
                    url: t.sizedArtwork(120),
                    width: 48,
                    height: 48,
                    borderRadius: 8,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        if (t.artist.isNotEmpty)
                          Text(
                            t.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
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
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(),
                      )
                    else if (_playlists.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(s.tr('no_playlists_available')),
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
                                width: 40,
                                height: 40,
                                borderRadius: 6,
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
