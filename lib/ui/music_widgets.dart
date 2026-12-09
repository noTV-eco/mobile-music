import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';

/// Icon used for a track kind (fallback artwork, chips).
IconData kindIcon(String kind) => switch (kind) {
  'album' => Icons.album_rounded,
  'playlist' => Icons.queue_music_rounded,
  'artist' => Icons.person_rounded,
  'station' => Icons.radio_rounded,
  _ => Icons.music_note_rounded,
};

/// Press feedback: content scales down slightly while touched.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.96,
    this.borderRadius,
    this.semanticLabel,
    this.longPressHint,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final BorderRadius? borderRadius;
  final String? semanticLabel;
  final String? longPressHint;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      onLongPressHint: widget.longPressHint,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? const Duration(milliseconds: 90) : Motion.medium,
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: widget.borderRadius,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            onTapDown: (_) => _set(true),
            onTapUp: (_) => _set(false),
            onTapCancel: () => _set(false),
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Staggered entrance: fades and lifts children in, delayed by [index].
/// Only the first build animates; later rebuilds are static.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.axis = Axis.vertical,
  });

  final Widget child;
  final int index;
  final Axis axis;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  // The stagger delay is folded into the curve (no timers), so tests and
  // pumpAndSettle see one continuous animation.
  late final int _delayMs = 35 * widget.index.clamp(0, 8);
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: Motion.slow.inMilliseconds + _delayMs),
  )..forward();
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: Interval(
      _delayMs / (Motion.slow.inMilliseconds + _delayMs),
      1,
      curve: Motion.emphasized,
    ),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _a,
    child: SlideTransition(
      position: Tween(
        begin: widget.axis == Axis.vertical
            ? const Offset(0, 0.06)
            : const Offset(0.08, 0),
        end: Offset.zero,
      ).animate(_a),
      child: widget.child,
    ),
  );
}

/// Shelf / section title with an optional trailing text action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(
      Space.lg,
      Space.xl,
      Space.sm,
      Space.sm,
    ),
  });

  final String title;
  final String? eyebrow;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (eyebrow != null)
                    Text(
                      eyebrow!.toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.primary,
                      ),
                    ),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                ],
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: cs.onSurfaceVariant,
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(actionLabel!),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Large page title used at the top of each tab.
class LargeTitle extends StatelessWidget {
  const LargeTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(
      Space.lg,
      Space.lg,
      Space.sm,
      Space.sm,
    ),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (subtitle != null)
                    Text(
                      subtitle!.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineLarge?.copyWith(
                      fontSize: 34,
                    ),
                  ),
                ],
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Text label height for cards, following the text scale so large text
/// never overflows fixed-height shelves.
double cardLabelExtent(TextScaler scaler) =>
    Space.md +
    scaler.scale(14) * 1.45 +
    Space.xxs +
    scaler.scale(12) * 1.45 +
    Space.xs;

/// Artwork card for shelves and grids: big rounded cover, title, subtitle.
class TrackCard extends StatelessWidget {
  const TrackCard({
    super.key,
    required this.track,
    required this.strings,
    required this.onTap,
    required this.onLongPress,
    this.showKind = true,
  });
  final MusicTrack track;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final bool showKind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = track;
    final kind = t.normalizedKind;
    final kindLabel = showKind && t.isCollection
        ? strings.tr('kind_$kind')
        : '';
    final subtitle = [
      if (kindLabel.isNotEmpty) kindLabel,
      if (t.artist.isNotEmpty && !t.isArtist) t.artist,
    ].join(' · ');
    final align = t.isArtist ? TextAlign.center : TextAlign.start;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      longPressHint: strings.tr('more_options'),
      borderRadius: BorderRadius.circular(Radii.lg),
      child: Column(
        crossAxisAlignment: t.isArtist
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, c) => DecoratedBox(
                decoration: BoxDecoration(
                  shape: t.isArtist ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: t.isArtist
                      ? null
                      : BorderRadius.circular(Radii.lg),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: theme.brightness == Brightness.dark
                            ? 0.28
                            : 0.10,
                      ),
                      blurRadius: 24,
                      spreadRadius: -4,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ArtworkImage(
                  url: t.sizedArtwork(400),
                  seed: t.title,
                  width: c.maxWidth,
                  height: c.maxWidth,
                  borderRadius: Radii.lg,
                  circular: t.isArtist,
                  fallbackIcon: kindIcon(kind),
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          Text(
            t.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.xxs),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// List row for songs: artwork (or track number), titles, duration, menu.
class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.strings,
    required this.onTap,
    required this.onMenu,
    this.number,
    this.showDuration = true,
    this.subtitle,
  });

