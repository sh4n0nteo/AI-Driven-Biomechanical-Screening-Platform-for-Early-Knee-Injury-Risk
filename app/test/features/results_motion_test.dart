import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/app/routes.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/features/results/results_page.dart';
import 'package:acl_screening/features/results/score_card.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// The results choreography and reduced motion everywhere (D-033): the reveal
/// lands within Motion.revealCap, a click or key skips it to rest, and under
/// reduced motion no screen runs a ticker after its first frame.
void main() {
  Future<void> pumpApp(WidgetTester tester, {bool reduce = false}) async {
    if (reduce) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    }
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [pipelineProvider.overrideWithValue(MockScreeningPipeline(speed: 0, delay: (_) async {}))],
        child: const ScreeningApp(),
      ),
    );
    await tester.pump();
  }

  GoRouter router(WidgetTester tester) =>
      tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;

  /// Runs demo trial A from Home and stops on the first frame the result is
  /// on screen: the reveal's frame zero.
  Future<void> runToResult(WidgetTester tester) async {
    await tester.tap(find.text(S.startScreening).first);
    for (var i = 0; i < 30; i++) {
      await tester.pump(Motion.fast);
    }
    await tester.tap(find.text(S.demoTrialA));
    for (var i = 0; i < 400 && find.byType(ResultsPage).evaluate().isEmpty; i++) {
      await tester.pump(Motion.fast ~/ 10);
    }
    expect(find.byType(ResultsPage), findsOneWidget);
  }

  String scoreLine(WidgetTester tester) => tester
      .widgetList<Text>(find.descendant(of: find.byType(ResultsPage), matching: find.byType(Text)))
      .map((t) => t.data ?? t.textSpan!.toPlainText())
      .firstWhere((s) => s.contains('(range'));

  Animation<double> clock(WidgetTester tester) => Reveal.maybeOf(tester.element(find.byType(ScoreCard)))!;

  testWidgets('the results reveal is moving just before the cap and at rest at it', (tester) async {
    await pumpApp(tester);
    await runToResult(tester);
    await tester.pump(Motion.revealCap - Motion.fast);
    expect(clock(tester).value, lessThan(1), reason: 'the reveal should still be running');
    await tester.pump(Motion.fast);
    expect(clock(tester).value, 1, reason: 'everything must be at rest by Motion.revealCap');
    // The clock's ticker stops on the frame after it lands.
    await tester.pump(Motion.fast);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('a click during the reveal jumps it to rest', (tester) async {
    await pumpApp(tester);
    await runToResult(tester);
    await tester.pump(Motion.base);
    final mid = scoreLine(tester);
    await tester.tapAt(const Offset(900, 1800));
    await tester.pump();
    expect(clock(tester).value, 1);
    final rest = scoreLine(tester);
    expect(rest, isNot(mid), reason: 'the count was mid-way and must now show its final line');
    // The final line is what the reveal lands on anyway.
    await tester.pump(Motion.revealCap);
    expect(scoreLine(tester), rest);
  });

  testWidgets('a key press during the reveal jumps it to rest', (tester) async {
    await pumpApp(tester);
    await runToResult(tester);
    await tester.pump(Motion.base);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(clock(tester).value, 1);
  });

  testWidgets('reduced motion: every screen is at rest with no ticker after its first frame', (tester) async {
    await pumpApp(tester, reduce: true);
    expect(tester.binding.transientCallbackCount, 0, reason: Routes.home);
    await runToResult(tester);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0, reason: 'results');
    final id = router(tester).routerDelegate.currentConfiguration.uri.pathSegments.last;
    for (final route in [
      Routes.home,
      Routes.newScreening,
      Routes.processing,
      Routes.resultsFor(id),
      Routes.reportFor(id),
      Routes.session,
      Routes.methodology,
    ]) {
      router(tester).go(route);
      await tester.pump();
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0, reason: route);
    }
  });
}
