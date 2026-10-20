/// The real, fully client-side screening pipeline (D-027): browser pose
/// (D-019, D-020) -> per-view preprocess -> two-view sync (D-023) -> the
/// Python port's views, checklist, inclusion and feature row (D-021) ->
/// model v1c + TreeSHAP (D-022, D-026) -> the D-018 range.
///
/// Every number in the result comes from those stages; the adapter at the
/// bottom only moves them into the domain's [ScreeningResult]. A recording
/// the training path would have excluded is "unable to assess" with the
/// exact reason code; nothing falls back to the mock (D-027 3).
///
/// Laterality: the participant's anatomical sides ('L' / 'R'), as the port.
/// Frame axis: the frontal clip's container pts (D-019 b); the lateral is moved
/// onto it by the sync lag (D-023 c 6).
library;

import 'dart:async';

import '../domain/domain.dart';
import 'config.dart';
import 'events/detect.dart' show noDescent;
import 'features/build.dart';
import 'kinematics/normalise.dart';
import 'model/booster.dart';
import 'model/errors.dart';
import 'pose/browser.dart';
import 'pose/browser_pose_estimator.dart';
import 'pose/pose_run.dart' hide landmarkCount;
import 'pose/preprocess.dart';
import 'pose/sync.dart';

/// Runs pose on one clip (a File or Blob). In the app: [BrowserPoseEstimator];
/// in VM tests: a replay of stored landmarks.
typedef PoseRunner =
    Future<PoseRun> Function(
      Object clip,
      DelegateChoice choice,
      void Function(int done, int total) onProgress,
    );

/// The shared files the real pipeline reads, parsed once at start-up
/// (main.dart) or from disk in tests.
class RealPipelineAssets {
  const RealPipelineAssets({required this.pipeline, required this.less, required this.booster});

  final PipelineConfig pipeline;
  final LessConfig less;
  final Booster booster;

  static RealPipelineAssets? _current;

  static RealPipelineAssets get current =>
      _current ??
      (throw StateError('Real pipeline assets not loaded: call RealPipelineAssets.install first'));

  static void install(RealPipelineAssets assets) => _current = assets;
}

/// A fault in the app, not in the recording (MODEL_LOAD, WORKER_ERROR, a
/// refused model file): carried as [PipelineFailed.error] (D-027 3).
class PipelineFault {
  const PipelineFault(this.code, this.detail);

  final String code;
  final String detail;

  @override
  String toString() => '$code: $detail';
}

/// D-032's identity check only: a build with `--dart-define=ACLSCREEN_SEQUENTIAL_POSE=true`
/// runs the two-view clips through pose one after the other; everything else is this code.
const sequentialPoseBuild = bool.fromEnvironment('ACLSCREEN_SEQUENTIAL_POSE');

class RealScreeningPipeline implements ScreeningPipeline {
  RealScreeningPipeline({
    required this.assets,
    required this.delegate,
    PoseRunner? pose,
    DateTime Function()? clock,
    this.sequentialPose = sequentialPoseBuild,
  }) : _pose = pose ?? _browserPose(assets.pipeline),
       _clock = clock ?? DateTime.now;

  /// Pose the clips one after the other instead of at once ([sequentialPoseBuild]).
  final bool sequentialPose;

  final RealPipelineAssets assets;

  /// The delegate to try (D-020 addendum); each run records what ran.
  final DelegateChoice delegate;
  final PoseRunner _pose;
  final DateTime Function() _clock;
  int _runs = 0;

  static PoseRunner _browserPose(PipelineConfig cfg) =>
      (clip, choice, onProgress) => BrowserPoseEstimator(
        targetShortEdge: cfg.targetShortEdgePx,
        choice: choice,
      ).run(clip, onProgress: onProgress);

  @override
  String get backendName => 'MediaPipe PoseLandmarker (in-browser)';

  @override
  bool get isDemo => false;

  @override
  String get modelVersion => assets.booster.modelVersion;

