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
import 'artwork_image.dart';
import 'now_playing_sheet.dart';
import 'playback_clock.dart';
import 'state_views.dart';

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
    final handler = MusicNotifications.instance.audioHandler;
    if (handler?.localAudioActive == true) handler?.syncState(st);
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
        _searchResults = const [];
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
        setState(() => _searchResults = results.all);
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

  /// Grid with loading skeleton, error + retry, empty state and pull-to-refresh.
  Widget _trackGrid({
    required List<MusicTrack> items,
    required bool loading,
    required String? error,
    required Future<void> Function() onRefresh,
    required Widget empty,
    Widget? footer,
  }) {
    final Widget child;
    if (loading && items.isEmpty) {
      child = const SkeletonGrid(key: ValueKey('loading'));
    } else if (error != null && items.isEmpty) {
      child = StatusView.error(
        key: const ValueKey('error'),
        strings: strings,
        message: error,
        onRetry: onRefresh,
      );
    } else if (items.isEmpty) {
      child = KeyedSubtree(key: const ValueKey('empty'), child: empty);
    } else {
      child = CustomScrollView(
        key: const ValueKey('grid'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.sm,
              Space.lg,
              Space.lg,
            ),
            sliver: SliverGrid.builder(
              gridDelegate: trackGridDelegate(MediaQuery.textScalerOf(context)),
              itemCount: items.length,
              itemBuilder: (_, i) {
                final t = items[i];
                return TrackCard(
                  key: ValueKey('${t.normalizedKind}:${t.id}:$i'),
                  track: t,
                  strings: strings,
                  onTap: () => _openItem(t),
                  onLongPress: () => _openMenu(t),
                );
              },
            ),
          ),
          if (footer != null) SliverToBoxAdapter(child: footer),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: AnimatedSwitcher(
        duration: Motion.medium,
        switchInCurve: Motion.curve,
        child: child,
      ),
    );
  }

  Widget _browseTab() => _trackGrid(
    items: _charts,
    loading: _loading,
    error: _error,
    onRefresh: _loadInitial,
    empty: StatusView(
      icon: Icons.explore_outlined,
      title: strings.tr('browse_empty_title'),
      message: strings.tr('browse_empty'),
      actionLabel: strings.tr('refresh'),
      actionIcon: Icons.refresh_rounded,
      onAction: _loadInitial,
    ),
  );

  Widget _libraryTab() {
    const kinds = ['songs', 'playlists', 'albums', 'artists'];
    const icons = {
      'songs': Icons.music_note_rounded,
      'playlists': Icons.queue_music_rounded,
      'albums': Icons.album_rounded,
      'artists': Icons.person_rounded,
    };
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.lg,
              vertical: Space.sm,
            ),
            children: [
              for (final kind in kinds)
                Padding(
                  padding: const EdgeInsets.only(right: Space.sm),
                  child: ChoiceChip(
                    avatar: _libraryKind == kind
                        ? null
                        : Icon(icons[kind], size: 18),
                    label: Text(strings.tr('lib_$kind')),
                    selected: _libraryKind == kind,
                    onSelected: (_) {
                      if (_libraryKind == kind) return;
                      tapHaptic();
                      setState(() {
                        _libraryKind = kind;
                        _library = [];
                        _hasMore = false;
                      });
                      _loadInitial();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _trackGrid(
            items: _library,
            loading: _loading,
            error: _error,
            onRefresh: _loadInitial,
            empty: StatusView(
              icon: Icons.library_music_outlined,
              title: strings.tr('library_empty_title'),
              message: strings.tr('library_empty'),
              actionLabel: strings.tr('library_empty_action'),
              actionIcon: Icons.explore_rounded,
              onAction: () => setState(() => _tab = 0),
            ),
            footer: _hasMore
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.lg,
                      0,
                      Space.lg,
                      Space.xl,
                    ),
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: Motion.fast,
                        child: _loadingMore
                            ? const Padding(
                                padding: EdgeInsets.all(Space.md),
                                child: SizedBox.square(
                                  dimension: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              )
                            : OutlinedButton.icon(
                                onPressed: _loadMoreLibrary,
                                icon: const Icon(Icons.expand_more_rounded),
                                label: Text(strings.tr('load_more')),
                              ),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }

  Widget _searchTab() {
    final noQuery = _lastQuery.isEmpty;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.lg,
            Space.sm,
          ),
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _searchCtrl,
            builder: (context, value, _) => TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: strings.tr('search_hint'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: strings.tr('clear_search'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchCtrl.clear();
                          _search('');
                        },
                      ),
              ),
              onSubmitted: _search,
            ),
          ),
        ),
        _ThinProgress(visible: _searching && _searchResults.isNotEmpty),
        Expanded(
          child: _trackGrid(
            items: noQuery ? const [] : _searchResults,
            loading: _searching,
            error: _searchError,
            onRefresh: () => _search(_searchCtrl.text),
            empty: noQuery
                ? StatusView(
                    icon: Icons.manage_search_rounded,
                    title: strings.tr('search_prompt'),
                    message: strings.tr('search_prompt_sub'),
                  )
                : StatusView(
                    icon: Icons.search_off_rounded,
                    title: strings.tr('search_no_results_title'),
                    message: strings.tr('search_no_results', {
                      'query': _lastQuery,
                    }),
                  ),
          ),
        ),
      ],
    );
  }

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

  Widget _accountTab() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final email = widget.session.email ?? '';
    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.xs,
        Space.xl,
        Space.xs,
        Space.sm,
      ),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(
          color: cs.onSurfaceVariant,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    Widget chevron() =>
        Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: cs.primary.withValues(alpha: 0.14),
                      foregroundColor: cs.primary,
                      child: Text(
                        email.isNotEmpty ? email[0].toUpperCase() : '?',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: cs.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.tr('app_name'),
                            style: theme.textTheme.titleMedium,
                          ),
                          if (email.isNotEmpty)
                            Text(
                              strings.tr('signed_in_as', {'email': email}),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            section(strings.tr('audio_section')),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(
                      _localAudio
                          ? Icons.headphones_rounded
                          : Icons.headphones_outlined,
                    ),
                    title: Text(
                      strings.tr(
                        _localAudio ? 'listening_here' : 'listen_here',
                      ),
                    ),
                    subtitle: Text(
                      strings.tr(
                        _localAudio ? 'listening_here_sub' : 'listen_here_sub',
                      ),
                    ),
                    value: _localAudio,
                    onChanged: (_) {
                      tapHaptic();
                      _run(_toggleAudioStream);
                    },
                  ),
                  const Divider(indent: Space.lg, endIndent: Space.lg),
                  ListTile(
                    leading: const Icon(Icons.devices_rounded),
                    title: Text(strings.tr('device_handoff')),
                    subtitle: Text(strings.tr('device_handoff_short')),
                    trailing: chevron(),
                    enabled: _continuity != null,
                    onTap: _continuity == null
                        ? null
                        : () => showContinuitySheet(
                            context: context,
                            continuity: _continuity!,
                            strings: strings,
                            currentState: _state,
                            onHandOff: (target) async {
                              await _continuity!.handoffToDevice(
                                target,
                                _state,
                              );
                            },
                            onTakeOver: (remote) async {
                              await _continuity!.takeOverFrom(remote);
                            },
                          ),
                  ),
                  const Divider(indent: Space.lg, endIndent: Space.lg),
                  ListTile(
                    leading: const Icon(Icons.groups_rounded),
                    title: Text(strings.tr('aux_title')),
                    subtitle: Text(strings.tr('aux_short')),
                    trailing: chevron(),
                    onTap: () => showAuxPartySheet(
                      context: context,
                      api: widget.api,
                      strings: strings,
                      onToast: _toast,
                    ),
                  ),
                ],
              ),
            ),
            section(strings.tr('account_section')),
            Card(
              child: ListTile(
                leading: Icon(Icons.logout_rounded, color: cs.error),
                title: Text(
                  strings.tr('sign_out'),
                  style: TextStyle(
                    color: cs.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: _signOut,
              ),
            ),
          ],
        ),
      ),
    );
  }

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
      transitionBuilder: (child, a) => SizeTransition(
        sizeFactor: a,
        alignment: Alignment.topCenter,
        child: FadeTransition(opacity: a, child: child),
      ),
      child: st.title.isEmpty
          ? const SizedBox(width: double.infinity, key: ValueKey('none'))
          : MiniPlayer(
              key: const ValueKey('mini'),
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isTablet = width >= 600;
    // Large tablets / landscape: a persistent player panel replaces the mini player.
    final sidePanel = width >= 1100 && _state.title.isNotEmpty;
    final theme = Theme.of(context);
    final navItems = [
      (Icons.explore_outlined, Icons.explore_rounded, strings.tr('tab_browse')),
      (
        Icons.library_music_outlined,
        Icons.library_music_rounded,
        strings.tr('tab_library'),
      ),
      (
        Icons.search_rounded,
        Icons.saved_search_rounded,
        strings.tr('tab_search'),
      ),
      (
        Icons.account_circle_outlined,
        Icons.account_circle_rounded,
        strings.tr('tab_account'),
      ),
    ];
    void selectTab(int i) {
      if (i == _tab) return;
      tapHaptic();
      FocusScope.of(context).unfocus();
      setState(() => _tab = i);
    }

    final content = Column(
      children: [
        Expanded(
          child: IndexedStack(
            index: _tab,
            children: [
              _browseTab(),
              _libraryTab(),
              _searchTab(),
              _accountTab(),
            ],
          ),
        ),
        if (!sidePanel) _miniPlayer(),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: isTablet ? Space.xl : Space.lg,
        title: _tab == 0
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/brand/app_icon.png',
                    width: 28,
                    height: 28,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: Space.sm),
                  Flexible(
                    child: Text(
                      strings.tr('app_name'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              )
            : Text(navItems[_tab].$3),
        actions: [
          if (_tab <= 1)
            IconButton(
              tooltip: strings.tr('refresh'),
              onPressed: _loading ? null : _loadInitial,
              icon: const Icon(Icons.refresh_rounded),
            ),
          const SizedBox(width: Space.xs),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: _ThinProgress(
            visible: _loading && (_charts.isNotEmpty || _library.isNotEmpty),
          ),
        ),
      ),
      body: isTablet
          ? SafeArea(
              top: false,
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _tab,
                    labelType: NavigationRailLabelType.all,
                    groupAlignment: -0.9,
                    onDestinationSelected: selectTab,
                    destinations: [
                      for (final item in navItems)
                        NavigationRailDestination(
                          icon: Icon(item.$1),
                          selectedIcon: Icon(item.$2),
                          label: Text(item.$3),
                        ),
                    ],
                  ),
                  VerticalDivider(width: 1, color: theme.dividerTheme.color),
                  Expanded(child: content),
                  if (sidePanel) ...[
                    VerticalDivider(width: 1, color: theme.dividerTheme.color),
                    SizedBox(
                      width: 400,
                      child: NowPlayingView(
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
                  ],
                ],
              ),
            )
          : SafeArea(top: false, bottom: false, child: content),
      bottomNavigationBar: isTablet
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: selectTab,
              destinations: [
                for (final item in navItems)
                  NavigationDestination(
                    icon: Icon(item.$1),
                    selectedIcon: Icon(item.$2),
                    label: item.$3,
                    tooltip: '',
                  ),
              ],
            ),
    );
  }
}

