import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/io.dart';

import '../api/music_api.dart';
import '../auth/sso_client.dart';
import '../models/music_models.dart';
import '../services/music_audio_handler.dart';
import 'now_playing_sheet.dart';

class MusicHomeShell extends StatefulWidget {
  const MusicHomeShell({
    super.key,
    required this.api,
    required this.sso,
    required this.session,
    required this.onSignedOut,
    this.enableLiveSocket = true,
  });

  final MusicApi api;
  final SsoClient sso;
  final SessionInfo session;
  final VoidCallback onSignedOut;
  final bool enableLiveSocket;

  @override
  State<MusicHomeShell> createState() => _MusicHomeShellState();
}

class _MusicHomeShellState extends State<MusicHomeShell> {
  int _tab = 0;
  AppleState _state = const AppleState();
  List<MusicTrack> _charts = const [];
  List<MusicTrack> _library = const [];
  List<MusicTrack> _searchResults = const [];
  final _searchCtrl = TextEditingController();
  IOWebSocketChannel? _ws;
  bool _localAudio = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadInitial();
    if (widget.enableLiveSocket) {
      _connectLive();
    }
    final handler = MusicNotifications.instance.audioHandler;
    if (handler != null) {
      handler.onToggleRequested = () => widget.api.togglePlay();
      handler.onSkipNextRequested = () => widget.api.skip(1);
      handler.onSkipPrevRequested = () => widget.api.skip(-1);
      handler.onSeekRequested = (pos) => widget.api.seek(pos.inMilliseconds / 1000.0);
    }
  }

  Future<void> _loadInitial() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.getAppleState().catchError((_) => const AppleState()),
        widget.api.charts().catchError((_) => <MusicTrack>[]),
        widget.api.library('songs').catchError((_) => <MusicTrack>[]),
      ]);
      if (mounted) {
        setState(() {
          _state = results[0] as AppleState;
          _charts = results[1] as List<MusicTrack>;
          _library = results[2] as List<MusicTrack>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _connectLive() {
    final cookie = widget.sso.cookie;
    if (cookie == null || cookie.isEmpty) return;
    try {
      _ws = IOWebSocketChannel.connect(
        Uri.parse('$kMediaWsOrigin/app/api/apple/live'),
        headers: {'Cookie': 'noemt_sso=$cookie'},
      );
      _ws!.stream.listen((raw) {
        try {
          final parsed = jsonDecode(raw.toString()) as Map<String, dynamic>;
          final st = AppleState.fromJson(parsed);
          if (mounted) setState(() => _state = st);
          MusicNotifications.instance.audioHandler?.syncState(st);
        } catch (_) {}
      }, onError: (_) {}, onDone: () {});
    } catch (_) {}
  }

  Future<void> _toggleAudioStream() async {
    final handler = MusicNotifications.instance.audioHandler;
    if (handler == null) return;
    if (_localAudio) {
      await handler.stopAudioStream();
      if (mounted) setState(() => _localAudio = false);
    } else {
      await handler.startAudioStream(widget.api.authHeaders);
      await MusicNotifications.instance.notifyEvent('Audio connected', 'Streaming noTV Music on this device');
      if (mounted) setState(() => _localAudio = true);
    }
  }

  Future<void> _playItem(MusicTrack t) async {
    if (t.isCollection) {
      await widget.api.playCollection(t.kind, t.id);
    } else {
      await widget.api.playIds([t.id]);
    }
  }

  Widget _trackGrid(List<MusicTrack> items) {
    if (_loading && items.isEmpty) return const Center(child: CircularProgressIndicator());
    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 260,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.78,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) {
        final t = items[i];
        final art = t.sizedArtwork(400);
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _playItem(t),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: art.isNotEmpty
                      ? CachedNetworkImage(imageUrl: art, fit: BoxFit.cover)
                      : const ColoredBox(color: Colors.black26, child: Center(child: Icon(Icons.album, size: 42))),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _miniPlayer() {
    if (_state.title.isEmpty) return const SizedBox.shrink();
    final art = _state.sizedArtwork(120);
    return Material(
      elevation: 4,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => NowPlayingView(
              api: widget.api,
              state: _state,
              localAudio: _localAudio,
              onToggleAudioStream: _toggleAudioStream,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              if (art.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: CachedNetworkImage(imageUrl: art, width: 42, height: 42, fit: BoxFit.cover),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_state.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(_state.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(_state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                onPressed: () => widget.api.togglePlay(),
              ),
              IconButton(
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => widget.api.skip(1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bodyForTab() {
    switch (_tab) {
      case 0:
        return _trackGrid(_charts);
      case 1:
        return _trackGrid(_library);
      case 2:
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: const InputDecoration(hintText: 'Search Apple Music…', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
                      onSubmitted: (q) async {
                        final res = await widget.api.search(q);
                        if (mounted) setState(() => _searchResults = res);
                      },
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _trackGrid(_searchResults)),
          ],
        );
      default:
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              leading: const Icon(Icons.headphones),
              title: Text(_localAudio ? 'Stop local device audio stream' : 'Stream Apple Music audio on this device'),
              onTap: _toggleAudioStream,
            ),
            ListTile(
              leading: const Icon(Icons.devices),
              title: const Text('Device handoff'),
              onTap: () async {
                final sessions = await widget.api.continuitySessions();
                if (!mounted || sessions.isEmpty) return;
                await widget.api.handoffTo(sessions.first.deviceId);
                await MusicNotifications.instance.notifyEvent('Handoff', 'Handed off to ${sessions.first.deviceName}');
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sign out'),
              subtitle: Text(widget.session.email ?? ''),
              onTap: () async {
                await widget.sso.logout();
                widget.onSignedOut();
              },
            ),
          ],
        );
    }
  }

  @override
  void dispose() {
    _ws?.sink.close();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    const navItems = [
      (Icons.explore_outlined, Icons.explore, 'Browse'),
      (Icons.library_music_outlined, Icons.library_music, 'Library'),
      (Icons.search, Icons.search, 'Search'),
      (Icons.settings_outlined, Icons.settings, 'Account'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('noTV Music')),
      body: isTablet
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: [
                    for (final item in navItems)
                      NavigationRailDestination(icon: Icon(item.$1), selectedIcon: Icon(item.$2), label: Text(item.$3)),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: _bodyForTab()),
                      _miniPlayer(),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              children: [
                Expanded(child: _bodyForTab()),
                _miniPlayer(),
              ],
            ),
      bottomNavigationBar: isTablet
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: [
                for (final item in navItems)
                  NavigationDestination(icon: Icon(item.$1), selectedIcon: Icon(item.$2), label: item.$3),
              ],
            ),
    );
  }
}
