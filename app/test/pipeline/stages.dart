import 'dart:typed_data';

import 'package:acl_screening/pipeline/config.dart';
import 'package:acl_screening/pipeline/events/detect.dart';
import 'package:acl_screening/pipeline/features/build.dart';
import 'package:acl_screening/pipeline/kinematics/geometry.dart' show sides;
import 'package:acl_screening/pipeline/kinematics/sources.dart';
import 'package:acl_screening/pipeline/labels/kinematics.dart';
import 'package:acl_screening/pipeline/labels/less_rules.dart';
import 'package:acl_screening/pipeline/pose/browser.dart';
import 'package:acl_screening/pipeline/pose/pose_run.dart';
import 'package:acl_screening/pipeline/pose/preprocess.dart';

import 'golden_io.dart';

/// Runs one trial dump (ml/tests/data/make_pipeline_golden.py `dump_trial`
/// format: synthetic goldens and the real-data parity files alike) through the
/// Dart pipeline and compares every stage. Returns the first diverging stage,
/// or null if everything matches.
///
/// Tolerances: masks, gaps, event frames, item scores and the NaN / null
/// pattern exact; filtered coordinates 1e-9; angles and kinematics 1e-6
/// (degrees, ratios); features 1e-6.
const coordTol = 1e-9;
const angleTol = 1e-6;
const featureTol = 1e-6;

/// The browser's JSON result -> the PoseRun BrowserPoseEstimator returns.
PoseRun poseRunFromJson(Map<String, Object?> js) {
  final r = js['result']! as Map<String, Object?>;
  Float32List f32(Object? v) => Float32List.fromList([
    for (final x in v! as List<Object?>) x == null ? double.nan : (x as num).toDouble(),
  ]);
  final frames = Int32List.fromList((r['frames']! as List<Object?>).cast<int>());
  return PoseRun(
    frames: frames,
    timestampsMs: Int32List.fromList((r['timestampsMs']! as List<Object?>).cast<int>()),
    detected: (r['detected']! as List<Object?>).cast<bool>(),
    landmarks: f32(r['landmarks']),
    world: f32(r['world']),
    inferMs: Float64List(frames.length),
    modelLoadMs: 0,
    fps: (r['fps']! as num).toDouble(),
    width: r['width']! as int,
    height: r['height']! as int,
    delegate: const DelegateChoice(PoseDelegate.cpu),
  );
}

/// Columns the goldens store: image x, y and world x, y, z of the landmarks a stage reads.
const usedLandmarks = [11, 12, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32];
final usedCols = [
  for (final i in usedLandmarks) ...[lmCol(i, 0), lmCol(i, 1)],
  for (final i in usedLandmarks) ...[wlmCol(i, 0), wlmCol(i, 1), wlmCol(i, 2)],
];

TrialResult runTrial(Map<String, Object?> input, PipelineConfig cfg, LessConfig less) {
  final n = input['n_frames']! as int;
  return buildTrial(
    frontal: rawFromBrowser(poseRunFromJson(input['frontal']! as Map<String, Object?>), n),
    lateral: rawFromBrowser(poseRunFromJson(input['lateral']! as Map<String, Object?>), n),
    nearSide: input['near_side']! as String,
    width: (input['width']! as num).toDouble(),
    height: (input['height']! as num).toDouble(),
    cfg: cfg,
    less: less,
  );
}

String? compareTrial(
  String name,
  Map<String, Object?> input,
  Map<String, Object?> stages,
  Deltas d,
  PipelineConfig cfg,
  LessConfig less,
) {
  final before = d.failures.length;
  String? first;
  void mark(String stage) {
    if (first == null && d.failures.length > before) first = stage;
  }

  final t = runTrial(input, cfg, less);
  for (final (cam, pv) in [('frontal', t.frontal), ('lateral', t.lateral!)]) {
    final g = stages[cam]! as Map<String, Object?>;
    d.exact('preprocess.gate_fill_gaps', '$name $cam gate_pass', g['gate_pass'], pv.gatePass);
    d.exact('preprocess.gate_fill_gaps', '$name $cam filled', g['filled'], pv.filled);
    d.exact('preprocess.gate_fill_gaps', '$name $cam gaps', g['gaps'], [
      for (final gp in pv.gaps) [gp.code, gp.start, gp.end],
    ]);
    mark('preprocess (gate / fill / gaps)');
    final want = mat(g['coords']);
    for (var f = 0; f < want.length; f++) {
      d.list('preprocess.coords', '$name $cam frame $f', want[f], [
        for (final c in usedCols) pv.coords[f][c],
      ], coordTol);
    }
    mark('preprocess (filtered coordinates)');
  }

  final views = stages['views']! as Map<String, Object?>;
  final height = (input['height']! as num).toDouble();
  final width = (input['width']! as num).toDouble();
  for (final view in ['two_view', 'single_view']) {
    final g = views[view]! as Map<String, Object?>;
    final r = t.views[view]!;
    final w = '$name $view';
    if (g['error'] != null) {
      d.exact('error', '$w error', g['error'], r.error?.message);
      mark('$view: DegenerateGeometryError');
      continue;
    }
    d.exact('error', '$w error', null, r.error?.message);
    if (r.error != null) {
      mark('$view: DegenerateGeometryError');
      continue;
    }
    _compareAngles(d, w, g['angles']! as Map<String, Object?>, r.angles!);
    mark('$view: angles');
    _compareEvents(d, w, g['events']! as Map<String, Object?>, t.frontal, r.angles!, width, height, cfg);
    mark('$view: events');
    _compareKinematics(d, w, g['kinematics']! as Map<String, Object?>, r.kinematics!);
    // The per-foot IC reason the app reads (D-033) is the detector's, as Python gives it.
    for (final s in sides) {
      final e = (g['events']! as Map<String, Object?>)[s]! as Map<String, Object?>;
      d.exact('events', '$w $s ic_reason (kinematics)', e['ic_reason'], r.kinematics!.icReason[s]);
    }
    mark('$view: kinematics');
    final scores = r.scores!;
    d.exact('rules', '$w scores', g['scores'], {for (final e in scores.entries) '${e.key}': e.value});
    d.exact('rules', '$w total', g['total'], total(scores));
    d.exact('rules', '$w n_measured', g['n_measured'], nMeasured(scores));
    mark('$view: checklist');
    final win = g['window'];
    d.exact(
      'inclusion',
      '$w window',
      win is String ? null : win,
      r.window == null ? null : [r.window!.$1, r.window!.$2],
    );
    d.exact('inclusion', '$w inclusion', g['inclusion'], r.inclusionReason);
    mark('$view: inclusion');
    final row = r.featureRow!;
    final wantRow = (g['feature_row']! as List<Object?>).cast<List<Object?>>();
    d.exact('features', '$w columns', [for (final c in wantRow) c[0]], row.keys.toList());
    for (final c in wantRow) {
      d.num('features', '$w ${c[0]}', num_(c[1]), row[c[0]], featureTol);
    }
    mark('$view: feature_row');
  }
  return first;
}

