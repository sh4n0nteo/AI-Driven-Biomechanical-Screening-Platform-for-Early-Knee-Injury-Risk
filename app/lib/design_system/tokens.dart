import 'dart:ui' show Color, FontFeature;

import 'package:flutter/animation.dart' show Curve, Curves;
import 'package:flutter/painting.dart' show TextStyle, FontWeight;

/// Design tokens: the only place raw colour, size and timing values live.
/// Components read these through [AppPalette] (via the theme extension) and
/// the static spacing/type/motion classes below. No component uses a raw hex.

/// Accent candidates under review in the /design-system gallery.
/// Once one is chosen, the others are deleted and [appAccent] becomes fixed.
enum AccentScheme { monochrome, steel, orange }

/// The accent the app ships with (provisional until chosen).
const AccentScheme appAccent = AccentScheme.monochrome;

/// Colour roles. One instance per theme; dark is derived from the same roles.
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
    required this.accentSubtle,
    required this.onAccent,
    required this.focusRing,
    required this.inverseBg,
    required this.inverseText,
    required this.elevatedFg,
    required this.elevatedBg,
    required this.elevatedBorder,
    required this.typicalFg,
    required this.typicalBg,
    required this.typicalBorder,
    required this.insufficientFg,
    required this.insufficientBg,
    required this.insufficientBorder,
    required this.errorFg,
    required this.errorBg,
    required this.errorBorder,
    required this.seriesLeft,
    required this.seriesRight,
    required this.referenceBand,
    required this.overlayScrim,
    required this.shadow,
  });

  // Neutrals (slate).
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

  // Brand: ink plus one accent. Accent = primary actions, focus, selection only.
  final Color ink;
  final Color accent;

  /// Accent used as text/glyph colour (links, selected labels). Lighter in dark.
  final Color accentText;
  final Color accentSubtle;
  final Color onAccent;

  /// Keyboard focus ring. Same hue as the accent, tuned for >= 3:1 against
  /// surface and bg in each theme (WCAG 1.4.11).
  final Color focusRing;

  /// High-contrast neutral pair for the persistent "Demo data" pill.
  final Color inverseBg;
  final Color inverseText;

  // Semantic: risk states. Never reused as brand colours.
  final Color elevatedFg;
  final Color elevatedBg;
  final Color elevatedBorder;
  final Color typicalFg;
  final Color typicalBg;
  final Color typicalBorder;
  final Color insufficientFg;
  final Color insufficientBg;

  /// Drawn dashed: the dash pattern is part of the "insufficient" signal.
  final Color insufficientBorder;

  /// App/system errors only. Never used for risk (red reads as alarm).
  final Color errorFg;
  final Color errorBg;
  final Color errorBorder;

  // Data visualisation. Left/right are told apart by line style + label too.
  final Color seriesLeft;
  final Color seriesRight;
  final Color referenceBand;

  // Overlays.
  final Color overlayScrim;
  final Color shadow;

  static const _lightBase = AppPalette(
    bg: Color(0xFFF7F8FA),
    surface: Color(0xFFFFFFFF),
    subtle: Color(0xFFF1F3F6),
    border: Color(0xFFE4E7EC),
    borderStrong: Color(0xFFD0D5DD),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475467),
    textTertiary: Color(0xFF98A2B3),
    ink: Color(0xFF0B1220),
    accent: Color(0xFF4F46E5),
    accentText: Color(0xFF4F46E5),
    accentSubtle: Color(0xFFEEF0FF),
    onAccent: Color(0xFFFFFFFF),
    focusRing: Color(0xFF4F46E5),
    inverseBg: Color(0xFF0B1220),
    inverseText: Color(0xFFF7F8FA),
    elevatedFg: Color(0xFFC2410C),
    elevatedBg: Color(0xFFFFF4ED),
    elevatedBorder: Color(0xFFF9C9A8),
    typicalFg: Color(0xFF0F766E),
    typicalBg: Color(0xFFECFDF8),
    typicalBorder: Color(0xFFA7E3D5),
    insufficientFg: Color(0xFF475467),
    insufficientBg: Color(0xFFF1F3F6),
    insufficientBorder: Color(0xFF98A2B3),
    errorFg: Color(0xFFB42318),
    errorBg: Color(0xFFFEF3F2),
    errorBorder: Color(0xFFFDA29B),
    seriesLeft: Color(0xFF0F172A),
    seriesRight: Color(0xFF667085),
    referenceBand: Color(0xFFEEF0F3),
    overlayScrim: Color(0x660B1220),
    shadow: Color(0x1A0B1220),
  );

  static const _darkBase = AppPalette(
    bg: Color(0xFF0B0F17),
    surface: Color(0xFF111723),
    subtle: Color(0xFF182030),
    border: Color(0xFF242D3D),
    borderStrong: Color(0xFF334055),
    textPrimary: Color(0xFFE7EBF1),
    textSecondary: Color(0xFFA6B0BF),
    textTertiary: Color(0xFF677387),
    ink: Color(0xFFE7EBF1),
    accent: Color(0xFF4F46E5),
    accentText: Color(0xFFA5B4FC),
    accentSubtle: Color(0xFF1E1F4A),
    onAccent: Color(0xFFFFFFFF),
    focusRing: Color(0xFF818CF8),
    inverseBg: Color(0xFFE7EBF1),
    inverseText: Color(0xFF0B1220),
    elevatedFg: Color(0xFFFB923C),
    elevatedBg: Color(0xFF2A170C),
    elevatedBorder: Color(0xFF6B2F12),
    typicalFg: Color(0xFF2DD4BF),
    typicalBg: Color(0xFF0B2622),
    typicalBorder: Color(0xFF155E56),
    insufficientFg: Color(0xFFA6B0BF),
    insufficientBg: Color(0xFF182030),
    insufficientBorder: Color(0xFF5B6678),
    errorFg: Color(0xFFF97066),
    errorBg: Color(0xFF2D1513),
    errorBorder: Color(0xFF7A271A),
    seriesLeft: Color(0xFFE7EBF1),
    seriesRight: Color(0xFF8C97A8),
    referenceBand: Color(0xFF1A2232),
    overlayScrim: Color(0x99000000),
    shadow: Color(0x66000000),
  );

  /// Light palette for an accent scheme. Defaults to the app's current scheme.
  static AppPalette light([AccentScheme accent = appAccent]) => _lightBase._withAccent(accent, dark: false);

  /// Dark palette for an accent scheme, derived from the same roles.
  static AppPalette dark([AccentScheme accent = appAccent]) => _darkBase._withAccent(accent, dark: true);

  AppPalette _withAccent(AccentScheme accent, {required bool dark}) => switch ((accent, dark)) {
    // Monochrome: actions are ink on light, near-white on dark. Colour on
    // screen then only ever means something (risk state, SHAP direction).
    (AccentScheme.monochrome, false) => _copy(
      accent: const Color(0xFF0B1220),
      accentText: const Color(0xFF0F172A),
      accentSubtle: const Color(0xFFE9ECF1),
      onAccent: const Color(0xFFFFFFFF),
      focusRing: const Color(0xFF0B1220),
    ),
    (AccentScheme.monochrome, true) => _copy(
      accent: const Color(0xFFE7EBF1),
      accentText: const Color(0xFFFFFFFF),
      accentSubtle: const Color(0xFF232B3A),
      onAccent: const Color(0xFF0B1220),
      focusRing: const Color(0xFFE7EBF1),
    ),
    // Steel: a desaturated blue-grey, clearly not a semantic colour.
    (AccentScheme.steel, false) => _copy(
      accent: const Color(0xFF3B5A74),
      accentText: const Color(0xFF3B5A74),
      accentSubtle: const Color(0xFFE8EEF3),
      onAccent: const Color(0xFFFFFFFF),
      focusRing: const Color(0xFF3B5A74),
    ),
    (AccentScheme.steel, true) => _copy(
      accent: const Color(0xFF3B5A74),
      accentText: const Color(0xFF9DB6CB),
      accentSubtle: const Color(0xFF1A2633),
      onAccent: const Color(0xFFFFFFFF),
      focusRing: const Color(0xFF8FAAC1),
    ),
    // Orange: orange becomes the action colour, so the risk pair has to move
    // off orange or every primary button would read as a risk flag.
    // Elevated -> magenta, typical -> blue (a weaker colour-blind pair).
    (AccentScheme.orange, false) => _copy(
      accent: const Color(0xFFC2410C),
      accentText: const Color(0xFFC2410C),
      accentSubtle: const Color(0xFFFFF1E8),
      onAccent: const Color(0xFFFFFFFF),
      focusRing: const Color(0xFFC2410C),
      elevatedFg: const Color(0xFFA21CAF),
      elevatedBg: const Color(0xFFFDF4FF),
      elevatedBorder: const Color(0xFFF0ABFC),
      typicalFg: const Color(0xFF1D4ED8),
      typicalBg: const Color(0xFFEFF6FF),
      typicalBorder: const Color(0xFFBFDBFE),
    ),
    (AccentScheme.orange, true) => _copy(
      accent: const Color(0xFFC2410C),
      accentText: const Color(0xFFFB923C),
      accentSubtle: const Color(0xFF2A1609),
      onAccent: const Color(0xFFFFFFFF),
      focusRing: const Color(0xFFFB923C),
      elevatedFg: const Color(0xFFE879F9),
      elevatedBg: const Color(0xFF2A0E2E),
      elevatedBorder: const Color(0xFF701A75),
      typicalFg: const Color(0xFF60A5FA),
      typicalBg: const Color(0xFF0C1A33),
      typicalBorder: const Color(0xFF1E3A8A),
    ),
  };

  AppPalette _copy({
    Color? accent,
    Color? accentText,
    Color? accentSubtle,
    Color? onAccent,
    Color? focusRing,
    Color? elevatedFg,
    Color? elevatedBg,
    Color? elevatedBorder,
    Color? typicalFg,
    Color? typicalBg,
    Color? typicalBorder,
  }) => AppPalette(
    bg: bg,
    surface: surface,
    subtle: subtle,
    border: border,
    borderStrong: borderStrong,
    textPrimary: textPrimary,
    textSecondary: textSecondary,
    textTertiary: textTertiary,
    ink: ink,
    accent: accent ?? this.accent,
    accentText: accentText ?? this.accentText,
    accentSubtle: accentSubtle ?? this.accentSubtle,
    onAccent: onAccent ?? this.onAccent,
    focusRing: focusRing ?? this.focusRing,
    inverseBg: inverseBg,
    inverseText: inverseText,
    elevatedFg: elevatedFg ?? this.elevatedFg,
    elevatedBg: elevatedBg ?? this.elevatedBg,
    elevatedBorder: elevatedBorder ?? this.elevatedBorder,
    typicalFg: typicalFg ?? this.typicalFg,
    typicalBg: typicalBg ?? this.typicalBg,
    typicalBorder: typicalBorder ?? this.typicalBorder,
    insufficientFg: insufficientFg,
    insufficientBg: insufficientBg,
    insufficientBorder: insufficientBorder,
    errorFg: errorFg,
    errorBg: errorBg,
    errorBorder: errorBorder,
    seriesLeft: seriesLeft,
    seriesRight: seriesRight,
    referenceBand: referenceBand,
    overlayScrim: overlayScrim,
    shadow: shadow,
  );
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
