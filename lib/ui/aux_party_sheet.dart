import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../services/sse_client.dart';
import '../theme.dart';
import 'artwork_image.dart';
import 'state_views.dart';

Future<void> showAuxPartySheet({
  required BuildContext context,
  required MusicApi api,
  required AppStrings strings,
  required void Function(String message) onToast,
  AuxSession? initialSession,
  void Function(AuxSession? session)? onSessionChanged,
  bool enableSse = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (_, scrollCtrl) => _AuxPartySheetBody(
        api: api,
        strings: strings,
        scrollController: scrollCtrl,
        initialSession: initialSession,
        onSessionChanged: onSessionChanged,
        onToast: onToast,
        enableSse: enableSse,
      ),
    ),
  );
}

class _AuxPartySheetBody extends StatefulWidget {
  const _AuxPartySheetBody({
    required this.api,
    required this.strings,
    required this.scrollController,
    required this.onToast,
    this.initialSession,
    this.onSessionChanged,
    this.enableSse = true,
  });

  final MusicApi api;
  final AppStrings strings;
  final ScrollController scrollController;
  final AuxSession? initialSession;
  final void Function(AuxSession? session)? onSessionChanged;
  final void Function(String message) onToast;
  final bool enableSse;

  @override
  State<_AuxPartySheetBody> createState() => _AuxPartySheetBodyState();
}

class _AuxPartySheetBodyState extends State<_AuxPartySheetBody> {
  AuxSession? _session;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  SseSubscription? _sse;

  @override
  void initState() {
    super.initState();
    _session = widget.initialSession;
    _loading = widget.initialSession == null;
    _refresh();
    if (widget.enableSse) {
      _sse = SseSubscription(
        uriProvider: widget.api.auxStreamUri,
        headersProvider: () => widget.api.authHeaders,
        onEvent: _handleSse,
      )..start();
    }
  }

  @override
  void dispose() {
    _sse?.dispose();
    super.dispose();
  }

  void _setSession(AuxSession? s) {
    if (!mounted) return;
    setState(() => _session = s);
    widget.onSessionChanged?.call(s);
  }

