import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'artwork_palette.dart';

/// Cached, rounded artwork. While loading, when the URL is empty or the image
/// fails, a generative cover is shown: a warm gradient derived from [seed]
/// (usually the title) so missing artwork still looks deliberate and varied.
/// Decodes at display size to keep memory low in long shelves and grids.
class ArtworkImage extends StatelessWidget {
  const ArtworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.borderRadius = Radii.sm,
    this.circular = false,
    this.fallbackIcon = Icons.music_note_rounded,
    this.iconSize,
    this.seed = '',
  });

  final String url;
  final double? width;
  final double? height;
  final double borderRadius;
  final bool circular;
  final IconData fallbackIcon;
  final double? iconSize;
  final String seed;

  @override
  Widget build(BuildContext context) {
    final placeholder = GenerativeCover(
      seed: seed.isEmpty ? url : seed,
      icon: fallbackIcon,
      iconSize: iconSize,
      fallbackSide: width ?? height ?? 48,
    );

    Widget image;
    if (url.isEmpty) {
      image = placeholder;
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final cacheW = width == null || !width!.isFinite
          ? null
          : (width! * dpr).round();
      image = Stack(
        fit: StackFit.expand,
        children: [
          placeholder,
          Image(
            image: ResizeImage.resizeIfNeeded(
              cacheW,
              null,
              artworkProvider(url),
            ),
            width: width,
            height: height,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            frameBuilder: (context, child, frame, sync) => sync
                ? child
                : AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: Motion.medium,
                    curve: Curves.easeOut,
                    child: child,
                  ),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ],
      );
    }
    image = SizedBox(width: width, height: height, child: image);

    if (circular) return ClipOval(child: image);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: image,
    );
  }
}

/// Deterministic warm gradient + soft glyph used when there is no artwork.
class GenerativeCover extends StatelessWidget {
  const GenerativeCover({
    super.key,
    required this.seed,
    this.icon = Icons.music_note_rounded,
    this.iconSize,
    this.fallbackSide = 48,
  });

  final String seed;
  final IconData icon;
  final double? iconSize;
  final double fallbackSide;

  /// Two hues inside the brand family (magenta through red to coral).
  static (Color, Color) colorsFor(String seed, Brightness b) {
    var h = 0x811C9DC5;
    for (final unit in seed.codeUnits) {
      h = ((h ^ unit) * 0x01000193) & 0x7FFFFFFF;
    }
    final hue1 = (300 + (h % 90)) % 360.0;
    final hue2 = (hue1 + 25 + (h >> 8) % 30) % 360.0;
    final dark = b == Brightness.dark;
    final c1 = HSLColor.fromAHSL(1, hue1, 0.62, dark ? 0.34 : 0.70).toColor();
    final c2 = HSLColor.fromAHSL(1, hue2, 0.55, dark ? 0.20 : 0.84).toColor();
    return (c1, c2);
  }

  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;
    final (c1, c2) = colorsFor(seed, b);
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide.isFinite
            ? c.biggest.shortestSide
            : fallbackSide;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c1, c2],
            ),
          ),
          child: Center(
            child: Icon(
              icon,
              size: iconSize ?? (side * 0.36).clamp(14.0, 96.0),
              color: (b == Brightness.dark ? Colors.white : Colors.black)
                  .withValues(alpha: 0.38),
            ),
          ),
        );
      },
    );
  }
}
