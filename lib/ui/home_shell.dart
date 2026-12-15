import 'dart:async';

import 'package:flutter/services.dart';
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
import '../theme.dart';
import 'account_tab.dart';
import 'home_tab.dart';
import 'downloads_screen.dart';
import 'library_tab.dart';
import 'mini_player.dart';
import 'now_playing_sheet.dart';
import 'playback_clock.dart';
import 'search_tab.dart';
import 'state_views.dart';

export 'mini_player.dart' show MiniPlayer, MusicTabBar, MusicSideNav;
export 'music_widgets.dart' show TrackCard, TrackRow;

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
  List<MusicTrack> _chartSongs = const [];
  List<MusicTrack> _chartAlbums = const [];
  List<MusicTrack> _chartPlaylists = const [];
  List<MusicTrack> _library = const [];
  SearchResults? _searchResults;
  final List<String> _recentSearches = [];
  Timer? _searchDebounce;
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
  String? _searchError;
  String _lastQuery = '';
  bool _loadingMore = false;
  late final PlaybackClock _clock = PlaybackClock();
  bool _busy = false;
  bool _searching = false;
  String _libraryKind = 'songs';
  bool _hasMore = false;
  int _searchGeneration = 0;
  Timer? _fallback;

  int _stateVersion = 0;
  bool _accountIdle = false;
  double _lastWorkerSample = 0;
  bool _workerMissing = false;

  AppleState _currentState() => _state.copyWith(positionSec: _clock.compute());

  void _accountPlayback(PlaybackSnapshot? song) {
    if (!mounted || _localAudio) return;
    _accountIdle = song == null;
    if (song == null) {
      if (_state.hasSong) _displayState(const AppleState(stopped: true));
      return;
    }
    // The live worker carries queue, lyrics and more precise progress. Seed
    // observers on join/reconnect without feeding their snapshots back.
    if (_ws?.isLive == true && _state.hasSong &&
        (_state.bestSongId == song.itemId || song.updatedAt < _lastWorkerSample)) {
      return;
    }
    _displayState(AppleState(
      songId: song.itemId,
      title: song.title,
      artist: song.subtitle,
      artwork: song.artworkUrl,
      durationSec: song.durationSec,
      positionSec: song.livePositionSec(_continuity!.serverNowSec),
      playing: !song.paused,
    ));
  }

  void _acceptState(AppleState st) {
    if (!mounted || (_accountIdle && !_localAudio)) return;
    if (st.stopped) {
      _accountIdle = true;
      if (_localAudio) {
        // The worker has already stopped. Do not echo this back as a command.
        setState(() => _localAudio = false);
        unawaited(MusicNotifications.instance.audioHandler?.stopLocal());
      }
      _displayState(const AppleState(stopped: true));
      return;
    }
    // Never infer Stop from a loading or empty frame, even after a timeout.
    // Keep the last UI, but don't renew a stale snapshot through the grace period.
    _workerMissing = !st.hasSong || st.transportPending;
    if (_workerMissing) return;
    _lastWorkerSample = _continuity?.serverNowSec ?? 0;
    final changed = _state.bestSongId != st.bestSongId || _state.playing != st.playing;
    _displayState(st);
    if (_localAudio) {
      MusicNotifications.instance.audioHandler?.syncState(st);
      if (changed) unawaited(_continuity?.sendHeartbeat(st, localAudioActive: true));
    }
  }

  void _displayState(AppleState st) {
    _stateVersion++;
    final visibilityChanged = st.title.isEmpty != _state.title.isEmpty;
    _state = st;
    if (visibilityChanged) setState(() {});
    _liveState.value = st;
    _clock.update(st);
  }

  void _toast(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      final version = _stateVersion;
      final songId = _state.bestSongId;
      final result = await action();
      final next = result is AppleState ? result : await widget.api.getAppleState();
      if (version == _stateVersion || (next.stopped && songId == _state.bestSongId)) {
        _acceptState(next);
      }
    } on UnauthorizedException {
      await MusicNotifications.instance.audioHandler?.stopLocal();
      if (mounted) widget.onSignedOut();
    } catch (e) {
      _toast(friendlyError(strings, e));
    } finally {
      _busy = false;
    }
  }

  Future<void> _search(String query) async {
    final q = query.trim();
    final generation = ++_searchGeneration;
    if (q.isEmpty) {
      setState(() {
        _searching = false;
        _searchError = null;
        _lastQuery = '';
        _searchResults = null;
      });
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _lastQuery = q;
    });
    try {
      final results = await widget.api.search(q);
      if (mounted && generation == _searchGeneration) {
        setState(() => _searchResults = results);
      }
    } catch (e) {
      if (mounted && generation == _searchGeneration) {
        setState(() => _searchError = friendlyError(strings, e));
      }
    } finally {
      if (mounted && generation == _searchGeneration) {
        setState(() => _searching = false);
      }
    }
  }

  /// Live search while typing (debounced); submit searches immediately.
  void _onSearchChanged(String text) {
    _searchDebounce?.cancel();
    if (text.trim().isEmpty) {
      _search('');
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _search(text);
    });
  }

  void _submitSearch(String text) {
    _searchDebounce?.cancel();
    final q = text.trim();
    if (q.isNotEmpty) {
      setState(() {
        _recentSearches
          ..remove(q)
          ..insert(0, q);
        if (_recentSearches.length > 8) _recentSearches.removeLast();
      });
    }
    _search(text);
  }

  Future<bool> _receiveHandoff(PlaybackSnapshot snapshot, String id) async {
    if (!mounted || _localAudio || snapshot.mediaType != 'music') return false;
    final handler = MusicNotifications.instance.ensureAudioHandler();
    final current = await widget.api.getAppleState();
    if (!mounted || _localAudio || !current.hasSong || current.stopped ||
        current.transportPending ||
        (current.bestSongId != snapshot.itemId && current.songId != snapshot.itemId)) {
      return false;
    }
    // The shared worker may have advanced since the request. Never replay a
    // song, replace the queue, seek, or change pause state to join its output.
    _accountIdle = false;
    _acceptState(current);
    await handler.startAudioStream(
      () => widget.api.authHeaders,
      playing: current.playing,
      prepareOnly: true,
    );
    return mounted && handler.localAudioActive;
  }

  Future<void> _finishHandoff(bool accepted) async {
    final handler = MusicNotifications.instance.audioHandler;
    if (handler == null) return;
    await handler.finishHandoff(accepted && mounted);
    if (mounted && accepted && handler.localAudioActive) _activateOutput(handler);
  }

  void _activateOutput(MusicAudioHandler handler) {
    _accountIdle = false;
    setState(() => _localAudio = true);
    handler.syncState(_state);
    if (!_workerMissing) {
      unawaited(_continuity?.sendHeartbeat(_currentState(), localAudioActive: true));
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
        final version = _stateVersion;
        try {
          final current = await widget.api.getAppleState();
          if (version == _stateVersion) _acceptState(current);
        } catch (_) {}
      });
      _continuity = ContinuityService(
        api: widget.api,
        onIncomingHandoff: _receiveHandoff,
        onHandoffFinished: _finishHandoff,
        onPlaybackChanged: _accountPlayback,
        onPauseHandoff: (_, keepWorker) async {
          final handler = MusicNotifications.instance.audioHandler;
          if (!mounted || handler == null || !handler.localAudioActive) return;
          final owned = _localAudio;
          // Displacement has already moved the account. Do not send a stop.
          if (owned) setState(() => _localAudio = false);
          await handler.stopLocal();
          if (owned && !keepWorker) await widget.api.pause();
        },
      );
      _continuity!.init(userKey: widget.session.userKey).then(
        (_) => _continuity?.startHeartbeatLoop(
          () => _workerMissing ? const AppleState() : _currentState(),
          () => _localAudio,
        ),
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
        if (!mounted || !_localAudio) return;
        setState(() => _localAudio = false);
        unawaited(_continuity?.sendHeartbeat(
          _state,
          localAudioActive: false,
          stopped: true,
        ));
      };
      handler.onPlayRequested = () => _run(() => widget.api.togglePlay());
      handler.onPauseRequested = () => _run(widget.api.pause);
      handler.onStopRequested = _stopAccount;
      handler.onSkipNextRequested = () => _run(() => widget.api.skip(1));
      handler.onSkipPrevRequested = () => _run(() => widget.api.skip(-1));
      handler.onSeekRequested = (pos) =>
          _run(() => widget.api.seek(pos.inMilliseconds / 1000.0));
    }
  }

  Future<void> _loadInitial() async {
    final generation = ++_loadGeneration;
    final version = _stateVersion;
    setState(() => _loading = true);
    try {
      final results = await Future.wait<dynamic>([
        widget.api.getAppleState(),
        widget.api.charts(),
        widget.api.library(_libraryKind),
      ]);
      if (!mounted || generation != _loadGeneration) return;
      if (version == _stateVersion) _acceptState(results[0] as AppleState);
      final charts = results[1] as ChartsData;
      if (mounted) {
        setState(() {
          _error = null;
          _chartSongs = charts.songs;
          _chartAlbums = charts.albums;
          _chartPlaylists = charts.playlists;
          _library = (results[2] as LibraryPage).items;
          _hasMore = (results[2] as LibraryPage).hasMore;
        });
      }
    } catch (e) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _error = friendlyError(strings, e));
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

  Future<void> _stopAccount() => _run(widget.api.stop);

  Future<void> _toggleAudioStream({bool announce = false}) async {
    final handler = MusicNotifications.instance.audioHandler;
    final continuity = _continuity;
    if (handler == null || continuity == null) return;
    if (_localAudio) {
      await handler.stopLocal();
      if (announce) _toast(strings.tr('listen_here_off_toast'));
      return;
    }
    final granted = await continuity.claimLocalOutput(pullHere: announce);
    if (!mounted) return;
    if (granted && !_localAudio) {
      try {
        final version = _stateVersion;
        final revision = continuity.outputRevision;
        final current = await widget.api.getAppleState();
        if (!mounted || revision != continuity.outputRevision) return;
        _accountIdle = false;
        if (version == _stateVersion || !_state.hasSong) _acceptState(current);
        if (_accountIdle) return;
        await handler.startAudioStream(() => widget.api.authHeaders, playing: _state.playing);
        if (mounted && handler.localAudioActive) _activateOutput(handler);
      } catch (_) {
        await handler.stopAudioStream();
        await continuity.sendHeartbeat(_state, localAudioActive: false);
        rethrow;
      }
    }
    if (announce && _localAudio) _toast(strings.tr('listen_here_on_toast'));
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
    if ((!t.isCollection || t.isStation) && !_localAudio) await _toggleAudioStream();
  }

  void _openItem(MusicTrack t) {
    tapHaptic();
    if (_tab == 2 &&
        _lastQuery.isNotEmpty &&
        !_recentSearches.contains(_lastQuery)) {
      _recentSearches.insert(0, _lastQuery);
      if (_recentSearches.length > 8) _recentSearches.removeLast();
    }
    t.isCollection && !t.isStation ? _playItem(t) : _run(() => _playItem(t));
  }

  void _openMenu(MusicTrack t) {
    HapticFeedback.mediumImpact();
    showTrackMenuSheet(
      context: context,
      api: widget.api,
      strings: strings,
      track: t,
      onPlayNow: () => t.isCollection && !t.isStation
          ? _playItem(t)
          : _run(() => _playItem(t)),
      onToast: _toast,
    );
  }

  Future<void> _loadMoreLibrary() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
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
    } catch (e) {
      _toast(friendlyError(strings, e));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _openShelf(String title, List<MusicTrack> items) {
    tapHaptic();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ShelfScreen(
          title: title,
          items: items,
          strings: strings,
          onOpen: _openItem,
          onMenu: _openMenu,
        ),
      ),
    );
  }

  void _selectLibraryKind(String kind) {
    if (_libraryKind == kind) return;
    tapHaptic();
    setState(() {
      _libraryKind = kind;
      _library = [];
      _hasMore = false;
    });
    _loadInitial();
  }

  Widget _homeTab() => HomeFeed(
    strings: strings,
    songs: _chartSongs,
    albums: _chartAlbums,
    playlists: _chartPlaylists,
    loading: _loading,
    error: _error,
    onRefresh: _loadInitial,
    onOpen: _openItem,
    onMenu: _openMenu,
    onSeeAll: _openShelf,
  );

  Widget _libraryTab() => LibraryView(
    strings: strings,
    kind: _libraryKind,
    onKind: _selectLibraryKind,
    items: _library,
    loading: _loading,
    error: _error,
    hasMore: _hasMore,
    loadingMore: _loadingMore,
    onRefresh: _loadInitial,
    onLoadMore: _loadMoreLibrary,
    onOpen: _openItem,
    onMenu: _openMenu,
    onBrowse: () => _selectTab(0),
    onDownloads: _openDownloads,
  );

  void _openDownloads() {
    tapHaptic();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DownloadsScreen(api: widget.api, strings: strings),
      ),
    );
  }

  Widget _searchTab() => SearchView(
    strings: strings,
    controller: _searchCtrl,
    results: _searchResults,
    query: _lastQuery,
    searching: _searching,
    error: _searchError,
    recent: _recentSearches,
    onChanged: _onSearchChanged,
    onSubmitted: _submitSearch,
    onClear: () {
      _searchCtrl.clear();
      _onSearchChanged('');
    },
    onClearRecent: () => setState(_recentSearches.clear),
    onOpen: _openItem,
    onMenu: _openMenu,
    onRefresh: () => _search(_searchCtrl.text),
  );

  Future<void> _signOut() async {
    final ok = await confirmAction(
      context,
      strings: strings,
      title: strings.tr('sign_out_confirm_title'),
      message: strings.tr('sign_out_confirm_body'),
      confirmLabel: strings.tr('sign_out'),
    );
    if (!ok) return;
    await MusicNotifications.instance.audioHandler?.stopLocal();
    await widget.sso.logout();
    widget.onSignedOut();
  }

  void _showHandoff() => showContinuitySheet(
    context: context,
    continuity: _continuity!,
    strings: strings,
    currentState: _state,
    onHandOff: (target) async {
      await _continuity!.handoffToDevice(target, _currentState());
    },
    onTakeOver: (remote) async {
      final playing = await _continuity!.takeOverFrom(remote);
      if (playing == null) throw StateError('Device not ready');
    },
  );

  Widget _accountTab() => AccountView(
    strings: strings,
    email: widget.session.email ?? '',
    localAudio: _localAudio,
    onToggleAudio: () {
      tapHaptic();
      _run(() => _toggleAudioStream(announce: true));
    },
    onHandoff: _continuity == null ? null : _showHandoff,
    onAux: () => showAuxPartySheet(
      context: context,
      api: widget.api,
      strings: strings,
      onToast: _toast,
    ),
    onSignOut: _signOut,
    onDownloads: _openDownloads,
  );

  void _openNowPlaying() {
    Navigator.of(context).push(
      nowPlayingRoute(
        (_) => NowPlayingView(
          api: widget.api,
          state: _state,
          liveState: _liveState,
          strings: strings,
          localAudio: _localAudio,
          onHandoff: _continuity == null ? null : _showHandoff,
          onStop: _stopAccount,
          onToggleAudioStream: () => _run(() => _toggleAudioStream(announce: true)),
        ),
      ),
    );
  }

  Widget _miniPlayer() => ValueListenableBuilder<AppleState>(
    valueListenable: _liveState,
    builder: (context, st, _) => AnimatedSize(
      duration: Motion.medium,
      curve: Motion.curve,
      alignment: Alignment.bottomCenter,
      child: st.title.isEmpty
          ? const SizedBox(width: double.infinity)
          : MiniPlayer(
              state: st,
              clock: _clock,
              strings: strings,
              onOpen: _openNowPlaying,
              onTogglePlay: () {
                primaryHaptic();
                _run(widget.api.togglePlay);
              },
              onNext: () {
                tapHaptic();
                _run(() => widget.api.skip(1));
              },
            ),
    ),
  );

  void _selectTab(int i) {
    if (i == _tab) return;
    tapHaptic();
    FocusScope.of(context).unfocus();
    setState(() => _tab = i);
  }

  @override
  void dispose() {
    _ws?.dispose();
    _fallback?.cancel();
    _continuity?.dispose();
    _liveState.dispose();
    _clock.dispose();
    final handler = MusicNotifications.instance.audioHandler;
    widget.api.onAudioDiscontinuity = null;
    handler?.onLocalAudioStopped = null;
    handler?.onPlayRequested = null;
    handler?.onPauseRequested = null;
    handler?.onStopRequested = null;
    handler?.onSkipNextRequested = null;
    handler?.onSkipPrevRequested = null;
    handler?.onSeekRequested = null;
    _searchCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final isTablet = width >= 600;
    // Large tablets / landscape: a persistent player panel replaces the mini player.
    final sidePanel = width >= 1100 && _state.title.isNotEmpty;
    final labels = [
      strings.tr('tab_home'),
      strings.tr('tab_library'),
      strings.tr('tab_search'),
      strings.tr('tab_account'),
    ];

    final tabs = IndexedStack(
      index: _tab,
      children: [_homeTab(), _libraryTab(), _searchTab(), _accountTab()],
    );

    final overlay =
        (theme.brightness == Brightness.dark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
            );

    if (!isTablet) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: Scaffold(
          body: tabs,
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _miniPlayer(),
              MusicTabBar(labels: labels, selected: _tab, onSelect: _selectTab),
            ],
          ),
        ),
      );
    }

    // Tablet: text navigation in a left column, the mini player docked at
    // the bottom of the content (or a persistent player panel on the right).
    final content = Column(
      children: [
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeLeft: true,
            removeBottom: !sidePanel && _state.title.isNotEmpty,
            child: tabs,
          ),
        ),
        if (!sidePanel)
          DecoratedBox(
            decoration: BoxDecoration(
              color: NoemtTheme.raised(theme.colorScheme),
            ),
            child: SafeArea(top: false, left: false, child: _miniPlayer()),
          ),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MusicSideNav(
              title: strings.tr('app_name'),
              labels: labels,
              selected: _tab,
              onSelect: _selectTab,
            ),
            Expanded(child: content),
            if (sidePanel)
              SizedBox(
                width: 400,
                child: NowPlayingView(
                  key: const ValueKey('side-player'),
                  api: widget.api,
                  state: _state,
                  liveState: _liveState,
                  strings: strings,
                  localAudio: _localAudio,
                  onHandoff: _continuity == null ? null : _showHandoff,
                  onStop: _stopAccount,
                  onToggleAudioStream: () => _run(() => _toggleAudioStream(announce: true)),
                  embedded: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
