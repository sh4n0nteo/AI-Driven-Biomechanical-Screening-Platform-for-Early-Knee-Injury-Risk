import 'dart:async';

import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/app/routes.dart';
import 'package:acl_screening/app/session.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/results/failure_card.dart';
import 'package:acl_screening/features/results/score_card.dart';
import 'package:acl_screening/features/results/player.dart';
import 'package:acl_screening/features/run/run_controller.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:acl_screening/pipeline/pose/pose_run.dart' hide landmarkCount;
import 'package:acl_screening/pipeline/real_pipeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../pipeline/golden_io.dart';
import '../pipeline/real_pipeline_test.dart' show inputOf, replay;

/// The provider swap (D-027 1): the app's composite pipeline sends a recording
/// to the real pipeline and a demo trial to the mock, the "Demo data" pill
/// follows the run, and a real failure shows the failure card with its code.
/// Pose is replayed from a synthetic golden; everything after it is real.
void main() {
  final clean = readJson('$goldenDir/clean_bilateral.json.gz')['input']! as Map<String, Object?>;
  final short = readJson('$goldenDir/short_clip.json.gz')['input']! as Map<String, Object?>;

  Future<ProviderContainer> pump(WidgetTester tester, PoseRunner pose) async {
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pipelineProvider.overrideWithValue(
            CompositeScreeningPipeline(
              real: RealScreeningPipeline(
                assets: RealPipelineAssets.current,
                delegate: const DelegateChoice.gpu(),
                pose: pose,
              ),
              demo: MockScreeningPipeline(speed: 0, delay: (_) async {}),
            ),
          ),
        ],
        child: const ScreeningApp(),
      ),
    );
    await tester.pump();
    return ProviderScope.containerOf(tester.element(find.byType(ScreeningApp)));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
  }

  Future<void> start(WidgetTester tester, ProviderContainer c, VideoInput input, CaptureConfig config) async {
    c.read(runControllerProvider.notifier).start(input, config);
    (tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter).go(Routes.processing);
    await settle(tester);
  }

  testWidgets('an upload runs the real pipeline: its estimate, no demo pill, the model\'s own attributions', (
    tester,
  ) async {
    final c = await pump(tester, replay(clean));
    await start(tester, c, inputOf(clean, twoView: true), CaptureConfig.twoView);
    expect(tester.takeException(), isNull);
    final r = c.read(sessionProvider).single;
    expect(r.provenance.isDemo, isFalse);
    expect(r.provenance.poseRan, isTrue);
    expect(r.provenance.modelVersion, RealPipelineAssets.current.booster.modelVersion);
    expect(r.score.hasEstimate, isTrue);
    expect(find.byType(ScoreCard), findsOneWidget);
    expect(find.text(S.playerTrackedNote), findsOneWidget);
    expect(find.text(S.playerSyntheticNote), findsNothing);
    expect(find.byType(DemoDataPill), findsNothing);
    final top = r.explanation!.ranked.first;
    expect(find.text(S.featureColumnLabels[top.column]!), findsWidgets);
    // The report and the session list render a real result too.
    final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;
    for (final route in [Routes.reportFor(r.id), Routes.session]) {
      router.go(route);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: route);
    }
  });

  testWidgets('a complete CPU pair opens each flagged pose frame in the corresponding camera', (
    tester,
  ) async {
    final input = readJson('$goldenDir/near_left.json.gz')['input']! as Map<String, Object?>;
    final c = await pump(tester, replay(input));
    await start(tester, c, inputOf(input, twoView: true), CaptureConfig.twoView);
    final r = c.read(sessionProvider).single;
    expect(r.reviewSuggested, isTrue);
    expect(r.adjustedChecklist, closeTo(7 - 94 / 48, 1e-12));
    expect(find.text(S.checklistReviewBody(r)), findsOneWidget);
    final flags = r.explanation!.less.items.where((i) => i.state == LessItemState.flagged).toList();
    await tester.ensureVisible(find.text(S.reviewFramesAction));
    await tester.tap(find.text(S.reviewFramesAction));
    await settle(tester);
    for (final (i, row) in flags.indexed) {
      if (i > 0) {
        await tester.tap(find.text(S.nextFlaggedItem));
        await settle(tester);
      }
      expect(find.text(S.reviewProgress(row, i + 1, flags.length)), findsOneWidget);
      final player = tester.widget<ResultPlayer>(find.byType(ResultPlayer));
      expect(player.controller.frame, row.frame);
      expect(player.controller.playing, isFalse);
      expect(player.focusItem!.value, row.item);
      final camera = tester.widget<SegmentedControl<CameraView>>(find.byType(SegmentedControl<CameraView>));
      if (row.item.plane != LessPlane.both) {
        expect(
          camera.selected,
          row.item.plane == LessPlane.sagittal ? CameraView.sagittal : CameraView.frontal,
        );
      }
    }
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, S.nextFlaggedItem)).onPressed, isNull);
    await tester.tap(find.text(S.previousFlaggedItem));
    await settle(tester);
    expect(
      find.text(S.reviewProgress(flags[flags.length - 2], flags.length - 1, flags.length)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a demo trial runs the mock and is labelled demo data', (tester) async {
    final c = await pump(tester, replay(clean));
    await start(tester, c, const VideoInput.demo('A'), CaptureConfig.twoView);
    final r = c.read(sessionProvider).single;
    expect(r.provenance.isDemo, isTrue);
    expect(r.provenance.poseRan, isFalse);
    expect(r.adjustedChecklist, isNull);
    expect(find.text(S.reviewFramesAction), findsNothing);
    expect(find.byType(DemoDataPill), findsOneWidget);
  });

  testWidgets('processing a recording shows the measured expected time and the elapsed time (D-032)', (
    tester,
  ) async {
    final hold = Completer<void>();
    final c = await pump(tester, (clip, choice, onProgress) async {
      await hold.future;
      return replay(clean)(clip, choice, onProgress);
    });
    c.read(runControllerProvider.notifier).start(inputOf(clean, twoView: true), CaptureConfig.twoView);
    (tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter).go(Routes.processing);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text(S.processingTitle), findsWidgets);
    // Pose has measured nothing yet: no number is promised.
    final line = tester.widget<Text>(find.byKey(const Key('processing-time'))).data!;
    expect(line, startsWith('${S.measuringSpeed} · Elapsed '));
    hold.complete();
    await settle(tester);
    expect(c.read(sessionProvider).single.provenance.isDemo, isFalse);
  });

  testWidgets('a demo trial shows no expected time: no pose model runs', (tester) async {
    final c = await pump(tester, replay(clean));
    c.read(runControllerProvider.notifier).start(const VideoInput.demo('A'), CaptureConfig.twoView);
    (tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter).go(Routes.processing);
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text(S.processingTitle), findsWidgets);
    expect(find.byKey(const Key('processing-time')), findsNothing);
    await settle(tester);
  });

  testWidgets('a real NO_POSE failure shows the failure card with its reason and code', (tester) async {
    final c = await pump(
      tester,
      replay(clean, failure: const PoseFailure(PoseFailureReason.noPose, 'no pose')),
    );
    await start(tester, c, inputOf(clean, twoView: true), CaptureConfig.twoView);
    expect(tester.takeException(), isNull);
    expect(find.byKey(FailureCard.testKey), findsOneWidget);
    expect(find.text(S.failNoPoseTitle), findsOneWidget);
    expect(find.text(S.failCode('NO_POSE', 'no pose')), findsOneWidget);
    expect(find.text(S.playerNoLandmarks), findsOneWidget);
    expect(find.byType(DemoDataPill), findsNothing);
  });

  testWidgets('an unresolved sync shows "unable to assess" with the sync reason (D-023 d)', (tester) async {
    final c = await pump(tester, replay(short));
    await start(tester, c, inputOf(short, twoView: true), CaptureConfig.twoView);
    expect(tester.takeException(), isNull);
    expect(c.read(sessionProvider).single.state, ScoreState.unableToAssess);
    expect(find.byKey(FailureCard.testKey), findsOneWidget);
    expect(find.text(S.failSyncTitle), findsOneWidget);
    expect(find.textContaining('SYNC_TOO_FEW_TRACKS'), findsOneWidget);
    for (final tip in S.failSyncTips) {
      expect(find.text(tip), findsOneWidget);
    }
  });
}