  void _handleSse(SseEvent ev) {
    if (!mounted) return;
    try {
      final data = jsonDecode(ev.data);
      if (data is! Map<String, dynamic>) return;
      if (ev.event == 'session') {
        if (data['active'] == true && data['session'] is Map<String, dynamic>) {
          _setSession(
            AuxSession.fromJson(data['session'] as Map<String, dynamic>),
          );
        } else {
          _setSession(null);
        }
      } else if (ev.event == 'queue' &&
          _session != null &&
          data['queue'] is List) {
        final q =
            (data['queue'] as List)
                .whereType<Map<String, dynamic>>()
                .map(AuxQueueItem.fromJson)
                .toList()
              ..sort((a, b) {
                final dv = b.votes.compareTo(a.votes);
                return dv != 0 ? dv : a.addedAt.compareTo(b.addedAt);
              });
        _setSession(_session!.copyWith(queue: q));
      } else if (ev.event == 'reaction' && _session != null) {
        final r = AuxReaction.fromJson(data);
        final list = [
          ..._session!.recentReactions.where((x) => x.id != r.id),
          r,
        ];
        _setSession(
          _session!.copyWith(
            recentReactions: list.length > 12
                ? list.sublist(list.length - 12)
                : list,
          ),
        );
      } else if (ev.event == 'session_closed') {
        _setSession(null);
      }
    } catch (_) {}
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await widget.api.getAuxSession();
      _setSession(s);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(widget.strings, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<AuxSession?> Function() fn, [String? okMsg]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await fn();
      _setSession(next);
      if (okMsg != null && okMsg.isNotEmpty) {
        widget.onToast(okMsg);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = friendlyError(widget.strings, e));
        widget.onToast(friendlyError(widget.strings, e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final sess = _session;
    final cs = Theme.of(context).colorScheme;

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
      children: [
        Row(
          children: [
            Icon(Icons.podcasts_rounded, color: cs.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                s.tr('aux_title'),
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (sess != null)
              Chip(
                label: Text(
                  sess.isPaused
                      ? s.tr('aux_paused_badge')
                      : s.tr('aux_active_badge'),
                ),
                backgroundColor: sess.isPaused
                    ? NoemtTheme.warning.withValues(alpha: 0.18)
                    : NoemtTheme.success.withValues(alpha: 0.18),
                side: BorderSide.none,
              ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: s.tr('refresh'),
              onPressed: _busy ? null : _refresh,
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: Space.sm),
          Text(_error!, style: TextStyle(color: cs.error)),
        ],
        const SizedBox(height: 12),
        if (_loading && sess == null)
          const Padding(
            padding: EdgeInsets.all(Space.xxl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (sess == null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Icon(Icons.queue_music_rounded, size: 48, color: cs.primary),
                  const SizedBox(height: 12),
                  Text(
                    s.tr('aux_subtitle'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() => widget.api.startAuxSession()),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(s.tr('aux_start')),
                  ),
                ],
              ),
            ),
          )
        else ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    s.tr('aux_pin'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    sess.pin,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 6,
                    ),
                  ),
                  if (sess.remainingMinutes() > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      s.tr('aux_time_left', {'min': sess.remainingMinutes()}),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (sess.shareUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: Text(
                        sess.shareUrl.replaceFirst(RegExp(r'^https?://'), ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: sess.shareUrl),
                        );
                        widget.onToast(s.tr('aux_link_copied'));
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (sess.isPaused)
                        FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _run(widget.api.resumeAux),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(s.tr('aux_resume')),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _run(widget.api.pauseAux),
                          icon: const Icon(Icons.pause_rounded),
                          label: Text(s.tr('aux_pause')),
                        ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _run(() => widget.api.extendAux(60)),
                        icon: const Icon(Icons.more_time_rounded),
                        label: Text(s.tr('aux_extend')),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _run(widget.api.skipAuxTrack),
                        icon: const Icon(Icons.skip_next_rounded),
                        label: Text(s.tr('aux_skip')),
                      ),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          foregroundColor: cs.error,
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                                final ok = await confirmAction(
                                  context,
                                  strings: s,
                                  title: s.tr('aux_close_confirm_title'),
                                  message: s.tr('aux_close_confirm_body'),
                                  confirmLabel: s.tr('aux_close'),
                                );
                                if (ok) {
                                  await _run(
                                    widget.api.closeAux,
                                    s.tr('aux_party_closed'),
                                  );
                                }
                              },
                        icon: const Icon(Icons.close_rounded),
                        label: Text(s.tr('aux_close')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.tr('aux_guest_queue', {'count': sess.queue.length}),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (sess.queue.isNotEmpty)
                FilledButton.tonalIcon(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => widget.api.approveAuxTrack(),
                          s.tr('aux_queued_next'),
                        ),
                  icon: const Icon(Icons.queue_play_next_rounded, size: 18),
                  label: Text(s.tr('aux_approve_next')),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (sess.queue.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                s.tr('aux_queue_empty'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            )
          else
            ...sess.queue.map(
              (item) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: ArtworkImage(
                    url: item.sizedArtwork(96),
                    width: 44,
                    height: 44,
                    borderRadius: 8,
                  ),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      if (item.artist.isNotEmpty) item.artist,
                      if (item.addedByName.isNotEmpty)
                        s.tr('aux_added_by', {'name': item.addedByName}),
                      s.tr('aux_votes', {'count': item.votes}),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: s.tr('aux_approve_next'),
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        onPressed: _busy
                            ? null
                            : () => _run(
                                () => widget.api.approveAuxTrack(item.id),
                                s.tr('aux_queued_next'),
                              ),
                      ),
                      IconButton(
                        tooltip: s.tr('aux_remove'),
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: _busy
                            ? null
                            : () async {
                                final ok = await confirmAction(
                                  context,
                                  strings: s,
                                  title: s.tr('aux_remove_confirm_title'),
                                  message: item.title,
                                  confirmLabel: s.tr('aux_remove'),
                                );
                                if (ok) {
                                  await _run(
                                    () => widget.api.removeAuxTrack(item.id),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            s.tr('aux_guests', {'count': sess.activeGuests.length}),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (sess.activeGuests.isEmpty)
            Text(
              s.tr('aux_no_guests'),
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: sess.activeGuests
                  .map(
                    (g) => InputChip(
                      avatar: const Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                      ),
                      label: Text(g.nickname),
                      deleteButtonTooltipMessage: s.tr('aux_kick'),
                      onDeleted: _busy
                          ? null
                          : () async {
                              final ok = await confirmAction(
                                context,
                                strings: s,
                                title: s.tr('aux_kick_confirm_title', {
                                  'name': g.nickname,
                                }),
                                confirmLabel: s.tr('aux_kick'),
                              );
                              if (ok) {
                                await _run(
                                  () => widget.api.kickAuxGuest(g.guestId),
                                  s.tr('aux_guest_kicked'),
                                );
                              }
                            },
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 16),
          Text(
            s.tr('aux_reactions'),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (sess.recentReactions.isEmpty)
            Text(
              s.tr('aux_no_reactions'),
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: sess.recentReactions.reversed
                  .take(10)
                  .map(
                    (r) => Chip(
                      label: Text(
                        [
                          if (r.emoji.isNotEmpty) r.emoji,
                          if (r.text.isNotEmpty) r.text,
                          if (r.guestName.isNotEmpty) '· ${r.guestName}',
                        ].join(' '),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ],
    );
  }
}
