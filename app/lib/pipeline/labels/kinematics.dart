/// Port of ml/src/aclscreen/labels/kinematics.py, the BlazePose adapter only
/// (`from_blazepose`, the rule-based checklist's input). The mocap adapter
/// (labels, D-001) stays in Python: labels are never computed in the app.
///
/// null = not available (MISSING for the items that need it). Angles in
/// degrees; frontal distances in hip widths (items 5, 15) or shoulder widths
/// (7, 8). Per-leg fields are keyed by the ANATOMICAL side 'L' / 'R'.
///
/// Events: per-foot IC = impact detector on the frontal camera's ankle, on the
/// video's own clock (D-004, D-010); KFmax per leg from the view's knee
/// series. Trial IC = earlier foot, trial KFmax = later leg. A leg without its
/// own KFmax (two_view far leg) uses the trial KFmax for its frontal window
/// (D-014 §7).
library;

import 'dart:typed_data';

import '../config.dart';
import '../events/detect.dart' as ev;
import '../kinematics/geometry.dart' as g;
import '../kinematics/sources.dart' as src;
import '../pose/preprocess.dart';

const views = ['two_view', 'single_view'];

/// D-013: sagittal angles at IC are not measurable from one camera (items 1-4).
const singleViewSagittalIc = {1, 2, 3, 4};

/// D-014 §4, primary: the displacement items are not measurable in single view.
const singleViewDisplacement = {12, 13, 14, 16};

typedef Sided = Map<String, double?>;

class LandingKinematics {
  LandingKinematics({
    required this.view,
    required this.icTimeS,
    required this.kfmaxTimeS,
    required this.kneeFlexionIc,
    required this.kneeFlexionKfmax,
    required this.hipFlexionIc,
    required this.hipFlexionKfmax,
    required this.trunkFlexionIc,
    required this.trunkFlexionKfmax,
    required this.footAngleIc,
    required this.kneeMedialOffsetIc,
    required this.kneeMedialOffsetMax,
    required this.trunkLateralIc,
    required this.stanceWidthIc,
    required this.footProgressionIc,
    required this.footProgressionMax,
    required this.footProgressionMin,
    this.maskedItems = const {},
    this.icReason = const {},
  });

  /// Always "blazepose" in the app.
  final String source = 'blazepose';
  final String view;
  final Sided icTimeS;
  final Sided kfmaxTimeS;
  final Sided kneeFlexionIc;
  final Sided kneeFlexionKfmax;
  final Sided hipFlexionIc;
  final Sided hipFlexionKfmax;
  final double? trunkFlexionIc;
  final double? trunkFlexionKfmax;
  final Sided footAngleIc;
  final Sided kneeMedialOffsetIc;
  final Sided kneeMedialOffsetMax;
  final double? trunkLateralIc;
  final double? stanceWidthIc;
  final Sided footProgressionIc;
  final Sided footProgressionMax;
  final Sided footProgressionMin;

  /// Items forced MISSING (D-013, D-014).
  final Set<int> maskedItems;

  /// Per foot, why the IC detector gave no frame (NO_DESCENT, DESCENT_GAP, NO_IC); null
  /// where it found one. The app's user-facing reasons only (D-033); not a Python field.
  final Map<String, String?> icReason;

  /// |IC_R - IC_L| in ms (LESS item 11); null without both feet. Rounded to
  /// 1 µs like Python's round(x, 3) (a numerical guard, never a tolerance).
  double? get contactOffsetMs {
    final r = icTimeS['R'], l = icTimeS['L'];
    if (r == null || l == null) return null;
    return _round3((r - l).abs() * 1000.0);
  }
}

/// Python round(x, 3): the decimal value correctly rounded to 3 places.
/// toStringAsFixed is correctly rounded too; the two differ only on an exact
/// binary tie, which a difference of frame times / fps does not produce.
double _round3(double x) => double.parse(x.toStringAsFixed(3));

double? _f(double x) => x.isFinite ? x : null;

double? _window(Float64List series, int lo, int hi, double Function(List<double>) fn) {
  final seg = [for (var i = lo; i <= hi && i < series.length; i++) series[i]];
  return seg.any((v) => v.isFinite) ? _f(fn(seg)) : null;
}

/// np.nanmax / np.nanmin over a segment with at least one finite value.
double nanMax(List<double> xs) => xs.where((v) => !v.isNaN).reduce((a, b) => b > a ? b : a);
double nanMin(List<double> xs) => xs.where((v) => !v.isNaN).reduce((a, b) => b < a ? b : a);

