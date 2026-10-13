import 'dart:ui' show Color, FontFeature;

import 'package:flutter/animation.dart' show Curve, Curves;
import 'package:flutter/painting.dart' show TextStyle, FontWeight;

/// Design tokens: the only place raw colour, size and timing values live.
/// Components read these through [AppPalette] (via the theme extension) and
/// the static spacing/type/motion classes below. No component uses a raw hex.

/// Accent candidates under review in the /design-system gallery. Once one
/// is chosen, the others are deleted and [appAccent] becomes fixed.
enum AccentScheme { graphite, forest, bronze }

/// The accent the app ships with (provisional until chosen).
const AccentScheme appAccent = AccentScheme.forest;

/// Colour roles. One instance per theme; dark is derived from the same roles.
///
/// Colour policy (after clinical lab reports, which colour only the abnormal
/// value): the chrome is neutral grey plus one accent for actions, focus and
/// selection. Exactly one risk colour exists, [elevated], and it is always
/// solid, never a translucent tint. "Not flagged" and "unable to assess" are
/// neutral, so the screen never implies an athlete is cleared or safe.
class AppPalette {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.subtle,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.ink,
    required this.accent,
    required this.accentText,
    required this.onAccent,
    required this.focusRing,
    required this.inverseBg,
    required this.inverseText,
    required this.elevated,
    required this.elevatedSolid,
    required this.onElevatedSolid,
    required this.markNeutral,
    required this.errorFg,
    required this.seriesLeft,
    required this.seriesRight,
    required this.referenceBand,
    required this.overlayScrim,
    required this.shadow,
  });

  final Color bg;
  final Color surface;
  final Color subtle;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;

  /// Below 4.5:1 on surface. Use only for placeholders, disabled text and
  /// decorative separators, never for information a reader needs.
  final Color textTertiary;
  final Color ink;

  /// Fill for primary actions.
  final Color accent;

  /// Accent as text or glyph colour (links, selected labels, icons).
  final Color accentText;
  final Color onAccent;

  /// Keyboard focus ring, >= 3:1 against surface and bg (WCAG 1.4.11).
  final Color focusRing;

  /// High-contrast neutral pair for the persistent "Demo data" pill.
  final Color inverseBg;
  final Color inverseText;

  /// The only risk colour: text, icons and data marks for an elevated finding.
  final Color elevated;

  /// Solid fill for the elevated verdict block.
  final Color elevatedSolid;
  final Color onElevatedSolid;

  /// Data marks with no risk meaning (e.g. attributions toward "not flagged").
  final Color markNeutral;

  /// App and system faults only. Never used for risk (red reads as alarm).
  final Color errorFg;

  /// Chart series. Left and right also differ by line style and label.
  final Color seriesLeft;
  final Color seriesRight;
  final Color referenceBand;
  final Color overlayScrim;
  final Color shadow;

  static AppPalette light([AccentScheme accent = appAccent]) => _of(accent, dark: false);

  static AppPalette dark([AccentScheme accent = appAccent]) => _of(accent, dark: true);

  static AppPalette _of(AccentScheme accent, {required bool dark}) => switch ((accent, dark)) {
    (AccentScheme.graphite, false) => const AppPalette(
      bg: Color(0xFFF7F7F5),
      surface: Color(0xFFFFFFFF),
      subtle: Color(0xFFF1F1EF),
      border: Color(0xFFE4E4E1),
      borderStrong: Color(0xFFD2D2CE),
      textPrimary: Color(0xFF171717),
      textSecondary: Color(0xFF525252),
      textTertiary: Color(0xFFA3A3A3),
      ink: Color(0xFF171717),
      accent: Color(0xFF171717),
      accentText: Color(0xFF171717),
      onAccent: Color(0xFFFFFFFF),
      focusRing: Color(0xFF171717),
      inverseBg: Color(0xFF171717),
      inverseText: Color(0xFFFAFAF9),
      elevated: Color(0xFFC2410C),
      elevatedSolid: Color(0xFFC2410C),
      onElevatedSolid: Color(0xFFFFFFFF),
      markNeutral: Color(0xFF737373),
      errorFg: Color(0xFFB42318),
      seriesLeft: Color(0xFF171717),
      seriesRight: Color(0xFF737373),
      referenceBand: Color(0xFFEFEFEC),
      overlayScrim: Color(0x66171717),
      shadow: Color(0x1A000000),
    ),
    (AccentScheme.graphite, true) => const AppPalette(
      bg: Color(0xFF121212),
      surface: Color(0xFF1A1A1A),
      subtle: Color(0xFF222222),
      border: Color(0xFF2C2C2C),
      borderStrong: Color(0xFF3D3D3D),
      textPrimary: Color(0xFFEDEDED),
      textSecondary: Color(0xFFA3A3A3),
      textTertiary: Color(0xFF6E6E6E),
      ink: Color(0xFFEDEDED),
      accent: Color(0xFFEDEDED),
      accentText: Color(0xFFFFFFFF),
      onAccent: Color(0xFF171717),
      focusRing: Color(0xFFEDEDED),
      inverseBg: Color(0xFFEDEDED),
      inverseText: Color(0xFF171717),
      elevated: Color(0xFFFF8A4C),
      elevatedSolid: Color(0xFFC2410C),
      onElevatedSolid: Color(0xFFFFFFFF),
      markNeutral: Color(0xFF8F8F8F),
      errorFg: Color(0xFFF97066),
      seriesLeft: Color(0xFFEDEDED),
      seriesRight: Color(0xFF8F8F8F),
      referenceBand: Color(0xFF232323),
      overlayScrim: Color(0x99000000),
      shadow: Color(0x66000000),
    ),
    (AccentScheme.forest, false) => const AppPalette(
      bg: Color(0xFFF7F7F5),
      surface: Color(0xFFFFFFFF),
      subtle: Color(0xFFF1F1EF),
      border: Color(0xFFE4E4E1),
      borderStrong: Color(0xFFD2D2CE),
      textPrimary: Color(0xFF171717),
      textSecondary: Color(0xFF525252),
      textTertiary: Color(0xFFA3A3A3),
      ink: Color(0xFF171717),
      accent: Color(0xFF2D5A47),
      accentText: Color(0xFF2D5A47),
      onAccent: Color(0xFFFFFFFF),
      focusRing: Color(0xFF2D5A47),
      inverseBg: Color(0xFF171717),
      inverseText: Color(0xFFFAFAF9),
      elevated: Color(0xFFC2410C),
      elevatedSolid: Color(0xFFC2410C),
      onElevatedSolid: Color(0xFFFFFFFF),
      markNeutral: Color(0xFF737373),
      errorFg: Color(0xFFB42318),
      seriesLeft: Color(0xFF171717),
      seriesRight: Color(0xFF737373),
      referenceBand: Color(0xFFEFEFEC),
      overlayScrim: Color(0x66171717),
      shadow: Color(0x1A000000),
    ),
    (AccentScheme.forest, true) => const AppPalette(
      bg: Color(0xFF121212),
      surface: Color(0xFF1A1A1A),
      subtle: Color(0xFF222222),
      border: Color(0xFF2C2C2C),
      borderStrong: Color(0xFF3D3D3D),
      textPrimary: Color(0xFFEDEDED),
      textSecondary: Color(0xFFA3A3A3),
      textTertiary: Color(0xFF6E6E6E),
      ink: Color(0xFFEDEDED),
      accent: Color(0xFF2D5A47),
      accentText: Color(0xFF93C5AE),
      onAccent: Color(0xFFFFFFFF),
      focusRing: Color(0xFF7FB59C),
      inverseBg: Color(0xFFEDEDED),
      inverseText: Color(0xFF171717),
      elevated: Color(0xFFFF8A4C),
      elevatedSolid: Color(0xFFC2410C),
      onElevatedSolid: Color(0xFFFFFFFF),
      markNeutral: Color(0xFF8F8F8F),
      errorFg: Color(0xFFF97066),
      seriesLeft: Color(0xFFEDEDED),
      seriesRight: Color(0xFF8F8F8F),
      referenceBand: Color(0xFF232323),
      overlayScrim: Color(0x99000000),
      shadow: Color(0x66000000),
    ),
    (AccentScheme.bronze, false) => const AppPalette(
      bg: Color(0xFFF7F7F5),
      surface: Color(0xFFFFFFFF),
      subtle: Color(0xFFF1F1EF),
      border: Color(0xFFE4E4E1),
      borderStrong: Color(0xFFD2D2CE),
      textPrimary: Color(0xFF171717),
      textSecondary: Color(0xFF525252),
      textTertiary: Color(0xFFA3A3A3),
      ink: Color(0xFF171717),
      accent: Color(0xFF7A5A2B),
      accentText: Color(0xFF7A5A2B),
      onAccent: Color(0xFFFFFFFF),
      focusRing: Color(0xFF7A5A2B),
      inverseBg: Color(0xFF171717),
      inverseText: Color(0xFFFAFAF9),
      elevated: Color(0xFFC2410C),
      elevatedSolid: Color(0xFFC2410C),
      onElevatedSolid: Color(0xFFFFFFFF),
      markNeutral: Color(0xFF737373),
      errorFg: Color(0xFFB42318),
      seriesLeft: Color(0xFF171717),
      seriesRight: Color(0xFF737373),
      referenceBand: Color(0xFFEFEFEC),
      overlayScrim: Color(0x66171717),
      shadow: Color(0x1A000000),
    ),
    (AccentScheme.bronze, true) => const AppPalette(
      bg: Color(0xFF121212),
      surface: Color(0xFF1A1A1A),
      subtle: Color(0xFF222222),
      border: Color(0xFF2C2C2C),
      borderStrong: Color(0xFF3D3D3D),
      textPrimary: Color(0xFFEDEDED),
      textSecondary: Color(0xFFA3A3A3),
      textTertiary: Color(0xFF6E6E6E),
      ink: Color(0xFFEDEDED),
      accent: Color(0xFF7A5A2B),
      accentText: Color(0xFFD2B482),
      onAccent: Color(0xFFFFFFFF),
      focusRing: Color(0xFFC4A36E),
      inverseBg: Color(0xFFEDEDED),
      inverseText: Color(0xFF171717),
      elevated: Color(0xFFFF8A4C),
      elevatedSolid: Color(0xFFC2410C),
      onElevatedSolid: Color(0xFFFFFFFF),
      markNeutral: Color(0xFF8F8F8F),
      errorFg: Color(0xFFF97066),
      seriesLeft: Color(0xFFEDEDED),
      seriesRight: Color(0xFF8F8F8F),
      referenceBand: Color(0xFF232323),
      overlayScrim: Color(0x99000000),
      shadow: Color(0x66000000),
    ),
  };
}

