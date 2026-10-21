import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/app/routes.dart';
import 'package:acl_screening/app/session.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/capture/capture_setup.dart';
import 'package:acl_screening/features/capture/new_screening_page.dart';
import 'package:acl_screening/features/home/home_page.dart';
import 'package:acl_screening/features/methodology/methodology_page.dart';
import 'package:acl_screening/features/report/report_page.dart';
import 'package:acl_screening/features/results/results_page.dart';
import 'package:acl_screening/features/session/session_page.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Page entrances (D-033 addendum): every nav page's first blocks enter on one
/// Reveal clock within 0.7 s, only when the page is navigated to; reduced
/// motion and a click or key leave it at rest; and nothing on the capture page
/// is ever untappable because of it.
void main() {
  late ProviderContainer container;

  Future<void> pumpApp(WidgetTester tester, {bool reduce = false, String? deepLink}) async {
    if (reduce) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    }
    if (deepLink != null) {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = deepLink;
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
    }
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [pipelineProvider.overrideWithValue(MockScreeningPipeline(speed: 0, delay: (_) async {}))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const ScreeningApp()));
  }

  GoRouter router(WidgetTester tester) =>
      tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;

  /// The entrance clock of the page [page] (its first RevealIn's Reveal).
  Animation<double> clockOf(WidgetTester tester, Type page) => Reveal.maybeOf(
    tester.element(find.descendant(of: find.byType(page), matching: find.byType(RevealIn)).first),
  )!;

  /// Runs demo trial A so a result (and its report) exists; returns its id.
  Future<String> runDemo(WidgetTester tester) async {
    router(tester).go(Routes.newScreening);
    for (var i = 0; i < 10; i++) {
      await tester.pump(Motion.fast);
    }
    await tester.tap(find.text(S.demoTrialA));
    for (var i = 0; i < 400 && find.byType(ResultsPage).evaluate().isEmpty; i++) {
      await tester.pump(Motion.fast ~/ 10);
    }
    await tester.pump(Motion.revealCap);
    await tester.pump(Motion.fast);
    return router(tester).routerDelegate.currentConfiguration.uri.pathSegments.last;
  }

  /// Every page the nav rail (and a result's Report action) opens.
  Future<List<(String, Type)>> pages(WidgetTester tester) async {
    final id = await runDemo(tester);
    return [
      (Routes.home, HomePage),
      (Routes.newScreening, NewScreeningPage),
      (Routes.session, SessionPage),
      (Routes.methodology, MethodologyPage),
      (Routes.reportFor(id), ReportPage),
    ];
  }

  Future<void> goFresh(WidgetTester tester, String route) async {
    // Leave for another page first, so [route] is a real navigation.
    router(tester).go(route == Routes.methodology ? Routes.session : Routes.methodology);
    await tester.pump();
    await tester.pump(Motion.long);
    router(tester).go(route);
    await tester.pump();
    // The router builds the page on the next frame: its first frame.
    await tester.pump(Motion.fast ~/ 150);
  }

  testWidgets('each page is moving just before 0.7 s and at rest at it', (tester) async {
    await pumpApp(tester);
    await tester.pump();
    for (final (route, page) in await pages(tester)) {
      await goFresh(tester, route);
      final clock = clockOf(tester, page);
      expect(clock.value, closeTo(0, 0.01), reason: '$route has just started its entrance');
      await tester.pump(Reveal.pageTotal - Motion.fast);
      expect(clock.value, lessThan(1), reason: '$route is still entering');
      await tester.pump(Motion.fast);
      expect(clock.value, 1, reason: '$route at rest by ${Reveal.pageTotal}');
      await tester.pump(Motion.fast);
      expect(tester.binding.transientCallbackCount, 0, reason: '$route: nothing left running');
    }
    expect(Reveal.pageTotal, lessThanOrEqualTo(const Duration(milliseconds: 700)), reason: 'the 0.7 s cap');
  });

  testWidgets('Home: the footer enters with the sixth block, not before the blocks above it', (tester) async {
    /// The product of the entrance fades above [f] inside the page (1 = fully
    /// visible). The route transition's own fade sits above the page and is
    /// left out, so it can't make a block look as if it were entering.
    double opacity(Finder f) => tester
        .widgetList<FadeTransition>(
          find.ancestor(
            of: f,
            matching: find.descendant(of: find.byType(HomePage), matching: find.byType(FadeTransition)),
          ),
        )
        .fold(1.0, (a, t) => a * t.opacity.value);
    final footer = find.text(S.researchPrototype);
    final sixth = find.text(S.sessionNotSaved);

    await pumpApp(tester);
    await goFresh(tester, Routes.home);
    expect(opacity(footer), lessThan(1), reason: 'not fully visible on the first frame');

    // Half-way through the sixth block's step, the footer is exactly as far in.
    await tester.pump(Reveal.pageDelay + Motion.stagger * (Reveal.pageSlots - 1) + Motion.base ~/ 2);
    expect(opacity(footer), inExclusiveRange(0, 1));
    expect(opacity(footer), closeTo(opacity(sixth), 1e-9));

    await tester.pump(Reveal.pageTotal);
    expect(opacity(footer), 1, reason: 'fully visible at rest');
  });

  testWidgets('reduced motion: every page at rest on its first frame, no ticker after it', (tester) async {
    await pumpApp(tester, reduce: true);
    await tester.pump();
    for (final (route, page) in await pages(tester)) {
      await goFresh(tester, route);
      expect(clockOf(tester, page).value, 1, reason: route);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0, reason: route);
    }
  });

  testWidgets('a click or a key press skips the entrance to rest', (tester) async {
    await pumpApp(tester);
    await tester.pump();
    await goFresh(tester, Routes.methodology);
    await tester.pump(Motion.fast);
    expect(clockOf(tester, MethodologyPage).value, inExclusiveRange(0, 1));
    await tester.tapAt(const Offset(900, 1200));
    await tester.pump();
    expect(clockOf(tester, MethodologyPage).value, 1);

    await goFresh(tester, Routes.session);
    await tester.pump(Motion.fast);
    expect(clockOf(tester, SessionPage).value, inExclusiveRange(0, 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(clockOf(tester, SessionPage).value, 1);
  });

  testWidgets('the entrance replays on navigation only, not on a resize or a provider refresh', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.pump();
    await runDemo(tester);
    await goFresh(tester, Routes.session);
    final first = clockOf(tester, SessionPage);
    await tester.pump(Reveal.pageTotal);
    expect(first.value, 1);

    tester.view.physicalSize = const Size(1300, 2400);
    await tester.pump();
    container.read(sessionProvider.notifier).clear();
    await tester.pump();
    expect(identical(clockOf(tester, SessionPage), first), isTrue, reason: 'same page state, same clock');
    expect(clockOf(tester, SessionPage).value, 1, reason: 'no replay');

    await goFresh(tester, Routes.session);
    expect(clockOf(tester, SessionPage).value, closeTo(0, 0.01), reason: 'navigating back replays it');
  });

  group('the capture page stays tappable through its entrance', () {
    final twoView = find.textContaining(S.captureTwoViewLong);

    /// Two-view, Choose file and the drop zone answer hit tests; then a tap on
    /// Two-view lands (the setup was single view, and becomes two-view).
    Future<void> expectLive(WidgetTester tester, String when) async {
      expect(twoView.hitTestable(), findsOneWidget, reason: '$when: Two-view');
      expect(find.text(S.chooseFile).hitTestable(), findsWidgets, reason: '$when: Choose file');
      expect(find.text(S.dropHint).hitTestable(), findsWidgets, reason: '$when: upload zone');
      expect(container.read(captureSetupProvider).config, CaptureConfig.singleViewFrontal);
      await tester.tap(twoView);
      await tester.pump();
      expect(
        container.read(captureSetupProvider).config,
        CaptureConfig.twoView,
        reason: '$when: the tap landed',
      );
    }

    Future<void> openOnSingleView(WidgetTester tester, {required bool deepLink}) async {
      await pumpApp(tester, deepLink: deepLink ? Routes.newScreening : null);
      container.read(captureSetupProvider.notifier).setConfig(CaptureConfig.singleViewFrontal);
      if (!deepLink) {
        await tester.pump();
        router(tester).go(Routes.newScreening);
        await tester.pump();
        // The router builds the page on the next frame: that is its first frame.
        await tester.pump(Motion.fast ~/ 150);
      }
      expect(clockOf(tester, NewScreeningPage).value, lessThan(1), reason: 'the entrance is running');
    }

    for (final deepLink in [true, false]) {
      final how = deepLink ? 'opened by URL' : 'navigated to';
      testWidgets('$how: on its very first frame', (tester) async {
        await openOnSingleView(tester, deepLink: deepLink);
        await expectLive(tester, 'first frame');
      });

      testWidgets('$how: mid-entrance', (tester) async {
        await openOnSingleView(tester, deepLink: deepLink);
        // Half-way through slot 2, the block that holds Two-view and the upload zone.
        await tester.pump(Reveal.pageDelay + Motion.stagger * 2 + Motion.base ~/ 2);
        expect(clockOf(tester, NewScreeningPage).value, inExclusiveRange(0, 1));
        await expectLive(tester, 'mid-entrance');
      });

      testWidgets('$how: at rest', (tester) async {
        await openOnSingleView(tester, deepLink: deepLink);
        await tester.pump(Reveal.pageTotal);
        expect(clockOf(tester, NewScreeningPage).value, 1);
        await expectLive(tester, 'at rest');
      });
    }
  });
}
