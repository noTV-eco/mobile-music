import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Spacing scale (4dp grid). Use these instead of one-off paddings.
abstract final class Space {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

/// Corner radii: one modest family. Artists are circles; buttons are pills.
abstract final class Radii {
  /// Small thumbnails (list rows, mini player).
  static const double thumb = 6;

  /// Cover art in grids, headers and the player.
  static const double cover = 8;

  /// Fields, dialogs, menus.
  static const double control = 10;

  /// Top corners of bottom sheets.
  static const double sheet = 16;
}

/// Motion tokens. Motion answers a touch; keep it short.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 350);
  static const Curve curve = Curves.easeOutCubic;
}

/// The noTV Music palette: true neutral greys plus one vermilion accent.
/// Cover art supplies every other colour.
abstract final class Palette {
  static const Color paper = Color(0xFFFAFAFA);
  static const Color paperDark = Color(0xFF1A1A1A);
  static const Color raised = Color(0xFFFFFFFF);
  static const Color raisedDark = Color(0xFF242424);
  static const Color ink = Color(0xFF161616);
  static const Color inkDark = Color(0xFFF2F2F2);
  static const Color grey = Color(0xFF6B6B6B);
  static const Color greyDark = Color(0xFFA6A6A6);
  static const Color rule = Color(0xFFE6E6E6);
  static const Color ruleDark = Color(0xFF333333);

  /// The accent: primary actions, selection, progress.
  static const Color vermilion = Color(0xFFD23A1C);
  static const Color vermilionDark = Color(0xFFFF6B4A);
}

/// A flat ground taken from cover art and the text colour that reads on it
/// (black or white, at least 4.5:1).
@immutable
class SleeveGround {
  const SleeveGround(this.ground, this.on);
  final Color ground;
  final Color on;

  /// True when the text on this ground is white.
  bool get isDark => on == Colors.white;

  /// Contrast ratio of [on] against [ground].
  double get contrast => contrastRatio(ground, on);

  @override
  bool operator ==(Object other) =>
      other is SleeveGround && other.ground == ground && other.on == on;

  @override
  int get hashCode => Object.hash(ground, on);
}

/// WCAG contrast ratio between two opaque colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

class NoemtTheme {
  /// Semantic status colours (online / live, paused / warning).
  static const Color success = Color(0xFF1F7A4A);
  static const Color warning = Color(0xFFA35F00);

  /// Minimum interactive size (Material guideline).
  static const double minTap = 48;

  static final ThemeData _light = _build(_lightScheme);
  static final ThemeData _dark = _build(_darkScheme);
  static ThemeData light() => _light;
  static ThemeData dark() => _dark;

  /// Raised surface (mini player, sheets): white on light, a lighter grey
  /// than the page on dark.
  static Color raised(Brightness b) =>
      b == Brightness.dark ? Palette.raisedDark : Palette.raised;

  /// Accent for a brightness (vermilion, lighter in dark mode).
  static Color accent(Brightness b) =>
      b == Brightness.dark ? Palette.vermilionDark : Palette.vermilion;

  /// Minimum lightness distance between the artwork colour and its ground.
  static const double minArtworkOffset = 0.07;

  /// Turns an artwork colour into a flat ground whose text (black or white)
  /// reaches at least 4.5:1. Very saturated colours are toned down slightly
  /// and lightness is nudged away from the text colour only as far as
  /// contrast needs. Without artwork, a neutral grey ground is returned.
  static SleeveGround sleeveGround(Color? art) {
    if (art == null || art.a < 0.5) {
      return const SleeveGround(Color(0xFF2B2B2B), Colors.white);
    }
    var hsl = HSLColor.fromColor(art.withValues(alpha: 1));
    if (hsl.saturation > 0.75) hsl = hsl.withSaturation(0.75);
    var c = hsl.toColor();
    final white = contrastRatio(c, Colors.white);
    final black = contrastRatio(c, Colors.black);
    final on = white >= black ? Colors.white : Colors.black;
    // Step away from the text colour until the text reads (4.5:1) and the
    // ground sits at least a little apart from the artwork, so the cover's
    // edge stays visible when its background is the dominant colour.
    final start = hsl.lightness;
    final step = on == Colors.white ? -0.015 : 0.015;
    var guard = 0;
    while ((contrastRatio(c, on) < 4.5 ||
            (hsl.lightness - start).abs() < minArtworkOffset) &&
        guard++ < 70) {
      hsl = hsl.withLightness((hsl.lightness + step).clamp(0.0, 1.0));
      c = hsl.toColor();
      if (hsl.lightness == 0 || hsl.lightness == 1) break;
    }
    return SleeveGround(c, on);
  }

  static final Map<int, ThemeData> _groundCache = {};