  @override
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config) async* {
    if (input.isDemo) throw ArgumentError('demo trials run on the mock pipeline (D-027 1)');
    final id = 'R${(++_runs).toString().padLeft(3, '0')}';
    final cfg = assets.pipeline;
    final twoView = config == CaptureConfig.twoView;
    final timings = <StageTiming>[];
    final watch = Stopwatch();
    var ran = delegate;

    Provenance provenance(bool poseRan) => Provenance(
      modelVersion: assets.booster.modelVersion,
      rulesVersion: rulesVersion,
      backend: backendName,
      isDemo: false,
      delegate: ran,
      poseRan: poseRan,
      modelSha256: assets.booster.modelSha256,
    );

    StageStarted start(PipelineStage s) {
      watch
        ..reset()
        ..start();
      return StageStarted(s);
    }

    StageCompleted done(PipelineStage s) {
      timings.add(StageTiming(s, watch.elapsedMilliseconds));
      return StageCompleted(s, watch.elapsedMilliseconds);
    }

    // Lets the browser paint and handle input between stages (NFR4).
    Future<void> yieldToBrowser() => Future<void>.delayed(Duration.zero);

    ScreeningResult unable(QualityReport q, {PoseData? pose, bool poseRan = true, RunTrace? trace}) =>
        ScreeningResult(
          id: id,
          createdAt: _clock(),
          config: config,
          input: input.withoutSources(),
          pose: pose ?? _noPose(input),
          quality: q,
          score: ScoreEstimate.unableToAssess(cutoff: assets.less.cutoff),
          timings: List.unmodifiable(timings),
          provenance: provenance(poseRan),
          trace: trace,
        );

    // M1: validate.
    yield start(PipelineStage.validate);
    final issues = validateInput(input, config);
    if (hasBlockingIssues(issues)) {
      yield PipelineFailed(PipelineStage.validate, error: InputValidationFailure(issues));
      return;
    }
    yield done(PipelineStage.validate);
    await yieldToBrowser();

    // M2: pose, both clips at once, each on a fresh worker (D-032: same model, frames and
    // settings as one at a time; only the wall time changes). Outcomes are read frontal
    // first, so failure precedence and the delegate that applies are as before.
    yield start(PipelineStage.pose);
    final clips = [input.frontal!, if (twoView) input.sagittal!];
    if (clips.any((c) => c.source == null)) {
      yield PipelineFailed(
        PipelineStage.pose,
        error: const PipelineFault('NO_SOURCE', 'the clip has no bytes'),
      );
      return;
    }
    // Progress is forwarded live while the runs are pending: the mean of the clips' fractions,
    // so it only rises (a clip that hasn't reported yet counts as 0).
    final fractions = List.filled(clips.length, 0.0);
    final live = StreamController<PipelineEvent>();
    void progress(int i, int d, int t) {
      fractions[i] = d / t;
      live.add(StageProgress(PipelineStage.pose, fractions.reduce((a, b) => a + b) / clips.length));
    }

    // ponytail: a failed frontal run still waits for the lateral one (no cancel in PoseRunner);
    // the outcome is the same, only a failure is reported later.
    final outcomes = <Future<Object>>[];
    for (final (i, clip) in clips.indexed) {
      Future<Object> run() => _pose(
        clip.source!,
        delegate,
        (d, t) => progress(i, d, t),
      ).then<Object>((r) => r, onError: (Object e) => e);
      // Sequential (identity-check builds only): the lateral clip starts when the frontal one ends.
      outcomes.add(sequentialPose && i > 0 ? outcomes[i - 1].then((_) => run()) : run());
    }
    unawaited(Future.wait(outcomes).whenComplete(live.close));
    yield* live.stream;
    final runs = <PoseRun>[];
    for (final (i, outcome) in outcomes.indexed) {
      final r = await outcome;
      if (r is PoseFailure) {
        if (r.delegate != null) ran = r.delegate!;
        final reason = _poseReason(r.reason);
        if (reason == null) {
          yield PipelineFailed(PipelineStage.pose, error: PipelineFault(r.reason.wire, r.detail));
        } else {
          final q = QualityReport.failed(reason, code: r.reason.wire, detail: r.detail);
          yield PipelineFailed(PipelineStage.pose, result: unable(q, poseRan: r.delegate != null));
        }
        return;
      }
      if (r is! PoseRun) throw r;
      runs.add(r);
      // The CPU limits apply if either clip ran on CPU (D-027 5).
      if (i == 0 || r.delegate.delegate == PoseDelegate.cpu) ran = r.delegate;
    }
    yield done(PipelineStage.pose);
    await yieldToBrowser();

    // M3: per-view preprocess and the two-view sync.
    yield start(PipelineStage.events);
    final nearSide = input.sideCamera == null
        ? null
        : (input.sideCamera == ParticipantSide.left ? 'left' : 'right');
    final rawF = rawFromBrowser(runs[0]);
    final rawL = twoView ? rawFromBrowser(runs[1]) : null;
    final fPv = preprocess(rawF, cfg.gateLandmarks('frontal'), cfg);
    Preprocessed? lPv;
    SyncResult? sync;
    if (rawL != null) {
      final own = preprocess(rawL, cfg.gateLandmarks('lateral', nearSide), cfg);
      sync = estimateLag(fPv, own, nearSide!, rawF.fps, rawL.fps, SyncConfig.current);
      if (!sync.resolved) {
        final q = _quality(
          rawF,
          rawL,
          null,
          fPv,
          null,
          cfg,
          nearSide,
        ).withReason(QualityReasonCode.syncUnresolved, code: sync.reason, detail: _syncDetail(sync));
        yield PipelineFailed(
          PipelineStage.events,
          result: unable(
            q,
            pose: _poseData(rawF, rawL, 0),
            trace: RunTrace(syncTrackLags: sync.perTrackLags),
          ),
        );
        return;
      }
      lPv = alignLateral(own, sync.lag!, fPv.frame);
    }
    final pose = _poseData(rawF, rawL, sync?.lag ?? 0);
    yield done(PipelineStage.events);
    await yieldToBrowser();

    // M4: angles, events, checklist, inclusion and the model's input row.
    yield start(PipelineStage.kinematics);
    final view = twoView ? 'two_view' : 'single_view';
    final trial = buildViews(
      frontal: fPv,
      lateral: lPv,
      nearSide: nearSide,
      width: rawF.width.toDouble(),
      height: rawF.height.toDouble(),
      fps: rawF.fps,
      cfg: cfg,
      less: assets.less,
    );
    final vr = trial.views[view]!;
    final quality = _quality(rawF, rawL, sync?.lag, fPv, lPv, cfg, nearSide);
    if (!vr.included) {
      final code = vr.error != null ? degenerateGeometry : vr.inclusionReason!;
      // No foot dropped far enough: say so, and how to fix it (D-033 6).
      final tooLow = code == noEvents && vr.kinematics!.icReason.values.every((r) => r == noDescent);
      final q = quality.withReason(
        tooLow ? QualityReasonCode.dropTooSmall : _inclusionReason(code),
        code: code,
        detail: tooLow ? noDescent : vr.error?.message,
      );
      yield PipelineFailed(
        PipelineStage.kinematics,
        result: unable(
          q.withSpans(_landingSpans(q.spans, vr.window)),
          pose: pose,
          trace: RunTrace(syncLag: sync?.lag, syncTrackLags: sync?.perTrackLags, items: vr.scores),
        ),
      );
      return;
    }
    final (ic, kfmax) = vr.window!;
    // Exactly one foot landed: checklist only, two-foot items not assessed (D-033).
    final landed = [
      for (final s in const ['L', 'R'])
        if (vr.kinematics!.icTimeS[s] != null) s,
    ];
    final oneFoot = landed.length != 1
        ? null
        : (landed.single == 'L' ? ParticipantSide.left : ParticipantSide.right);
    final events = LandingEvents.trial(icFrame: ic, kfmaxFrame: kfmax, fps: rawF.fps);
    final kinematics = KinematicSeries(
      kneeFlexionLeft: vr.angles!['knee_flexion_L'],
      kneeFlexionRight: vr.angles!['knee_flexion_R'],
      fppaLeft: vr.angles!['fppa_L'],
      fppaRight: vr.angles!['fppa_R'],
      trunkSeries: twoView ? vr.angles!['trunk_flexion'] : null,
      kneeFlexionBasis: twoView ? MeasurementBasis.measured : MeasurementBasis.estimated,
    );
    final less = LessResult([
      for (final item in LessItem.values)
        _lessItem(
          item,
          vr.scores![item.number],
          item.group == LessGroup.initialContact ? ic : kfmax,
          oneFoot,
        ),
    ]);
    yield done(PipelineStage.kinematics);
    await yieldToBrowser();

    // M5: the estimate (two-view with both feet only, D-018, D-033) and its range for the
    // delegate that ran.
    yield start(PipelineStage.score);
    final ModelEstimate? estimate;
    try {
      estimate = twoView && oneFoot == null ? assets.booster.evaluate(vr.featureRow!) : null;
    } on ModelError catch (e) {
      yield PipelineFailed(PipelineStage.score, error: PipelineFault('MODEL_ERROR', e.message));
      return;
    }
    final score = estimate == null
        ? ScoreEstimate.checklistOnly(cutoff: assets.less.cutoff)
        : scoreEstimateFor(
            estimate.rawScore,
            limits: ModelEval.current.limitsFor(ran.delegate),
            cutoff: assets.less.cutoff,
            maxScore: assets.less.maxScore,
          );
    yield done(PipelineStage.score);
    await yieldToBrowser();

    // M6: TreeSHAP attributions (computed with the estimate, from the same trees).
    yield start(PipelineStage.explain);
    final row = vr.featureRow!;
    final explanation = Explanation(
      baseValue: estimate?.baseValue ?? 0,
      attributions: [
        if (estimate != null)
          for (final MapEntry(key: column, value: value) in estimate.attributions.entries)
            if (value != 0)
              Attribution(
                column: column,
                value: value,
                observed: row[column]!.isFinite ? row[column] : null,
                frame: _atIc(column) ? ic : kfmax,
              ),
      ],
      less: less,
    );
    yield done(PipelineStage.explain);

    yield PipelineCompleted(
      ScreeningResult(
        id: id,
        createdAt: _clock(),
        config: config,
        input: input.withoutSources(),
        pose: pose,
        quality: quality,
        score: score,
        timings: List.unmodifiable(timings),
        provenance: provenance(true),
        events: events,
        kinematics: kinematics,
        explanation: explanation,
        trace: RunTrace(
          syncLag: sync?.lag,
          syncTrackLags: sync?.perTrackLags,
          featureRow: row,
          items: vr.scores,
          rawEstimate: estimate?.rawScore,
          leaves: estimate?.leaves,
        ),
        oneFootLanding: oneFoot,
      ),
    );
  }
}

