/// The demo pipeline: synthetic landmarks instead of a pose model, a
/// hand-authored linear model instead of the trained one (score space). Everything between
/// (quality gate, event detection, kinematics, features, LESS rules) is the
/// real domain code, so it is exercised exactly as it will be in production.
library;

import 'dart:async';

import '../../domain/domain.dart';
import 'fixtures.dart';
import 'mock_model.dart';
import 'synthetic_dvj.dart';

class MockScreeningPipeline implements ScreeningPipeline {
  MockScreeningPipeline({
    this.speed = 1.0,
    Future<void> Function(Duration)? delay,
    DateTime Function()? clock,
    this.progressSteps = 12,
    this.delegate = const DelegateChoice(PoseDelegate.cpu),
  }) : _delay = delay ?? Future<void>.delayed,
       _clock = clock ?? DateTime.now;

  /// The delegate the browser would run pose on. No pose model runs here
  /// (synthetic landmarks), but the run records it and shows its range, so the
  /// GPU and CPU-fallback paths can both be seen (D-020).
  final DelegateChoice delegate;

  /// Multiplies the simulated stage durations (0 = instant).
  final double speed;

  /// Progress events per stage.
  final int progressSteps;
  final Future<void> Function(Duration) _delay;
  final DateTime Function() _clock;
  int _runs = 0;

  @override
  String get backendName => 'Mock (synthetic landmarks)';

  @override
  bool get isDemo => true;

  @override
  String get modelVersion => MockRiskModel.version;

  /// Uploads have no real analysis yet: two-view uploads replay trial A's
  /// movement, single-view uploads trial B's, with a seed from the file name
  /// so repeated uploads differ slightly. Demo inputs use their own trial.
  DemoTrial _trialFor(VideoInput input, CaptureConfig config) =>
      DemoTrial.byId(input.demoTrialId) ?? (config == CaptureConfig.twoView ? DemoTrial.a : DemoTrial.b);

