import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Test seam: screenshot/widget tests can serve artwork from memory.
@visibleForTesting
ImageProvider Function(String url)? debugArtworkProviderOverride;

/// The image provider used for every artwork URL (cached on disk).
ImageProvider artworkProvider(String url) =>
    debugArtworkProviderOverride?.call(url) ?? CachedNetworkImageProvider(url);

/// Picks a representative colour from raw RGBA pixels: hues are bucketed and
/// weighted by saturation and mid-lightness so a vivid accent wins over large
/// grey/black/white areas. Falls back to the average colour for greyscale art.
/// Returns null for empty or fully transparent input.
Color? dominantColorFromRgba(Uint8List rgba) {
  const buckets = 24;
  final score = List<double>.filled(buckets, 0);
  final r = List<double>.filled(buckets, 0);
  final g = List<double>.filled(buckets, 0);
  final b = List<double>.filled(buckets, 0);
  final w = List<double>.filled(buckets, 0);
  double ar = 0, ag = 0, ab = 0, an = 0;

  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final a = rgba[i + 3];
    if (a < 128) continue;
    final pr = rgba[i] / 255.0;
    final pg = rgba[i + 1] / 255.0;
    final pb = rgba[i + 2] / 255.0;
    ar += pr;
    ag += pg;
    ab += pb;
    an += 1;
    final max = [pr, pg, pb].reduce((x, y) => x > y ? x : y);
    final min = [pr, pg, pb].reduce((x, y) => x < y ? x : y);
    final l = (max + min) / 2;
    final d = max - min;
    if (d < 0.08 || l < 0.08 || l > 0.94) continue; // grey, black or white
    final s = d / (1 - (2 * l - 1).abs());
    double h;
    if (max == pr) {
      h = ((pg - pb) / d) % 6;
    } else if (max == pg) {
      h = (pb - pr) / d + 2;
    } else {
      h = (pr - pg) / d + 4;
    }
    h = (h * 60 + 360) % 360;
    final bucket = (h / (360 / buckets)).floor() % buckets;
    // Favour saturated, mid-lightness pixels.
    final weight = s * s * (1 - (l - 0.5).abs() * 1.4).clamp(0.05, 1.0);
    score[bucket] += weight;
    r[bucket] += pr * weight;
    g[bucket] += pg * weight;
    b[bucket] += pb * weight;
    w[bucket] += weight;
  }
  if (an == 0) return null;

  var best = -1;
  var bestScore = 0.0;
  for (var i = 0; i < buckets; i++) {
    // Neighbouring hues reinforce each other (gradients, soft shading).
    final s =
        score[i] +
        0.5 * score[(i + 1) % buckets] +
        0.5 * score[(i - 1 + buckets) % buckets];
    if (s > bestScore) {
      bestScore = s;
      best = i;
    }
  }
  // Need a meaningful amount of colour (~3% of pixels fully saturated).
  if (best < 0 || bestScore < an * 0.03) {
    return Color.from(alpha: 1, red: ar / an, green: ag / an, blue: ab / an);
  }
  final ww = w[best];
  return Color.from(
    alpha: 1,
    red: (r[best] / ww).clamp(0.0, 1.0),
    green: (g[best] / ww).clamp(0.0, 1.0),
    blue: (b[best] / ww).clamp(0.0, 1.0),
  );
}

/// Extracts and caches dominant colours for artwork URLs. Decodes a tiny
/// 24px thumbnail, so it is cheap enough to call for every visible cover.
class ArtworkPalette {
  ArtworkPalette._();

  static const int _maxEntries = 96;
  static final Map<String, Color?> _cache = {};
  static final Map<String, Future<Color?>> _pending = {};

  /// Cached colour, if already known (null when unknown or colourless).
  static Color? peek(String url) => _cache[url];

  static bool isKnown(String url) => _cache.containsKey(url);

  static Future<Color?> dominant(String url) {
    if (url.isEmpty) return Future.value(null);
    if (_cache.containsKey(url)) return Future.value(_cache[url]);
    return _pending[url] ??= _extract(url).then((c) {
      _pending.remove(url);
      if (_cache.length >= _maxEntries) _cache.remove(_cache.keys.first);
      _cache[url] = c;
      return c;
    });
  }

  @visibleForTesting
  static void clear() {
    _cache.clear();
    _pending.clear();
  }

  static Future<Color?> _extract(String url) async {
    final completer = Completer<ui.Image?>();
    final provider = ResizeImage(
      artworkProvider(url),
      width: 24,
      height: 24,
      policy: ResizeImagePolicy.exact,
    );
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image.clone());
        info.dispose();
        stream.removeListener(listener);
      },
      onError: (_, _) {
        if (!completer.isCompleted) completer.complete(null);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    try {
      final image = await completer.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => null,
      );
      if (image == null) return null;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      if (data == null) return null;
      return dominantColorFromRgba(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }
}

/// Resolves the dominant colour of [url] and animates between colours as the
/// artwork changes. [builder] receives null until a colour is known.
class ArtworkColorBuilder extends StatefulWidget {
  const ArtworkColorBuilder({
    super.key,
    required this.url,
    required this.builder,
    this.duration = Motion.ambient,
  });

  final String url;
  final Widget Function(BuildContext context, Color? color) builder;
  final Duration duration;

  @override
  State<ArtworkColorBuilder> createState() => _ArtworkColorBuilderState();
}

class _ArtworkColorBuilderState extends State<ArtworkColorBuilder> {
  Color? _color;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant ArtworkColorBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _resolve();
  }

  void _resolve() {
    final url = widget.url;
    if (url.isEmpty) {
      _color = null;
      return;
    }
    if (ArtworkPalette.isKnown(url)) {
      _color = ArtworkPalette.peek(url);
      return;
    }
    ArtworkPalette.dominant(url).then((c) {
      if (mounted && widget.url == url) setState(() => _color = c);
    });
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    // ColorTween needs a non-null end; transparent stands for "unknown".
    tween: ColorTween(end: _color ?? const Color(0x00000000)),
    duration: widget.duration,
    curve: Curves.easeOut,
    builder: (context, c, _) =>
        widget.builder(context, _color == null ? null : c),
  );
}
