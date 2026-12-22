import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/routes.dart';
import 'package:acl_screening/app/session.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/capture/new_screening_page.dart';
import 'package:acl_screening/features/results/failure_card.dart';
import 'package:acl_screening/features/results/results_page.dart';
import 'package:acl_screening/features/session/session_page.dart';
import 'package:acl_screening/features/runtime/runtime_drawer.dart';
import 'package:acl_screening/features/shared/presentation.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/expected_score.dart';
import '../support/demo.dart';

class _RealPipeline implements ScreeningPipeline {
  @override
  String get backendName => 'test';
  @override
  String get modelVersion => 'test';
  @override
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config) => const Stream.empty();
}

Future<void> _pumpApp(
  WidgetTester tester, {
  ScreeningPipeline? pipeline,
  Size size = const Size(1440, 2600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(overrides: [...demoOverrides(pipeline)], child: const ScreeningApp()),
  );
  await tester.pump();
}

/// Lets a route transition finish (D-031): the incoming screen is offstage for
/// its first frame, fades in over Motion.base, and the outgoing one is removed
/// on a later frame that advances time (a zero-length pump is not enough).
Future<void> _settleRoute(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(Motion.base);
  await tester.pump(Motion.fast);
}

/// Home -> New screening -> demo trial -> processing -> results.
Future<void> _runDemo(WidgetTester tester, String buttonLabel) async {
  await tester.tap(find.text(S.startScreening).first);
  await _settleRoute(tester);
  await tester.tap(find.text(buttonLabel));
  // Let the instant pipeline stream through, then the processing screen's
  // short pause before it shows the result.
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 1200));
  await tester.pump();
}

/// The product of every route-level fade above [page] (1 = no route fade).
double _routeOpacity(WidgetTester tester, Finder page) => tester
    .widgetList<FadeTransition>(find.ancestor(of: page, matching: find.byType(FadeTransition)))
    .fold(1.0, (a, f) => a * f.opacity.value);

/// The demo trials' real results (D-039), from the same pipeline the app runs.
final _want = <DemoTrial, ScreeningResult>{};
late ScreeningResult _gpuA;

int _errors(ScreeningResult r) => r.explanation!.less.score;