/// Per-foot IC (impact, no bias correction: its LOSO offset is 0 frames) and
/// per-leg KFmax from the view's knee series; null where a detector fails, with the
/// IC detector's reason.
(Map<String, int?>, Map<String, int?>, Map<String, String?>) blazeposeEvents(
  Preprocessed frontal,
  Map<String, Float64List> knee,
  double width,
  double height,
  double fps,
  PipelineConfig cfg,
) {
  final impact = {
    for (final s in g.sides)
      s: ev.impact(
        src.ankleHeightImage(frontal, s, height),
        fps,
        cfg,
        leg: src.legLengthImage(frontal, s, width, height),
      ),
  };
  final ic = {for (final s in g.sides) s: impact[s]!.frame};
  final kf = {for (final s in g.sides) s: ic[s] != null ? ev.kfmax(knee[s]!, ic[s]!, fps, cfg).frame : null};
  return (ic, kf, {for (final s in g.sides) s: impact[s]!.reason});
}

/// Checklist inputs from per-view-gated, filtered landmarks (D-009).
///
/// view 'two_view': frontal measures from the frontal camera, sagittal from
/// the lateral camera's near leg (nearSide 'left' | 'right'). view
/// 'single_view': frontal camera only, sagittal from world landmarks (D-012);
/// items 1-4 masked (D-013) and, unless [singleViewDisplacementSecondary]
/// (the D-014 §4 secondary analysis), 12, 13, 14, 16 too (the primary).
LandingKinematics fromBlazepose(
  Preprocessed frontal,
  Preprocessed? lateral,
  String? nearSide,
  double width,
  double height,
  double fps,
  String view,
  PipelineConfig cfg, {
  bool singleViewDisplacementSecondary = false,
}) {
  final src.LandingAngles a;
  final Set<int> masked;
  if (view == 'two_view') {
    a = src.twoView(frontal, lateral!, nearSide!, width, height, fps);
    masked = {};
  } else if (view == 'single_view') {
    a = src.singleView(frontal, width, height, fps);
    masked = {...singleViewSagittalIc, if (!singleViewDisplacementSecondary) ...singleViewDisplacement};
  } else {
    throw ArgumentError('view must be one of $views, got $view');
  }

  final (ic, kf, reasons) = blazeposeEvents(
    frontal,
    {for (final s in g.sides) s: a['knee_flexion_$s']},
    width,
    height,
    fps,
    cfg,
  );
  final ics = [for (final f in ic.values) ?f];
  final kfs = [for (final f in kf.values) ?f];
  final tIc = ics.isEmpty ? null : ics.reduce((x, y) => y < x ? y : x);
  final tKf = kfs.isEmpty ? null : kfs.reduce((x, y) => y > x ? y : x);
  final end = {for (final s in g.sides) s: kf[s] ?? tKf};

  double? at(String name, int? f) => f == null ? null : _f(a[name][f]);

  double? win(String name, String s, double Function(List<double>) fn) {
    if (ic[s] == null || end[s] == null || end[s]! < ic[s]!) return null;
    return _window(a[name], ic[s]!, end[s]!, fn);
  }

  final footAngle = <String, double?>{for (final s in g.sides) s: null};
  if (view == 'two_view') {
    final near = src.sideWord[nearSide]!;
    final f = ic[near];
    if (f != null) {
      final heel = src.px(lateral!, src.bp['heel']![near]!, width, height)[f];
      final toe = src.px(lateral, src.bp['foot_index']![near]!, width, height)[f];
      footAngle[near] = _f(g.footAngle([heel], [toe], g.imageUp, src.lateralForward(nearSide!))[0]);
    }
  }

  final lean = at('trunk_lean', tIc);
  return LandingKinematics(
    view: view,
    icTimeS: {for (final s in g.sides) s: ic[s] == null ? null : ic[s]! / fps},
    kfmaxTimeS: {for (final s in g.sides) s: kf[s] == null ? null : kf[s]! / fps},
    kneeFlexionIc: {for (final s in g.sides) s: at('knee_flexion_$s', ic[s])},
    kneeFlexionKfmax: {for (final s in g.sides) s: at('knee_flexion_$s', kf[s])},
    hipFlexionIc: {for (final s in g.sides) s: at('hip_flexion_$s', tIc)},
    hipFlexionKfmax: {for (final s in g.sides) s: at('hip_flexion_$s', tKf)},
    trunkFlexionIc: at('trunk_flexion', tIc),
    trunkFlexionKfmax: at('trunk_flexion', tKf),
    footAngleIc: footAngle,
    kneeMedialOffsetIc: {for (final s in g.sides) s: at('knee_medial_offset_$s', ic[s])},
    kneeMedialOffsetMax: {for (final s in g.sides) s: win('knee_medial_offset_$s', s, nanMax)},
    trunkLateralIc: lean?.abs(),
    stanceWidthIc: at('stance_width', tIc),
    footProgressionIc: {for (final s in g.sides) s: at('foot_rotation_$s', ic[s])},
    footProgressionMax: {for (final s in g.sides) s: win('foot_rotation_$s', s, nanMax)},
    footProgressionMin: {for (final s in g.sides) s: win('foot_rotation_$s', s, nanMin)},
    maskedItems: masked,
    icReason: reasons,
  );
}