  final MusicTrack track;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  /// When set, a track number replaces the artwork (album tracklists).
  final int? number;
  final bool showDuration;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = track;
    final sub = subtitle ?? t.artist;
    return InkWell(
      onTap: onTap,
      onLongPress: onMenu,
      borderRadius: BorderRadius.circular(Radii.md),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.xs,
          Space.sm,
        ),
        child: Row(
          children: [
            if (number != null)
              SizedBox(
                width: 36,
                child: Text(
                  '$number',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              )
            else
              ArtworkImage(
                url: t.sizedArtwork(120),
                seed: t.title,
                width: 52,
                height: 52,
                borderRadius: Radii.sm,
                circular: t.isArtist,
                fallbackIcon: kindIcon(t.normalizedKind),
              ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (t.explicit) ...[
                        const SizedBox(width: Space.xs),
                        const _ExplicitBadge(),
                      ],
                    ],
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (showDuration && t.durationSec > 0)
              Padding(
                padding: const EdgeInsets.only(left: Space.sm),
                child: Text(
                  formatDuration(t.durationSec),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            IconButton(
              tooltip: strings.tr('more_options'),
              icon: const Icon(Icons.more_horiz_rounded),
              color: cs.onSurfaceVariant,
              onPressed: onMenu,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExplicitBadge extends StatelessWidget {
  const _ExplicitBadge();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(
          color: cs.onSurfaceVariant.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          'E',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: 9,
            letterSpacing: 0,
            color: cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Horizontal single-choice pills with an animated filled selection.
class PillSegments<T> extends StatelessWidget {
  const PillSegments({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.iconOf,
    this.padding = const EdgeInsets.symmetric(horizontal: Space.lg),
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final IconData Function(T)? iconOf;
  final ValueChanged<T> onSelected;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final selectedBg = dark ? cs.onSurface : const Color(0xFF2A1A22);
    final selectedFg = dark ? const Color(0xFF1A0E14) : Colors.white;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (final v in values)
            Padding(
              padding: const EdgeInsets.only(right: Space.sm),
              child: Semantics(
                selected: v == selected,
                button: true,
                child: Material(
                  color: v == selected ? selectedBg : cs.surfaceContainerHigh,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: v == selected ? null : () => onSelected(v),
                    child: AnimatedContainer(
                      duration: Motion.medium,
                      curve: Motion.curve,
                      constraints: const BoxConstraints(minHeight: 40),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.lg,
                        vertical: Space.sm,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (iconOf != null) ...[
                            Icon(
                              iconOf!(v),
                              size: 18,
                              color: v == selected
                                  ? selectedFg
                                  : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: Space.xs + 2),
                          ],
                          Text(
                            labelOf(v),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: v == selected ? selectedFg : cs.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Frosted surface used for the floating dock and mini player.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = Radii.xl,
    this.tint,
    this.opacity,
    this.shadow = true,
  });

  final Widget child;
  final double radius;
  final Color? tint;
  final double? opacity;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final base = dark ? Ember.nightHigh : Colors.white;
    final fill = tint == null
        ? base.withValues(alpha: opacity ?? (dark ? 0.78 : 0.82))
        : Color.alphaBlend(
            tint!.withValues(alpha: dark ? 0.35 : 0.16),
            base,
          ).withValues(alpha: opacity ?? (dark ? 0.86 : 0.9));
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: (dark ? Colors.black : Ember.plum).withValues(
                    alpha: dark ? 0.4 : 0.08,
                  ),
                  blurRadius: 30,
                  spreadRadius: -6,
                  offset: const Offset(0, 12),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: shape,
              border: Border.all(
                color: (dark ? Colors.white : Ember.plum).withValues(
                  alpha: dark ? 0.08 : 0.06,
                ),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Primary call to action with the brand gradient.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.gradient = Ember.gradient,
    this.expand = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  final Gradient gradient;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onPressed != null && !busy;
    final scaled = MediaQuery.textScalerOf(context).scale(16) * 1.45 + 22;
    final height = scaled > 54 ? scaled : 54.0;
    final content = AnimatedSwitcher(
      duration: Motion.fast,
      child: busy
          ? const SizedBox.square(
              key: ValueKey('busy'),
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white,
              ),
            )
          : Row(
              key: ValueKey(label),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: Colors.white, size: 22),
                  const SizedBox(width: Space.sm),
                ],
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: busy ? label : null,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(Radii.pill),
        child: AnimatedOpacity(
          duration: Motion.fast,
          opacity: onPressed == null ? 0.5 : 1,
          child: Container(
            height: height,
            constraints: const BoxConstraints(minWidth: 120),
            width: expand ? double.infinity : null,
            padding: const EdgeInsets.symmetric(horizontal: Space.xl),
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: BorderRadius.circular(Radii.pill),
              boxShadow: [
                BoxShadow(
                  color: Ember.flame.withValues(alpha: 0.3),
                  blurRadius: 20,
                  spreadRadius: -4,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [Flexible(child: content)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Round monogram avatar on the brand gradient.
class Monogram extends StatelessWidget {
  const Monogram({super.key, required this.text, this.size = 44});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = text.trim().isEmpty ? '?' : text.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: Ember.gradient,
      ),
      child: Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.42,
          height: 1,
        ),
      ),
    );
  }
}
