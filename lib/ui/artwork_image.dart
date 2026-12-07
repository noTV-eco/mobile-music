import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

class ArtworkImage extends StatelessWidget {
  const ArtworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.borderRadius = 10,
    this.circular = false,
    this.fallbackIcon = Icons.music_note_rounded,
    this.iconSize = 32,
  });

  final String url;
  final double? width;
  final double? height;
  final double borderRadius;
  final bool circular;
  final IconData fallbackIcon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surfaceContainerHighest;
    final fg = Theme.of(context).colorScheme.onSurfaceVariant;
    final placeholder = ColoredBox(
      color: bg,
      child: Center(
        child: Icon(fallbackIcon, size: iconSize, color: fg),
      ),
    );

    final image = url.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: url,
            width: width,
            height: height,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          )
        : SizedBox(width: width, height: height, child: placeholder);

    if (circular) {
      return ClipOval(child: image);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: image,
    );
  }
}
