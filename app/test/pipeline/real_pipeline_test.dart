import 'package:acl_screening/domain/domain.dart';
import 'package:acl_screening/pipeline/config.dart' show SyncConfig;
import 'package:acl_screening/pipeline/pose/pose_run.dart' hide landmarkCount;
import 'package:acl_screening/pipeline/real_pipeline.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_io.dart';
import 'stages.dart';

/// The real pipeline (D-027) on the committed synthetic goldens
/// (ml/tests/data/make_pipeline_golden.py), with pose replayed from each
/// golden's stored browser output: every stage after pose is the app's real
/// code. Its result must be what the port and the shipped model give on the
/// same trial (the goldens' Python stage outputs), and every failure must carry
/// its exact reason code.

/// Pose replay: the clip "bytes" are the golden key ('frontal' / 'lateral').
PoseRunner replay(Map<String, Object?> input, {PoseFailure? failure}) => (clip, choice, onProgress) async {
  if (failure != null) throw failure;
  final run = poseRunFromJson(input[clip]! as Map<String, Object?>);
  onProgress(run.length ~/ 2, run.length);
  onProgress(run.length, run.length);
  return run;
};

VideoInput inputOf(Map<String, Object?> input, {required bool twoView}) => VideoInput(
  frontal: const VideoClip(
    name: 'front.mp4',
    mimeType: 'video/mp4',
    sizeBytes: 1,
    view: CameraView.frontal,
    source: 'frontal',
  ),
  sagittal: twoView
      ? const VideoClip(
          name: 'side.mp4',
          mimeType: 'video/mp4',
          sizeBytes: 1,
          view: CameraView.sagittal,
          source: 'lateral',
        )
      : null,
  sideCamera: twoView ? (input['near_side'] == 'left' ? ParticipantSide.left : ParticipantSide.right) : null,
);

Future<List<PipelineEvent>> runReal(
  Map<String, Object?> input, {
  bool twoView = true,
  PoseFailure? failure,
}) =>
    RealScreeningPipeline(
          assets: RealPipelineAssets.current,
          delegate: const DelegateChoice.gpu(),
          pose: replay(input, failure: failure),
        )
        .run(
          inputOf(input, twoView: twoView),
          twoView ? CaptureConfig.twoView : CaptureConfig.singleViewFrontal,
        )
        .toList();

ScreeningResult resultOf(List<PipelineEvent> events) => switch (events.last) {
  PipelineCompleted(:final result) => result,
  PipelineFailed(:final result?) => result,
  final e => throw StateError('no result: $e'),
};

/// Golden item scores {"1": 0, ...} -> {1: 0, ...}.
Map<int, int?> goldScores(Map<String, Object?> view) => {
  for (final e in (view['scores']! as Map<String, Object?>).entries) int.parse(e.key): e.value as int?,
};

