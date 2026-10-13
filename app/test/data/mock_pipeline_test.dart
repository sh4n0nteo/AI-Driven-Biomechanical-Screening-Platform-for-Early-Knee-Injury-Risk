import 'dart:async';
import 'dart:math' as math;

import 'package:acl_screening/data/mock/fixtures.dart';
import 'package:acl_screening/data/mock/mock_screening_pipeline.dart';
import 'package:acl_screening/data/mock/synthetic_dvj.dart';
import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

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

DvjParams _variantOfA({double? icValgus, double? peakValgus, double? contactAsymmetryMs}) {
  final a = DemoTrial.a.params;
  return DvjParams(
    seed: a.seed,
    icKneeFlexionDeg: a.icKneeFlexionDeg,
    peakKneeFlexionDeg: a.peakKneeFlexionDeg,
    icValgusDeg: icValgus ?? a.icValgusDeg,
    peakValgusDeg: peakValgus ?? a.peakValgusDeg,
    trunkLeanIcDeg: a.trunkLeanIcDeg,
    trunkLeanPeakDeg: a.trunkLeanPeakDeg,
    stanceWidthRatio: a.stanceWidthRatio,
    contactAsymmetryMs: contactAsymmetryMs ?? a.contactAsymmetryMs,
  );
}

void main() {
  group('SHAP additivity: base value + sum of attributions = model output (logit)', () {
    final inputs = <String, (VideoInput, CaptureConfig)>{
      'demo A': (const VideoInput.demo('A'), CaptureConfig.twoView),
      'demo B': (const VideoInput.demo('B'), CaptureConfig.singleViewFrontal),
      'upload, two-view': (
        const VideoInput(
          frontal: VideoClip(name: 'f.mp4', mimeType: 'video/mp4', sizeBytes: 1, view: CameraView.frontal),
          sagittal: VideoClip(name: 's.mp4', mimeType: 'video/mp4', sizeBytes: 1, view: CameraView.sagittal),
        ),
        CaptureConfig.twoView,
      ),
      'upload, single-view': (
        const VideoInput(
          frontal: VideoClip(name: 'f.webm', mimeType: 'video/webm', sizeBytes: 1, view: CameraView.frontal),
        ),
        CaptureConfig.singleViewFrontal,
      ),
    };
    inputs.forEach((name, input) {
      test(name, () async {
        final last = (await _run(input.$1, input.$2)).last as PipelineCompleted;
        final r = last.result;
        final ex = r.explanation!;
        expect(ex.outputLogit, closeTo(r.risk.logit!, 1e-9));
        // And the calibrated score is the logistic of that logit.
        final score = r.risk.score!;
        expect(math.log(score / (1 - score)), closeTo(r.risk.logit!, 1e-9));
      });
    });

    test('fixtures that cannot be assessed carry no explanation', () async {
      expect((await _result(DemoTrial.c)).explanation, isNull);
      expect((await _result(DemoTrial.e)).explanation, isNull);
    });
  });

  group('fixture A: elevated-risk pattern, two-view', () {
    late ScreeningResult r;
    setUpAll(() async => r = await _result(DemoTrial.a));

    test('is flagged with high confidence and passes the quality gate', () {
      expect(r.verdict, Verdict.elevatedPattern);
      expect(r.config, CaptureConfig.twoView);
      expect(r.quality.passed, isTrue);
      expect(r.risk.band, ConfidenceBand.high);
    });

    test('LESS score is 8, so the LESS checklist agrees', () {
      expect(r.explanation!.less.score, 8);
      expect(r.checklistDisagrees, isFalse);
      expect(r.explanation!.less.flagged, isTrue);
      expect(r.explanation!.less.isPartial, isFalse);
    });

    test('top drivers: knee valgus at contact, low knee flexion at contact, narrow stance', () {
      final top = r.explanation!.ranked.take(3).map((a) => a.feature).toList();
      // Valgus and knee flexion at contact contribute almost equally, so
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

  group('fixture B: no elevated-risk pattern, single-view frontal', () {
    late ScreeningResult r;
    setUpAll(() async => r = await _result(DemoTrial.b));

    test('is not flagged, with confidence reduced below high (FR13)', () {
      expect(r.verdict, Verdict.noElevatedPattern);
      expect(r.config, CaptureConfig.singleViewFrontal);
      expect(r.risk.band, isNot(ConfidenceBand.high));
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
      expect(r.verdict, Verdict.unableToAssess);
      expect(r.quality.reasons, [QualityReasonCode.lowLandmarkConfidence]);
      final feet = r.quality.spans.where((s) => s.group == JointGroup.feet).toList();
      expect(feet, isNotEmpty);
      expect(feet.first.startFrame, 36);
      expect(feet.first.endFrame, 58);
      expect(feet.first.minConfidence, lessThan(landmarkConfidenceGate));
    });
  });

  group('fixture D: the model flags, the LESS checklist does not', () {
    late ScreeningResult r;
    setUpAll(() async => r = await _result(DemoTrial.d));

    test('model flags the landing; checklist scores 4', () {
      expect(r.verdict, Verdict.elevatedPattern);
      expect(r.explanation!.less.score, 4);
      expect(r.explanation!.less.flagged, isFalse);
    });

    test('is reported as a disagreement with confidence capped at moderate', () {
      expect(r.checklistDisagrees, isTrue);
      expect(r.risk.band, isNot(ConfidenceBand.high));
    });
  });

  group('fixture E: unable to assess, landing not detected', () {
    test('fails at the events stage', () async {
      final failed = (await _run(const VideoInput.demo('E'), CaptureConfig.twoView)).last as PipelineFailed;
      expect(failed.stage, PipelineStage.events);
      expect(failed.result!.quality.reasons, contains(QualityReasonCode.landingNotDetected));
      expect(failed.result!.verdict, Verdict.unableToAssess);
      expect(failed.result!.checklistDisagrees, isFalse);
    });
  });

  group('LESS cut-off on real pipeline output (score >= 5 is flagged)', () {
    // Trial A without its knee valgus flags items 1, 2, 3 and 8 on a soft
    // landing with no frontal or transverse error, so item 17 is 0: score 4.
    test('a trial scoring 4 is not flagged', () {
      final less = _less(_variantOfA(icValgus: 2, peakValgus: 3));
      expect(less.score, 4);
      expect(
        [
          for (final r in less.items)
            if (r.points > 0) r.item.number,
        ],
        [1, 2, 3, 8],
      );
      expect(less.flagged, isFalse);
    });

    // ...and with the feet landing 35 ms apart, item 11 adds one point (it is
    // not a frontal or transverse item, so item 17 stays 0): 4 -> 5.
    test('a trial scoring exactly 5 is flagged', () {
      final less = _less(_variantOfA(icValgus: 2, peakValgus: 3, contactAsymmetryMs: 35));
      expect(less.score, 5);
      expect(
        [
          for (final r in less.items)
            if (r.points > 0) r.item.number,
        ],
        [1, 2, 3, 8, 11],
      );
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