void main() {
  setUpAll(() async {
    for (final t in DemoTrial.values) {
      _want[t] = await demoResult(t);
    }
    _gpuA = await demoResult(DemoTrial.a, delegate: const DelegateChoice.gpu());
  });

  testWidgets('screens fade through, but a run hands over to Results with no route fade (D-031)', (
    tester,
  ) async {
    await _pumpApp(tester);
    await tester.tap(find.text(S.startScreening).first);
    await tester.pump();
    await tester.pump(Motion.base * 0.8);
    expect(_routeOpacity(tester, find.byType(NewScreeningPage)), lessThan(1), reason: 'mid-fade');
    await _settleRoute(tester);
    expect(_routeOpacity(tester, find.byType(NewScreeningPage)), 1);

    await tester.tap(find.text(S.demoTrialA));
    var frames = 0;
    while (find.byType(ResultsPage).evaluate().isEmpty && frames++ < 100) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    // First frame of Results: the route adds no fade; the reveal is its own.
    expect(_routeOpacity(tester, find.byType(ResultsPage)), 1);

    final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;
    router.go(Routes.session);
    await tester.pump();
    await tester.pump(Motion.base * 0.8);
    expect(_routeOpacity(tester, find.byType(SessionPage)), lessThan(1), reason: 'mid-fade');
  });

  testWidgets('home shows the designed empty state and privacy statement; no demo pill without a demo run', (
    tester,
  ) async {
    await _pumpApp(tester);
    expect(find.text(S.emptySessionTitle), findsOneWidget);
    expect(find.text(S.privacyStatement), findsWidgets);
    expect(find.text(S.sessionNotSaved), findsOneWidget);
    // Per run (D-027 1): the pill marks demo results, not the app.
    expect(find.byType(DemoDataPill), findsNothing);
  });

  testWidgets('the demo pill disappears with a real pipeline (single override)', (tester) async {
    await _pumpApp(tester, pipeline: _RealPipeline());
    expect(find.byType(DemoDataPill), findsNothing);
  });

  testWidgets('A: inconclusive, estimate with its range on the scale, checklist with its bias', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    expect(tester.takeException(), isNull);
    expect(find.text(S.scoreTitle.toUpperCase()), findsOneWidget);
    final want = ExpectedScore.of(_want[DemoTrial.a]!);
    expect(find.byType(DemoDataPill), findsOneWidget, reason: 'a demo result is labelled');
    expect(find.text(want.stateText), findsOneWidget);
    expect(find.byType(ScoreScale), findsOneWidget);
    expect(find.bySemanticsLabel(want.scaleLabel), findsOneWidget);
    expect(find.text(want.line), findsOneWidget);
    expect(find.text(S.cutoffExplainer), findsOneWidget);
    // Inconclusive says where the estimate sits and which end crosses the cut-off.
    expect(
      find.text(S.stateInconclusiveBody(points(want.estimate), points(want.lower), points(want.upper), 5)),
      findsOneWidget,
    );
    expect(find.textContaining('could be as high as ${points(want.upper)}'), findsOneWidget);
    // The checklist total is a header on its own card, never the result.
    expect(find.text(S.checklistErrors(_errors(_want[DemoTrial.a]!))), findsOneWidget);
    expect(
      find.text(S.checklistBias(ModelEval.current.checklistBiasFor(PoseDelegate.cpu, twoView: true))),
      findsOneWidget,
    );
    expect(find.text(S.driversTitle.toUpperCase()), findsOneWidget);
    expect(find.text(S.driversCaveat(9)), findsOneWidget);
    // A's complete two-view CPU checklist reaches the D-037 review cut-off.
    expect(_want[DemoTrial.a]!.reviewSuggested, isTrue);
    expect(find.text(S.checklistReviewBody(_want[DemoTrial.a]!)), findsOneWidget);
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
  });

  testWidgets('GPU (?delegate=gpu): the result says GPU and shows the GPU range and bias', (tester) async {
    await _pumpApp(tester, pipeline: demoPipeline(delegate: const DelegateChoice.gpu()));
    await _runDemo(tester, S.demoTrialA);
    expect(tester.takeException(), isNull);
    final want = ExpectedScore.of(_gpuA);
    expect(find.text(want.line), findsOneWidget);
    expect(
      find.text(S.checklistBias(ModelEval.current.checklistBiasFor(PoseDelegate.gpu, twoView: true))),
      findsOneWidget,
    );
    expect(find.text('GPU'), findsWidgets);
    expect(find.textContaining('demo data: no pose model ran'), findsWidgets);
  });

  testWidgets('B: checklist only: no scale, no drivers, items not measurable', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialB);
    expect(tester.takeException(), isNull);
    expect(find.text(S.stateChecklistOnly), findsOneWidget);
    expect(find.byIcon(AppIcons.checklistOnly), findsWidgets);
    expect(find.byType(ScoreScale), findsNothing);
    expect(find.textContaining('(range '), findsNothing);
    expect(find.text(S.cutoffExplainer), findsNothing);
    expect(find.text(S.driversTitle.toUpperCase()), findsNothing);
    expect(find.text(S.singleViewNote), findsWidgets);
    expect(
      find.text(S.lessNotMeasurable),
      findsNWidgets(lessItemCount - _want[DemoTrial.b]!.explanation!.less.measurableCount),
    );
    expect(
      find.text(S.checklistBias(ModelEval.current.checklistBiasFor(PoseDelegate.cpu, twoView: false))),
      findsOneWidget,
    );
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
  });

  testWidgets('D: below the cut-off, estimate with its range', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialD);
    expect(tester.takeException(), isNull);
    final want = ExpectedScore.of(_want[DemoTrial.d]!);
    expect(find.text(want.stateText), findsOneWidget);
    expect(find.text(want.line), findsOneWidget);
    expect(find.text(S.checklistErrors(_errors(_want[DemoTrial.d]!))), findsOneWidget);
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
  });

  testWidgets('how to read this result opens to the four points', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    final lines = S.howToRead(ModelEval.current, PoseDelegate.cpu);
    expect(find.text(lines.first), findsNothing);
    await tester.ensureVisible(find.text(S.howToReadTitle));
    await tester.tap(find.text(S.howToReadTitle));
    await tester.pumpAndSettle();
    for (final line in lines) {
      expect(find.text(line), findsOneWidget);
    }
  });

  testWidgets('LESS rows tag every item whose rule is not simply the published criterion', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    int count(LessItemSource s) => LessItem.values.where((i) => i.source == s).length;
    expect(find.text(S.tagProvisional), findsNWidgets(count(LessItemSource.provisional)));
    expect(find.text(S.tagOperationalised), findsNWidgets(count(LessItemSource.operationalised)));
    expect(find.text(S.tagPublished), findsNothing);
  });

  testWidgets('failure (low landmark confidence): which joints, when, three tips, two ways on', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialC);
    expect(tester.takeException(), isNull);
    expect(find.byKey(FailureCard.testKey), findsOneWidget);
    expect(find.text(S.verdictInsufficient), findsOneWidget);
    expect(find.byIcon(AppIcons.insufficient), findsWidgets);
    expect(find.text(S.failQualityTitle), findsOneWidget);
    final c = _want[DemoTrial.c]!;
    final span = c.quality.spans.single;
    String secs(int f) => (f / c.quality.fps).toStringAsFixed(2);
    expect(find.text(S.failSpanTitle(S.jointGroup(span.group), S.cameraName(span.view))), findsOneWidget);
    expect(
      find.text(
        S.failSpanFrames(span.startFrame + 1, span.endFrame + 1, secs(span.startFrame), secs(span.endFrame)),
      ),
      findsWidgets,
    );
    expect(find.text(S.timelineLowConfidence.toUpperCase()), findsOneWidget);
    for (final tip in S.failQualityTips) {
      expect(find.text(tip), findsOneWidget);
    }
    expect(find.text(S.tryAgain), findsOneWidget);
    expect(find.text(S.useDemoTrial), findsOneWidget);
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
    expect(find.text(S.driversTitle.toUpperCase()), findsNothing);
    // The player opens on the first failed frame.
    expect(
      find.text(
        S.frameCounter(span.startFrame + 1, c.pose.frameCount, (span.startFrame / c.pose.fps * 1000).round()),
      ),
      findsOneWidget,
    );
  });

  testWidgets('failure (no landing): what was checked, three tips, two ways on', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialE);
    expect(tester.takeException(), isNull);
    expect(find.byKey(FailureCard.testKey), findsOneWidget);
    expect(find.text(S.failLandingTitle), findsOneWidget);
    for (final line in [...S.failLandingChecks, ...S.failLandingTips]) {
      expect(find.text(line), findsOneWidget);
    }
    expect(find.text(S.tryAgain), findsOneWidget);
    expect(find.text(S.useDemoTrial), findsOneWidget);
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
  });

  testWidgets('"Use a demo trial" on a failure screen runs trial A', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialE);
    await tester.ensureVisible(find.text(S.useDemoTrial));
    await tester.tap(find.text(S.useDemoTrial));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text(S.stateInconclusive), findsOneWidget);
  });

  testWidgets('player keys: K jumps to peak flexion, I to contact, arrows step', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    final container = ProviderScope.containerOf(tester.element(find.byType(ScreeningApp)));
    final events = container.read(sessionProvider).first.events!;

    final pose = container.read(sessionProvider).first.pose;
    String counter(int frame) =>
        S.frameCounter(frame + 1, pose.frameCount, (frame / pose.fps * 1000).round());
    expect(find.text(counter(events.icFrame)), findsOneWidget);

    await tester.tap(find.text(S.playerSyntheticNote));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(find.text(counter(events.kfmaxFrame)), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text(counter(events.kfmaxFrame + 1)), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(find.text(counter(events.icFrame)), findsOneWidget);
  });

  testWidgets('tapping a LESS item moves the shared playhead to its frame', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    final container = ProviderScope.containerOf(tester.element(find.byType(ScreeningApp)));
    final r = container.read(sessionProvider).first;
    final k = r.events!.kfmaxFrame;
    final item = find.text(S.lessItems[LessItem.jointDisplacement.number - 1]);
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pump();
    expect(
      find.text(S.frameCounter(k + 1, r.pose.frameCount, (k / r.pose.fps * 1000).round())),
      findsOneWidget,
    );
  });

  testWidgets('session page: every trial with its state, the not-saved banner, and clear', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;
    router.go('/new');
    await _settleRoute(tester);
    await tester.tap(find.text(S.demoTrialD));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 1200));
    router.go('/session');
    await _settleRoute(tester);
    expect(tester.takeException(), isNull);
    expect(find.text(S.sessionNotSaved), findsOneWidget);
    expect(find.text('S001'), findsOneWidget);
    expect(find.text('S002'), findsOneWidget);
    expect(find.byType(VerdictBadge), findsNWidgets(2));
    expect(find.text(S.toneInconclusiveShort), findsWidgets);
    expect(find.text(S.toneBelowShort), findsOneWidget);

    await tester.tap(find.text(S.clearSession));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, S.clearSession).last);
    await tester.pumpAndSettle();
    expect(find.text(S.emptySessionTitle), findsOneWidget);
    expect(find.text(S.sessionNotSaved), findsOneWidget);
  });

  testWidgets('a stale results link explains that results live only in this tab', (tester) async {
    await _pumpApp(tester);
    final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!;
    (router as dynamic).go('/results/S999');
    await tester.pump();
    await tester.pump();
    expect(find.text(S.trialNotFoundTitle), findsOneWidget);
  });

  for (final size in const [Size(1024, 3200), Size(390, 6000)]) {
    testWidgets('results lay out without overflow at ${size.width.toInt()} px', (tester) async {
      await _pumpApp(tester, size: size);
      await _runDemo(tester, S.demoTrialA);
      expect(tester.takeException(), isNull);
      expect(find.text(S.stateInconclusive), findsOneWidget);
    });
  }

  for (final size in const [Size(1440, 5200), Size(390, 9000)]) {
    testWidgets('methodology states provenance and the cut-offs at ${size.width.toInt()} px', (tester) async {
      await _pumpApp(tester, size: size);
      final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!;
      (router as dynamic).go('/methodology');
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      final e = ModelEval.current;
      expect(find.text(S.methodPerformanceTitle(e)), findsOneWidget);
      expect(find.text(S.methodPerformanceIntro(e)), findsOneWidget);
      for (final m in LadderModel.values) {
        expect(find.text(S.methodModelName(m, e)), findsOneWidget);
        expect(find.text(S.methodModelSentence(m, e)), findsOneWidget);
      }
      final d = e.models[LadderModel.d]!;
      expect(find.text(S.methodError(d.maeMean, d.maeSd)), findsOneWidget);
      expect(find.text(S.methodRange(e)), findsOneWidget);
      for (final line in S.methodModelLimits(e)) {
        expect(find.text(line), findsOneWidget);
      }
      expect(find.text(S.lessCutoffCitation), findsOneWidget);
      expect(find.text(S.methodBaseline), findsOneWidget);
      expect(find.text(S.methodSensitivity(lessSensitivityThresholds)), findsOneWidget);
      // One chip per item plus one in the legend: items 1, 9, 10, 12, 13, 14
      // are published; 17 is operationalised; the rest are provisional.
      expect(find.text(S.tagPublished), findsNWidgets(6 + 1));
      expect(find.text(S.tagOperationalised), findsNWidgets(1 + 1));
      expect(find.text(S.tagProvisional), findsNWidgets(10 + 1));
      expect(find.text(S.methodMedialKneeNote), findsOneWidget);
      expect(find.text(S.methodOverlapNote(LessRules.current.overallImpression)), findsOneWidget);
      expect(find.text(S.lessRule(LessItem.footPositionToeIn)), findsOneWidget);
      expect(find.byKey(Disclaimer.testKey), findsOneWidget);
    });
  }

  for (final size in const [Size(1440, 3000), Size(390, 3000)]) {
    for (final (trial, pages) in [(S.demoTrialA, 2), (S.demoTrialC, 1)]) {
      testWidgets('report preview for ${trial.split(' ').first} at ${size.width.toInt()} px', (tester) async {
        await _pumpApp(tester, size: size);
        await _runDemo(tester, trial);
        await tester.tap(find.text(S.reportOpen));
        await _settleRoute(tester);
        expect(tester.takeException(), isNull);
        expect(find.text(S.reportDownload), findsOneWidget);
        expect(find.text(S.reportPrint), findsOneWidget);
        expect(find.text(S.reportPreviewNote), findsOneWidget);
        // Every page carries the disclaimer and the demo stamp.
        expect(find.byKey(Disclaimer.testKey), findsNWidgets(pages));
        expect(find.text(S.reportDemoStamp), findsNWidgets(pages));
      });
    }
  }

  testWidgets('Ctrl+. opens Runtime details with the last run, and closes it again', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    Future<void> chord(LogicalKeyboardKey modifier) async {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.period);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await chord(LogicalKeyboardKey.controlLeft);
    expect(find.byKey(RuntimeDrawer.testKey), findsOneWidget);
    expect(find.text(S.runtimeTitle), findsOneWidget);
    final last = ProviderScope.containerOf(
      tester.element(find.byType(ScreeningApp)),
    ).read(sessionProvider).last;
    expect(find.text(S.stageMs(last.totalMs)), findsWidgets);
    for (final t in last.timings) {
      expect(find.text(S.stageMs(t.ms)), findsWidgets, reason: t.stage.name);
    }
    expect(find.text(S.runtimeModelNone), findsOneWidget);
    expect(find.text(S.runtimeUnavailable), findsOneWidget);

    await chord(LogicalKeyboardKey.controlLeft);
    expect(find.byKey(RuntimeDrawer.testKey), findsNothing);

    await chord(LogicalKeyboardKey.metaLeft);
    expect(find.byKey(RuntimeDrawer.testKey), findsOneWidget);
  });

  testWidgets('webcam tab says recording is off (D-027 2) and offers upload instead', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text(S.startScreening).first);
    await _settleRoute(tester);
    await tester.tap(find.text(S.tabWebcam));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text(S.webcamOffTitle), findsOneWidget);
    await tester.tap(find.text(S.webcamUploadInstead));
    await tester.pump();
    expect(find.text(S.webcamOffTitle), findsNothing);
    expect(find.text(S.chooseFile), findsWidgets);
  });

  // Every screen, with real content, at phone, tablet and desktop widths.
  for (final size in const [Size(390, 4000), Size(768, 4000), Size(1280, 4000)]) {
    testWidgets('every screen lays out without overflow at ${size.width.toInt()} px', (tester) async {
      await _pumpApp(tester, size: size);
      await _runDemo(tester, S.demoTrialA);
      final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;
      router.go(Routes.newScreening);
      await _settleRoute(tester);
      await tester.tap(find.text(S.demoTrialC));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 1200));
      for (final route in [
        Routes.home,
        Routes.newScreening,
        Routes.session,
        Routes.methodology,
        Routes.resultsFor('S001'),
        Routes.resultsFor('S002'),
        Routes.reportFor('S001'),
        Routes.reportFor('S002'),
      ]) {
        router.go(route);
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull, reason: route);
      }
    });
  }
}
