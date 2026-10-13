import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/app/session.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RealPipeline implements ScreeningPipeline {
  @override
  String get backendName => 'test';
  @override
  bool get isDemo => false;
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
    ProviderScope(
      overrides: [
        pipelineProvider.overrideWithValue(pipeline ?? MockScreeningPipeline(speed: 0, delay: (_) async {})),
      ],
      child: const ScreeningApp(),
    ),
  );
  await tester.pump();
}

/// Home -> New screening -> demo trial -> processing -> results.
Future<void> _runDemo(WidgetTester tester, String buttonLabel) async {
  await tester.tap(find.text(S.startScreening).first);
  await tester.pump();
  await tester.tap(find.text(buttonLabel));
  // Let the instant pipeline stream through, then the processing screen's
  // short pause before it shows the result.
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 1200));
  await tester.pump();
}

void main() {
  testWidgets('home shows the designed empty state, privacy statement and demo pill', (tester) async {
    await _pumpApp(tester);
    expect(find.text(S.emptySessionTitle), findsOneWidget);
    expect(find.text(S.privacyStatement), findsWidgets);
    expect(find.text(S.sessionNotSaved), findsOneWidget);
    expect(find.byType(DemoDataPill), findsOneWidget);
  });

  testWidgets('the demo pill disappears with a real pipeline (single override)', (tester) async {
    await _pumpApp(tester, pipeline: _RealPipeline());
    expect(find.byType(DemoDataPill), findsNothing);
  });

  testWidgets('elevated result: verdict with icon and label, LESS line, disclaimer', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    expect(tester.takeException(), isNull);
    expect(find.text(S.verdictElevated), findsOneWidget);
    expect(find.byIcon(AppIcons.elevated), findsWidgets);
    expect(find.text(S.lessScoreLine(8)), findsWidgets);
    expect(find.text(S.checklistDisagrees), findsNothing);
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
    expect(find.text(S.driversTitle.toUpperCase()), findsOneWidget);
  });

  testWidgets('no-flag result (single view): reduced-confidence note, items not measurable, disclaimer', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialB);
    expect(find.text(S.verdictTypical), findsOneWidget);
    expect(find.byIcon(AppIcons.typical), findsWidgets);
    expect(find.text(S.singleViewNote), findsWidgets);
    expect(find.text(S.lessNotMeasurable), findsNWidgets(7));
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
  });

  testWidgets('model and checklist disagree: neutral banner, confidence capped, disclaimer', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialD);
    expect(tester.takeException(), isNull);
    expect(find.text(S.verdictElevated), findsOneWidget);
    expect(find.text(S.lessScoreLine(4)), findsWidgets);
    expect(find.text(S.checklistDisagrees), findsOneWidget);
    expect(find.byIcon(AppIcons.disagree), findsOneWidget);
    expect(find.textContaining(S.confidenceHigh), findsNothing);
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
  });

  testWidgets('LESS rows tag every item whose rule is not simply the published criterion', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    int count(LessItemSource s) => LessItem.values.where((i) => i.source == s).length;
    expect(find.text(S.tagProvisional), findsNWidgets(count(LessItemSource.provisional)));
    expect(find.text(S.tagOperationalised), findsNWidgets(count(LessItemSource.operationalised)));
    expect(find.text(S.tagPublished), findsNothing);
  });

  testWidgets('unable-to-assess result: dashed state, disclaimer, no drivers', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialC);
    expect(find.text(S.verdictInsufficient), findsOneWidget);
    expect(find.byIcon(AppIcons.insufficient), findsWidgets);
    expect(find.byKey(Disclaimer.testKey), findsOneWidget);
    expect(find.text(S.driversTitle.toUpperCase()), findsNothing);
  });

  testWidgets('player keys: K jumps to peak flexion, I to contact, arrows step', (tester) async {
    await _pumpApp(tester);
    await _runDemo(tester, S.demoTrialA);
    final container = ProviderScope.containerOf(tester.element(find.byType(ScreeningApp)));
    final events = container.read(sessionProvider).first.events!;

    String counter(int frame) => S.frameCounter(frame + 1, 150, (frame / 60 * 1000).round());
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
    final events = container.read(sessionProvider).first.events!;
    final item = find.text(S.lessItems[LessItem.jointDisplacement.number - 1]);
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pump();
    expect(
      find.text(S.frameCounter(events.kfmaxFrame + 1, 150, (events.kfmaxFrame / 60 * 1000).round())),
      findsOneWidget,
    );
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
      expect(find.text(S.verdictElevated), findsOneWidget);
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
      expect(find.text(S.methodClassifierCutoff), findsOneWidget);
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
}