void main() {
  final names = (readAny('$goldenDir/cases.json')! as List<Object?>).cast<String>();
  final booster = RealPipelineAssets.current.booster;
  final eval = ModelEval.current;

  for (final name in names) {
    final gold = readJson('$goldenDir/$name.json.gz');
    final input = gold['input']! as Map<String, Object?>;
    final views = (gold['stages']! as Map<String, Object?>)['views']! as Map<String, Object?>;

    group(name, () {
      final tv = views['two_view']! as Map<String, Object?>;
      final frames =
          (((input['frontal']! as Map<String, Object?>)['result']! as Map<String, Object?>)['frames']!
                  as List<Object?>)
              .length;
      final fps =
          ((((input['frontal']! as Map<String, Object?>)['result']! as Map<String, Object?>)['fps'])! as num)
              .toDouble();
      // The sync needs SYNC_MIN_OVERLAP_S of overlap; Python has no sync step.
      final tooShortToSync = frames < (SyncConfig.current.minOverlapS * fps).round();

      test('two-view: the outcome the port gives, through the real stages', () async {
        final events = await runReal(input);
        final r = resultOf(events);
        expect(r.provenance.isDemo, isFalse);
        expect(r.provenance.modelSha256, booster.modelSha256);
        expect(r.input.frontal!.source, isNull, reason: 'a result keeps no byte handle (D-027 6)');
        // far_leg_no_ic (D-033): the frontal frames 14-34 are lost, so the app's two-view sync
        // (which Python doesn't have) has too few tracks and fails before events. The port's
        // NO_EVENTS (DESCENT_GAP both feet) is what single view gives (owner, 2026-10-21).
        if (name == 'far_leg_no_ic') {
          expect(r.state, ScoreState.unableToAssess);
          expect(r.quality.reasons, [QualityReasonCode.syncUnresolved]);
          expect(r.quality.code, 'SYNC_TOO_FEW_TRACKS');
          expect(tv['inclusion'], 'NO_EVENTS', reason: "the port's own two-view outcome");
          return;
        }
        if (tooShortToSync) {
          expect(r.state, ScoreState.unableToAssess);
          expect(r.quality.reasons, [QualityReasonCode.syncUnresolved]);
          expect(r.quality.code, 'SYNC_TOO_FEW_TRACKS');
          return;
        }
        if (tv['error'] != null) {
          expect(r.quality.code, 'DEGENERATE_GEOMETRY');
          expect(r.quality.reasons.last, QualityReasonCode.degenerateGeometry);
          return;
        }
        if (tv['inclusion'] != null) {
          expect(r.state, ScoreState.unableToAssess);
          expect(r.quality.code, tv['inclusion']);
          return;
        }
        // One foot landed (D-033): checklist only, no model, two-foot items not assessed,
        // per-foot items scored from the leg that landed and labelled with it.
        final feet = tv['events']! as Map<String, Object?>;
        final landed = [
          for (final s in const ['L', 'R'])
            if ((feet[s]! as Map<String, Object?>)['ic'] != null) s,
        ];
        if (landed.length == 1) {
          final side = landed.single == 'L' ? ParticipantSide.left : ParticipantSide.right;
          expect(events.last, isA<PipelineCompleted>());
          expect(r.state, ScoreState.checklistOnly);
          expect(r.oneFootLanding, side);
          expect(r.score.hasEstimate, isFalse);
          expect(r.trace!.rawEstimate, isNull, reason: 'the model is not run');
          expect(r.explanation!.attributions, isEmpty);
          expect(r.trace!.items, goldScores(tv), reason: "the trace keeps the port's own items");
          for (final i in r.explanation!.less.items) {
            final gold = goldScores(tv)[i.item.number];
            final scope = i.item.footScope;
            if (scope == FootScope.bothFeet) {
              expect(
                (i.state, i.points, i.needsBothFeet, i.leg),
                (LessItemState.notMeasurable, 0, true, null),
              );
            } else {
              expect((i.points, i.needsBothFeet), (gold ?? 0, false), reason: 'item ${i.item.number}');
              expect(i.leg, scope == FootScope.perFoot && gold != null ? side : null);
            }
          }
          return;
        }
        // Included: the row, the items, the estimate and its range.
        expect(events.last, isA<PipelineCompleted>());
        expect(r.trace!.syncLag, 0, reason: 'the goldens share one frame axis');
        final want = (tv['feature_row']! as List<Object?>).cast<List<Object?>>();
        final row = r.trace!.featureRow!;
        expect(row.keys.toList(), [for (final c in want) c[0]]);
        for (final c in want) {
          final w = num_(c[1]);
          final g = row[c[0]]!;
          if (w == null || w.isNaN) {
            expect(g.isNaN, isTrue, reason: '${c[0]}');
          } else {
            expect(g, closeTo(w, 1e-6), reason: '${c[0]}');
          }
        }
        expect(r.trace!.items, goldScores(tv));
        expect(
          {for (final i in r.explanation!.less.items) i.item.number: i.points},
          {for (final e in goldScores(tv).entries) e.key: e.value ?? 0},
        );
        final model = booster.evaluate({for (final c in want) c[0]! as String: num_(c[1]) ?? double.nan});
        expect(r.score.rawEstimate, model.rawScore);
        expect(r.score.estimate, model.estimate);
        expect(r.trace!.leaves, model.leaves);
        // The replay records CPU, so the CPU limits apply (D-020, D-027 5).
        expect(r.provenance.delegate.delegate, PoseDelegate.cpu);
        final range = scoreEstimateFor(
          model.rawScore,
          limits: eval.limitsFor(PoseDelegate.cpu),
          cutoff: lessThreshold,
          maxScore: lessMaxScore,
        );
        expect((r.score.lower, r.score.upper, r.state), (range.lower, range.upper, range.state));
        // Attributions: the model's own, labelled by column, adding up to the raw score.
        expect(r.explanation!.outputScore, closeTo(model.rawScore, 1e-5));
        expect(r.explanation!.attributions.every((a) => a.column != null && a.value != 0), isTrue);
      });

      test('single view: checklist only, items equal the port\'s single_view row', () async {
        final r = resultOf(await runReal(input, twoView: false));
        final sv = views['single_view']! as Map<String, Object?>;
        if (sv['error'] != null) {
          expect(r.quality.code, 'DEGENERATE_GEOMETRY');
          return;
        }
        if (sv['inclusion'] != null) {
          expect(r.quality.code, sv['inclusion']);
          return;
        }
        expect(r.state, ScoreState.checklistOnly);
        expect(r.score.hasEstimate, isFalse);
        expect(r.explanation!.attributions, isEmpty);
        expect(r.trace!.items, goldScores(sv));
      });
    });
  }

  group('every failure carries its reason code; none falls back to the mock (D-027 3)', () {
    final input = readJson('$goldenDir/clean_bilateral.json.gz')['input']! as Map<String, Object?>;
    final cases = {
      PoseFailureReason.noPose: QualityReasonCode.noPose,
      PoseFailureReason.unsupportedCodec: QualityReasonCode.videoUnreadable,
      PoseFailureReason.unsupportedContainer: QualityReasonCode.videoUnreadable,
      PoseFailureReason.unsupportedTiming: QualityReasonCode.videoUnreadable,
      PoseFailureReason.rotationMismatch: QualityReasonCode.videoUnreadable,
      PoseFailureReason.droppedFrame: QualityReasonCode.decodeFailed,
      PoseFailureReason.unexpectedFrame: QualityReasonCode.decodeFailed,
      PoseFailureReason.decodeError: QualityReasonCode.decodeFailed,
    };
    for (final MapEntry(key: reason, value: want) in cases.entries) {
      test('${reason.wire} -> unable to assess, ${want.name}', () async {
        final events = await runReal(input, failure: PoseFailure(reason, 'injected'));
        final failed = events.last as PipelineFailed;
        expect(failed.stage, PipelineStage.pose);
        expect(failed.result!.state, ScoreState.unableToAssess);
        expect(failed.result!.quality.reasons, [want]);
        expect(failed.result!.quality.code, reason.wire);
        expect(failed.result!.pose.frameCount, 0);
      });
    }
    for (final reason in [PoseFailureReason.modelLoad, PoseFailureReason.workerError]) {
      test('${reason.wire} -> a fault in the app: system error, no result', () async {
        final failed =
            (await runReal(input, failure: PoseFailure(reason, 'injected'))).last as PipelineFailed;
        expect(failed.result, isNull);
        expect((failed.error! as PipelineFault).code, reason.wire);
      });
    }

    test('invalid input fails at validation with the issues', () async {
      const bad = VideoInput(
        frontal: VideoClip(
          name: 'x.avi',
          mimeType: 'video/x-msvideo',
          sizeBytes: 1,
          view: CameraView.frontal,
        ),
      );
      final p = RealScreeningPipeline(
        assets: RealPipelineAssets.current,
        delegate: const DelegateChoice.gpu(),
        pose: replay(input),
      );
      final failed = (await p.run(bad, CaptureConfig.singleViewFrontal).toList()).last as PipelineFailed;
      expect(failed.stage, PipelineStage.validate);
      expect((failed.error! as InputValidationFailure).issues.map((i) => i.code), [
        ValidationCode.unsupportedFormat,
      ]);
    });

    test('a demo trial is refused: it belongs to the mock', () {
      final p = RealScreeningPipeline(
        assets: RealPipelineAssets.current,
        delegate: const DelegateChoice.gpu(),
      );
      expect(() => p.run(const VideoInput.demo('A'), CaptureConfig.twoView).toList(), throwsArgumentError);
    });
  });

  test('stage events: every stage starts and completes in order, with progress during pose', () async {
    final input = readJson('$goldenDir/clean_bilateral.json.gz')['input']! as Map<String, Object?>;
    final events = await runReal(input);
    expect([for (final e in events.whereType<StageCompleted>()) e.stage], PipelineStage.values);
    expect([for (final e in events.whereType<StageStarted>()) e.stage], PipelineStage.values);
    final progress = [
      for (final e in events.whereType<StageProgress>())
        if (e.stage == PipelineStage.pose) e.fraction,
    ];
    expect(progress, [0.25, 0.5, 0.75, 1.0]);
    expect(resultOf(events).timings.map((t) => t.stage), PipelineStage.values);
  });
}
