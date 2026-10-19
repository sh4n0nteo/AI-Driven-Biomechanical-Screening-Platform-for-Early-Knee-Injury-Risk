import 'package:acl_screening/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.1.1: everything that responds to a click also responds to the
/// keyboard. Attribution rows (seek to frame) and tappable cards were
/// pointer-only before D-031.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Center(child: SizedBox(width: 600, child: child)),
      ),
    ),
  );

  Future<void> tabThenEnter(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  testWidgets('attribution row: Tab focuses, Enter activates', (tester) async {
    var taps = 0;
    await pump(
      tester,
      AttributionRow(sentence: 's', value: '1', attribution: 0.4, maxAbsAttribution: 1, onTap: () => taps++),
    );
    await tabThenEnter(tester);
    expect(taps, 1);
  });

  testWidgets('tappable card: Tab shows the focus ring, Enter activates', (tester) async {
    var taps = 0;
    await pump(tester, AppCard(onTap: () => taps++, child: const Text('c')));
    final ringColor = AppPalette.light.focusRing;
    final ring = find.byWidgetPredicate((w) {
      if (w is! AnimatedContainer) return false;
      final d = w.decoration;
      return d is BoxDecoration && d.border is Border && (d.border! as Border).top.color == ringColor;
    });
    expect(ring, findsNothing);
    await tabThenEnter(tester);
    // Before D-031 the card's InkWell took focus but drew only a faint overlay.
    expect(ring, findsOneWidget);
    expect(taps, 1);
  });

  testWidgets('Tab finishes one card before the next, even side by side', (tester) async {
    final order = <String>[];
    Widget card(String id) => Expanded(
      child: AppCard(
        child: Column(
          children: [
            for (final n in [1, 2])
              AttributionRow(
                sentence: '$id$n',
                value: '1',
                attribution: 0.4,
                maxAbsAttribution: 1,
                onTap: () => order.add('$id$n'),
              ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox(width: 1200, child: Row(children: [card('a'), card('b')])),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tabThenEnter(tester);
    }
    // Reading order across the row would give a1, b1, a2, b2.
    expect(order, ['a1', 'a2', 'b1', 'b2']);
  });

  testWidgets('a row without onTap is not a tab stop', (tester) async {
    var taps = 0;
    await pump(
      tester,
      Column(
        children: [
          const AttributionRow(sentence: 's', value: '1', attribution: 0.4, maxAbsAttribution: 1),
          AppCard(onTap: () => taps++, child: const Text('c')),
        ],
      ),
    );
    // The first Tab skips the inert row and lands on the card.
    await tabThenEnter(tester);
    expect(taps, 1);
  });
}
