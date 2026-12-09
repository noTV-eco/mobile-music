import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The noTV Music glyph (assets/brand/app_icon.png) on a glowing ember tile.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 88});
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.3),
          gradient: Ember.gradient,
          boxShadow: [
            BoxShadow(
              color: Ember.flame.withValues(alpha: 0.45),
              blurRadius: size * 0.45,
              offset: Offset(0, size * 0.12),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(size * 0.035),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(size * 0.27),
            ),
            child: Padding(
              padding: EdgeInsets.all(size * 0.14),
              child: Image.asset(
                'assets/brand/app_icon.png',
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-bleed warm backdrop: soft coral and magenta glows on the page colour.
/// The glows drift into place once (no endless animation).
class EmberBackdrop extends StatelessWidget {
  const EmberBackdrop({super.key, this.child, this.intensity = 1});
  final Widget? child;
  final double intensity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final a = (dark ? 0.55 : 0.38) * intensity;
    Widget glow(Color c, double alpha) => DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            c.withValues(alpha: alpha),
            c.withValues(alpha: 0),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(color: dark ? Ember.night : Ember.dawn),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1200),
        curve: Motion.emphasized,
        builder: (context, t, child) => LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth.isFinite ? c.maxWidth : 400.0;
            final h = c.maxHeight.isFinite ? c.maxHeight : 800.0;
            final big = (w > h ? w : h) * 0.9;
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: -big * 0.45 + 30 * t,
                  top: -big * 0.42 + 40 * t,
                  width: big,
                  height: big,
                  child: Opacity(opacity: t, child: glow(Ember.coral, a)),
                ),
                Positioned(
                  right: -big * 0.5 + 20 * t,
                  top: h * 0.18,
                  width: big * 0.9,
                  height: big * 0.9,
                  child: Opacity(opacity: t, child: glow(Ember.magenta, a)),
                ),
                Positioned(
                  left: w * 0.1,
                  bottom: -big * 0.55 + 30 * t,
                  width: big,
                  height: big,
                  child: Opacity(opacity: t, child: glow(Ember.flame, a * 0.7)),
                ),
                ?child,
              ],
            );
          },
        ),
        child: child,
      ),
    );
  }
}

/// Launch/session-check screen: glowing logo on the ember backdrop.
class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key, this.label, this.title});
  final String? label;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: EmberBackdrop(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandLogo(size: 104),
              const SizedBox(height: Space.xl),
              if (title != null) ...[
                Text(title!, style: theme.textTheme.headlineMedium),
                const SizedBox(height: Space.lg),
              ],
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.pill),
                child: SizedBox(
                  width: 96,
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    color: theme.colorScheme.primary,
                    backgroundColor: theme.colorScheme.primary.withValues(
                      alpha: 0.15,
                    ),
                  ),
                ),
              ),
              if (label != null) ...[
                const SizedBox(height: Space.md),
                Text(
                  label!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