  /// Theme for the now-playing screen on its flat artwork ground: text,
  /// icons and controls use the ground's text colour.
  static ThemeData onGround(SleeveGround g) {
    final key = g.ground.toARGB32();
    final cached = _groundCache[key];
    if (cached != null) return cached;
    final dark = g.isDark;
    final on = g.on;
    final quiet = Color.alphaBlend(on.withValues(alpha: 0.10), g.ground);
    final scheme = ColorScheme(
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: on,
      onPrimary: g.ground,
      primaryContainer: quiet,
      onPrimaryContainer: on,
      secondary: on,
      onSecondary: g.ground,
      error: dark ? const Color(0xFFFFB4AB) : const Color(0xFF8C1D18),
      onError: dark ? Colors.black : Colors.white,
      surface: g.ground,
      onSurface: on,
      onSurfaceVariant: on,
      surfaceContainerLowest: g.ground,
      surfaceContainerLow: quiet,
      surfaceContainer: quiet,
      surfaceContainerHigh: quiet,
      surfaceContainerHighest: quiet,
      outline: on,
      outlineVariant: on.withValues(alpha: 0.25),
      inverseSurface: on,
      onInverseSurface: g.ground,
      inversePrimary: g.ground,
      surfaceTint: Colors.transparent,
    );
    if (_groundCache.length > 24) _groundCache.clear();
    return _groundCache[key] = _build(scheme, raisedOverride: quiet);
  }

