import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/app/routes.dart';
import 'package:acl_screening/app/shell.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/features/report/report_page.dart';
import 'package:acl_screening/features/results/results_page.dart';
import 'package:acl_screening/features/session/session_page.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Global micro-motion (D-033): the nav indicator and the segmented pill slide
/// rather than fade, routes slide only along a run's flow, and changing
/// numbers move to their new value.
void main() {
  Future<void> pumpApp(WidgetTester tester) async {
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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(Motion.fast);
    }
  }

  double indicatorY(WidgetTester tester) => tester
      .widget<Transform>(
        find.ancestor(of: find.byKey(AppShell.navIndicatorKey), matching: find.byType(Transform)).first,
      )
      .transform
      .getTranslation()
      .y;

  /// The horizontal offset of the route transition above [page].
  double routeDx(WidgetTester tester, Finder page) => tester
      .widgetList<Transform>(find.ancestor(of: page, matching: find.byType(Transform)))
      .map((t) => t.transform.getTranslation().x)
      .fold(0.0, (a, x) => a + x);

  testWidgets('the nav indicator slides between items, not fades', (tester) async {
    await pumpApp(tester);
    final home = indicatorY(tester);
    router(tester).go(Routes.session);
    await tester.pump();
    await tester.pump(Motion.base ~/ 2);
    final mid = indicatorY(tester);
    await settle(tester);
    final end = indicatorY(tester);
    expect(end, greaterThan(home));
    expect(
      mid,
      inExclusiveRange(home, end),
      reason: 'half way through, the indicator is between the two items',
    );
    expect(find.byKey(AppShell.navIndicatorKey), findsOneWidget);
  });

  testWidgets('the segmented pill slides to the chosen segment', (tester) async {
    var value = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, setState) => SegmentedControl<bool>(
                options: const [false, true],
                selected: value,
                onChanged: (v) => setState(() => value = v),
                labelOf: (v) => v ? S.tabWebcam : S.tabUpload,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    Rect pill() =>
        (tester
                        .widgetList<CustomPaint>(
                          find.descendant(
                            of: find.byType(SegmentedControl<bool>),
                            matching: find.byType(CustomPaint),
                          ),
                        )
                        .firstWhere((c) => c.painter.runtimeType.toString() == '_PillPainter')
                        .painter!
                    as dynamic)
                .rect
            as Rect;
    final from = pill();
    await tester.tap(find.text(S.tabWebcam));
    await tester.pump();
    await tester.pump(Motion.base ~/ 2);
    final mid = pill();
    await tester.pump(Motion.base);
    await tester.pump();
    final to = pill();
    expect(to.left, greaterThan(from.left));
    expect(mid.left, inExclusiveRange(from.left, to.left));
    // Natural widths: "Record with webcam" is wider than "Upload", so the pill
    // changes width as it travels.
    expect(to.width, greaterThan(from.width));
  });

  testWidgets('routes slide along the flow (forward from the right, back from the left), fade elsewhere', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text(S.startScreening).first);
    await settle(tester);
    await tester.tap(find.text(S.demoTrialA));
    for (var i = 0; i < 400 && find.byType(ResultsPage).evaluate().isEmpty; i++) {
      await tester.pump(Motion.fast ~/ 10);
    }
    await tester.pump(Motion.revealCap);
    final id = router(tester).routerDelegate.currentConfiguration.uri.pathSegments.last;

    // Forward: results -> report enters from the right.
    router(tester).go(Routes.reportFor(id));
    await tester.pump();
    await tester.pump(Motion.base * 0.6);
    expect(routeDx(tester, find.byType(ReportPage)), greaterThan(0));
    await settle(tester);

    // Back: report -> results enters from the left.
    router(tester).go(Routes.resultsFor(id));
    await tester.pump();
    await tester.pump(Motion.base * 0.6);
    expect(routeDx(tester, find.byType(ResultsPage)), lessThan(0));
    await settle(tester);

    // A nav-rail jump is a fade-through: no horizontal travel.
    router(tester).go(Routes.session);
    await tester.pump();
    await tester.pump(Motion.base * 0.6);
    expect(routeDx(tester, find.byType(SessionPage)), 0);
  });

  testWidgets('AnimatedCount moves to a new value, lands on it, and jumps under reduced motion', (
    tester,
  ) async {
    Future<void> show(int v, {bool reduce = false}) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: AnimatedCount(value: v, format: (n) => '$n'),
        ),
      ),
    );
    await show(10);
    expect(find.text('10'), findsOneWidget, reason: 'first shown as is, not counted in');
    await show(0);
    await tester.pump(Motion.long ~/ 4);
    final mid = int.parse(tester.widget<Text>(find.byType(Text)).data!);
    expect(mid, inExclusiveRange(0, 10));
    expect(tester.getSemantics(find.byType(AnimatedCount)).label, '0', reason: 'readers get the final value');
    await tester.pump(Motion.long);
    expect(find.text('0'), findsOneWidget);
    await show(7, reduce: true);
    await tester.pump();
    expect(find.text('7'), findsOneWidget);
  });
}
