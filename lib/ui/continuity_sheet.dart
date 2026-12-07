import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../services/continuity_service.dart';

Future<void> showContinuitySheet({
  required BuildContext context,
  required ContinuityService continuity,
  required AppStrings strings,
  required AppleState currentState,
  required Future<void> Function(ContinuitySession target) onHandOff,
  required Future<void> Function(ContinuitySession remote) onTakeOver,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _ContinuitySheetBody(
      continuity: continuity,
      strings: strings,
      currentState: currentState,
      onHandOff: onHandOff,
      onTakeOver: onTakeOver,
    ),
  );
}

class _ContinuitySheetBody extends StatefulWidget {
  const _ContinuitySheetBody({
    required this.continuity,
    required this.strings,
    required this.currentState,
    required this.onHandOff,
    required this.onTakeOver,
  });

  final ContinuityService continuity;
  final AppStrings strings;
  final AppleState currentState;
  final Future<void> Function(ContinuitySession target) onHandOff;
  final Future<void> Function(ContinuitySession remote) onTakeOver;

  @override
  State<_ContinuitySheetBody> createState() => _ContinuitySheetBodyState();
}

class _ContinuitySheetBodyState extends State<_ContinuitySheetBody> {
  List<ContinuitySession> _sessions = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.continuity.fetchOtherSessions();
      if (mounted) setState(() => _sessions = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  IconData _deviceIcon(String kind) {
    switch (kind) {
      case 'tv':
        return Icons.tv_rounded;
      case 'phone':
        return Icons.smartphone_rounded;
      default:
        return Icons.computer_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final canHandOff = widget.currentState.hasSong;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.devices_rounded),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.tr('household_devices'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: s.tr('refresh'),
                  onPressed: _loading || _busy ? null : _load,
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    Icon(
                      Icons.devices_other_rounded,
                      size: 42,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.tr('no_devices_online'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _sessions.length,
                  itemBuilder: (_, i) {
                    final dev = _sessions[i];
                    final statusText = !dev.online
                        ? s.tr('device_offline')
                        : dev.title.isNotEmpty
                        ? '${dev.title}${dev.artist.isNotEmpty ? ' · ${dev.artist}' : ''}${dev.snapshot?.paused == true ? ' (${s.tr('device_paused')})' : ''}'
                        : s.tr('device_idle');
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(_deviceIcon(dev.kind)),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dev.deviceName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        statusText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: dev.online
                                        ? Colors.green
                                        : Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                            if (dev.online) ...[
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (dev.snapshot != null &&
                                      dev.snapshot!.mediaType == 'music')
                                    OutlinedButton(
                                      onPressed: _busy
                                          ? null
                                          : () async {
                                              setState(() => _busy = true);
                                              try {
                                                await widget.onTakeOver(dev);
                                                if (context.mounted) {
                                                  Navigator.of(context).pop();
                                                }
                                              } finally {
                                                if (mounted) {
                                                  setState(() => _busy = false);
                                                }
                                              }
                                            },
                                      child: Text(s.tr('take_over')),
                                    ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    onPressed: (_busy || !canHandOff)
                                        ? null
                                        : () async {
                                            setState(() => _busy = true);
                                            try {
                                              await widget.onHandOff(dev);
                                              if (context.mounted) {
                                                Navigator.of(context).pop();
                                              }
                                            } finally {
                                              if (mounted) {
                                                setState(() => _busy = false);
                                              }
                                            }
                                          },
                                    child: Text(s.tr('hand_off_here')),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
