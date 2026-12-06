import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../models/music_models.dart';

class NowPlayingView extends StatefulWidget {
  const NowPlayingView({
    super.key,
    required this.api,
    required this.state,
    required this.localAudio,
    required this.onToggleAudioStream,
  });

  final MusicApi api;
  final AppleState state;
  final bool localAudio;
  final VoidCallback onToggleAudioStream;

  @override
  State<NowPlayingView> createState() => _NowPlayingViewState();
}

class _NowPlayingViewState extends State<NowPlayingView> {
  List<LyricLine> _lyrics = const [];
  String _lastSongId = '';

  @override
  void didUpdateWidget(covariant NowPlayingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.songId.isNotEmpty && widget.state.songId != _lastSongId) {
      _lastSongId = widget.state.songId;
      _loadLyrics();
    }
  }

  @override
  void initState() {
    super.initState();
    _lastSongId = widget.state.songId;
    if (_lastSongId.isNotEmpty) _loadLyrics();
  }

  Future<void> _loadLyrics() async {
    try {
      final lines = await widget.api.lyrics();
      if (mounted) setState(() => _lyrics = lines);
    } catch (_) {}
  }

  Widget _controlsColumn() {
    final st = widget.state;
    final art = st.sizedArtwork(600);
    final pos = st.positionSec.clamp(0.0, st.durationSec > 0 ? st.durationSec : 1.0);
    final maxDur = st.durationSec > 0 ? st.durationSec : 1.0;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: art.isNotEmpty
                ? CachedNetworkImage(imageUrl: art, width: 260, height: 260, fit: BoxFit.cover)
                : const SizedBox(width: 260, height: 260, child: ColoredBox(color: Colors.black26, child: Icon(Icons.music_note, size: 64))),
          ),
          const SizedBox(height: 18),
          Text(st.title.isNotEmpty ? st.title : 'Nothing playing', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text([st.artist, st.album].where((x) => x.isNotEmpty).join(' — '), style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Slider(
            value: pos,
            max: maxDur,
            onChanged: (v) => widget.api.seek(v),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: Icon(Icons.shuffle, color: st.shuffle ? Theme.of(context).colorScheme.primary : null),
                onPressed: () => widget.api.setShuffle(!st.shuffle),
              ),
              IconButton(iconSize: 34, icon: const Icon(Icons.skip_previous_rounded), onPressed: () => widget.api.skip(-1)),
              FilledButton(
                style: FilledButton.styleFrom(shape: const CircleBorder(), padding: const EdgeInsets.all(16)),
                onPressed: () => widget.api.togglePlay(),
                child: Icon(st.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 32),
              ),
              IconButton(iconSize: 34, icon: const Icon(Icons.skip_next_rounded), onPressed: () => widget.api.skip(1)),
              IconButton(
                icon: Icon(st.repeat == 2 ? Icons.repeat_one : Icons.repeat, color: st.repeat > 0 ? Theme.of(context).colorScheme.primary : null),
                onPressed: () => widget.api.setRepeat((st.repeat + 1) % 3),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: Icon(widget.localAudio ? Icons.volume_up : Icons.headphones),
            label: Text(widget.localAudio ? 'Streaming audio on this device' : 'Listen on this device'),
            onPressed: widget.onToggleAudioStream,
          ),
        ],
      ),
    );
  }

  Widget _lyricsAndQueue() {
    final activeIdx = LyricLine.activeIndex(_lyrics, widget.state.positionSec);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'Lyrics'), Tab(text: 'Up Next')]),
          Expanded(
            child: TabBarView(
              children: [
                _lyrics.isEmpty
                    ? const Center(child: Text('No synced lyrics for this track'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _lyrics.length,
                        itemBuilder: (_, i) {
                          final line = _lyrics[i];
                          final active = i == activeIdx;
                          return ListTile(
                            title: Text(
                              line.text,
                              style: TextStyle(
                                fontSize: active ? 18 : 15,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                                color: active ? Theme.of(context).colorScheme.primary : null,
                              ),
                            ),
                            onTap: () => widget.api.seekLyricLine(i),
                          );
                        },
                      ),
                ListView.builder(
                  itemCount: widget.state.queue.length,
                  itemBuilder: (_, i) {
                    final q = widget.state.queue[i];
                    return ListTile(
                      leading: q.sizedArtwork(96).isNotEmpty
                          ? CachedNetworkImage(imageUrl: q.sizedArtwork(96), width: 44, height: 44, fit: BoxFit.cover)
                          : const Icon(Icons.music_note),
                      title: Text(q.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(q.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                      selected: i == widget.state.queueIndex,
                      onTap: () => widget.api.jumpToIndex(i),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 820;
    return Scaffold(
      appBar: AppBar(title: const Text('Now Playing')),
      body: isWide
          ? Row(
              children: [
                Expanded(child: SingleChildScrollView(child: _controlsColumn())),
                const VerticalDivider(width: 1),
                Expanded(child: _lyricsAndQueue()),
              ],
            )
          : Column(
              children: [
                SingleChildScrollView(child: _controlsColumn()),
                Expanded(child: _lyricsAndQueue()),
              ],
            ),
    );
  }
}
