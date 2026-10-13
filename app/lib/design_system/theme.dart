import 'package:flutter/material.dart';

import 'tokens.dart';

/// Exposes the token palette through the theme so every widget reads colours
/// from one place, and light/dark switch by swapping a single object.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens(this.palette, {this.instrument = appInstrumentDetails});

  final AppPalette palette;

  /// The instrument detail layer (see [appInstrumentDetails]).
  final bool instrument;

  @override
  AppTokens copyWith({AppPalette? palette, bool? instrument}) =>
      AppTokens(palette ?? this.palette, instrument: instrument ?? this.instrument);

  // Theme changes are instant; colour interpolation between palettes would
  // briefly produce off-token colours.
  @override
  AppTokens lerp(AppTokens? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension AppThemeContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppTokens>()!.palette;

  bool get instrument => Theme.of(this).extension<AppTokens>()!.instrument;

  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// Motion duration, zeroed when the user asks for reduced motion.
  Duration motion(Duration d) => reduceMotion ? Duration.zero : d;
}

abstract final class AppTheme {
  static ThemeData light({AccentScheme accent = appAccent, bool instrument = appInstrumentDetails}) =>
      _build(AppPalette.light(accent), Brightness.light, instrument);
  static ThemeData dark({AccentScheme accent = appAccent, bool instrument = appInstrumentDetails}) =>
      _build(AppPalette.dark(accent), Brightness.dark, instrument);

  static ThemeData _build(AppPalette p, Brightness brightness, bool instrument) {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.ink,
      onSecondary: p.surface,
      error: p.errorFg,
      onError: p.surface,
      surface: p.surface,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.bg,
      surfaceContainer: p.subtle,
      surfaceContainerHigh: p.subtle,
      surfaceContainerHighest: p.subtle,
      outline: p.borderStrong,
      outlineVariant: p.border,
      shadow: p.shadow,
      scrim: p.overlayScrim,
      inverseSurface: p.inverseBg,
      onInverseSurface: p.inverseText,
    );

    TextStyle c(TextStyle s, Color color) => s.copyWith(color: color);

    final textTheme = TextTheme(
      displayLarge: c(TypeScale.display, p.textPrimary),
      displayMedium: c(TypeScale.display, p.textPrimary),
      displaySmall: c(TypeScale.h1, p.textPrimary),
      headlineLarge: c(TypeScale.h1, p.textPrimary),
      headlineMedium: c(TypeScale.h1, p.textPrimary),
      headlineSmall: c(TypeScale.h2, p.textPrimary),
      titleLarge: c(TypeScale.h2, p.textPrimary),
      titleMedium: c(TypeScale.title, p.textPrimary),
      titleSmall: c(TypeScale.bodyStrong, p.textPrimary),
      bodyLarge: c(TypeScale.bodyLarge, p.textPrimary),
      bodyMedium: c(TypeScale.body, p.textPrimary),
      bodySmall: c(TypeScale.small, p.textSecondary),
      labelLarge: c(TypeScale.bodyStrong, p.textPrimary),
      labelMedium: c(TypeScale.smallStrong, p.textPrimary),
      labelSmall: c(TypeScale.label, p.textSecondary),
    );

    final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.control));
    OutlineInputBorder inputBorder(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.control),
      borderSide: BorderSide(color: color, width: width),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: TypeScale.sansFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.surface,
      dividerColor: p.border,
      // Calm interactions: no ink ripples, subtle hover fills instead.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: p.subtle,
      focusColor: p.subtle,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: [AppTokens(p, instrument: instrument)],
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: p.textSecondary, size: 18),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 300),
        textStyle: TypeScale.caption.copyWith(color: p.inverseText),
        padding: const EdgeInsets.symmetric(horizontal: Space.x2, vertical: Space.x1 + 2),
        decoration: BoxDecoration(
          color: p.inverseBg,
          borderRadius: BorderRadius.circular(Radii.control),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 12, offset: const Offset(0, 4))],
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(Radii.mark),
        thumbColor: WidgetStatePropertyAll(p.borderStrong),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.x3, vertical: Space.x2 + 2),
        hintStyle: TypeScale.body.copyWith(color: p.textTertiary),
        labelStyle: TypeScale.body.copyWith(color: p.textSecondary),
        border: inputBorder(p.border),
        enabledBorder: inputBorder(p.border),
        focusedBorder: inputBorder(p.focusRing, Borders.focusRing),
        errorBorder: inputBorder(p.errorFg),
      ),
      // Overlays are the only place shadows appear.
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: p.border),
        ),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: p.shadow,
        textStyle: TypeScale.body.copyWith(color: p.textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: p.border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentText,
          textStyle: TypeScale.bodyStrong,
          shape: controlShape,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.accent,
        selectionColor: p.accent.withValues(alpha: 0.24),
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values) platform: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}