void _compareAngles(Deltas d, String w, Map<String, Object?> want, LandingAngles got) {
  d.exact('angles', '$w series', (want.keys.toList()..sort()), (got.series.keys.toList()..sort()));
  for (final e in want.entries) {
    final g = got.series[e.key];
    if (g == null) continue;
    d.list('angles', '$w ${e.key}', vec(e.value), g, angleTol);
  }
}

void _compareEvents(
  Deltas d,
  String w,
  Map<String, Object?> want,
  Preprocessed frontal,
  LandingAngles a,
  double width,
  double height,
  PipelineConfig cfg,
) {
  for (final s in sides) {
    final e = want[s]! as Map<String, Object?>;
    final h = ankleHeightImage(frontal, s, height);
    final leg = legLengthImage(frontal, s, width, height);
    final (desc, reason) = descentWindow(h, a.fps, cfg, leg: leg);
    d.exact(
      'events',
      '$w $s descent',
      e['descent'],
      desc == null ? reason : [desc.start, desc.midpoint, desc.peakDown, desc.end],
    );
    final imp = impact(h, a.fps, cfg, leg: leg);
    d.exact('events', '$w $s ic', [e['ic'], e['ic_reason']], [imp.frame, imp.reason]);
    final kf = imp.ok ? kfmax(a['knee_flexion_$s'], imp.frame!, a.fps, cfg) : null;
    d.exact('events', '$w $s kfmax', [e['kfmax'], e['kfmax_reason']], [kf?.frame, kf?.reason]);
  }
}

void _compareKinematics(Deltas d, String w, Map<String, Object?> want, LandingKinematics k) {
  final sided = <String, Sided>{
    'ic_time_s': k.icTimeS,
    'kfmax_time_s': k.kfmaxTimeS,
    'knee_flexion_ic': k.kneeFlexionIc,
    'knee_flexion_kfmax': k.kneeFlexionKfmax,
    'hip_flexion_ic': k.hipFlexionIc,
    'hip_flexion_kfmax': k.hipFlexionKfmax,
    'foot_angle_ic': k.footAngleIc,
    'knee_medial_offset_ic': k.kneeMedialOffsetIc,
    'knee_medial_offset_max': k.kneeMedialOffsetMax,
    'foot_progression_ic': k.footProgressionIc,
    'foot_progression_max': k.footProgressionMax,
    'foot_progression_min': k.footProgressionMin,
  };
  final scalar = <String, double?>{
    'trunk_flexion_ic': k.trunkFlexionIc,
    'trunk_flexion_kfmax': k.trunkFlexionKfmax,
    'trunk_lateral_ic': k.trunkLateralIc,
    'stance_width_ic': k.stanceWidthIc,
    'contact_offset_ms': k.contactOffsetMs,
  };
  d.exact(
    'kinematics',
    '$w fields',
    (want.keys.toList()..sort()),
    ([...sided.keys, ...scalar.keys, 'masked_items']..sort()),
  );
  for (final e in sided.entries) {
    final ws = want[e.key]! as Map<String, Object?>;
    for (final s in sides) {
      d.num('kinematics', '$w ${e.key}.$s', num_(ws[s]), e.value[s], angleTol);
    }
  }
  for (final e in scalar.entries) {
    d.num('kinematics', '$w ${e.key}', num_(want[e.key]), e.value, angleTol);
  }
  d.exact('kinematics', '$w masked_items', want['masked_items'], k.maskedItems.toList()..sort());
}
