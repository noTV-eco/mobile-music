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
import 'artwork_palette.dart';
import 'brand.dart';
import 'home_tab.dart';
import 'library_tab.dart';
import 'mini_player.dart';
import 'now_playing_sheet.dart';
import 'playback_clock.dart';
import 'search_tab.dart';
import 'state_views.dart';

export 'mini_player.dart' show MiniPlayer, MusicDock, MusicRail;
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

class _MusicHomeShellState extends State<MusicHomeShell>
    with SingleTickerProviderStateMixin {
  int _tab = 0;
  AppleState _state = const AppleState();
  List<MusicTrack> _chartSongs = const [];
  List<MusicTrack> _chartAlbums = const [];
  List<MusicTrack> _chartPlaylists = const [];
  List<MusicTrack> _library = const [];
  SearchResults? _searchResults;
  final List<String> _recentSearches = [];
  Timer? _searchDebounce;
  final ValueNotifier<Color?> _tint = ValueNotifier(null);
  String _tintUrl = '';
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

  void _acceptState(AppleState st) {
    if (!mounted) return;
    final visibilityChanged = st.title.isEmpty != _state.title.isEmpty;
    // Only the mini player / side panel listen to every live update; the
    // shell itself rebuilds only when the player appears or disappears.
    _state = st;
    if (visibilityChanged) setState(() {});
    _liveState.value = st;
    _clock.update(st);
    _updateTint(st.sizedArtwork(120));
    final handler = MusicNotifications.instance.audioHandler;
    if (handler?.localAudioActive == true) handler?.syncState(st);
  }

  void _updateTint(String url) {
    if (url == _tintUrl) return;
    _tintUrl = url;
    if (url.isEmpty) {
      _tint.value = null;
      return;
    }
    ArtworkPalette.dominant(url).then((c) {
      if (mounted && _tintUrl == url) _tint.value = c;
    });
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
      final result = await action();
      if (result is AppleState) {
        _acceptState(result);
      } else {
        _acceptState(await widget.api.getAppleState());
      }
    } on UnauthorizedException {
      await MusicNotifications.instance.audioHandler?.stop();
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
    tint: _tint,
    accountLabel: widget.session.email ?? '',
    onAccount: () => _selectTab(3),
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
  );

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
    await MusicNotifications.instance.audioHandler?.stop();
    await widget.sso.logout();
    widget.onSignedOut();
  }

  void _showHandoff() => showContinuitySheet(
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
  );

  Widget _accountTab() => AccountView(
    strings: strings,
    email: widget.session.email ?? '',
    localAudio: _localAudio,
    onToggleAudio: () {
      tapHaptic();
      _run(_toggleAudioStream);
    },
    onHandoff: _continuity == null ? null : _showHandoff,
    onAux: () => showAuxPartySheet(
      context: context,
      api: widget.api,
      strings: strings,
      onToast: _toast,
    ),
    onSignOut: _signOut,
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
          onToggleAudioStream: () => _run(_toggleAudioStream),
        ),
      ),
    );
  }

  Widget _miniPlayer() => ValueListenableBuilder<AppleState>(
    valueListenable: _liveState,
    builder: (context, st, _) => AnimatedSwitcher(
      duration: Motion.medium,
      switchInCurve: Motion.curve,
      transitionBuilder: (child, a) => SizeTransition(
        sizeFactor: a,
        alignment: Alignment.bottomCenter,
        child: FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.4),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        ),
      ),
      child: st.title.isEmpty
          ? const SizedBox(width: double.infinity, key: ValueKey('none'))
          : Padding(
              key: const ValueKey('mini'),
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: ValueListenableBuilder<Color?>(
                valueListenable: _tint,
                builder: (context, tint, _) => MiniPlayer(
                  state: st,
                  clock: _clock,
                  strings: strings,
                  tint: tint,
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
            ),
    ),
  );

  void _selectTab(int i) {
    if (i == _tab) return;
    tapHaptic();
    FocusScope.of(context).unfocus();
    setState(() => _tab = i);
    _tabFade.forward(from: 0);
  }

  late final AnimationController _tabFade = AnimationController(
    vsync: this,
    duration: Motion.medium,
    value: 1,
  );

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
    handler?.onSkipNextRequested = null;
    handler?.onSkipPrevRequested = null;
    handler?.onSeekRequested = null;
    _searchCtrl.dispose();
    _searchDebounce?.cancel();
    _tint.dispose();
    _tabFade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final isTablet = width >= 600;
    // Large tablets / landscape: a persistent player panel replaces the mini player.
    final sidePanel = width >= 1100 && _state.title.isNotEmpty;
    final navItems = [
      NavItem(Icons.home_outlined, Icons.home_rounded, strings.tr('tab_home')),
      NavItem(
        Icons.library_music_outlined,
        Icons.library_music_rounded,
        strings.tr('tab_library'),
      ),
      NavItem(
        Icons.search_rounded,
        Icons.manage_search_rounded,
        strings.tr('tab_search'),
      ),
      NavItem(
        Icons.account_circle_outlined,
        Icons.account_circle_rounded,
        strings.tr('tab_account'),
      ),
    ];

    final tabs = FadeTransition(
      opacity: CurvedAnimation(parent: _tabFade, curve: Curves.easeOut),
      child: IndexedStack(
        index: _tab,
        children: [_homeTab(), _libraryTab(), _searchTab(), _accountTab()],
      ),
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
          extendBody: true,
          body: tabs,
          bottomNavigationBar: _BottomChrome(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _miniPlayer(),
                MusicDock(
                  items: navItems,
                  selected: _tab,
                  onSelect: _selectTab,
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Tablet: rail on the left, floating mini player over the content (or a
    // persistent player panel on the right when there is room).
    final miniSpace = !sidePanel && _state.title.isNotEmpty
        ? MiniPlayer.extent(media.textScaler) + Space.sm + Space.lg
        : 0.0;
    final content = Stack(
      children: [
        MediaQuery(
          data: media.copyWith(
            padding: media.padding.copyWith(
              left: 0,
              bottom: media.padding.bottom + miniSpace,
            ),
          ),
          child: tabs,
        ),
        if (!sidePanel)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BottomChrome(maxWidth: 720, child: _miniPlayer()),
          ),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MusicRail(
              items: navItems,
              selected: _tab,
              onSelect: _selectTab,
              leading: const BrandLogo(size: 44),
            ),
            Expanded(child: content),
            if (sidePanel)
              SizedBox(
                width: 400,
                child: ValueListenableBuilder<Color?>(
                  valueListenable: _tint,
                  builder: (context, tint, _) => NowPlayingView(
                    key: const ValueKey('side-player'),
                    api: widget.api,
                    state: _state,
                    liveState: _liveState,
                    strings: strings,
                    localAudio: _localAudio,
                    onToggleAudioStream: () => _run(_toggleAudioStream),
                    embedded: true,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bottom area holding the mini player and dock: a soft scrim so floating
/// elements stay legible over scrolling artwork, plus safe-area padding.
class _BottomChrome extends StatelessWidget {
  const _BottomChrome({required this.child, this.maxWidth = 640});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = theme.scaffoldBackgroundColor;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bg.withValues(alpha: 0), bg.withValues(alpha: 0.92)],
          stops: const [0, 0.6],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.md,
          Space.lg,
          Space.md,
          bottom > 0 ? bottom : Space.md,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: child,
          ),
        ),
      ),
    );
  }
}
