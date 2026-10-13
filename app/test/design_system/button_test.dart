import 'package:acl_screening/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.4.7: keyboard focus must be visible, including on a primary button
/// whose fill is the same colour as the focus ring (the light theme).
void main() {
  for (final accent in AccentScheme.values) {
    for (final dark in [false, true]) {
      testWidgets(
        'focused primary button draws an offset ring (${accent.name}, ${dark ? 'dark' : 'light'})',
        (tester) async {
          final controller = WidgetStatesController();
          addTearDown(controller.dispose);
          final theme = dark ? AppTheme.dark(accent: accent) : AppTheme.light(accent: accent);
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: Center(
                  child: AppButton.primary(label: 'x', onPressed: () {}, statesController: controller),
                ),
              ),
            ),
          );
          final ring = find.byWidgetPredicate((w) {
            if (w is! DecoratedBox) return false;
            final d = w.decoration;
            return d is BoxDecoration &&
                d.border is Border &&
                (d.border! as Border).top.color == theme.extension<AppTokens>()!.palette.focusRing;
          });
          expect(ring, findsNothing);

          controller.update(WidgetState.focused, true);
          await tester.pump();
          await tester.pump();
          expect(ring, findsOneWidget);

          // The ring sits outside the button, so it never paints over the fill.
          final ringRect = tester.getRect(ring);
          final buttonRect = tester.getRect(find.byType(TextButton));
          expect(ringRect.left, lessThan(buttonRect.left));
          expect(ringRect.right, greaterThan(buttonRect.right));
        },
      );
    }
  }
}