  static const ColorScheme _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Palette.vermilion,
    onPrimary: Colors.white,
    primaryContainer: Color(0xFFFBE3DC),
    onPrimaryContainer: Color(0xFF6E1606),
    secondary: Palette.grey,
    onSecondary: Colors.white,
    secondaryContainer: Color(0xFFEDEDED),
    onSecondaryContainer: Palette.ink,
    error: Color(0xFFB3261E),
    onError: Colors.white,
    errorContainer: Color(0xFFF9DEDC),
    onErrorContainer: Color(0xFF410E0B),
    surface: Palette.paper,
    onSurface: Palette.ink,
    onSurfaceVariant: Palette.grey,
    surfaceContainerLowest: Palette.raised,
    surfaceContainerLow: Color(0xFFF5F5F5),
    surfaceContainer: Color(0xFFF0F0F0),
    surfaceContainerHigh: Color(0xFFEBEBEB),
    surfaceContainerHighest: Color(0xFFE4E4E4),
    outline: Color(0xFFBDBDBD),
    outlineVariant: Palette.rule,
    inverseSurface: Color(0xFF2A2A2A),
    onInverseSurface: Palette.inkDark,
    inversePrimary: Palette.vermilionDark,
    surfaceTint: Colors.transparent,
  );

  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Palette.vermilionDark,
    onPrimary: Palette.paperDark,
    primaryContainer: Color(0xFF4A1C12),
    onPrimaryContainer: Color(0xFFFFDBD1),
    secondary: Palette.greyDark,
    onSecondary: Palette.paperDark,
    secondaryContainer: Color(0xFF2E2E2E),
    onSecondaryContainer: Palette.inkDark,
    error: Color(0xFFF2B8B5),
    onError: Color(0xFF601410),
    errorContainer: Color(0xFF8C1D18),
    onErrorContainer: Color(0xFFF9DEDC),
    surface: Palette.paperDark,
    onSurface: Palette.inkDark,
    onSurfaceVariant: Palette.greyDark,
    surfaceContainerLowest: Color(0xFF141414),
    surfaceContainerLow: Color(0xFF202020),
    surfaceContainer: Palette.raisedDark,
    surfaceContainerHigh: Color(0xFF2B2B2B),
    surfaceContainerHighest: Color(0xFF333333),
    outline: Color(0xFF5C5C5C),
    outlineVariant: Palette.ruleDark,
    inverseSurface: Palette.inkDark,
    onInverseSurface: Palette.paperDark,
    inversePrimary: Palette.vermilion,
    surfaceTint: Colors.transparent,
  );

  /// Modest scale on the platform font: 12 / 14 / 16 / 20 / 28,
  /// weights 400 / 500 / 600, no tracking.
  static TextTheme _text(TextTheme t, Color ink) {
    TextStyle? s(TextStyle? b, double size, FontWeight w, double h) =>
        b?.copyWith(fontSize: size, fontWeight: w, height: h, letterSpacing: 0);
    return t
        .copyWith(
          displaySmall: s(t.displaySmall, 34, FontWeight.w600, 1.15),
          headlineLarge: s(t.headlineLarge, 28, FontWeight.w600, 1.2),
          headlineMedium: s(t.headlineMedium, 24, FontWeight.w600, 1.2),
          headlineSmall: s(t.headlineSmall, 22, FontWeight.w600, 1.25),
          titleLarge: s(t.titleLarge, 20, FontWeight.w600, 1.25),
          titleMedium: s(t.titleMedium, 16, FontWeight.w500, 1.3),
          titleSmall: s(t.titleSmall, 14, FontWeight.w500, 1.3),
          bodyLarge: s(t.bodyLarge, 16, FontWeight.w400, 1.4),
          bodyMedium: s(t.bodyMedium, 14, FontWeight.w400, 1.4),
          bodySmall: s(t.bodySmall, 12, FontWeight.w400, 1.35),
          labelLarge: s(t.labelLarge, 14, FontWeight.w600, 1.2),
          labelMedium: s(t.labelMedium, 12, FontWeight.w500, 1.2),
          labelSmall: s(t.labelSmall, 11, FontWeight.w500, 1.2),
        )
        .apply(bodyColor: ink, displayColor: ink);
  }

  static ThemeData _build(ColorScheme cs, {Color? raisedOverride}) {
    final dark = cs.brightness == Brightness.dark;
    final raised =
        raisedOverride ?? (dark ? Palette.raisedDark : Palette.raised);
    final base = ThemeData(
      useMaterial3: true,
      brightness: cs.brightness,
      colorScheme: cs,
      scaffoldBackgroundColor: cs.surface,
      canvasColor: cs.surface,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );
    final text = _text(base.textTheme, cs.onSurface);
    final overlay =
        (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
            );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.control),
      borderSide: BorderSide(color: cs.outlineVariant),
    );
    const pill = StadiumBorder();

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        surfaceTintColor: Colors.transparent,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        systemOverlayStyle: overlay,
      ),
      cardTheme: CardThemeData(
        color: raised,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          side: BorderSide(color: cs.outlineVariant),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
        iconColor: cs.onSurfaceVariant,
        textColor: cs.onSurface,
        selectedColor: cs.primary,
        selectedTileColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodyMedium?.copyWith(
          color: cs.onSurfaceVariant,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      iconTheme: IconThemeData(color: cs.onSurface, size: 24),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: raised,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: raised,
        elevation: 1,
        modalElevation: 1,
        showDragHandle: true,
        dragHandleColor: cs.outline,
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: raised,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sheet),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: raised,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        textStyle: text.bodyLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cs.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: cs.onInverseSurface),
        actionTextColor: cs.inversePrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: raised,
        labelStyle: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: cs.primary),
        hintStyle: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
        prefixIconColor: cs.onSurfaceVariant,
        suffixIconColor: cs.onSurfaceVariant,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md + 2,
        ),
        border: field,
        enabledBorder: field,
        disabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: BorderSide(color: cs.primary, width: 1.5),
        ),
        errorBorder: field.copyWith(borderSide: BorderSide(color: cs.error)),
        focusedErrorBorder: field.copyWith(
          borderSide: BorderSide(color: cs.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          disabledBackgroundColor: cs.onSurface.withValues(alpha: 0.12),
          disabledForegroundColor: cs.onSurface.withValues(alpha: 0.4),
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          textStyle: text.labelLarge?.copyWith(fontSize: 15),
          elevation: 0,
          shape: pill,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          foregroundColor: cs.onSurface,
          side: BorderSide(color: cs.outline),
          textStyle: text.labelLarge?.copyWith(fontSize: 15),
          shape: pill,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cs.primary,
          minimumSize: const Size(48, minTap),
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          textStyle: text.labelLarge,
          shape: pill,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: pill,
        side: BorderSide(color: cs.outlineVariant),
        backgroundColor: raised,
        selectedColor: cs.primary,
        secondarySelectedColor: cs.primary,
        checkmarkColor: cs.onPrimary,
        labelStyle: text.labelMedium?.copyWith(color: cs.onSurface),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: cs.onPrimary),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? cs.primary
              : cs.surfaceContainerHighest,
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: cs.primary,
        inactiveTrackColor: cs.onSurface.withValues(alpha: 0.18),
        thumbColor: cs.primary,
        overlayColor: cs.primary.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 7,
          elevation: 0,
          pressedElevation: 0,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.onSurface.withValues(alpha: 0.1),
        circularTrackColor: Colors.transparent,
        linearMinHeight: 2,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: cs.onSurface,
        unselectedLabelColor: cs.onSurfaceVariant,
        indicatorSize: TabBarIndicatorSize.label,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        dividerColor: Colors.transparent,
        tabAlignment: TabAlignment.start,
        labelPadding: const EdgeInsets.symmetric(horizontal: Space.md),
        labelStyle: text.titleSmall?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: text.titleSmall?.copyWith(fontSize: 15),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: cs.inverseSurface,
          borderRadius: BorderRadius.circular(Radii.thumb),
        ),
        textStyle: text.bodySmall?.copyWith(color: cs.onInverseSurface),
      ),
      // Android: predictive back (peek at the previous screen while swiping).
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(),
        },
      ),
    );
  }
}
