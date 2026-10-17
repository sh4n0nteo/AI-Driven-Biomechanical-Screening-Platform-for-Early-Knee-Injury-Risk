import 'dart:async';

import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/data/mock/synthetic_dvj.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/expected_score.dart';

MockScreeningPipeline _instant() => MockScreeningPipeline(speed: 0, delay: (_) async {});

Future<List<PipelineEvent>> _run(VideoInput input, CaptureConfig config) =>
    _instant().run(input, config).toList();

Future<ScreeningResult> _result(DemoTrial t) async {
  final last = (await _run(VideoInput.demo(t.id), t.config)).last;
  return switch (last) {
    PipelineCompleted(:final result) => result,
    PipelineFailed(:final result?) => result,
    _ => throw StateError('no result for ${t.id}'),
  };
}

/// Runs a synthetic trial through the real domain chain (as the pipeline does)
/// and returns its LESS result.
LessResult _less(DvjParams p) {
  final pose = generateDvj(p).pose;
  final k = KinematicSeries.fromPose(pose);
  final e = detectLandingEvents(pose, k)!;
  return scoreLess(extractFeatures(pose, k, e), e);
}

/// A stiff, upright, narrow landing (trial A's movement before D-018 re-tuned
/// it), fixed here so the checklist cut-off tests do not move with the demo.
DvjParams _stiffLanding({double icValgus = 20, double peakValgus = 19, double contactAsymmetryMs = 20}) =>
    DvjParams(
      seed: 1101,
      icKneeFlexionDeg: 4,
      peakKneeFlexionDeg: 80,
      icValgusDeg: icValgus,
      peakValgusDeg: peakValgus,
      trunkLeanIcDeg: 8,
      trunkLeanPeakDeg: 40,
      stanceWidthRatio: 0.78,
      contactAsymmetryMs: contactAsymmetryMs,
    );

List<int> _errorItems(LessResult less) => [
  for (final r in less.items)
    if (r.points > 0) r.item.number,
];

