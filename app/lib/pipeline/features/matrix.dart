/// Port of ml/src/aclscreen/features/matrix.py: feature matrix v1, one row per
/// BlazePose trial (D-016). The column order is the model's input order and
/// equals ml/spikes/2026-10-15-model-v1/feature_dictionary.csv (policy test).
///
/// Laterality (D-016): sagittal per-leg features use the D-014 §2 one-leg
/// aggregation (worst = min at IC; mean for KFmax and displacements); frontal
/// per-leg features are the worse leg plus |L - R| (NaN unless both legs).
/// MISSING is NaN, never 0. single_view: a raw feature whose LESS items are
/// all masked (D-013, D-014 §4) is NaN like the items themselves.
///
/// Units, sources and justifications are in feature_dictionary.csv; only the
/// LESS items each column feeds are needed here (they drive the masking).
library;

import '../kinematics/geometry.dart' show sides;
import '../kinematics/sources.dart';
import '../labels/kinematics.dart';
import '../labels/less_rules.dart';

const _items = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17];

/// name -> LESS items it feeds, in the model's input order.
const columns = <String, List<int>>{
  'knee_flex_ic': [1],
  'knee_flex_kfmax': [12, 16],
  'knee_flex_disp': [12, 16],
  'hip_flex_ic': [2],
  'hip_flex_kfmax': [13, 16],
  'hip_flex_disp': [13, 16],
  'trunk_flex_ic': [3],
  'trunk_flex_kfmax': [14, 16],
  'trunk_flex_disp': [14, 16],
  'foot_angle_ic': [4],
  'sagittal_disp_total': [16],
  'time_to_kfmax_ms': [16],
  'knee_medial_offset_ic_worse': [5],
  'knee_medial_offset_ic_asym': [5],
  'knee_medial_offset_max_worse': [15],
  'knee_medial_offset_max_asym': [15],
  'knee_medial_offset_change': [15],
  'fppa_ic_worse': [5],
  'fppa_kfmax_worse': [15],
  'fppa_change': [15],
  'kasr_ic': [5],
  'kasr_kfmax': [15],
  'trunk_lateral_ic': [6],
  'stance_width_ic': [7, 8],
  'foot_prog_max_worse': [9],
  'foot_prog_min_worse': [10],
  'contact_offset_ms': [11],
  'item1': [1],
  'item2': [2],
  'item3': [3],
  'item4': [4],
  'item5': [5],
  'item6': [6],
  'item7': [7],
  'item8': [8],
  'item9': [9],
  'item10': [10],
  'item11': [11],
  'item12': [12],
  'item13': [13],
  'item14': [14],
  'item15': [15],
  'item16': [16],
  'item17': [17],
  'checklist_total': _items,
  'n_measured': [],
};

List<String> get features => columns.keys.toList();

List<double> _availD(Map<String, double?> d) => [for (final s in sides) ?d[s]];

double _agg(Map<String, double?> d, double Function(List<double>) fn) {
  final xs = _availD(d);
  return xs.isEmpty ? double.nan : fn(xs);
}

double _asym(Map<String, double?> d) {
  final xs = _availD(d);
  return xs.length == 2 ? (xs[0] - xs[1]).abs() : double.nan;
}

double _n(num? x) => x == null ? double.nan : x.toDouble();

double _minL(List<double> xs) => xs.reduce((a, b) => b < a ? b : a);
double _maxL(List<double> xs) => xs.reduce((a, b) => b > a ? b : a);

/// np.mean: summed in order, then divided.
double _meanL(List<double> xs) => xs.reduce((a, b) => a + b) / xs.length;

