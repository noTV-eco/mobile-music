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

/// Corner radii. Music artwork is generously rounded; controls are pills.
abstract final class Radii {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 30;
  static const double pill = 999;
}

/// Motion tokens. Keep transitions short and decelerating.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Duration ambient = Duration(milliseconds: 700);
  static const Curve curve = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeOutQuart;
}

/// "Ember": the noTV Music palette. Warm coral through flame red to magenta,
/// on plum-tinted night surfaces (dark) or blush paper (light).
abstract final class Ember {
  static const Color coral = Color(0xFFFF7A59);
  static const Color flame = Color(0xFFFF3D5E);
  static const Color magenta = Color(0xFFD8308A);
  static const Color plum = Color(0xFF5B1846);

  // Dark surfaces: warm, almost-black plum so artwork colour reads warmer.
  static const Color night = Color(0xFF110B0F);
  static const Color nightRaised = Color(0xFF1B1318);
  static const Color nightHigh = Color(0xFF261A21);
  static const Color nightHighest = Color(0xFF32222B);

  // Light surfaces: blush paper with white raised cards.
  static const Color dawn = Color(0xFFFFF7F4);
  static const Color dawnRaised = Color(0xFFFFFFFF);
  static const Color dawnHigh = Color(0xFFFBEAE6);
  static const Color dawnHighest = Color(0xFFF5DCD7);

  /// Signature brand gradient (buttons, selected nav pill, logo glow).
  static const LinearGradient gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [coral, flame, magenta],
    stops: [0, 0.5, 1],
  );
}

class NoemtTheme {
  /// Brand accent (kept for callers that need a single colour).
  static const Color accent = Ember.flame;

  /// Semantic status colours (online / live, paused / warning).
  static const Color success = Color(0xFF2FB36B);
  static const Color warning = Color(0xFFE59A1A);

  /// Minimum interactive size (Material guideline).
  static const double minTap = 48;

  static final ThemeData _light = _build(Brightness.light);
  static final ThemeData _dark = _build(Brightness.dark);
  static ThemeData light() => _light;
  static ThemeData dark() => _dark;

  static final Map<int, ThemeData> _playerCache = {};

  /// Immersive dark theme for the now-playing view, keyed to the artwork's
  /// dominant colour so controls pick up the cover's hue.
  static ThemeData player(Color? tint) {
    final key = tint?.toARGB32() ?? 0;
    final cached = _playerCache[key];
    if (cached != null) return cached;
    final accent = tint == null ? null : playerAccent(tint);
    final theme = _build(Brightness.dark, accent: accent, transparent: true);
    if (_playerCache.length > 24) _playerCache.clear();
    return _playerCache[key] = theme;
  }

  /// A bright, saturated version of [c] that stays legible on dark backdrops.
  static Color playerAccent(Color c) {
    final hsl = HSLColor.fromColor(c);
    if (hsl.saturation < 0.18) return const Color(0xFFFF8A73);
    return hsl
        .withSaturation(hsl.saturation.clamp(0.55, 0.9))
        .withLightness(0.72)
        .toColor();
  }

  /// Deep backdrop colour derived from artwork (used behind the player).
  static Color backdropFrom(Color? c, {double lightness = 0.2}) {
    if (c == null) return Color.lerp(Ember.plum, Ember.night, 0.35)!;
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withSaturation((hsl.saturation * 0.85).clamp(0.0, 0.7))
        .withLightness(lightness)
        .toColor();
  }

  /// Soft wash colour for light/dark page headers derived from artwork.
  static Color washFrom(Color? c, Brightness b) {
    final base = c ?? Ember.flame;
    final hsl = HSLColor.fromColor(base);
    final sat = hsl.saturation < 0.15 ? hsl.saturation : 0.65;
    return hsl
        .withSaturation(sat)
        .withLightness(b == Brightness.dark ? 0.32 : 0.82)
        .toColor();
  }

