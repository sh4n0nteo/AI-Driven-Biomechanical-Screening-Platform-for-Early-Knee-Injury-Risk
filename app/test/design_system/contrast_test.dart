import 'dart:ui' show Color;

import 'package:acl_screening/design_system/contrast.dart';
import 'package:acl_screening/design_system/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.1 AA on every token pair the UI actually renders.
/// Text: 4.5:1 (1.4.3). Non-text UI and chart marks: 3:1 (1.4.11).
void main() {
  final palettes = [
    for (final accent in AccentScheme.values) ...[
      ('${accent.name} light', AppPalette.light(accent)),
      ('${accent.name} dark', AppPalette.dark(accent)),
    ],
  ];
  for (final (name, p) in palettes) {
    group('$name palette', () {
      final text = <String, (Color, Color)>{
        'text-primary on surface': (p.textPrimary, p.surface),
        'text-primary on bg': (p.textPrimary, p.bg),
        'text-primary on subtle': (p.textPrimary, p.subtle),
        'text-secondary on surface': (p.textSecondary, p.surface),
        'text-secondary on bg': (p.textSecondary, p.bg),
        'text-secondary on subtle': (p.textSecondary, p.subtle),
        'accent-text on surface': (p.accentText, p.surface),
        'on-accent on accent (primary button)': (p.onAccent, p.accent),
        'inverse text on inverse bg (demo pill)': (p.inverseText, p.inverseBg),
        'elevated on surface (LESS flagged label)': (p.elevated, p.surface),
        'elevated on bg': (p.elevated, p.bg),
        'elevated on subtle (selected row)': (p.elevated, p.subtle),
        'on-elevated-solid on elevated-solid (verdict block)': (p.onElevatedSolid, p.elevatedSolid),
        'error on surface': (p.errorFg, p.surface),
        'error on subtle (callout)': (p.errorFg, p.subtle),
      };
      final nonText = <String, (Color, Color)>{
        'focus ring on surface': (p.focusRing, p.surface),
        'focus ring on bg': (p.focusRing, p.bg),
        'accent rule on subtle (selection, callout)': (p.accentText, p.subtle),
        'series left on surface': (p.seriesLeft, p.surface),
        'series right on surface': (p.seriesRight, p.surface),
        'elevated bar on track': (p.elevated, p.subtle),
        'neutral bar on track': (p.markNeutral, p.subtle),
        'dashed outline on bg (unable to assess)': (p.markNeutral, p.bg),
      };

      text.forEach((label, pair) {
        test('$label >= 4.5:1', () {
          final ratio = contrastRatio(pair.$1, pair.$2);
          expect(ratio, greaterThanOrEqualTo(4.5), reason: '$label is ${ratio.toStringAsFixed(2)}:1');
        });
      });
      nonText.forEach((label, pair) {
        test('$label >= 3:1', () {
          final ratio = contrastRatio(pair.$1, pair.$2);
          expect(ratio, greaterThanOrEqualTo(3.0), reason: '$label is ${ratio.toStringAsFixed(2)}:1');
        });
      });
    });
  }

  test('contrast maths matches WCAG reference values', () {
    expect(contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)), closeTo(21, 0.01));
    expect(contrastRatio(const Color(0xFF777777), const Color(0xFFFFFFFF)), closeTo(4.48, 0.01));
  });
}
