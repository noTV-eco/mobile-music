import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../services/continuity_service.dart';
import '../theme.dart';
import 'state_views.dart';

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
    useSafeArea: true,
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
  bool _loading = false;
  bool _busy = false;
  String? _error;
  String? _failedDevice;
  String? _transferError;

  Future<void> _transfer(
    ContinuitySession device,
    Future<void> Function(ContinuitySession) action,
  ) async {
    if (_busy || _loading) return;
    setState(() {
      _busy = true;
      _failedDevice = null;
    });
    try {
      await action(device);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _failedDevice = device.deviceId;
        _transferError = friendlyError(widget.strings, error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy || _loading) return;
    setState(() {
      _failedDevice = null;
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.continuity.fetchOtherSessions();
      if (mounted) setState(() => _sessions = list);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(widget.strings, e));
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
    final canHandOff = widget.currentState.bestSongId.isNotEmpty ||
        _sessions.any((s) => s.snapshot?.mediaType == 'music');

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 20),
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
            const SizedBox(height: 8),
            if (_loading)
              const ExcludeSemantics(
                child: SkeletonList(count: 2, shrinkWrap: true),
              )
            else if (_error != null)
              StatusView.error(
                strings: s,
                message: _error,
                onRetry: _load,
                compact: true,
                scrollable: false,
              )
            else if (_sessions.isEmpty)
              StatusView(
                icon: Icons.devices_other_rounded,
                title: s.tr('household_devices'),
                message: s.tr('no_devices_online'),
                actionLabel: s.tr('refresh'),
                onAction: _load,
                compact: true,
                scrollable: false,
              )
            else
              for (final device in _sessions)
                _deviceCard(context, device, canHandOff),
          ],
        ),
      ),
    );
  }

  Widget _deviceCard(
    BuildContext context,
    ContinuitySession dev,
    bool canHandOff,
  ) {
    final s = widget.strings;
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dev.deviceName,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        statusText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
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
                        ? NoemtTheme.success
                        : Theme.of(context).colorScheme.outline,
                  ),
                ),
              ],
            ),
            if (dev.online) ...[
              const SizedBox(height: 10),
              if (_failedDevice == dev.deviceId)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _transferError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    if (dev.snapshot?.mediaType == 'music')
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => _transfer(dev, widget.onTakeOver),
                        child: Text(
                          s.tr('take_over'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    FilledButton(
                      onPressed: _busy || !canHandOff ||
                              dev.snapshot?.sourceDeviceId == dev.deviceId
                          ? null
                          : () => _transfer(dev, widget.onHandOff),
                      child: Text(
                        s.tr('hand_off_here'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
