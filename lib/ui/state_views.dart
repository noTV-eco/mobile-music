import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';

import '../api/music_api.dart';
import '../l10n/app_strings.dart';
import '../theme.dart';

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

/// Centered icon, title, message and optional action. Used for empty and
/// error states.
class StatusView extends StatelessWidget {
  const StatusView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
    this.scrollable = true,
  });

  /// Standard error state with a retry button.
  factory StatusView.error({
    Key? key,
    required AppStrings strings,
    String? message,
    VoidCallback? onRetry,
    bool compact = false,
    bool scrollable = true,
  }) => StatusView(
    key: key,
    icon: Icons.cloud_off_rounded,
    title: strings.tr('error_title'),
    message: message ?? strings.tr('error_load_failed'),
    actionLabel: onRetry == null ? null : strings.tr('retry'),
    onAction: onRetry,
    compact: compact,
    scrollable: scrollable,
  );

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  /// When false the view sizes to its content (for use inside slivers/lists).
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: M3eShapeAvatar(
            spec: M3eShapeSpec.cookie9,
            size: compact ? 64 : 88,
            background: cs.secondaryContainer,
            child: Icon(
              icon,
              size: compact ? 28 : 36,
              color: cs.onSecondaryContainer,
            ),
          ),
        ),
        SizedBox(height: compact ? Space.md : Space.lg),
        Text(
          title,
          textAlign: TextAlign.center,
          style: compact
              ? theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                )
              : theme.textTheme.titleLarge,
        ),
        if (message != null && message!.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Text(
            message!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: Space.xl),
          FilledButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    );
    final padded = Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: content,
      ),
    );
    if (!scrollable) return Center(child: padded);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Scrollable so it never overflows in landscape / large text, and so
        // RefreshIndicator can be pulled on an empty list.
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.hasBoundedHeight
                  ? (constraints.maxHeight -
                            MediaQuery.paddingOf(context).bottom)
                        .clamp(0.0, double.infinity)
                  : 0,
              minWidth: constraints.hasBoundedWidth ? constraints.maxWidth : 0,
            ),
            child: Center(child: padded),
          ),
        );
      },
    );
  }
}

/// Wraps static placeholder blocks (no shimmer) and hides them from
/// screen readers.
class SkeletonPulse extends StatelessWidget {
  const SkeletonPulse({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: child);
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = Radii.thumb,
    this.circle = false,
  });
  final double? width;
  final double? height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(radius),
    ),
  );
}

/// Skeleton matching the artwork card grid.
class SkeletonGrid extends StatelessWidget {
  const SkeletonGrid({super.key, this.count = 8, this.shrinkWrap = false});
  final int count;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => SkeletonPulse(
    child: GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(Space.lg),
      gridDelegate: trackGridDelegate(MediaQuery.textScalerOf(context)),
      itemCount: count,
      itemBuilder: (_, _) => const _SkeletonCard(),
    ),
  );
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) => const SizedBox(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(aspectRatio: 1, child: SkeletonBox(radius: Radii.cover)),
        SizedBox(height: Space.md),
        FractionallySizedBox(widthFactor: 0.8, child: SkeletonBox(height: 12)),
        SizedBox(height: Space.sm),
        FractionallySizedBox(widthFactor: 0.5, child: SkeletonBox(height: 10)),
      ],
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
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.sm,
        ),
        child: Row(
          children: [
            const SkeletonBox(width: 48, height: 48),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FractionallySizedBox(
                    widthFactor: 0.55 + (i % 3) * 0.12,
                    child: const SkeletonBox(height: 12),
                  ),
                  const SizedBox(height: Space.sm),
                  FractionallySizedBox(
                    widthFactor: 0.3 + (i % 2) * 0.1,
                    child: const SkeletonBox(height: 10),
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

/// Label area under a grid cover (title + artist), following the text scale
/// so 2x text never overflows the card.
double coverLabelExtent(TextScaler scaler) =>
    Space.sm +
    scaler.scale(14) * 1.35 +
    Space.xxs +
    scaler.scale(12) * 1.4 +
    Space.sm;

/// Columns and row stride of the cover grid at [width]. The library uses a
/// smaller [maxTileWidth] for a denser grid.
({int columns, double tile, double stride}) coverGridMetrics(
  double width,
  TextScaler scaler, {
  double maxTileWidth = 200,
}) {
  const spacing = Space.md;
  final columns = ((width + spacing) / (maxTileWidth + spacing)).ceil().clamp(
    2,
    12,
  );
  final tile = (width - spacing * (columns - 1)) / columns;
  return (
    columns: columns,
    tile: tile,
    stride: tile + coverLabelExtent(scaler) + Space.sm,
  );
}

/// Grid layout shared by the home/library/search grids and their skeleton.
SliverGridDelegate trackGridDelegate(
  TextScaler scaler, {
  double maxTileWidth = 200,
}) => _ArtworkGridDelegate(scaler: scaler, maxTileWidth: maxTileWidth);

class _ArtworkGridDelegate extends SliverGridDelegate {
  const _ArtworkGridDelegate({
    required this.scaler,
    required this.maxTileWidth,
  });
  final TextScaler scaler;
  final double maxTileWidth;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final m = coverGridMetrics(
      constraints.crossAxisExtent,
      scaler,
      maxTileWidth: maxTileWidth,
    );
    return SliverGridRegularTileLayout(
      crossAxisCount: m.columns,
      mainAxisStride: m.stride,
      crossAxisStride: m.tile + Space.md,
      childMainAxisExtent: m.tile + coverLabelExtent(scaler),
      childCrossAxisExtent: m.tile,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(_ArtworkGridDelegate oldDelegate) =>
      oldDelegate.scaler != scaler || oldDelegate.maxTileWidth != maxTileWidth;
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
