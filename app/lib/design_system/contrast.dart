import 'dart:math' as math;
import 'dart:ui' show Color;

/// WCAG 2.1 contrast maths, used by the gallery (to display ratios) and by
/// the token contrast test (to enforce AA).

double _channel(double c) => c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// Relative luminance per WCAG 2.1 (alpha ignored; tokens used for text are opaque).
double relativeLuminance(Color c) => 0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Hex string for display, e.g. "#4F46E5".
String hexOf(Color c) {
  String two(double v) => (v * 255).round().toRadixString(16).padLeft(2, '0').toUpperCase();
  final rgb = '#${two(c.r)}${two(c.g)}${two(c.b)}';
  return c.a < 1 ? '$rgb @ ${(c.a * 100).round()}%' : rgb;
}
