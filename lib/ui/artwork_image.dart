import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'artwork_palette.dart';

/// Cached cover art, with modest rounded corners. While loading, when the URL is
/// empty or the image fails, a blank sleeve is shown. Decodes at display size
/// to keep memory low in long lists and grids.
class ArtworkImage extends StatelessWidget {
  const ArtworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.borderRadius = Radii.cover,
    this.circular = false,
    this.fallbackIcon = Icons.music_note_rounded,
    this.iconSize,
  });

  final String url;
  final double? width;
  final double? height;
  final double borderRadius;
  final bool circular;
  final IconData fallbackIcon;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final placeholder = BlankCover(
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

/// What a missing cover looks like: a plain, uncoloured cover with the kind
/// glyph. Colour in this app only ever comes from real artwork.
class BlankCover extends StatelessWidget {
  const BlankCover({
    super.key,
    this.icon = Icons.music_note_rounded,
    this.iconSize,
    this.fallbackSide = 48,
  });

  final IconData icon;
  final double? iconSize;
  final double fallbackSide;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide.isFinite
            ? c.biggest.shortestSide
            : fallbackSide;
        return ColoredBox(
          color: cs.surfaceContainerHigh,
          child: Center(
            child: Icon(
              icon,
              size: iconSize ?? (side * 0.34).clamp(14.0, 96.0),
              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
        );
      },
    );
  }
}
