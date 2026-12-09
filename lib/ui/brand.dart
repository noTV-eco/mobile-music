import 'package:material_ui/material_ui.dart';

/// The noTV Music mark: a flat accent tile with a note.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: cs.primary,
          borderRadius: BorderRadius.circular(size * 0.22),
        ),
        child: Icon(
          Icons.music_note_rounded,
          size: size * 0.58,
          color: cs.onPrimary,
        ),
      ),
    );
  }
}

/// Launch/session-check screen: mark, app name and a thin progress line.
class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key, this.label, this.title});
  final String? label;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandLogo(size: 64),
            if (title != null) ...[
              const SizedBox(height: 20),
              Text(title!, style: theme.textTheme.titleLarge),
            ],
            const SizedBox(height: 20),
            const SizedBox(
              width: 96,
              child: LinearProgressIndicator(minHeight: 2),
            ),
            if (label != null) ...[
              const SizedBox(height: 12),
              Text(
                label!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