/// All [features] for one trial, in order. k and a must come from the same
/// BlazePose configuration.
Map<String, double> featureRow(LandingKinematics k, LandingAngles a, LessRulesPort rules) {
  if (a.source != k.view) {
    throw ArgumentError('features take BlazePose inputs only (D-001), got ${k.source}/${a.source}');
  }
  // Per-leg IC / KFmax frames back from the times (Python round(t * fps)), trial
  // IC / KFmax, and each leg's frontal-window end (trial KFmax without its own).
  Map<String, int?> fr(Map<String, double?> t) => {
    for (final s in sides) s: t[s] == null ? null : (t[s]! * a.fps).round(),
  };
  final ic = fr(k.icTimeS), kf = fr(k.kfmaxTimeS);
  final kfs = [for (final f in kf.values) ?f];
  final ics = [for (final f in ic.values) ?f];
  final tIc = ics.isEmpty ? null : ics.reduce((x, y) => y < x ? y : x);
  final tKf = kfs.isEmpty ? null : kfs.reduce((x, y) => y > x ? y : x);
  final end = {for (final s in sides) s: kf[s] ?? tKf};

  double at(String name, int? f) => f == null ? double.nan : a[name][f];

  final fppaIc = {for (final s in sides) s: at('fppa_$s', ic[s])};
  final fppaKf = {for (final s in sides) s: at('fppa_$s', end[s])};
  final fin = {for (final s in sides) s: fppaIc[s]!.isFinite && fppaKf[s]!.isFinite};
  final moIc = k.kneeMedialOffsetIc, moMax = k.kneeMedialOffsetMax;
  final kneeD = kneeDisplacement(k), hipD = hipIncrease(k), trunkD = trunkIncrease(k);
  final parts = [kneeD, hipD, trunkD];
  final ttk = [
    for (final s in sides)
      if (kf[s] != null && ic[s] != null) (kf[s]! - ic[s]!).toDouble(),
  ];
  final scores = rules.score(k);

  final row = <String, double>{
    'knee_flex_ic': _agg(k.kneeFlexionIc, _minL),
    'knee_flex_kfmax': _agg(k.kneeFlexionKfmax, _meanL),
    'knee_flex_disp': _n(kneeD),
    'hip_flex_ic': _agg(k.hipFlexionIc, _meanL),
    'hip_flex_kfmax': _agg(k.hipFlexionKfmax, _meanL),
    'hip_flex_disp': _n(hipD),
    'trunk_flex_ic': _n(k.trunkFlexionIc),
    'trunk_flex_kfmax': _n(k.trunkFlexionKfmax),
    'trunk_flex_disp': _n(trunkD),
    'foot_angle_ic': _agg(k.footAngleIc, _minL),
    // Python float(sum(parts)): knee + hip + trunk, in that order.
    'sagittal_disp_total': parts.contains(null) ? double.nan : kneeD! + hipD! + trunkD!,
    'time_to_kfmax_ms': ttk.isEmpty ? double.nan : _meanL(ttk) * 1000.0 / a.fps,
    'knee_medial_offset_ic_worse': _agg(moIc, _maxL),
    'knee_medial_offset_ic_asym': _asym(moIc),
    'knee_medial_offset_max_worse': _agg(moMax, _maxL),
    'knee_medial_offset_max_asym': _asym(moMax),
    'knee_medial_offset_change': _agg({
      for (final s in sides) s: moMax[s] != null && moIc[s] != null ? moMax[s]! - moIc[s]! : null,
    }, _maxL),
    'fppa_ic_worse': _agg({
      for (final s in sides)
        if (fppaIc[s]!.isFinite) s: fppaIc[s],
    }, _maxL),
    'fppa_kfmax_worse': _agg({
      for (final s in sides)
        if (fppaKf[s]!.isFinite) s: fppaKf[s],
    }, _maxL),
    'fppa_change': _agg({
      for (final s in sides)
        if (fin[s]!) s: fppaKf[s]! - fppaIc[s]!,
    }, _maxL),
    'kasr_ic': at('kasr', tIc),
    'kasr_kfmax': at('kasr', tKf),
    'trunk_lateral_ic': _n(k.trunkLateralIc),
    'stance_width_ic': _n(k.stanceWidthIc),
    'foot_prog_max_worse': _agg(k.footProgressionMax, _maxL),
    'foot_prog_min_worse': _agg(k.footProgressionMin, _minL),
    'contact_offset_ms': _n(k.contactOffsetMs),
    for (final n in _items) 'item$n': _n(scores[n]),
    'checklist_total': total(scores).toDouble(),
    'n_measured': nMeasured(scores).toDouble(),
  };
  // single_view (D-013, D-014 §4): a raw feature whose items are all masked is NaN too.
  for (final e in columns.entries) {
    if (e.value.isNotEmpty && !e.key.startsWith('item') && e.value.every(k.maskedItems.contains)) {
      row[e.key] = double.nan;
    }
  }
  return row;
}
