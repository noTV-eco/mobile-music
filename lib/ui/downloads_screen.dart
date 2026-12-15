import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../offline/offline_service.dart';
import '../offline/offline_store.dart';
import '../services/music_audio_handler.dart';
import '../theme.dart';
import 'state_views.dart';

/// Downloads: the account's own songs, saved on this phone on demand or
/// cached automatically after playing, with storage use and settings.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({
    super.key,
    required this.api,
    required this.strings,
    this.store,
    this.audio,
    this.networkChanges,
    this.loadLibrary,
  });

  final MusicApi api;
  final AppStrings strings;

  /// Injected in tests; the app uses [OfflineService].
  final OfflineStore? store;
  final MusicAudioHandler? audio;
  final Stream<NetworkKind>? networkChanges;
  final Future<List<OfflineTrack>> Function()? loadLibrary;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  OfflineStore? _store;
  List<OfflineTrack>? _remote;
  bool _failed = false;
  bool _deviceOnly = false;
  bool _offline = false;
  StreamSubscription<NetworkKind>? _netSub;

  AppStrings get s => widget.strings;
  MusicAudioHandler? get _audio =>
      widget.audio ?? MusicNotifications.instance.audioHandler;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final store = widget.store ?? await OfflineService.store(widget.api);
    await store.load();
    if (!mounted) return;
    setState(() => _store = store);
    store.addListener(_changed);
    _netSub = (widget.networkChanges ?? OfflineService.networkChanges()).listen(
      (k) {
        final off = k == NetworkKind.none;
        if (off != _offline && mounted) {
          setState(() => _offline = off);
          if (!off) _refresh();
        }
      },
      onError: (_) {},
    );
    await _refresh();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    try {
      final list = await (widget.loadLibrary ?? widget.api.offlineLibrary)();
      if (mounted) {
        setState(() {
          _remote = list;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _remote ??= const [];
          _failed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_changed);
    _netSub?.cancel();
    super.dispose();
  }

  List<({OfflineTrack track, bool localOnly})> _tracks(OfflineStore store) {
    final byId = <String, ({OfflineTrack track, bool localOnly})>{};
    for (final t in _remote ?? const <OfflineTrack>[]) {
      byId[t.id] = (track: t, localOnly: false);
    }
    // Saved copies stay listed when offline or removed on the server.
    for (final e in store.entries) {
      byId.putIfAbsent(e.id, () => (track: e.track, localOnly: true));
    }
    final all = byId.values.toList();
    return _deviceOnly ? all.where((t) => store.has(t.track.id)).toList() : all;
  }

  void _toast(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _error(Object e) {
    final code = e is OfflineException ? e.code : '';
    return switch (code) {
      'full' => s.tr('dl_error_full'),
      'offline' => s.tr('dl_error_offline'),
      _ => s.tr('dl_error_failed'),
    };
  }

  Future<void> _save(OfflineTrack t) async {
    try {
      await _store!.save(t);
      _toast(s.tr('dl_saved_toast', {'title': t.title}));
    } catch (e) {
      _toast(_error(e));
    }
  }

  Future<void> _saveAll(List<OfflineTrack> tracks) async {
    for (final t in tracks) {
      try {
        await _store!.save(t);
      } catch (e) {
        _toast(_error(e));
        if (e is OfflineException && e.code == 'full') break;
      }
    }
  }

  Future<void> _play(OfflineTrack t, {required bool localOnly}) async {
    final store = _store!;
    final audio = _audio;
    if (audio == null) return;
    if (audio.localTrackId.value == t.id) {
      if (audio.playbackState.value.playing) {
        await audio.pause();
      } else {
        await audio.play();
      }
      return;
    }
    final file = store.fileFor(t.id);
    if (file == null && (localOnly || _offline)) {
      _toast(s.tr('dl_not_on_device'));
      return;
    }
    try {
      await audio.playOwnTrack(
        id: t.id,
        title: t.title,
        artist: t.artist,
        filePath: file?.path,
        url: file == null ? widget.api.offlineAudioUri(t.id) : null,
        headers: widget.api.authHeaders,
      );
      if (file != null) {
        unawaited(store.touch(t.id));
      } else {
        // Automatic cache in the background; skipped when the settings say no.
        unawaited(store.save(t, pinned: false).catchError((_) => null));
      }
    } catch (_) {
      _toast(s.tr('dl_play_failed'));
    }
  }

  String _titleOf(String id) {
    for (final t in _remote ?? const <OfflineTrack>[]) {
      if (t.id == id) return t.title;
    }
    return _store?.entry(id)?.title ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final store = _store;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.tr('dl_title')),
        actions: [
          if (_offline)
            Padding(
              padding: const EdgeInsets.only(right: Space.md),
              child: Chip(
                avatar: const Icon(Icons.cloud_off_rounded, size: 18),
                label: Text(s.tr('dl_offline')),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _audio == null
          ? null
          : _NowPlayingBar(audio: _audio!, strings: s, titleOf: _titleOf),
      body: store == null
          ? const Center(child: CircularProgressIndicator())
          : ValueListenableBuilder<Map<String, double>>(
              valueListenable: store.progress,
              builder: (context, progress, _) {
                final tracks = _tracks(store);
                final usage = store.usage;
                final limit = store.settings.limitBytes;
                final saveable = tracks
                    .where((t) => !t.localOnly && !store.isPinned(t.track.id))
                    .map((t) => t.track)
                    .toList();
                final bottom = MediaQuery.paddingOf(context).bottom;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: EdgeInsets.only(bottom: Space.xl + bottom),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.lg,
                          Space.sm,
                          Space.lg,
                          0,
                        ),
                        child: _UsageBar(
                          saved: usage.saved,
                          cached: usage.cached,
                          limit: limit,
                          color: cs.primary,
                          cachedColor: cs.tertiary,
                          track: cs.surfaceContainerHighest,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.lg,
                          Space.sm,
                          Space.lg,
                          0,
                        ),
                        child: Text(
                          s.tr('dl_usage', {
                            'used': formatBytes(usage.total, de: s.isDe, ru: s.isRu),
                            'limit': formatBytes(limit, de: s.isDe, ru: s.isRu),
                            'saved': formatBytes(usage.saved, de: s.isDe, ru: s.isRu),
                            'cached': formatBytes(usage.cached, de: s.isDe, ru: s.isRu),
                          }),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Space.lg,
                          Space.md,
                          Space.lg,
                          Space.xs,
                        ),
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: Text(s.tr('filter_all')),
                              selected: !_deviceOnly,
                              onSelected: (_) =>
                                  setState(() => _deviceOnly = false),
                            ),
                            const SizedBox(width: Space.sm),
                            ChoiceChip(
                              label: Text(s.tr('dl_on_device')),
                              selected: _deviceOnly,
                              onSelected: (_) =>
                                  setState(() => _deviceOnly = true),
                            ),
                            const Spacer(),
                            if (!_offline && saveable.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => _saveAll(saveable),
                                icon: const Icon(Icons.download_rounded),
                                label: Text(s.tr('dl_save_all')),
                              ),
                          ],
                        ),
                      ),
                      if (_remote == null)
                        const Padding(
                          padding: EdgeInsets.all(Space.xl),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      if (_failed && !_offline)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Space.lg,
                            vertical: Space.sm,
                          ),
                          child: Text(
                            s.tr('dl_library_failed'),
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        ),
                      if (_remote != null && tracks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(Space.xl),
                          child: Text(
                            s.tr(_deviceOnly ? 'dl_empty_device' : 'dl_empty'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      for (final item in tracks)
                        _row(
                          context,
                          store,
                          item.track,
                          item.localOnly,
                          progress[item.track.id],
                        ),
                      const Divider(height: Space.xl),
                      _settings(context, store),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _row(
    BuildContext context,
    OfflineStore store,
    OfflineTrack t,
    bool localOnly,
    double? progress,
  ) {
    final cs = Theme.of(context).colorScheme;
    final e = store.entry(t.id);
    final unavailable = e == null && (localOnly || _offline);
    final state = e == null
        ? null
        : s.tr(e.pinned ? 'dl_state_saved' : 'dl_state_cached');
    final sub = [
      if (t.artist.isNotEmpty) t.artist,
      formatBytes(t.sizeBytes, de: s.isDe, ru: s.isRu),
      ?state,
    ].join(' · ');
    final audio = _audio;
    final Widget trailing;
    if (progress != null) {
      trailing = SizedBox.square(
        dimension: 28,
        child: CircularProgressIndicator(
          value: progress > 0 ? progress.clamp(0.0, 1.0) : null,
          strokeWidth: 2.5,
          semanticsLabel: s.tr('dl_downloading'),
        ),
      );
    } else if (e?.pinned ?? false) {
      trailing = IconButton(
        tooltip: s.tr('dl_remove', {'title': t.title}),
        icon: Icon(Icons.download_done_rounded, color: cs.primary),
        onPressed: () => store.remove(t.id),
      );
    } else if (!localOnly && !_offline) {
      trailing = IconButton(
        tooltip: s.tr('dl_save', {'title': t.title}),
        icon: const Icon(Icons.download_rounded),
        onPressed: () => _save(t),
      );
    } else if (e != null) {
      trailing = IconButton(
        tooltip: s.tr('dl_remove', {'title': t.title}),
        icon: const Icon(Icons.delete_outline_rounded),
        onPressed: () => store.remove(t.id),
      );
    } else {
      trailing = const SizedBox.shrink();
    }
    final leading = audio == null
        ? const Icon(Icons.music_note_rounded)
        : ValueListenableBuilder<String?>(
            valueListenable: audio.localTrackId,
            builder: (_, id, _) => Icon(
              id == t.id ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
              color: id == t.id ? cs.primary : null,
            ),
          );
    return Opacity(
      opacity: unavailable ? 0.5 : 1,
      child: ListTile(
        leading: leading,
        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: trailing,
        enabled: !unavailable,
        onTap: () {
          tapHaptic();
          _play(t, localOnly: localOnly);
        },
      ),
    );
  }

  Widget _settings(BuildContext context, OfflineStore store) {
    final theme = Theme.of(context);
    final st = store.settings;
    final usage = store.usage;
    final idx = offlineLimitSteps
        .indexOf(st.limitBytes)
        .clamp(0, offlineLimitSteps.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.xs),
          child: Semantics(
            header: true,
            child: Text(
              s.tr('dl_settings'),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        SwitchListTile(
          title: Text(s.tr('dl_auto_cache')),
          subtitle: Text(s.tr('dl_auto_cache_sub')),
          value: st.autoCache,
          onChanged: (v) => store.updateSettings(st.copyWith(autoCache: v)),
        ),
        SwitchListTile(
          title: Text(s.tr('dl_wifi_only')),
          subtitle: Text(s.tr('dl_wifi_only_sub')),
          value: st.wifiOnly,
          onChanged: (v) => store.updateSettings(st.copyWith(wifiOnly: v)),
        ),
        ListTile(
          title: Text(
            s.tr('dl_limit', {'limit': formatBytes(st.limitBytes, de: s.isDe, ru: s.isRu)}),
          ),
          subtitle: Slider(
            value: idx.toDouble(),
            min: 0,
            max: (offlineLimitSteps.length - 1).toDouble(),
            divisions: offlineLimitSteps.length - 1,
            label: formatBytes(st.limitBytes, de: s.isDe, ru: s.isRu),
            onChanged: (v) => store.updateSettings(
              st.copyWith(limitBytes: offlineLimitSteps[v.round()]),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.cleaning_services_outlined),
          title: Text(s.tr('dl_clear_cache')),
          enabled: usage.cached > 0,
          onTap: () => store.clear(),
        ),
        ListTile(
          leading: Icon(
            Icons.delete_outline_rounded,
            color: theme.colorScheme.error,
          ),
          title: Text(
            s.tr('dl_remove_all'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
          enabled: usage.count > 0,
          onTap: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(s.tr('dl_remove_all_confirm')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: Text(s.tr('cancel')),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: Text(s.tr('confirm')),
                  ),
                ],
              ),
            );
            if (ok == true) {
              await _audio?.stopOwnTrack();
              await store.clear(onlyCached: false);
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
          child: Text(
            s.tr('dl_policy'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Title, play/pause and stop for the own track playing on this phone.
class _NowPlayingBar extends StatelessWidget {
  const _NowPlayingBar({
    required this.audio,
    required this.strings,
    required this.titleOf,
  });

  final MusicAudioHandler audio;
  final AppStrings strings;
  final String Function(String id) titleOf;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<String?>(
      valueListenable: audio.localTrackId,
      builder: (context, id, _) {
        if (id == null) return const SizedBox.shrink();
        return Material(
          color: cs.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: StreamBuilder(
              stream: audio.playbackState,
              builder: (context, snap) {
                final playing = snap.data?.playing ?? false;
                return ListTile(
                  leading: Icon(Icons.graphic_eq_rounded, color: cs.primary),
                  title: Text(
                    titleOf(id),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: strings.tr(playing ? 'pause' : 'play'),
                        icon: Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        onPressed: () => playing ? audio.pause() : audio.play(),
                      ),
                      IconButton(
                        tooltip: strings.tr('dl_stop'),
                        icon: const Icon(Icons.stop_rounded),
                        onPressed: audio.stopOwnTrack,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({
    required this.saved,
    required this.cached,
    required this.limit,
    required this.color,
    required this.cachedColor,
    required this.track,
  });

  final int saved;
  final int cached;
  final int limit;
  final Color color;
  final Color cachedColor;
  final Color track;

  @override
  Widget build(BuildContext context) {
    double frac(int v) => limit <= 0 ? 0 : (v / limit).clamp(0.0, 1.0);
    final a = frac(saved), b = frac(cached).clamp(0.0, 1.0 - a);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          children: [
            if (a > 0)
              Expanded(
                flex: (a * 1000).round().clamp(1, 1000),
                child: ColoredBox(color: color),
              ),
            if (b > 0)
              Expanded(
                flex: (b * 1000).round().clamp(1, 1000),
                child: ColoredBox(color: cachedColor),
              ),
            if (1 - a - b > 0.001)
              Expanded(
                flex: ((1 - a - b) * 1000).round().clamp(1, 1000),
                child: ColoredBox(color: track),
              ),
          ],
        ),
      ),
    );
  }
}