  @override
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config) async* {
    // Only built-in demo trials reach the mock; a recording never does (D-027 1).
    if (!input.isDemo) throw ArgumentError('the mock pipeline runs demo trials only (D-027 1)');
    final trial = _trialFor(input, config);
    final effectiveConfig = input.isDemo ? trial.config : config;
    final stageMs = trial.stageMs;
    final timings = <StageTiming>[];
    final id = 'S${(++_runs).toString().padLeft(3, '0')}';
    final provenance = Provenance(
      modelVersion: MockRiskModel.version,
      rulesVersion: rulesVersion,
      backend: backendName,
      isDemo: true,
      delegate: delegate,
      poseRan: false,
    );

    Stream<PipelineEvent> stage(PipelineStage s) async* {
      final ms = stageMs[s] ?? 0;
      yield StageStarted(s);
      for (var i = 1; i <= progressSteps; i++) {
        await _delay(Duration(microseconds: (ms * 1000 * speed / progressSteps).round()));
        yield StageProgress(s, i / progressSteps);
      }
      timings.add(StageTiming(s, ms));
    }

    // M1: validate.
    yield* stage(PipelineStage.validate);
    final issues = validateInput(input, effectiveConfig);
    if (hasBlockingIssues(issues)) {
      yield PipelineFailed(PipelineStage.validate, error: InputValidationFailure(issues));
      return;
    }
    yield StageCompleted(PipelineStage.validate, stageMs[PipelineStage.validate]!);

    // M2: pose (synthetic) and the landmark quality gate.
    yield* stage(PipelineStage.pose);
    var params = trial.params;
    if (!input.isDemo) params = _withSeed(params, input.frontal?.name.hashCode ?? 0, effectiveConfig);
    final pose = generateDvj(params).pose;
    var quality = assessQuality(pose);

    ScreeningResult unable(QualityReport q, {KinematicSeries? kinematics}) => ScreeningResult(
      id: id,
      createdAt: _clock(),
      config: effectiveConfig,
      input: input,
      pose: pose,
      quality: q,
      score: ScoreEstimate.unableToAssess(cutoff: lessThreshold),
      timings: List.unmodifiable(timings),
      provenance: provenance,
      kinematics: kinematics,
    );

    if (!quality.passed) {
      yield PipelineFailed(PipelineStage.pose, result: unable(quality));
      return;
    }
    yield StageCompleted(PipelineStage.pose, stageMs[PipelineStage.pose]!);

    // M3: landing events.
    yield* stage(PipelineStage.events);
    final kinematics = KinematicSeries.fromPose(pose);
    final events = detectLandingEvents(pose, kinematics);
    if (events == null) {
      quality = quality.withReason(QualityReasonCode.landingNotDetected);
      yield PipelineFailed(PipelineStage.events, result: unable(quality, kinematics: kinematics));
      return;
    }
    yield StageCompleted(PipelineStage.events, stageMs[PipelineStage.events]!);

    // M4: kinematics and features.
    yield* stage(PipelineStage.kinematics);
    final features = extractFeatures(pose, kinematics, events);
    if (features == null) {
      // Trial-level events only: no per-leg features (see extractFeatures).
      quality = quality.withReason(QualityReasonCode.landingNotDetected);
      yield PipelineFailed(PipelineStage.kinematics, result: unable(quality, kinematics: kinematics));
      return;
    }
    yield StageCompleted(PipelineStage.kinematics, stageMs[PipelineStage.kinematics]!);

    // M5: score.
    yield* stage(PipelineStage.score);
    // Single view: no estimate is made (D-018; the evaluation's single-view
    // numbers are in ModelEval and stated on the Methodology page).
    final singleView = effectiveConfig == CaptureConfig.singleViewFrontal;
    final output = singleView ? null : const MockRiskModel().evaluate(features);
    final score = output == null
        ? ScoreEstimate.checklistOnly(cutoff: lessThreshold)
        : scoreEstimateFor(
            output.estimate,
            limits: ModelEval.current.limitsFor(delegate.delegate),
            cutoff: lessThreshold,
            maxScore: lessMaxScore,
          );
    final less = scoreLess(features, events);
    yield StageCompleted(PipelineStage.score, stageMs[PipelineStage.score]!);

    // M6: explain.
    yield* stage(PipelineStage.explain);
    final explanation = Explanation(
      baseValue: output?.baseValue ?? MockRiskModel.intercept,
      attributions: output?.attributions ?? const [],
      less: less,
    );
    yield StageCompleted(PipelineStage.explain, stageMs[PipelineStage.explain]!);

    yield PipelineCompleted(
      ScreeningResult(
        id: id,
        createdAt: _clock(),
        config: effectiveConfig,
        input: input,
        pose: pose,
        quality: quality,
        score: score,
        timings: List.unmodifiable(timings),
        provenance: provenance,
        events: events,
        kinematics: kinematics,
        features: features,
        explanation: explanation,
      ),
    );
  }

  static DvjParams _withSeed(DvjParams p, int seed, CaptureConfig config) => DvjParams(
    seed: seed & 0x7FFFFFFF,
    icKneeFlexionDeg: p.icKneeFlexionDeg,
    peakKneeFlexionDeg: p.peakKneeFlexionDeg,
    icValgusDeg: p.icValgusDeg,
    peakValgusDeg: p.peakValgusDeg,
    trunkLeanIcDeg: p.trunkLeanIcDeg,
    trunkLeanPeakDeg: p.trunkLeanPeakDeg,
    lateralTrunkDeg: p.lateralTrunkDeg,
    stanceWidthRatio: p.stanceWidthRatio,
    contactAsymmetryMs: p.contactAsymmetryMs,
    toeAngleIcDeg: p.toeAngleIcDeg,
    footProgressionDeg: p.footProgressionDeg,
    noise: p.noise,
    dropouts: p.dropouts,
    dropFromBox: p.dropFromBox,
    twoView: config == CaptureConfig.twoView,
  );
}