// ---------------------------------------------------------------- failure mapping

/// D-027's table: a recording problem -> its failure card; null = a fault
/// in the app (system-error callout).
QualityReasonCode? _poseReason(PoseFailureReason r) => switch (r) {
  PoseFailureReason.unsupportedCodec ||
  PoseFailureReason.unsupportedContainer ||
  PoseFailureReason.unsupportedTiming ||
  PoseFailureReason.rotationMismatch => QualityReasonCode.videoUnreadable,
  PoseFailureReason.droppedFrame ||
  PoseFailureReason.unexpectedFrame ||
  PoseFailureReason.decodeError => QualityReasonCode.decodeFailed,
  PoseFailureReason.noPose => QualityReasonCode.noPose,
  PoseFailureReason.modelLoad || PoseFailureReason.workerError => null,
};

QualityReasonCode _inclusionReason(String code) => switch (code) {
  degenerateGeometry => QualityReasonCode.degenerateGeometry,
  noEvents || degenerateLandingWindow => QualityReasonCode.landingNotDetected,
  _ when code == 'LANDING_$syncNoOverlap' => QualityReasonCode.syncUnresolved,
  _ => QualityReasonCode.lowLandmarkConfidence,
};

String _syncDetail(SyncResult s) => [
  for (final MapEntry(key: track, value: lag) in s.perTrackLags.entries) '$track ${lag ?? '-'}',
].join(', ');