/// 4px spacing grid.
abstract final class Space {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x10 = 40;
  static const double x12 = 48;
  static const double x16 = 64;
}

/// Sharp corners: a technical, instrument-like feel rather than soft cards.
abstract final class Radii {
  static const double card = 4;
  static const double control = 2;

  /// Pills are deliberately not round either.
  static const double pill = 2;

  /// Data marks: bars, meter segments, progress tracks.
  static const double mark = 1;
}

abstract final class Borders {
  static const double hairline = 1;
  static const double focusRing = 2;
}

/// Layout breakpoints and widths.
abstract final class Layout {
  /// Below this: single column, nav collapses to a top menu.
  static const double compact = 768;

  /// Below this (and >= compact): two columns, collapsed nav rail.
  static const double expanded = 1280;
  static const double contentMaxWidth = 1440;
  static const double navRailWide = 232;
  static const double navRailNarrow = 72;
  static const double topBarHeight = 56;
  static const double controlHeight = 36;
  static const double controlHeightSmall = 28;
}

/// Motion: short, ease-out, no bounce. Zeroed when reduced motion is requested.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 200);
  static const Curve curve = Curves.easeOut;
}

/// Type scale 12/13/14/16/20/24/32; weights 400/500/600 only.
///
/// Tabular figures are applied to numeric text only, via [TabularFigures]:
/// Inter's `tnum` also makes punctuation such as the hyphen tabular, which
/// opens visible gaps in words like "Elevated-risk" if applied to prose.
abstract final class TypeScale {
  static const String sansFamily = 'Inter';
  static const String monoFamily = 'JetBrainsMono';
  static const List<FontFeature> tnum = [FontFeature.tabularFigures()];

