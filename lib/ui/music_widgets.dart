import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/music_models.dart';
import '../theme.dart';
import 'artwork_image.dart';

/// Icon used for a track kind (blank covers).
IconData kindIcon(String kind) => switch (kind) {
  'album' => Icons.album_rounded,
  'playlist' => Icons.queue_music_rounded,
  'artist' => Icons.person_rounded,
  'station' => Icons.radio_rounded,
  _ => Icons.music_note_rounded,
};

/// Press feedback: content dips slightly while touched.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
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
        duration: _down ? const Duration(milliseconds: 80) : Motion.fast,
        curve: Curves.easeOut,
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

/// Section title with an optional trailing text action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(
      Space.lg,
      Space.xl,
      Space.xs,
      Space.xs,
    ),
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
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
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

/// Page title at the top of a tab.
class LargeTitle extends StatelessWidget {
  const LargeTitle({
    super.key,
    required this.title,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(
      Space.lg,
      Space.lg,
      Space.xs,
      Space.sm,
    ),
  });

  final String title;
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
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineLarge,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// A cover in a grid: square artwork, title and artist.
/// Artists are circles.
class TrackCard extends StatelessWidget {
  const TrackCard({
    super.key,
    required this.track,
    required this.strings,
    required this.onTap,
    required this.onLongPress,
  });
  final MusicTrack track;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = track;
    final align = t.isArtist ? TextAlign.center : TextAlign.start;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      longPressHint: strings.tr('more_options'),
      child: Column(
        crossAxisAlignment: t.isArtist
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, c) => ArtworkImage(
                url: t.sizedArtwork(400),
                width: c.maxWidth,
                height: c.maxWidth,
                circular: t.isArtist,
                fallbackIcon: kindIcon(t.normalizedKind),
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
          Text(
            t.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: theme.textTheme.titleSmall,
          ),
          if (t.artist.isNotEmpty && !t.isArtist) ...[
            const SizedBox(height: Space.xxs),
            Text(
              t.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: align,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Song row: optional chart rank, cover (or the track number on album
/// pages), title and artist, duration, menu.
class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.strings,
    required this.onTap,
    required this.onMenu,
    this.number,
    this.rank,
    this.showDuration = true,
    this.subtitle,
  });

  final MusicTrack track;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  /// When set, a track number replaces the cover (album tracklists).
  final int? number;

  /// Chart position shown before the cover (charts are a real ranking).
  final int? rank;
  final bool showDuration;
  final String? subtitle;

  /// Row height for a text scale (lists use it as a fixed extent).
  static double extent(TextScaler scaler) {
    final text = scaler.scale(16) * 1.3 + scaler.scale(14) * 1.4 + 2;
    return (text > 48 ? text : 48) + Space.sm * 2;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final t = track;
    final sub = subtitle ?? t.artist;
    final figures = theme.textTheme.bodyMedium?.copyWith(
      color: cs.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return InkWell(
      onTap: onTap,
      onLongPress: onMenu,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.xs,
          Space.sm,
        ),
        child: Row(
          children: [
            if (rank != null)
              SizedBox(width: 28, child: Text('$rank', style: figures)),
            if (number != null)
              SizedBox(width: 32, child: Text('$number', style: figures))
            else
              ArtworkImage(
                url: t.sizedArtwork(120),
                width: 48,
                height: 48,
                borderRadius: Radii.thumb,
                circular: t.isArtist,
                fallbackIcon: kindIcon(t.normalizedKind),
              ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (t.explicit) ...[
                        const SizedBox(width: Space.xs + 2),
                        const ExplicitMark(),
                      ],
                    ],
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (showDuration && t.durationSec > 0)
              Padding(
                padding: const EdgeInsets.only(left: Space.sm),
                child: Text(formatDuration(t.durationSec), style: figures),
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

/// A larger row for albums, playlists and top results: cover, title,
/// subtitle (artist by default).
class RecordRow extends StatelessWidget {
  const RecordRow({
    super.key,
    required this.track,
    required this.strings,
    required this.onTap,
    required this.onMenu,
    this.coverSize = 72,
    this.subtitle,
  });

  final MusicTrack track;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback onMenu;
  final double coverSize;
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.xs,
          Space.sm,
        ),
        child: Row(
          children: [
            ArtworkImage(
              url: t.sizedArtwork(240),
              width: coverSize,
              height: coverSize,
              circular: t.isArtist,
              fallbackIcon: kindIcon(t.normalizedKind),
            ),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: Space.xxs),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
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

/// The "explicit" mark: a small outlined letter.
class ExplicitMark extends StatelessWidget {
  const ExplicitMark({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ExcludeSemantics(
      child: Container(
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cs.onSurfaceVariant.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          'E',
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            height: 1,
            color: cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Plain text tabs (library kinds, search filters): the selected label is
/// darker and underlined in the accent.
class TextTabs<T> extends StatelessWidget {
  const TextTabs({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: Space.xs),
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (final v in values)
            TextTab(
              label: labelOf(v),
              selected: v == selected,
              onTap: v == selected ? null : () => onSelected(v),
            ),
        ],
      ),
    );
  }
}

/// One text tab. Shared by [TextTabs] and the navigation bar/column.
class TextTab extends StatelessWidget {
  const TextTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.ruleOnTop = false,
    this.fontSize = 15,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// The bottom bar marks the selection on the edge facing the content.
  final bool ruleOnTop;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final rule = AnimatedContainer(
      duration: Motion.fast,
      height: 2,
      color: selected ? cs.primary : cs.primary.withValues(alpha: 0),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ruleOnTop) rule,
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.md),
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: fontSize,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: selected ? cs.onSurface : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (!ruleOnTop) rule,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Primary action button (accent pill). Shows a spinner while [busy] and is
/// disabled then.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.expand = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scaled = MediaQuery.textScalerOf(context).scale(15) * 1.2 + 28;
    final height = scaled > 50 ? scaled : 50.0;
    final child = AnimatedSwitcher(
      duration: Motion.fast,
      child: busy
          ? SizedBox.square(
              key: const ValueKey('busy'),
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: cs.onPrimary,
              ),
            )
          : Row(
              key: ValueKey(label),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: Space.sm),
                ],
                Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              ],
            ),
    );
    return Semantics(
      label: busy ? label : null,
      child: SizedBox(
        width: expand ? double.infinity : null,
        height: height,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          style: busy
              ? FilledButton.styleFrom(
                  disabledBackgroundColor: cs.primary,
                  disabledForegroundColor: cs.onPrimary,
                )
              : null,
          child: child,
        ),
      ),
    );
  }
}
