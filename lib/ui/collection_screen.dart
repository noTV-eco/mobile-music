import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../models/music_models.dart';
import '../l10n/app_strings.dart';
import 'artwork_image.dart';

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
  Future<CollectionDetail> _load() => widget.api.collection(
    widget.track.normalizedKind,
    widget.track.id,
    library: widget.track.inLibrary,
    fallback: widget.track,
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.track.title)),
    body: FutureBuilder<CollectionDetail>(
      future: _detail,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => _detail = _load()),
              child: Text(widget.strings.tr('retry')),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final detail = snapshot.data!;
        return ListView(
          children: [
            if (!widget.track.isArtist)
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: () => widget.onPlay(widget.track),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(widget.strings.tr('play_all')),
                ),
              ),
            if (detail.tracks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(widget.strings.tr('collection_empty')),
              ),
            for (final track in detail.tracks)
              ListTile(
                leading: ArtworkImage(
                  url: track.sizedArtwork(96),
                  width: 48,
                  height: 48,
                ),
                title: Text(track.title),
                subtitle: Text(track.artist),
                onTap: track.isCollection
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CollectionScreen(
                            api: widget.api,
                            track: track,
                            strings: widget.strings,
                            onPlay: widget.onPlay,
                          ),
                        ),
                      )
                    : () => widget.onPlay(track),
              ),
          ],
        );
      },
    ),
  );
}