  static const FontWeight regular = FontWeight.w400;
  static const FontWeight medium = FontWeight.w500;
  static const FontWeight semibold = FontWeight.w600;

  static TextStyle _s(
    double size,
    double height,
    FontWeight weight, {
    double tracking = 0,
    String family = sansFamily,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: height / size,
    fontWeight: weight,
    letterSpacing: tracking,
    fontFeatures: family == monoFamily ? tnum : null,
  );

  // Headings >= 20px get slight negative tracking.
  static final TextStyle display = _s(32, 40, semibold, tracking: -0.64);
  static final TextStyle h1 = _s(24, 32, semibold, tracking: -0.40);
  static final TextStyle h2 = _s(20, 28, semibold, tracking: -0.25);
  static final TextStyle title = _s(16, 24, semibold);
  static final TextStyle bodyLarge = _s(16, 24, regular);
  static final TextStyle body = _s(14, 20, regular);
  static final TextStyle bodyStrong = _s(14, 20, medium);
  static final TextStyle small = _s(13, 18, regular);
  static final TextStyle smallStrong = _s(13, 18, medium);
  static final TextStyle caption = _s(12, 16, regular);

  /// Section labels: 12px uppercase, +0.04em tracking. Apply `.toUpperCase()`
  /// to the string (Flutter has no text-transform).
  static final TextStyle label = _s(12, 16, medium, tracking: 0.48);

  /// Runtime details panel only.
  static final TextStyle mono = _s(13, 18, regular, family: monoFamily);
  static final TextStyle monoStrong = _s(13, 18, medium, family: monoFamily);
}

/// `style.tabular`: tabular figures for any text that shows numbers, so
/// values in columns, counters and timers never jitter as digits change.
extension TabularFigures on TextStyle {
  TextStyle get tabular => copyWith(fontFeatures: TypeScale.tnum);
}