/// 2dp indeterminate bar that is only built (and animating) while visible.
class _ThinProgress extends StatelessWidget {
  const _ThinProgress({required this.visible});
  final bool visible;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 2,
    child: AnimatedSwitcher(
      duration: Motion.fast,
      child: visible
          ? const LinearProgressIndicator(minHeight: 2)
          : const SizedBox.shrink(),
    ),
  );
}

/// Artwork card for the browse / library / search grids.
class TrackCard extends StatelessWidget {
  const TrackCard({
    super.key,
    required this.track,
    required this.strings,
    required this.onTap,
    required this.onLongPress,
  });
  final MusicTrack track;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = track;
    final kind = t.normalizedKind;
    final kindLabel = t.isCollection ? strings.tr('kind_$kind') : '';
    final subtitle = [
      if (kindLabel.isNotEmpty) kindLabel,
      if (t.artist.isNotEmpty && !t.isArtist) t.artist,
    ].join(' · ');
    final icon = switch (kind) {
      'album' => Icons.album_rounded,
      'playlist' => Icons.queue_music_rounded,
      'artist' => Icons.person_rounded,
      'station' => Icons.radio_rounded,
      _ => Icons.music_note_rounded,
    };
    return Semantics(
      button: true,
      onLongPressHint: strings.tr('more_options'),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(Space.xs),
          child: Column(
            crossAxisAlignment: t.isArtist
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder: (context, c) => ArtworkImage(
                    url: t.sizedArtwork(400),
                    width: c.maxWidth,
                    height: c.maxWidth,
                    borderRadius: Radii.md,
                    circular: t.isArtist,
                    fallbackIcon: icon,
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: t.isArtist ? TextAlign.center : TextAlign.start,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: Space.xxs),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: t.isArtist ? TextAlign.center : TextAlign.start,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact player docked above the navigation bar. Only its progress line
/// rebuilds per clock tick.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.state,
    required this.clock,
    required this.strings,
    required this.onOpen,
    required this.onTogglePlay,
    required this.onNext,
  });
  final AppleState state;
  final PlaybackClock clock;
  final AppStrings strings;
  final VoidCallback onOpen;
  final VoidCallback onTogglePlay;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final st = state;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.sm),
      child: Material(
        color: Color.alphaBlend(
          cs.primary.withValues(alpha: 0.06),
          cs.surfaceContainerHigh,
        ),
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(Radii.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Semantics(
            container: true,
            label: strings.tr('open_player'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.sm,
                    Space.sm,
                    Space.xs,
                    Space.sm,
                  ),
                  child: Row(
                    children: [
                      Hero(
                        tag: kNowPlayingArtHero,
                        child: ArtworkImage(
                          url: st.sizedArtwork(120),
                          width: 44,
                          height: 44,
                          borderRadius: Radii.xs,
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: Motion.medium,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...previous, ?current],
                          ),
                          child: Column(
                            key: ValueKey('${st.title}|${st.artist}'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                st.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                              if (st.artist.isNotEmpty)
                                Text(
                                  st.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: strings.tr(st.playing ? 'pause' : 'play'),
                        iconSize: 32,
                        icon: AnimatedSwitcher(
                          duration: Motion.fast,
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: Icon(
                            st.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            key: ValueKey(st.playing),
                          ),
                        ),
                        onPressed: onTogglePlay,
                      ),
                      IconButton(
                        tooltip: strings.tr('next_track'),
                        iconSize: 28,
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: onNext,
                      ),
                    ],
                  ),
                ),
                ExcludeSemantics(
                  child: ValueListenableBuilder<double>(
                    valueListenable: clock,
                    builder: (_, _, _) => LinearProgressIndicator(
                      value: clock.fraction,
                      minHeight: 2,
                      backgroundColor: cs.onSurface.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