void main() {
  group('SHAP additivity in score space: base value + attributions = estimate', () {
    final twoView = <String, VideoInput>{
      'demo A': const VideoInput.demo('A'),
      'demo D': const VideoInput.demo('D'),
      'upload, two-view': const VideoInput(
        frontal: VideoClip(name: 'f.mp4', mimeType: 'video/mp4', sizeBytes: 1, view: CameraView.frontal),
        sagittal: VideoClip(name: 's.mp4', mimeType: 'video/mp4', sizeBytes: 1, view: CameraView.sagittal),
        sideCamera: ParticipantSide.right,
      ),
    };
    twoView.forEach((name, input) {
      test(name, () async {
        final r = ((await _run(input, CaptureConfig.twoView)).last as PipelineCompleted).result;
        final ex = r.explanation!;
        expect(ex.attributions, isNotEmpty);
        // Additivity holds for the unclipped model output...
        expect(ex.outputScore, closeTo(r.score.rawEstimate!, 1e-9));
        // ...and the shown estimate is that output clipped to the LESS scale.
        expect(r.score.estimate, ex.outputScore.clamp(0, lessMaxScore));
      });
    });

    test('single view has no estimate and nothing to attribute', () async {
      const input = VideoInput(
        frontal: VideoClip(name: 'f.webm', mimeType: 'video/webm', sizeBytes: 1, view: CameraView.frontal),
      );
      final r = ((await _run(input, CaptureConfig.singleViewFrontal)).last as PipelineCompleted).result;
      expect(r.state, ScoreState.checklistOnly);
      expect(r.score.hasEstimate, isFalse);
      expect(r.explanation!.attributions, isEmpty);
    });

    test('fixtures that cannot be assessed carry no explanation', () async {
      expect((await _result(DemoTrial.c)).explanation, isNull);
      expect((await _result(DemoTrial.e)).explanation, isNull);
    });
  });

  group('fixture A: two-view, estimate 3.2', () {
    late ScreeningResult r;
    setUpAll(() async => r = await _result(DemoTrial.a));

    test('estimate 3.2; range and state from the JSON limits of its delegate (GPU by default)', () {
      expect(r.config, CaptureConfig.twoView);
      expect(r.quality.passed, isTrue);
      expect(r.provenance.delegate, const DelegateChoice.gpu());
      expect(r.score.estimate!.toStringAsFixed(1), '3.2');
      final want = ExpectedScore.of(r);
      expect(r.score.lower, closeTo(want.lower, 1e-9));
      expect(r.score.upper, closeTo(want.upper, 1e-9));
      expect(r.state, want.state);
    });

    test('video checklist: 6 errors (items 1, 2, 5, 15 and 17 x2)', () {
      final less = r.explanation!.less;
      expect(less.score, 6);
      expect(_errorItems(less), [1, 2, 5, 15, 17]);
      expect(less.of(LessItem.overallImpression).points, 2);
      expect(less.isPartial, isFalse);
    });

    test('top drivers: knee valgus at contact, low knee flexion at contact, narrow stance', () {
      final top = r.explanation!.ranked.take(3).map((a) => a.feature).toList();
      // Valgus and knee flexion at contact contribute a similar amount, so
      // their order is not asserted.
      final firstTwo = top.take(2).toSet();
      expect(firstTwo.intersection({FeatureId.fppaIcLeft, FeatureId.fppaIcRight}), hasLength(1));
      expect(
        firstTwo.intersection({FeatureId.kneeFlexionIcLeft, FeatureId.kneeFlexionIcRight}),
        hasLength(1),
      );
      expect(top[2], FeatureId.stanceWidthIc);
      expect(r.explanation!.ranked.take(3).every((a) => a.value > 0), isTrue);
    });

    test('simulated processing time totals 8.4 s', () => expect(r.totalMs, 8400));
  });

  group('fixture B: single-view frontal, checklist only', () {
    late ScreeningResult r;
    setUpAll(() async => r = await _result(DemoTrial.b));

    test('shows the checklist only: no estimate, no range, no attributions', () {
      expect(r.config, CaptureConfig.singleViewFrontal);
      expect(r.state, ScoreState.checklistOnly);
      expect(r.score.estimate, isNull);
      expect(r.score.lower, isNull);
      expect(r.score.upper, isNull);
      expect(r.explanation!.attributions, isEmpty);
    });

    test('sagittal items are not measurable or estimated; none claims a side-view measurement', () {
      final less = r.explanation!.less;
      for (final item in less.items.where((i) => i.item.plane == LessPlane.sagittal)) {
        final ok = item.state == LessItemState.notMeasurable || item.basis == MeasurementBasis.estimated;
        expect(ok, isTrue, reason: 'item ${item.item.number}');
      }
      expect(
        less.items.where((i) => i.state == LessItemState.notMeasurable).map((i) => i.item.number),
        containsAll([2, 3, 4, 13, 14, 16, 17]),
      );
      expect(less.isPartial, isTrue);
      expect(less.flagged, isFalse);
    });
  });

  group('fixture C: unable to assess, low landmark confidence', () {
    test('fails at the pose stage with the foot span that failed', () async {
      final events = await _run(const VideoInput.demo('C'), CaptureConfig.twoView);
      final failed = events.last as PipelineFailed;
      expect(failed.stage, PipelineStage.pose);
      final r = failed.result!;
      expect(r.state, ScoreState.unableToAssess);
      expect(r.score.hasEstimate, isFalse);
      expect(r.quality.reasons, [QualityReasonCode.lowLandmarkConfidence]);
      final feet = r.quality.spans.where((s) => s.group == JointGroup.feet).toList();
      expect(feet, isNotEmpty);
      expect(feet.first.startFrame, 36);
      expect(feet.first.endFrame, 58);
      expect(feet.first.minConfidence, lessThan(landmarkConfidenceGate));
    });
  });

  group('CPU fallback: the run gets the CPU range and checklist bias, never the GPU ones (D-020)', () {
    const cpu = DelegateChoice(PoseDelegate.cpu, fallback: DelegateFallback.webgl2Unavailable);
    late ScreeningResult gpuRun;
    late ScreeningResult cpuRun;
    setUpAll(() async {
      gpuRun = await _result(DemoTrial.a);
      final events = await MockScreeningPipeline(
        speed: 0,
        delay: (_) async {},
        delegate: cpu,
      ).run(const VideoInput.demo('A'), CaptureConfig.twoView).toList();
      cpuRun = (events.last as PipelineCompleted).result;
    });

    test('provenance records the delegate, its fallback reason, and that no pose model ran', () {
      expect(cpuRun.provenance.delegate, cpu);
      expect(cpuRun.provenance.poseRan, isFalse);
    });

    test('same estimate, CPU limits', () {
      expect(cpuRun.score.estimate, gpuRun.score.estimate);
      final want = ExpectedScore.at(cpuRun.score.estimate!, PoseDelegate.cpu);
      expect(cpuRun.score.lower, closeTo(want.lower, 1e-9));
      expect(cpuRun.score.upper, closeTo(want.upper, 1e-9));
      final l = ModelEval.current.limitsFor(PoseDelegate.cpu);
      expect(cpuRun.score.upper, closeTo(cpuRun.score.estimate! - l.lower, 1e-9));
      expect(cpuRun.score.upper, isNot(closeTo(gpuRun.score.upper!, 1e-9)), reason: 'not the GPU range');
    });
  });

  group('fixture D: two-view, estimate 1.8', () {
    late ScreeningResult r;
    setUpAll(() async => r = await _result(DemoTrial.d));

    test('estimate 1.8; range (clipped at 0) and state from the JSON limits of its delegate', () {
      expect(r.config, CaptureConfig.twoView);
      expect(r.score.estimate!.toStringAsFixed(1), '1.8');
      final want = ExpectedScore.of(r);
      expect(r.score.lower, closeTo(want.lower, 1e-9));
      expect(r.score.upper, closeTo(want.upper, 1e-9));
      expect(r.state, want.state);
    });

    test('video checklist: 3 errors (items 15 and 17 x2)', () {
      final less = r.explanation!.less;
      expect(less.score, 3);
      expect(_errorItems(less), [15, 17]);
    });
  });

  group('fixture E: unable to assess, landing not detected', () {
    test('fails at the events stage', () async {
      final failed = (await _run(const VideoInput.demo('E'), CaptureConfig.twoView)).last as PipelineFailed;
      expect(failed.stage, PipelineStage.events);
      expect(failed.result!.quality.reasons, contains(QualityReasonCode.landingNotDetected));
      expect(failed.result!.state, ScoreState.unableToAssess);
      expect(failed.result!.score.hasEstimate, isFalse);
    });
  });

  group('checklist cut-off on real pipeline output (score >= 5 is flagged)', () {
    // The stiff landing without its knee valgus flags items 1, 2, 3 and 8 with
    // no frontal or transverse error, so item 17 is 0: score 4.
    test('a trial scoring 4 is not flagged', () {
      final less = _less(_stiffLanding(icValgus: 2, peakValgus: 3));
      expect(less.score, 4);
      expect(_errorItems(less), [1, 2, 3, 8]);
      expect(less.flagged, isFalse);
    });

    // ...and with the feet landing 35 ms apart, item 11 adds one point (it is
    // not a frontal or transverse item, so item 17 stays 0): 4 -> 5.
    test('a trial scoring exactly 5 is flagged', () {
      final less = _less(_stiffLanding(icValgus: 2, peakValgus: 3, contactAsymmetryMs: 35));
      expect(less.score, 5);
      expect(_errorItems(less), [1, 2, 3, 8, 11]);
      expect(less.flagged, isTrue);
    });
  });

  group('event stream contract', () {
    test('every stage starts, reports progress, completes in order, then the run completes', () async {
      final events = await _run(const VideoInput.demo('A'), CaptureConfig.twoView);
      final stagesStarted = events.whereType<StageStarted>().map((e) => e.stage).toList();
      final stagesCompleted = events.whereType<StageCompleted>().map((e) => e.stage).toList();
      expect(stagesStarted, PipelineStage.values);
      expect(stagesCompleted, PipelineStage.values);
      expect(events.last, isA<PipelineCompleted>());
      for (final stage in PipelineStage.values) {
        final progress = events
            .whereType<StageProgress>()
            .where((e) => e.stage == stage)
            .map((e) => e.fraction);
        expect(progress.last, 1.0);
        expect(progress.toList(), orderedEquals([...progress]..toList().sort()));
      }
      final ms = {for (final e in events.whereType<StageCompleted>()) e.stage: e.ms};
      expect(ms, DemoTrial.a.stageMs);
    });

    test('invalid input fails at validation with the issues', () async {
      const input = VideoInput(
        frontal: VideoClip(
          name: 'x.avi',
          mimeType: 'video/x-msvideo',
          sizeBytes: 1,
          view: CameraView.frontal,
        ),
      );
      final failed = (await _run(input, CaptureConfig.singleViewFrontal)).last as PipelineFailed;
      expect(failed.stage, PipelineStage.validate);
      expect(failed.result, isNull);
      final issues = (failed.error! as InputValidationFailure).issues;
      expect(issues.map((i) => i.code), contains(ValidationCode.unsupportedFormat));
    });

    test('cancelling the subscription stops the run', () async {
      final gate = Completer<void>();
      var calls = 0;
      final pipeline = MockScreeningPipeline(
        delay: (_) {
          calls++;
          return calls == 1 ? Future<void>.value() : gate.future;
        },
      );
      final seen = <PipelineEvent>[];
      late StreamSubscription<PipelineEvent> sub;
      sub = pipeline.run(const VideoInput.demo('A'), CaptureConfig.twoView).listen((e) {
        seen.add(e);
        if (e is StageProgress) unawaited(sub.cancel());
      });
      await pumpEventQueue();
      gate.complete();
      await pumpEventQueue();
      expect(seen.whereType<PipelineCompleted>(), isEmpty);
      expect(seen.whereType<StageProgress>().length, 1);
    });
  });
}
