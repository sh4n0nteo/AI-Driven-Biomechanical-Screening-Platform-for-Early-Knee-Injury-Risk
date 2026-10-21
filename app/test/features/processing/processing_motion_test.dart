import 'dart:async';

import 'package:acl_screening/app/app.dart';
import 'package:acl_screening/app/providers.dart';
import 'package:acl_screening/app/routes.dart';
import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/design_system/design_system.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/features/processing/processing_page.dart';
import 'package:acl_screening/features/results/results_page.dart';
import 'package:acl_screening/features/run/run_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// A pipeline the test drives event by event.
class _Scripted implements ScreeningPipeline {
  final events = StreamController<PipelineEvent>();
  @override
  String get backendName => 'test';
  @override
  bool get isDemo => true;
  @override
  String get modelVersion => 'test';
  @override
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config) => events.stream;
}

/// The processing screen's motion (D-033): the scan sweep is bound to the pose
/// stage, reduced motion leaves nothing running, and the completion hold
/// hands over to the result at 40% of the exit, or at once on a click or key.
void main() {
  late _Scripted pipeline;
  late ScreeningResult result;

  final hold = Motion.base + Motion.long; // the landing strip's draw
  final goAt = hold + Motion.base * routeHandover;

  Finder sweep() => find.byWidgetPredicate((w) => w.runtimeType.toString() == '_ScanSweep');

  Future<void> start(WidgetTester tester, {bool reduce = false}) async {
    if (reduce) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    }
    tester.view.physicalSize = const Size(1440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final done = await tester.runAsync(
      () => MockScreeningPipeline(
        speed: 0,
        delay: (_) async {},
      ).run(VideoInput.demo(DemoTrial.a.id), DemoTrial.a.config).toList(),
    );
    result = (done!.last as PipelineCompleted).result;
    expect(result.events, isNotNull, reason: 'trial A must find a landing, or the strip has nothing to draw');
    pipeline = _Scripted();
    await tester.pumpWidget(
      ProviderScope(overrides: [pipelineProvider.overrideWithValue(pipeline)], child: const ScreeningApp()),
    );
    await tester.pump();
    ProviderScope.containerOf(
      tester.element(find.byType(ScreeningApp)),
    ).read(runControllerProvider.notifier).start(VideoInput.demo(DemoTrial.a.id), DemoTrial.a.config);
    (tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter).go(Routes.processing);
    await tester.pump();
    await tester.pump(Motion.base);
    await tester.pump(Motion.base);
  }

  Future<void> emit(WidgetTester tester, PipelineEvent e) async {
    pipeline.events.add(e);
    await tester.pump();
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    for (final s in PipelineStage.values) {
      await emit(tester, StageStarted(s));
      await emit(tester, StageCompleted(s, 10));
    }
    await emit(tester, PipelineCompleted(result));
  }

  testWidgets('the scan sweep runs only while pose is active, and nothing ticks after it ends', (tester) async {
    await start(tester);
    await emit(tester, const StageStarted(PipelineStage.validate));
    expect(sweep(), findsNothing);
    await emit(tester, const StageCompleted(PipelineStage.validate, 10));
    await emit(tester, const StageStarted(PipelineStage.pose));
    expect(sweep(), findsOneWidget);
    await tester.pump(Motion.base * 3);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await emit(tester, const StageCompleted(PipelineStage.pose, 10));
    expect(sweep(), findsNothing);
    // The connector draw and the ms count-up (which starts a frame after the
    // stage completes) end within Motion.long and a frame or two.
    await tester.pump(Motion.long + Motion.fast);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('reduced motion: no sweep and no running ticker, mid-run and in the hold', (tester) async {
    await start(tester, reduce: true);
    await emit(tester, const StageStarted(PipelineStage.validate));
    await emit(tester, const StageCompleted(PipelineStage.validate, 10));
    await emit(tester, const StageStarted(PipelineStage.pose));
    await emit(tester, const StageProgress(PipelineStage.pose, 0.5));
    expect(sweep(), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    await emit(tester, const StageCompleted(PipelineStage.pose, 10));
    expect(tester.binding.transientCallbackCount, 0);
    for (final s in PipelineStage.values.skip(2)) {
      await emit(tester, StageStarted(s));
      await emit(tester, StageCompleted(s, 10));
    }
    await emit(tester, PipelineCompleted(result));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('the result takes over at 40% of the exit and overlaps it', (tester) async {
    await start(tester);
    await finish(tester);
    await tester.pump(goAt - const Duration(milliseconds: 20));
    expect(find.byType(ResultsPage), findsNothing);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump();
    // Both on screen: the processing screen is still leaving under the result.
    expect(find.byType(ResultsPage), findsOneWidget);
    expect(find.byType(ProcessingPage), findsOneWidget);
    await tester.pump(Motion.base);
    await tester.pump(Motion.base);
    expect(find.byType(ProcessingPage), findsNothing);
  });

  testWidgets('a click during the hold goes straight to the result', (tester) async {
    await start(tester);
    await finish(tester);
    await tester.pump(Motion.base);
    expect(find.byType(ResultsPage), findsNothing);
    await tester.tapAt(const Offset(700, 400));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ResultsPage), findsOneWidget);
  });

  testWidgets('a key press during the hold goes straight to the result', (tester) async {
    await start(tester);
    await finish(tester);
    await tester.pump(Motion.base);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ResultsPage), findsOneWidget);
  });
}
