import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../theme.dart';

/// Formats seconds as m:ss (or h:mm:ss). Negative/NaN values become 0:00.
String formatDuration(double seconds) {
  if (seconds.isNaN || seconds.isInfinite || seconds < 0) seconds = 0;
  final total = seconds.floor();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// Maps an exception to a friendly, translated message (never raw exception text).
String friendlyError(AppStrings s, Object error) {
  if (error is UnauthorizedException) return s.tr('signed_out_expired');
  if (error is SocketException ||
      error is http.ClientException ||
      error is TimeoutException) {
    return s.tr('network_error');
  }
  return s.tr('error_action_failed');
}

/// Light haptic tick used for transport controls and toggles.
void tapHaptic() => HapticFeedback.selectionClick();

/// Slightly stronger haptic for primary actions (play/pause).
void primaryHaptic() => HapticFeedback.lightImpact();

/// Centered icon + title + message + optional action. Used for empty and error states.
class StatusView extends StatelessWidget {
  const StatusView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.compact = false,
  });

  /// Standard error state with a retry button.
  factory StatusView.error({
    Key? key,
    required AppStrings strings,
    String? message,
    VoidCallback? onRetry,
    bool compact = false,
  }) => StatusView(
    key: key,
    icon: Icons.cloud_off_rounded,
    title: strings.tr('error_title'),
    message: message ?? strings.tr('error_load_failed'),
    actionLabel: onRetry == null ? null : strings.tr('retry'),
    actionIcon: Icons.refresh_rounded,
    onAction: onRetry,
    compact: compact,
  );

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 56 : 72,
          height: compact ? 56 : 72,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: compact ? 28 : 36, color: cs.primary),
        ),
        const SizedBox(height: Space.lg),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        if (message != null && message!.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          Text(
            message!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: Space.lg),
          FilledButton.tonalIcon(
            onPressed: onAction,
            icon: Icon(actionIcon ?? Icons.arrow_forward_rounded),
            label: Text(actionLabel!),
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final padded = Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: content,
          ),
        );
        // Scrollable so it never overflows in landscape / large text, and so
        // RefreshIndicator can be pulled on an empty list.
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
              minWidth: constraints.hasBoundedWidth ? constraints.maxWidth : 0,
            ),
            child: Center(child: padded),
          ),
        );
      },
    );
  }
}

/// Gently pulsing placeholder block. All blocks below one [SkeletonPulse]
/// share a single animation controller.
class SkeletonPulse extends StatefulWidget {
  const SkeletonPulse({super.key, required this.child});
  final Widget child;

  @override
  State<SkeletonPulse> createState() => _SkeletonPulseState();
}

class _SkeletonPulseState extends State<SkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.45, end: 1.0).animate(
      CurvedAnimation(parent: _c, curve: Curves.easeInOut),
    ),
    child: widget.child,
  );
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = Radii.xs,
  });
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Skeleton matching the artwork card grid.
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({super.key, this.count = 8});
  final int count;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SkeletonPulse(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(Space.lg),
        gridDelegate: trackGridDelegate(MediaQuery.textScalerOf(context)),
        itemCount: count,
        itemBuilder: (_, _) => const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(aspectRatio: 1, child: SkeletonBox(radius: Radii.md)),
            SizedBox(height: Space.md),
            FractionallySizedBox(widthFactor: 0.8, child: SkeletonBox(height: 12)),
            SizedBox(height: Space.sm),
            FractionallySizedBox(widthFactor: 0.5, child: SkeletonBox(height: 10)),
          ],
        ),
      ),
    ),
  );
}

/// Skeleton matching a list of tracks (artwork + two lines).
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 8, this.shrinkWrap = false});
  final int count;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => SkeletonPulse(
    child: ListView.builder(
      shrinkWrap: shrinkWrap,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      itemCount: count,
      itemBuilder: (_, _) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
        child: Row(
          children: [
            SkeletonBox(width: 48, height: 48, radius: Radii.sm),
            SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FractionallySizedBox(
                    widthFactor: 0.7,
                    child: SkeletonBox(height: 12),
                  ),
                  SizedBox(height: Space.sm),
                  FractionallySizedBox(
                    widthFactor: 0.4,
                    child: SkeletonBox(height: 10),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Grid layout shared by the browse/library/search grids and their skeleton:
/// square artwork plus a label area whose height follows the text scale, so
/// 2x text never overflows the card.
SliverGridDelegate trackGridDelegate(TextScaler scaler) =>
    _ArtworkGridDelegate(
      labelExtent:
          Space.md +
          scaler.scale(14) * 1.5 +
          Space.xxs +
          scaler.scale(12) * 1.5 +
          Space.sm,
    );

class _ArtworkGridDelegate extends SliverGridDelegate {
  const _ArtworkGridDelegate({required this.labelExtent});
  final double labelExtent;
  static const double maxTileWidth = 200;
  static const double spacing = Space.md;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    final columns = ((width + spacing) / (maxTileWidth + spacing)).ceil().clamp(
      2,
      12,
    );
    final tile = (width - spacing * (columns - 1)) / columns;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: tile + labelExtent + Space.sm,
      crossAxisStride: tile + spacing,
      childMainAxisExtent: tile + labelExtent,
      childCrossAxisExtent: tile,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(_ArtworkGridDelegate oldDelegate) =>
      oldDelegate.labelExtent != labelExtent;
}

/// Asks for confirmation before a destructive action. Returns true on confirm.
Future<bool> confirmAction(
  BuildContext context, {
  required AppStrings strings,
  required String title,
  String? message,
  String? confirmLabel,
  bool destructive = true,
}) async {
  final cs = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(strings.tr('cancel')),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: cs.error,
                  foregroundColor: cs.onError,
                )
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel ?? strings.tr('confirm')),
        ),
      ],
    ),
  );
  return ok == true;
}
