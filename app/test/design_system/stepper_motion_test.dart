import 'package:acl_screening/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The stepper's two kept motions (D-033): the connector draws down from a
/// step as it completes, and the step's time counts up to what it measured.
/// Both are at rest at once under reduced motion.
void main() {
  Future<void> show(WidgetTester tester, StepStatus first) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: AppStepper(
          steps: [
            StepData(title: 'one', status: first, progress: 0.5, elapsedMs: 800),
            const StepData(title: 'two', status: StepStatus.pending),
          ],
        ),
      ),
    ),
  );

  void reduceMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  /// The connector's vertical scale: 0 not drawn, 1 drawn to the next step.
  double connector(WidgetTester tester) => tester
      .widgetList<Transform>(find.byType(Transform))
      .singleWhere((t) => t.alignment == Alignment.topCenter)
      .transform
      .storage[5];

  String time(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .firstWhere((s) => s.endsWith(' ms'));

  testWidgets('the connector draws on and the time counts up as a step completes', (tester) async {
    await show(tester, StepStatus.active);
    expect(connector(tester), 0);
    await show(tester, StepStatus.done);
    await tester.pump(Motion.base ~/ 2);
    expect(connector(tester), inExclusiveRange(0, 1));
    final mid = int.parse(time(tester).split(' ').first);
    expect(mid, inExclusiveRange(0, 800));
    await tester.pump(Motion.long);
    expect(connector(tester), 1);
    expect(time(tester), '800 ms');
  });

  testWidgets('reduced motion: the completed step is drawn and counted on its first frame', (tester) async {
    reduceMotion(tester);
    await show(tester, StepStatus.active);
    await show(tester, StepStatus.done);
    expect(connector(tester), 1);
    expect(time(tester), '800 ms');
  });

  testWidgets('reduced motion: nothing left running after a state change', (tester) async {
    reduceMotion(tester);
    for (final st in [StepStatus.pending, StepStatus.active, StepStatus.done]) {
      await show(tester, st);
      // A state change under zero durations leaves a one-frame ticker tail
      // (the glyph's switcher, unchanged by D-033) with nothing moving; it is
      // gone on the next frame that advances time.
      await tester.pump(Motion.fast);
      expect(tester.binding.transientCallbackCount, 0, reason: '$st');
    }
  });
}