  static ThemeData _build(
    Brightness brightness, {
    Color? accent,
    bool transparent = false,
  }) {
    final dark = brightness == Brightness.dark;
    final bg = transparent
        ? Colors.transparent
        : (dark ? Ember.night : Ember.dawn);
    final raised = dark ? Ember.nightRaised : Ember.dawnRaised;
    final high = dark ? Ember.nightHigh : Ember.dawnHigh;
    final highest = dark ? Ember.nightHighest : Ember.dawnHighest;
    final onSurface = dark ? const Color(0xFFF7EEF1) : const Color(0xFF22141B);
    final onVariant = dark ? const Color(0xFFC2AFB8) : const Color(0xFF6E5560);
    final line = dark ? const Color(0x24FFFFFF) : const Color(0x1F5B1846);
    final primary =
        accent ?? (dark ? const Color(0xFFFF6B7F) : const Color(0xFFD42450));
    final inverse = dark ? const Color(0xFFF7EEF1) : const Color(0xFF2A1A22);
    final onInverse = dark ? const Color(0xFF22141B) : Colors.white;

    final scheme = ColorScheme.fromSeed(
      seedColor: Ember.flame,
      brightness: brightness,
      primary: primary,
      onPrimary: dark && accent != null
          ? const Color(0xFF1A0E14)
          : Colors.white,
      secondary: dark ? const Color(0xFFFF9A7F) : const Color(0xFFC2452D),
      tertiary: dark ? const Color(0xFFF07AC0) : const Color(0xFFB0236F),
      surface: raised,
      onSurface: onSurface,
      onSurfaceVariant: onVariant,
      surfaceContainerLowest: dark ? const Color(0xFF0B070A) : Colors.white,
      surfaceContainerLow: dark
          ? const Color(0xFF160F13)
          : const Color(0xFFFFFBFA),
      surfaceContainer: raised,
      surfaceContainerHigh: high,
      surfaceContainerHighest: highest,
      outline: onVariant.withValues(alpha: 0.6),
      outlineVariant: line,
      inverseSurface: inverse,
      onInverseSurface: onInverse,
      primaryContainer: Color.alphaBlend(
        primary.withValues(alpha: dark ? 0.24 : 0.14),
        raised,
      ),
      onPrimaryContainer: dark
          ? const Color(0xFFFFD9DF)
          : const Color(0xFF6A0E2A),
      secondaryContainer: Color.alphaBlend(
        primary.withValues(alpha: dark ? 0.20 : 0.12),
        high,
      ),
      onSecondaryContainer: onSurface,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: dark ? Ember.night : Ember.dawn,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );

    // Type: tight, heavy display sizes for titles; calm body text.
    final t = base.textTheme;
    final text = t
        .copyWith(
          displaySmall: t.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1.2,
            height: 1.1,
          ),
          headlineLarge: t.headlineLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1.0,
            height: 1.12,
          ),
          headlineMedium: t.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
            height: 1.15,
          ),
          headlineSmall: t.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            height: 1.2,
          ),
          titleLarge: t.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
          titleMedium: t.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
          titleSmall: t.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
          bodyMedium: t.bodyMedium?.copyWith(height: 1.4),
          labelLarge: t.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0.1,
          ),
          labelSmall: t.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        )
        .apply(bodyColor: onSurface, displayColor: onSurface);

    final overlay =
        (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
            );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.md),
      borderSide: BorderSide.none,
    );
    final pillShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.pill),
    );

    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(color: onSurface),
        systemOverlayStyle: overlay,
      ),
      cardTheme: CardThemeData(
        color: raised,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
        iconColor: onVariant,
        selectedColor: primary,
        selectedTileColor: primary.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        titleTextStyle: text.titleSmall?.copyWith(
          color: onSurface,
          fontSize: 15,
        ),
        subtitleTextStyle: text.bodySmall?.copyWith(color: onVariant),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: onSurface),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: raised,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: raised,
        showDragHandle: true,
        dragHandleColor: onVariant.withValues(alpha: 0.35),
        dragHandleSize: const Size(40, 5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
        ),
        titleTextStyle: text.headlineSmall?.copyWith(
          color: onSurface,
          fontSize: 22,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: inverse,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: onInverse,
          fontWeight: FontWeight.w600,
        ),
        actionTextColor: dark
            ? const Color(0xFFD42450)
            : const Color(0xFFFF8FA0),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? Ember.nightHigh : Colors.white,
        hintStyle: text.bodyLarge?.copyWith(color: onVariant),
        prefixIconColor: onVariant,
        suffixIconColor: onVariant,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.lg,
        ),
        border: inputBorder,
        enabledBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: line),
        ),
        disabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: primary, width: 2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: Space.xl),
          textStyle: text.labelLarge?.copyWith(fontSize: 15),
          shape: pillShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, minTap),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          foregroundColor: onSurface,
          side: BorderSide(color: onVariant.withValues(alpha: 0.35)),
          textStyle: text.labelLarge,
          shape: pillShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, minTap),
          textStyle: text.labelLarge,
          shape: pillShape,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: pillShape,
        side: BorderSide.none,
        backgroundColor: high,
        selectedColor: primary,
        secondarySelectedColor: primary,
        checkmarkColor: scheme.onPrimary,
        labelStyle: text.labelLarge?.copyWith(color: onSurface),
        secondaryLabelStyle: text.labelLarge?.copyWith(color: scheme.onPrimary),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : onVariant,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? primary : highest,
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 6,
        activeTrackColor: dark ? Colors.white : primary,
        inactiveTrackColor: onSurface.withValues(alpha: 0.16),
        thumbColor: dark ? Colors.white : primary,
        overlayColor: primary.withValues(alpha: 0.14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: onSurface.withValues(alpha: 0.1),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: dark ? const Color(0xFF1A0E14) : Colors.white,
        unselectedLabelColor: onVariant,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: dark ? onSurface : const Color(0xFF2A1A22),
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        dividerColor: Colors.transparent,
        splashBorderRadius: BorderRadius.circular(Radii.pill),
        labelStyle: text.labelLarge,
        unselectedLabelStyle: text.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: inverse,
          borderRadius: BorderRadius.circular(Radii.xs),
        ),
        textStyle: text.bodySmall?.copyWith(color: onInverse),
      ),
      // Android: predictive back (peek at the previous screen while swiping).
      // Other platforms keep their framework defaults.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(),
        },
      ),
    );
  }
}