/// Inputs read at initial contact (else at peak knee flexion): the player
/// jumps there. Items 1-11 are judged at IC (LESS groups).
bool _atIc(String column) {
  final item = RegExp(r'^item(\d+)$').firstMatch(column);
  if (item != null) return int.parse(item.group(1)!) <= 11;
  return column.contains('_ic') ||
      column == 'contact_offset_ms' ||
      column == 'checklist_total' ||
      column == 'n_measured';
}

/// [oneFoot]: only that foot landed (D-033): two-foot items aren't assessed, per-foot
/// items are scored from that leg and say so, trunk items stand.
LessItemResult _lessItem(LessItem item, int? points, int frame, ParticipantSide? oneFoot) {
  final scope = oneFoot == null ? null : item.footScope;
  if (scope == FootScope.bothFeet) {
    return LessItemResult(
      item: item,
      state: LessItemState.notMeasurable,
      points: 0,
      frame: frame,
      needsBothFeet: true,
    );
  }
  return LessItemResult(
    item: item,
    state: points == null
        ? LessItemState.notMeasurable
        : points > 0
        ? LessItemState.flagged
        : LessItemState.notFlagged,
    points: points ?? 0,
    frame: frame,
    leg: scope == FootScope.perFoot && points != null ? oneFoot : null,
  );
}

// ---------------------------------------------------------------- adapter

/// A pose with no frames, for a run that stopped before pose produced any.
PoseData _noPose(VideoInput input) => PoseData(
  frontal: LandmarkSequence(
    view: CameraView.frontal,
    fps: input.frontal?.fps ?? 0,
    imageWidth: input.frontal?.width ?? 0,
    imageHeight: input.frontal?.height ?? 0,
    frames: const [],
  ),
);

