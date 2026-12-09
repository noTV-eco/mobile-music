import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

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

/// Centered illustration + title + message + optional action. Used for empty
/// and error states. The glyph sits on a soft brand-gradient disc with a halo.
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
    actionIcon: Icons.refresh_rounded,
    onAction: onRetry,
    compact: compact,
    scrollable: scrollable,
  );

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final bool compact;

  /// When false the view sizes to its content (for use inside slivers/lists).
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final disc = compact ? 64.0 : 96.0;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: disc + 24,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Halo
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        cs.primary.withValues(alpha: 0.18),
                        cs.primary.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                Container(
                  width: disc,
                  height: disc,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Ember.coral.withValues(alpha: 0.22),
                        Ember.magenta.withValues(alpha: 0.22),
                      ],
                    ),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.25),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(icon, size: disc * 0.44, color: cs.primary),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: compact ? Space.sm : Space.md),
        Text(
          title,
          textAlign: TextAlign.center,
          style: compact
              ? theme.textTheme.titleMedium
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
          FilledButton.icon(
            onPressed: onAction,
            icon: Icon(actionIcon ?? Icons.arrow_forward_rounded),
            label: Text(actionLabel!),
          ),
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

/// Shimmer for skeleton placeholders: one controller sweeps a soft highlight
/// across every [SkeletonBox] below it.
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
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highlight = dark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.75);
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Colors.transparent, highlight, Colors.transparent],
            stops: const [0.3, 0.5, 0.7],
            transform: _SweepTransform(_c.value),
          ).createShader(rect),
          child: child,
        ),
      ),
    );
  }
}

class _SweepTransform extends GradientTransform {
  const _SweepTransform(this.t);
  final double t;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2 - 1) * 1.2, 0, 0);
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height,
    this.radius = Radii.xs,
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
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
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
  const _SkeletonCard({this.width});
  final double? width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(aspectRatio: 1, child: SkeletonBox(radius: Radii.lg)),
        SizedBox(height: Space.md),
        FractionallySizedBox(widthFactor: 0.8, child: SkeletonBox(height: 12)),
        SizedBox(height: Space.sm),
        FractionallySizedBox(widthFactor: 0.5, child: SkeletonBox(height: 10)),
      ],
    ),
  );
}

/// Skeleton for the home screen: a header line plus horizontal shelves.
class SkeletonShelves extends StatelessWidget {
  const SkeletonShelves({super.key, this.shelves = 3});
  final int shelves;

  @override
  Widget build(BuildContext context) => SkeletonPulse(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var s = 0; s < shelves; s++) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              Space.xl,
              Space.lg,
              Space.md,
            ),
            child: SkeletonBox(width: 160, height: 20, radius: Radii.xs),
          ),
          SizedBox(
            height: 210,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(width: Space.md),
              itemBuilder: (_, _) => const _SkeletonCard(width: 150),
            ),
          ),
        ],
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
            const SkeletonBox(width: 52, height: 52, radius: Radii.sm),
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

/// Grid layout shared by the browse/library/search grids and their skeleton:
/// square artwork plus a label area whose height follows the text scale, so
/// 2x text never overflows the card.
SliverGridDelegate trackGridDelegate(TextScaler scaler) => _ArtworkGridDelegate(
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
