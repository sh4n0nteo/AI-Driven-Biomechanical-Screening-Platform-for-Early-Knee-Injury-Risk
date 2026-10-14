// Golden-vector harness for aclscreen.labels.less_rules (T13b labels, D-014).
//
// Runs the app's REAL scoreLess on hand-made cases. Copied into a scratch copy of app/test/
// by ml/tests/data/make_app_less_golden.py; app/ itself is never modified. Reads
// test/less_golden_cases.json, writes test/less_golden_out.json.
//
// Each case holds LandingKinematics fields (per leg "L" / "R", null = missing). They become a
// FeatureVector the way features.dart extractFeatures aggregates them: both-leg means and
// worse-leg values need both legs (extractFeatures always has both), foot progression is
// taken at IC only. A feature that can't be formed is absent, which the app scores as not
// measurable.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:acl_screening/domain/features.dart';
import 'package:acl_screening/domain/kinematics.dart';
import 'package:acl_screening/domain/landing_events.dart';
import 'package:acl_screening/domain/less.dart';
import 'package:flutter_test/flutter_test.dart';

FeatureVector toFeatures(Map<String, dynamic> c) {
  double? side(String key, String s) => ((c[key] as Map<String, dynamic>)[s] as num?)?.toDouble();
  double? scalar(String key) => (c[key] as num?)?.toDouble();
  double? both(String key, double Function(double, double) f) {
    final l = side(key, 'L');
    final r = side(key, 'R');
    return l == null || r == null ? null : f(l, r);
  }

  double? disp(String s) {
    final ic = side('knee_flexion_ic', s);
    final pk = side('knee_flexion_kfmax', s);
    return ic == null || pk == null ? null : pk - ic;
  }

  double worse(double a, double b) => math.max(math.max(a, 0), math.max(b, 0));

  final v = <FeatureId, FeatureValue>{};
  void put(FeatureId id, double? x) {
    if (x != null) v[id] = FeatureValue(x, MeasurementBasis.measured);
  }

  final dl = disp('L');
  final dr = disp('R');
  final il = side('ic_time_s', 'L');
  final ir = side('ic_time_s', 'R');
  put(FeatureId.kneeFlexionIcLeft, side('knee_flexion_ic', 'L'));
  put(FeatureId.kneeFlexionIcRight, side('knee_flexion_ic', 'R'));
  put(FeatureId.kneeFlexionPeakLeft, side('knee_flexion_kfmax', 'L'));
  put(FeatureId.kneeFlexionPeakRight, side('knee_flexion_kfmax', 'R'));
  put(FeatureId.kneeFlexionDisplacement, dl == null || dr == null ? null : (dl + dr) / 2);
  put(FeatureId.hipFlexionIc, both('hip_flexion_ic', (a, b) => (a + b) / 2));
  put(FeatureId.hipFlexionAtPeak, both('hip_flexion_kfmax', (a, b) => (a + b) / 2));
  put(FeatureId.trunkFlexionIc, scalar('trunk_flexion_ic'));
  put(FeatureId.trunkFlexionAtPeak, scalar('trunk_flexion_kfmax'));
  put(FeatureId.trunkLateralIc, scalar('trunk_lateral_ic'));
  put(FeatureId.stanceWidthIc, scalar('stance_width_ic'));
  put(FeatureId.footAngleIcLeft, side('foot_angle_ic', 'L'));
  put(FeatureId.footAngleIcRight, side('foot_angle_ic', 'R'));
  put(FeatureId.footProgressionLeft, side('foot_progression_ic', 'L'));
  put(FeatureId.footProgressionRight, side('foot_progression_ic', 'R'));
  put(FeatureId.contactOffset, il == null || ir == null ? null : ((ir - il) * 1000).abs());
  put(FeatureId.kneeMedialOffsetIc, both('knee_medial_offset_ic', worse));
  put(FeatureId.kneeMedialOffsetMax, both('knee_medial_offset_max', worse));
  return FeatureVector(v);
}

void main() {
  test('LESS golden vectors', () {
    final cases = jsonDecode(File('test/less_golden_cases.json').readAsStringSync()) as Map<String, dynamic>;
    const events = LandingEvents(
      left: SideEvents(icFrame: 10, kfmaxFrame: 30),
      right: SideEvents(icFrame: 10, kfmaxFrame: 30),
      fps: 60,
    );
    final out = <String, dynamic>{};
    for (final MapEntry(:key, :value) in cases.entries) {
      final r = scoreLess(toFeatures(value as Map<String, dynamic>), events);
      out[key] = {
        for (final i in r.items) '${i.item.number}': i.state == LessItemState.notMeasurable ? null : i.points,
        'score': r.score,
      };
    }
    File('test/less_golden_out.json').writeAsStringSync(const JsonEncoder.withIndent(' ').convert(out));
  });
}
