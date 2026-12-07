import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/app_strings.dart';
import '../services/music_audio_handler.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../models/music_models.dart';

class NowPlayingView extends StatefulWidget {
  const NowPlayingView({
    super.key,
    required this.api,
    this.liveState,
    this.strings = const AppStrings('en'),
    required this.state,
    required this.localAudio,
    required this.onToggleAudioStream,
  });

  final MusicApi api;
  final ValueListenable<AppleState>? liveState;
  final AppStrings strings;
  final AppleState state;
  final bool localAudio;
  final VoidCallback onToggleAudioStream;

  @override
  State<NowPlayingView> createState() => _NowPlayingViewState();
}

class _NowPlayingViewState extends State<NowPlayingView> {
  List<LyricLine> _lyrics = const [];
  String _lastSongId = '';
  late AppleState _state = widget.state;
  bool _busy = false;
  bool _loadingLyrics = false;
  double? _dragPosition;
  int _lyricsGeneration = 0;
  Timer? _clock;
  DateTime _receivedAt = DateTime.now();
  String tr(String key) => widget.strings.tr(key);
  void _update() {
    if (!mounted) return;
    final next = widget.liveState!.value;
    setState(() {
      _state = next;
      _receivedAt = DateTime.now();
    });
    if (next.bestSongId != _lastSongId) {
      _lastSongId = next.bestSongId;
      _loadLyrics();
    }
  }

  double get _position =>
      (_state.positionSec +
              (_state.playing
                  ? DateTime.now().difference(_receivedAt).inMilliseconds / 1000
                  : 0))
          .clamp(
            0,
            _state.durationSec > 0 ? _state.durationSec : double.infinity,
          );
  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr('error_load_failed'))));
      }
    } finally {
      _busy = false;
    }
  }

  @override
  void dispose() {
    widget.liveState?.removeListener(_update);
    _clock?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant NowPlayingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.liveState != oldWidget.liveState) {
      oldWidget.liveState?.removeListener(_update);
      widget.liveState?.addListener(_update);
    }
    if (widget.liveState == null && widget.state != oldWidget.state) {
      _state = widget.state;
      _receivedAt = DateTime.now();
      if (_state.bestSongId != _lastSongId) {
        _lastSongId = _state.bestSongId;
        _loadLyrics();
      }
    }
  }

  @override
  void initState() {
    super.initState();
    widget.liveState?.addListener(_update);
    _clock = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted && _state.playing) setState(() {});
    });
    _lastSongId = _state.bestSongId;
    if (_lastSongId.isNotEmpty) _loadLyrics();
  }

  Future<void> _loadLyrics() async {
    final generation = ++_lyricsGeneration;
    try {
      final song = _lastSongId;
      setState(() {
        _loadingLyrics = true;
        _lyrics = [];
      });
      final data = await widget.api.lyrics();
      if (mounted && song == _lastSongId && data.matchesSong(_state)) setState(() => _lyrics = data.lines);
    } catch (_) {
    } finally {
      if (mounted && generation == _lyricsGeneration) {
        setState(() => _loadingLyrics = false);
      }
    }
  }

  Widget _controlsColumn() {
    final st = _state;
    final art = st.sizedArtwork(600);
    final pos = _position.clamp(0.0, st.durationSec > 0 ? st.durationSec : 1.0);
    final maxDur = st.durationSec > 0 ? st.durationSec : 1.0;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: art.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: art,
                    width: 260,
                    height: 260,
                    fit: BoxFit.cover,
                  )
                : const SizedBox(
                    width: 260,
                    height: 260,
                    child: ColoredBox(
                      color: Colors.black26,
                      child: Icon(Icons.music_note, size: 64),
                    ),
                  ),
          ),
          const SizedBox(height: 18),
          Text(
            st.title.isNotEmpty ? st.title : tr('nothing_playing'),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            [st.artist, st.album].where((x) => x.isNotEmpty).join(' — '),
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Slider(
            value: (_dragPosition ?? pos).clamp(0, maxDur),
            max: maxDur,
            onChanged: st.durationSec > 0
                ? (v) => setState(() => _dragPosition = v)
                : null,
            onChangeEnd: (v) {
              setState(() => _dragPosition = null);
              _run(() => widget.api.seek(v));
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: Icon(
                  Icons.shuffle,
                  color: st.shuffle
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onPressed: () => _run(() => widget.api.setShuffle(!st.shuffle)),
              ),
              IconButton(
                iconSize: 34,
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: () => _run(() => widget.api.skip(-1)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  padding: const EdgeInsets.all(16),
                ),
                onPressed: () => _run(widget.api.togglePlay),
                child: Icon(
                  st.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 32,
                ),
              ),
              IconButton(
                iconSize: 34,
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => _run(() => widget.api.skip(1)),
              ),
              IconButton(
                icon: Icon(
                  st.repeat == 2 ? Icons.repeat_one : Icons.repeat,
                  color: st.repeat > 0
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onPressed: () =>
                    _run(() => widget.api.setRepeat((st.repeat + 1) % 3)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (MusicNotifications.instance.audioHandler case final handler?)
            ValueListenableBuilder<AudioStreamState>(valueListenable: handler.streamState,
              builder: (_, audio, _) => OutlinedButton.icon(
                icon: Icon(audio.active ? Icons.volume_up : Icons.headphones),
                label: Text(tr(switch (audio.status) {
                  AudioStreamStatus.connecting => 'connecting_audio',
                  AudioStreamStatus.reconnecting => 'reconnecting_audio',
                  AudioStreamStatus.error => 'audio_error',
                  _ => audio.active ? 'listening_here' : 'listen_here',
                })),
                onPressed: () {
                  if (audio.status == AudioStreamStatus.error) {
                    handler.refreshAfterDiscontinuity();
                  } else { widget.onToggleAudioStream(); }
                },
              )),

        ],
      ),
    );
  }

  Widget _lyricsAndQueue() {
    final activeIdx = LyricLine.activeIndex(_lyrics, _position);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: tr('tab_lyrics')),
              Tab(text: tr('tab_up_next')),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _loadingLyrics
                    ? const Center(child: CircularProgressIndicator())
                    : _lyrics.isEmpty
                    ? Center(child: Text(tr('no_lyrics')))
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
                                fontWeight: active
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: active
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                            ),
                            onTap: () =>
                                _run(() => widget.api.seekLyricLine(line.index)),
                          );
                        },
                      ),
                _state.queue.isEmpty
                    ? Center(child: Text(tr('queue_empty')))
                    : ListView.builder(
                        itemCount: _state.queue.length,
                        itemBuilder: (_, i) {
                          final q = _state.queue[i];
                          return ListTile(
                            leading: q.sizedArtwork(96).isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: q.sizedArtwork(96),
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                  )
                                : const Icon(Icons.music_note),
                            title: Text(
                              q.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              q.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: i == _state.queueIndex,
                            onTap: () => _run(() => widget.api.jumpToIndex(i)),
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
      appBar: AppBar(title: Text(tr('now_playing'))),
      body: isWide
          ? Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(child: _controlsColumn()),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _lyricsAndQueue()),
              ],
            )
          : DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  TabBar(
                    tabs: [
                      Tab(text: tr('tab_player')),
                      Tab(text: '${tr('tab_lyrics')} / ${tr('tab_up_next')}'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        SingleChildScrollView(child: _controlsColumn()),
                        _lyricsAndQueue(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
