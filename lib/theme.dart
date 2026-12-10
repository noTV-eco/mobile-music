import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';

/// Spacing scale (4dp grid, M3E). [Space.page] is the 16 dp page margin.
abstract final class Space {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
  static const double page = M3eSpace.page;
}

/// Corner radii from the M3E shape scale. Artists are circles; buttons are pills.
abstract final class Radii {
  /// Small thumbnails (list rows, mini player).
  static const double thumb = M3eShape.small;

  /// Cover art in grids, headers and the player.
  static const double cover = M3eShape.medium;

  /// Fields, cards, menus.
  static const double control = M3eShape.large;

  /// Top corners of bottom sheets, dialogs.
  static const double sheet = M3eShape.extraLarge;
}

/// Motion tokens (M3E). Springs live in [M3eMotion]; these are for implicit animations.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 350);
  static const Curve curve = M3eMotion.emphasized;
}

/// The app's own accent: used as seed only until the account has a theme.
const Color kMusicAccent = Color(0xFFD23A1C);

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

  static AccountTheme get _fallback => AccountTheme.fallback.copyWith(seed: kMusicAccent);

  /// M3E themes for the account theme (fallback: the music accent).
  static ThemeData light([AccountTheme? t]) => NoemtM3e.theme(t ?? _fallback, Brightness.light);
  static ThemeData dark([AccountTheme? t]) => NoemtM3e.theme(t ?? _fallback, Brightness.dark);

  /// Raised surface (mini player, docked bars).
  static Color raised(ColorScheme cs) => cs.surfaceContainer;

  /// Dynamic colour from the artwork: the account's colour style seeded with the cover colour, same brightness as
  /// the app. Without artwork it is the app theme. Cached by NoemtM3e.
  static ThemeData forArtwork(Color? art, AccountTheme account, Brightness brightness) {
    if (art == null || art.a < 0.5) return NoemtM3e.theme(account, brightness);
    return NoemtM3e.theme(account, brightness, seed: art.withValues(alpha: 1));
  }
}
