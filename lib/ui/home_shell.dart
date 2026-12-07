import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../services/live_state_socket.dart';
import '../services/continuity_service.dart';
import '../l10n/app_strings.dart';
import 'continuity_sheet.dart';
import 'aux_party_sheet.dart';
import 'track_menu_sheet.dart';
import 'collection_screen.dart';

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
  AppleLiveSocket? _ws;
  late final AppStrings strings = AppStrings.forSessionLanguage(
    widget.session.language,
  );
  final ValueNotifier<AppleState> _liveState = ValueNotifier(
    const AppleState(),
  );
  ContinuityService? _continuity;
  String? _error;
  bool _busy = false;
  bool _searching = false;
  String _libraryKind = 'songs';
  bool _hasMore = false;
  int _searchGeneration = 0;
  Timer? _fallback;

  void _acceptState(AppleState st) {
    if (!mounted) return;
    setState(() => _state = st);
    _liveState.value = st;
    final handler = MusicNotifications.instance.audioHandler;
    if (handler?.localAudioActive == true) handler?.syncState(st);
  }

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      final result = await action();
      if (result is AppleState) {
        _acceptState(result);
      } else {
        _acceptState(await widget.api.getAppleState());
      }
    } on UnauthorizedException {
      await MusicNotifications.instance.audioHandler?.stop();
      if (mounted) widget.onSignedOut();
    } catch (_) {
      _toast(strings.tr('error_load_failed'));
    } finally {
      _busy = false;
    }
  }

  Future<void> _search(String query) async {
    final generation = ++_searchGeneration;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await widget.api.search(query);
      if (mounted && generation == _searchGeneration) {
        setState(() => _searchResults = results.all);
      }
    } catch (_) {
      if (mounted && generation == _searchGeneration) {
        setState(() => _error = strings.tr('error_load_failed'));
      }
    } finally {
      if (mounted && generation == _searchGeneration) {
        setState(() => _searching = false);
      }
    }
  }

  Future<bool> _receiveHandoff(PlaybackSnapshot snapshot, String id) async {
    if (snapshot.mediaType != 'music') return false;
    try {
      // Household music shares one worker. Preserve its queue when already on this song.
      final current = await widget.api.getAppleState();
      if (current.bestSongId != snapshot.itemId) {
        await widget.api.playIds([snapshot.itemId]);
        await widget.api.seek(snapshot.positionSec);
      }
      if (snapshot.paused) {
        await widget.api.pause();
      } else if (!(await widget.api.getAppleState()).playing) {
        await widget.api.togglePlay();
      }
      await MusicNotifications.instance.ensureAudioHandler().startAudioStream(
        () => widget.api.authHeaders,
      );
      if (mounted) setState(() => _localAudio = true);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _localAudio = false;
  bool _loading = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _loadInitial();
    if (widget.enableLiveSocket) {
      _fallback = Timer.periodic(const Duration(seconds: 5), (_) async {
        if (_ws?.isLive == true) return;
        try {
          _acceptState(await widget.api.getAppleState());
        } catch (_) {}
      });
      _continuity = ContinuityService(
        api: widget.api,
        onIncomingHandoff: _receiveHandoff,
        onPauseHandoff: (_, keepWorker) async {
          if (!keepWorker) await widget.api.pause();
          await MusicNotifications.instance.audioHandler?.stopAudioStream();
          if (mounted) setState(() => _localAudio = false);
        },
      );
      _continuity!.init().then(
        (_) => _continuity?.startHeartbeatLoop(() => _state, () => _localAudio),
      );
    }
    if (widget.enableLiveSocket) {
      _connectLive();
    }
    final handler = widget.enableLiveSocket
        ? MusicNotifications.instance.ensureAudioHandler()
        : MusicNotifications.instance.audioHandler;
    if (handler != null) {
      widget.api.onAudioDiscontinuity = handler.refreshAfterDiscontinuity;
      _localAudio = handler.localAudioActive;
      handler.onLocalAudioStopped = () {
        if (mounted) setState(() => _localAudio = false);
      };
      handler.onPlayRequested = () => _run(() => widget.api.togglePlay());
      handler.onPauseRequested = () => _run(widget.api.pause);
      handler.onSkipNextRequested = () => _run(() => widget.api.skip(1));
      handler.onSkipPrevRequested = () => _run(() => widget.api.skip(-1));
      handler.onSeekRequested = (pos) =>
          _run(() => widget.api.seek(pos.inMilliseconds / 1000.0));
    }
  }

  Future<void> _loadInitial() async {
    final generation = ++_loadGeneration;
    setState(() => _loading = true);
    try {
      final results = await Future.wait<dynamic>([
        widget.api.getAppleState(),
        widget.api.charts(),
        widget.api.library(_libraryKind),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      _acceptState(results[0] as AppleState);
      final charts = results[1] as ChartsData;
      if (mounted) {
        setState(() {
          _error = null;
          _charts = [...charts.songs, ...charts.albums, ...charts.playlists];
          _library = (results[2] as LibraryPage).items;
          _hasMore = (results[2] as LibraryPage).hasMore;
        });
      }
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _error = strings.tr('error_load_failed'));
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  void _connectLive() {
    _ws = AppleLiveSocket(
      cookieProvider: () => widget.sso.cookie,
      onState: (st, _) => _acceptState(st),
      onUnauthorized: () => _run(() async {
        throw const UnauthorizedException();
      }),
    )..start();
  }

  Future<void> _toggleAudioStream() async {
    final handler = MusicNotifications.instance.audioHandler;
    if (handler == null) return;
    if (_localAudio) {
      await handler.stop();
      if (mounted) setState(() => _localAudio = false);
    } else {
      await handler.startAudioStream(() => widget.api.authHeaders);
      handler.syncState(_state);
      if (mounted) setState(() => _localAudio = true);
    }
  }

  Future<void> _playItem(MusicTrack t) async {
    if (t.isCollection && !t.isStation) {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CollectionScreen(
            api: widget.api,
            track: t,
            strings: strings,
            onPlay: (track) => _run(() async {
              if (track.isCollection) {
                await widget.api.playCollection(
                  track.normalizedKind,
                  track.id,
                  library: track.inLibrary,
                );
              } else {
                await widget.api.playIds([track.bestId]);
              }
              if (!_localAudio) await _toggleAudioStream();
            }),
          ),
        ),
      );
    } else if (t.isCollection) {
      await widget.api.playCollection(
        t.normalizedKind,
        t.id,
        library: t.inLibrary,
      );
    } else {
      await widget.api.playIds([t.bestId]);
    }
    if (!t.isCollection && !_localAudio) await _toggleAudioStream();
  }

  Widget _trackGrid(List<MusicTrack> items) {
    if (_loading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_searching) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            TextButton(
              onPressed: _tab == 2
                  ? () => _search(_searchCtrl.text)
                  : _loadInitial,
              child: Text(strings.tr('retry')),
            ),
          ],
        ),
      );
    }
    if (items.isEmpty) {
      return Center(
        child: Text(
          strings.tr(
            _tab == 2
                ? 'search_prompt'
                : _tab == 1
                ? 'library_empty'
                : 'browse_empty',
          ),
        ),
      );
    }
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
            onTap: () => t.isCollection && !t.isStation
                ? _playItem(t)
                : _run(() => _playItem(t)),
            onLongPress: () => showTrackMenuSheet(
              context: context,
              api: widget.api,
              strings: strings,
              track: t,
              onPlayNow: () => t.isCollection && !t.isStation
                  ? _playItem(t)
                  : _run(() => _playItem(t)),
              onToast: _toast,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: art.isNotEmpty
                      ? CachedNetworkImage(imageUrl: art, fit: BoxFit.cover)
                      : const ColoredBox(
                          color: Colors.black26,
                          child: Center(child: Icon(Icons.album, size: 42)),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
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
              liveState: _liveState,
              strings: strings,
              localAudio: _localAudio,
              onToggleAudioStream: () => _run(_toggleAudioStream),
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
                  child: CachedNetworkImage(
                    imageUrl: art,
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _state.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      _state.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  _state.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
                onPressed: () => _run(widget.api.togglePlay),
              ),
              IconButton(
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => _run(() => widget.api.skip(1)),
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
        return Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final kind in [
                    'songs',
                    'playlists',
                    'albums',
                    'artists',
                  ])
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: ChoiceChip(
                        label: Text(strings.tr('lib_$kind')),
                        selected: _libraryKind == kind,
                        onSelected: (_) {
                          setState(() {
                            _libraryKind = kind;
                            _library = [];
                          });
                          _loadInitial();
                        },
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: _trackGrid(_library)),
            if (_hasMore)
              TextButton(
                onPressed: _loading
                    ? null
                    : () async {
                        setState(() => _loading = true);
                        try {
                          final page = await widget.api.library(
                            _libraryKind,
                            offset: _library.length,
                          );
                          if (mounted) {
                            setState(() {
                              _library = [..._library, ...page.items];
                              _hasMore = page.hasMore;
                            });
                          }
                        } catch (_) {
                          _toast(strings.tr('error_load_failed'));
                        } finally {
                          if (mounted) setState(() => _loading = false);
                        }
                      },
                child: Text(strings.tr('load_more')),
              ),
          ],
        );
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
                      decoration: InputDecoration(
                        hintText: strings.tr('search_hint'),
                        prefixIcon: const Icon(Icons.search),
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: _search,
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
              title: Text(
                strings.tr(_localAudio ? 'listening_here' : 'listen_here'),
              ),
              onTap: () => _run(_toggleAudioStream),
            ),
            ListTile(
              leading: const Icon(Icons.devices),
              title: Text(strings.tr('device_handoff')),
              onTap: _continuity == null
                  ? null
                  : () => showContinuitySheet(
                      context: context,
                      continuity: _continuity!,
                      strings: strings,
                      currentState: _state,
                      onHandOff: (target) async {
                        await _continuity!.handoffToDevice(target, _state);
                      },
                      onTakeOver: (remote) async {
                        await _continuity!.takeOverFrom(remote);
                      },
                    ),
            ),
            ListTile(
              leading: const Icon(Icons.group),
              title: Text(strings.tr('aux_title')),
              onTap: () => showAuxPartySheet(
                context: context,
                api: widget.api,
                strings: strings,
                onToast: _toast,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(strings.tr('sign_out')),
              subtitle: Text(widget.session.email ?? ''),
              onTap: () async {
                await MusicNotifications.instance.audioHandler?.stop();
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
    _ws?.dispose();
    _fallback?.cancel();
    _continuity?.dispose();
    _liveState.dispose();
    final handler = MusicNotifications.instance.audioHandler;
    widget.api.onAudioDiscontinuity = null;
    handler?.onLocalAudioStopped = null;
    handler?.onPlayRequested = null;
    handler?.onPauseRequested = null;
    handler?.onSkipNextRequested = null;
    handler?.onSkipPrevRequested = null;
    handler?.onSeekRequested = null;
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    final navItems = [
      (Icons.explore_outlined, Icons.explore, strings.tr('tab_browse')),
      (
        Icons.library_music_outlined,
        Icons.library_music,
        strings.tr('tab_library'),
      ),
      (Icons.search, Icons.search, strings.tr('tab_search')),
      (Icons.settings_outlined, Icons.settings, strings.tr('tab_account')),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('noTV Music'),
        actions: [
          IconButton(
            tooltip: strings.tr('refresh'),
            onPressed: _loadInitial,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: isTablet
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: [
                    for (final item in navItems)
                      NavigationRailDestination(
                        icon: Icon(item.$1),
                        selectedIcon: Icon(item.$2),
                        label: Text(item.$3),
                      ),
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
                  NavigationDestination(
                    icon: Icon(item.$1),
                    selectedIcon: Icon(item.$2),
                    label: item.$3,
                  ),
              ],
            ),
    );
  }
}
