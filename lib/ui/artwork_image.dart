import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Cached, rounded artwork with a themed placeholder that is also used when
/// the URL is empty or the image fails to load. Decodes at display size to
/// keep memory low in long grids.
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
    final cs = Theme.of(context).colorScheme;
    final placeholder = LayoutBuilder(
      builder: (context, c) {
        final side = c.biggest.shortestSide.isFinite
            ? c.biggest.shortestSide
            : (width ?? height ?? 48);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.surfaceContainerHighest,
                Color.alphaBlend(
                  cs.primary.withValues(alpha: 0.10),
                  cs.surfaceContainerHigh,
                ),
              ],
            ),
          ),
          child: Center(
            child: Icon(
              fallbackIcon,
              size: iconSize ?? (side * 0.38).clamp(16.0, 96.0),
              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
        );
      },
    );

    Widget image;
    if (url.isEmpty) {
      image = placeholder;
    } else {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final cacheW = width == null ? null : (width! * dpr).round();
      image = CachedNetworkImage(
        imageUrl: url,
        width: width,
        height: height,
        fit: BoxFit.cover,
        memCacheWidth: cacheW,
        fadeInDuration: Motion.medium,
        fadeOutDuration: Motion.fast,
        placeholder: (_, _) => placeholder,
        errorWidget: (_, _, _) => placeholder,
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