/// The raw (unfiltered) landmarks for the player, on the frontal frame axis;
/// the lateral moved by [lag] (row i = lateral row i - lag). Missing frames
/// stay NaN, and the painter skips them.
PoseData _poseData(RawLandmarks f, RawLandmarks? l, int lag) {
  LandmarkSequence seq(RawLandmarks raw, CameraView view, int shift) => LandmarkSequence(
    view: view,
    fps: raw.fps,
    imageWidth: raw.width,
    imageHeight: raw.height,
    frames: [for (var i = 0; i < f.length; i++) _frame(raw, i - shift)],
  );
  return PoseData(
    frontal: seq(f, CameraView.frontal, 0),
    sagittal: l == null ? null : seq(l, CameraView.sagittal, lag),
  );
}

final _nanLandmarks = List.unmodifiable(
  List.filled(landmarkCount, const Landmark(double.nan, double.nan, double.nan, double.nan)),
);

PoseFrame _frame(RawLandmarks raw, int row) {
  if (row < 0 || row >= raw.length) return PoseFrame(_nanLandmarks.cast<Landmark>());
  final c = raw.coords[row];
  final v = raw.visibility[row];
  return PoseFrame([
    for (var i = 0; i < landmarkCount; i++) Landmark(c[lmCol(i, 0)], c[lmCol(i, 1)], c[lmCol(i, 2)], v[i]),
  ]);
}

/// Visibility of landmark [i] at frontal-axis frame [frame] of [raw], shifted.
double _vis(RawLandmarks raw, int frame, int i, int shift) {
  final row = frame - shift;
  return row < 0 || row >= raw.length ? double.nan : raw.visibility[row][i];
}

/// The quality report from the port's gate: mean visibility per joint group
/// (finite values only), frames passing every view's gate, and one span per
/// unfilled gap (SYNC_NO_OVERLAP excluded: it is a sync finding, not a
/// confidence one) with the gated group lowest in that gap.
QualityReport _quality(
  RawLandmarks f,
  RawLandmarks? l,
  int? lag,
  Preprocessed fPv,
  Preprocessed? lPv,
  PipelineConfig cfg,
  String? nearSide,
) {
  final views = <(CameraView, RawLandmarks, int, Preprocessed?, List<int>)>[
    (CameraView.frontal, f, 0, fPv, cfg.gateLandmarks('frontal')),
    if (l != null) (CameraView.sagittal, l, lag ?? 0, lPv, cfg.gateLandmarks('lateral', nearSide)),
  ];
  final sums = {for (final g in JointGroup.values) g: 0.0};
  final counts = {for (final g in JointGroup.values) g: 0};
  for (final (_, raw, shift, _, _) in views) {
    for (var fr = 0; fr < f.length; fr++) {
      for (final g in JointGroup.values) {
        for (final lm in g.landmarks) {
          final v = _vis(raw, fr, lm.index, shift);
          if (v.isFinite) {
            sums[g] = sums[g]! + v;
            counts[g] = counts[g]! + 1;
          }
        }
      }
    }
  }
  final spans = <LowConfidenceSpan>[];
  for (final (view, raw, shift, pv, gateSet) in views) {
    if (pv == null) continue;
    for (final gap in pv.gaps.where((g) => g.code != syncNoOverlap)) {
      JointGroup? worst;
      var low = double.infinity;
      for (final g in JointGroup.values.where((g) => g.gated)) {
        for (final lm in g.landmarks.where((lm) => gateSet.contains(lm.index))) {
          for (var fr = gap.start; fr <= gap.end; fr++) {
            final v = _vis(raw, fr, lm.index, shift);
            final x = v.isFinite ? v : 0.0;
            if (x < low) {
              low = x;
              worst = g;
            }
          }
        }
      }
      if (worst == null) continue;
      spans.add(
        LowConfidenceSpan(
          group: worst,
          view: view,
          startFrame: gap.start,
          endFrame: gap.end,
          minConfidence: low,
        ),
      );
    }
  }
  final passing = [
    for (var fr = 0; fr < f.length; fr++) fPv.gatePass[fr] && (lPv == null || lPv.gatePass[fr]),
  ];
  return QualityReport(
    groupConfidence: {for (final g in JointGroup.values) g: counts[g] == 0 ? 0 : sums[g]! / counts[g]!},
    framesAnalysed: passing.where((p) => p).length,
    framesTotal: f.length,
    fps: f.fps,
    reasons: const [],
    spans: spans,
  );
}

/// For a failed inclusion: the spans that overlap the landing phase (the
/// ones that failed it), or all of them when the phase is undefined.
List<LowConfidenceSpan> _landingSpans(List<LowConfidenceSpan> spans, (int, int)? window) => window == null
    ? spans
    : [
        for (final s in spans)
          if (s.startFrame <= window.$2 && s.endFrame >= window.$1) s,
      ];
