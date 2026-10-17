/// Port of one trial of ml/spikes/2026-10-15-model-v1/build_features.py
/// `build()`, plus the D-014 §7 inclusion flag it takes from the labels
/// spike's `baseline_scores()` (same functions, same order): per-view
/// preprocess -> fromBlazepose -> view sources -> featureRow.
///
/// This is the one place the port catches [DegenerateGeometryError], exactly
/// where Python does: around fromBlazepose + sources + featureRow, per view.
/// A view that throws is excluded with DEGENERATE_GEOMETRY; the other view is
/// still built.
library;

import '../config.dart';
import '../errors.dart';
import '../kinematics/geometry.dart' show sides;
import '../kinematics/normalise.dart';
import '../kinematics/sources.dart';
import '../labels/kinematics.dart';
import '../labels/less_rules.dart';
import '../pose/browser.dart';
import '../pose/preprocess.dart';
import 'matrix.dart';

const degenerateGeometry = 'DEGENERATE_GEOMETRY';

/// One view of one trial: the model's input row, or the exclusion reason.
class ViewResult {
  ViewResult.excluded(this.view, this.error)
    : kinematics = null,
      angles = null,
      scores = null,
      featureRow = null,
      window = null,
      inclusionReason = null;

  ViewResult(
    this.view,
    this.kinematics,
    this.angles,
    this.scores,
    this.featureRow,
    this.window,
    this.inclusionReason,
  ) : error = null;

  final String view;

  /// DegenerateGeometryError: the view is excluded (DEGENERATE_GEOMETRY).
  final DegenerateGeometryError? error;
  final LandingKinematics? kinematics;
  final LandingAngles? angles;
  final Map<int, int?>? scores;
  final Map<String, double>? featureRow;

  /// Landing phase (trial IC, trial KFmax); null when it is undefined
  /// ([inclusionReason] then says why).
  final (int, int)? window;

  /// null = included (CP1 inclusion rule passed); else the reason code.
  final String? inclusionReason;

  bool get included => error == null && inclusionReason == null;
}

class TrialResult {
  TrialResult(this.frontal, this.lateral, this.views);

  final Preprocessed frontal;
  final Preprocessed? lateral;
  final Map<String, ViewResult> views;
}

/// Both views of one trial (two_view needs [lateral] and [nearSide];
/// single_view uses the frontal camera only). width / height: the image the
/// landmarks are normalised to.
TrialResult buildTrial({
  required RawLandmarks frontal,
  RawLandmarks? lateral,
  String? nearSide,
  required double width,
  required double height,
  required PipelineConfig cfg,
  required LessConfig less,
}) {
  final fPv = preprocess(frontal, cfg.gateLandmarks('frontal'), cfg);
  final lPv = lateral == null ? null : preprocess(lateral, cfg.gateLandmarks('lateral', nearSide), cfg);
  return buildViews(
    frontal: fPv,
    lateral: lPv,
    nearSide: nearSide,
    width: width,
    height: height,
    fps: frontal.fps,
    cfg: cfg,
    less: less,
  );
}

/// [buildTrial] from views already preprocessed and on one frame axis: the
/// two-view sync (pose/sync.dart, D-023) preprocesses each clip on its own and
/// aligns the lateral to the frontal before this step.
TrialResult buildViews({
  required Preprocessed frontal,
  Preprocessed? lateral,
  String? nearSide,
  required double width,
  required double height,
  required double fps,
  required PipelineConfig cfg,
  required LessConfig less,
}) {
  final fPv = frontal;
  final lPv = lateral;
  final rules = LessRulesPort(less);
  final out = <String, ViewResult>{};
  for (final view in [if (lPv != null) 'two_view', 'single_view']) {
    try {
      final k = fromBlazepose(fPv, lPv, nearSide, width, height, fps, view, cfg);
      final a = view == 'two_view'
          ? twoView(fPv, lPv!, nearSide!, width, height, fps)
          : singleView(fPv, width, height, fps);
      final row = featureRow(k, a, rules);
      // Inclusion as baseline_scores(): frames back from the event times.
      Map<String, int?> fr(Sided t) => {
        for (final s in sides) s: t[s] == null ? null : (t[s]! * fps).round(),
      };
      final w = landingWindow(fr(k.icTimeS), fr(k.kfmaxTimeS));
      final gaps = [...fPv.gaps, if (view == 'two_view') ...lPv!.gaps];
      final reason = w.reason ?? inclusion(gaps, w.window!.$1, w.window!.$2);
      out[view] = ViewResult(view, k, a, rules.score(k), row, w.window, reason);
    } on DegenerateGeometryError catch (e) {
      out[view] = ViewResult.excluded(view, e);
    }
  }
  return TrialResult(fPv, lPv, out);
}
