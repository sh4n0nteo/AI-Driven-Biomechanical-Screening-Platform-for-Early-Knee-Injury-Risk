import 'dart:async';

import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/pipeline/real_pipeline.dart' show RealScreeningPipeline;
import 'package:flutter_test/flutter_test.dart';

import '../support/demo.dart';
import '../support/expected_score.dart';

/// The built-in demo trials through the one real pipeline (D-039): synthetic
/// landmarks replayed in place of pose, every later stage the app's own. Each
/// trial shows one result state; the numbers are the shipped model's on the
/// committed demo files (ml/tests/data/make_demo_trials.py).
List<int> _flaggedItems(LessResult less) => [
  for (final i in less.items)
    if (i.points > 0) i.item.number,
];

void main() {
  group('A: two-view, stiff landing, inconclusive', () {
    late ScreeningResult r;
    setUpAll(() async => r = await demoResult(DemoTrial.a));

    test('estimate 4.58; range and state from the JSON limits of its delegate (CPU by default)', () {
      expect(r.config, CaptureConfig.twoView);
      expect(r.score.estimate, closeTo(4.5767, 1e-4));
      final want = ExpectedScore.of(r);
      expect(r.score.lower, closeTo(want.lower, 1e-9));
      expect(r.score.upper, closeTo(want.upper, 1e-9));
      expect(r.state, ScoreState.inconclusive);
      expect(want.state, ScoreState.inconclusive);
    });

    test('checklist 7 (items 1, 8, 15, 16 x2, 17 x2); complete, so the review cue applies (D-037)', () {
      final less = r.explanation!.less;
      expect(less.score, 7);
      expect(_flaggedItems(less), [1, 8, 15, 16, 17]);
      expect(less.isPartial, isFalse);
      expect(r.adjustedChecklist, closeTo(7 - ModelEval.current.twoViewCpuReviewBias!, 1e-9));
      expect(r.reviewSuggested, isTrue);
    });

    test('SHAP additivity in score space: base value + attributions = the model output', () {
      expect(r.explanation!.outputScore, closeTo(r.trace!.rawEstimate!, 1e-4));
      expect(r.explanation!.ranked.first.column, 'knee_flex_disp');
    });

    test('provenance: a demo run, no pose model ran, the shipped model', () {
      expect(r.provenance.isDemo, isTrue);
      expect(r.provenance.poseRan, isFalse);
      expect(r.provenance.backend, RealScreeningPipeline.demoBackendName);
      expect(r.provenance.modelVersion, demoPipeline().modelVersion);
      expect(r.id, startsWith('S'));
    });
  });

  test('B: single view, checklist only: no estimate, no attributions, sagittal items masked', () async {
    final r = await demoResult(DemoTrial.b);
    expect(r.config, CaptureConfig.singleViewFrontal);
    expect(r.state, ScoreState.checklistOnly);
    expect(r.score.hasEstimate, isFalse);
    expect(r.explanation!.attributions, isEmpty);
    final less = r.explanation!.less;
    expect(less.score, 5);
    expect(_flaggedItems(less), [5, 8, 15, 17]);
    expect(less.isPartial, isTrue);
    expect(r.pose.sagittal, isNull);
  });

  test('C: unable to assess, the frontal ankles below the gate in the landing (LANDING_GAP_GT_3)', () async {
    final failed = (await runDemo(DemoTrial.c)).last as PipelineFailed;
    expect(failed.stage, PipelineStage.kinematics);
    final r = failed.result!;
    expect(r.state, ScoreState.unableToAssess);
    expect(r.quality.code, 'LANDING_GAP_GT_3');
    expect(r.quality.reasons, [QualityReasonCode.lowLandmarkConfidence]);
    final span = r.quality.spans.single;
    expect(
      (span.group, span.view, span.startFrame, span.endFrame),
      (JointGroup.ankles, CameraView.frontal, 36, 41),
    );
    expect(span.minConfidence, 0.1875);
  });

  test('D: two-view, soft landing, below the cut-off', () async {
    final r = await demoResult(DemoTrial.d);
    expect(r.score.estimate, closeTo(1.9979, 1e-4));
    final want = ExpectedScore.of(r);
    expect(r.score.lower, closeTo(want.lower, 1e-9));
    expect(r.score.upper, closeTo(want.upper, 1e-9));
    expect(r.state, ScoreState.belowCutoff);
    expect(r.explanation!.less.score, 5);
    expect(r.reviewSuggested, isFalse);
  });

  test('E: unable to assess, a 10 cm step has no landing (NO_EVENTS)', () async {
    final failed = (await runDemo(DemoTrial.e)).last as PipelineFailed;
    expect(failed.stage, PipelineStage.kinematics);
    expect(failed.result!.quality.code, 'NO_EVENTS');
    expect(failed.result!.quality.reasons, [QualityReasonCode.landingNotDetected]);
    expect(failed.result!.score.hasEstimate, isFalse);
  });

  group('GPU when asked for: the run gets the GPU range, never the CPU one (D-020)', () {
    test('same estimate, GPU limits, no CPU review cue', () async {
      final cpu = await demoResult(DemoTrial.a);
      final gpu = await demoResult(DemoTrial.a, delegate: const DelegateChoice.gpu());
      expect(gpu.provenance.delegate, const DelegateChoice.gpu());
      expect(gpu.score.estimate, cpu.score.estimate);
      final l = ModelEval.current.limitsFor(PoseDelegate.gpu);
      expect(gpu.score.upper, closeTo(ExpectedScore.at(gpu.score.estimate!, PoseDelegate.gpu).upper, 1e-9));
      expect(gpu.score.upper, closeTo(gpu.score.estimate! - l.lower, 1e-9));
      expect(gpu.score.upper, isNot(closeTo(cpu.score.upper!, 1e-9)), reason: 'not the CPU range');
      expect(gpu.adjustedChecklist, isNull, reason: 'the review cue is CPU-evaluated only (D-037)');
    });
  });

  group('event stream contract', () {
    test(
      'every stage starts and completes in order, pose reports rising progress, then the run completes',
      () async {
        final events = await runDemo(DemoTrial.a);
        expect(events.whereType<StageStarted>().map((e) => e.stage), PipelineStage.values);
        expect(events.whereType<StageCompleted>().map((e) => e.stage), PipelineStage.values);
        expect(events.last, isA<PipelineCompleted>());
        final pose = events.whereType<StageProgress>().map((e) => e.fraction).toList();
        expect(pose, isNotEmpty);
        expect(pose, orderedEquals([...pose]..sort()));
        expect(pose.last, 1.0);
      },
    );

    test('the pose stage is paced over the trial pose time, both clips at once', () async {
      final waits = <Duration>[];
      final p = demoPipeline(delay: (d) async => waits.add(d));
      await p.run(VideoInput.demo(DemoTrial.a.id), DemoTrial.a.config).toList();
      expect(waits, hasLength(24), reason: '12 reports per clip, two clips');
      final perClip = waits.take(12).fold(Duration.zero, (a, b) => a + b);
      expect(perClip.inMilliseconds, closeTo(DemoTrial.a.poseMs, 1));
    });

    test('the trial decides the capture: a demo run uses its own configuration', () async {
      final r = await demoResult(DemoTrial.b);
      final asked = (await demoPipeline().run(VideoInput.demo('B'), CaptureConfig.twoView).toList()).last;
      expect((asked as PipelineCompleted).result.config, r.config);
    });

    test('cancelling the subscription stops the run', () async {
      final gate = Completer<void>();
      var calls = 0;
      final p = demoPipeline(
        delay: (_) {
          calls++;
          return calls == 1 ? Future<void>.value() : gate.future;
        },
      );
      final seen = <PipelineEvent>[];
      late StreamSubscription<PipelineEvent> sub;
      sub = p.run(VideoInput.demo('A'), CaptureConfig.twoView).listen((e) {
        seen.add(e);
        if (e is StageProgress) unawaited(sub.cancel());
      });
      await pumpEventQueue();
      gate.complete();
      await pumpEventQueue();
      expect(seen.whereType<PipelineCompleted>(), isEmpty);
      expect(seen.whereType<StageCompleted>().map((e) => e.stage), [PipelineStage.validate]);
    });
  });
}
