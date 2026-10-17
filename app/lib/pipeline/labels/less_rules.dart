/// Port of ml/src/aclscreen/labels/less_rules.py: the 17 frozen LESS rules
/// (D-014) on one [LandingKinematics]. Every threshold comes from
/// less_rules.json through [LessConfig]; the only literal is the definition
/// "shoulder width" = 1 shoulder width (items 7/8), as in Python.
///
/// Each item returns its error points, or null (MISSING) when its input is not
/// available. Departures from app/lib/domain/less.dart are Python's, decided in
/// D-014: one-leg input aggregates over the AVAILABLE sides (§2); items 9/10
/// use each foot's [IC, KFmax] window (§6); masked items are MISSING (D-013,
/// §4).
library;

import '../config.dart';
import '../kinematics/geometry.dart' show sides;
import 'kinematics.dart';

/// Items 7/8 compare stance width with shoulder width itself (definition).
const shoulderWidth = 1.0;

List<double> _avail(Sided sided) => [for (final s in sides) ?sided[s]];

double? _mean(List<double> xs) => xs.isEmpty ? null : xs.fold<double>(0, (a, b) => a + b) / xs.length;

int _flag(bool error) => error ? 1 : 0;

double _min(List<double> xs) => xs.reduce((a, b) => b < a ? b : a);
double _max(List<double> xs) => xs.reduce((a, b) => b > a ? b : a);

/// Python max(x, 0.0): x unless 0.0 is strictly larger.
double _clip0(double x) {
  // -0.0 and NaN pass through, as in Python.
  if (x < 0) return 0;
  return x;
}

class LessRulesPort {
  LessRulesPort(this.less);

  final LessConfig less;

  double _t(int item, String key) => less.threshold(item, key);

  int? item1KneeFlexionIc(LandingKinematics k) {
    final xs = _avail(k.kneeFlexionIc);
    return xs.isEmpty ? null : _flag(_min(xs) < _t(1, 'minDeg'));
  }

  int? item2HipFlexionIc(LandingKinematics k) {
    final m = _mean(_avail(k.hipFlexionIc));
    return m == null ? null : _flag(m <= _t(2, 'inLineMaxDeg'));
  }

  int? item3TrunkFlexionIc(LandingKinematics k) {
    final x = k.trunkFlexionIc;
    return x == null ? null : _flag(x <= _t(3, 'uprightMaxDeg'));
  }

  int? item4AnklePlantarFlexionIc(LandingKinematics k) {
    final xs = _avail(k.footAngleIc);
    return xs.isEmpty ? null : _flag(_min(xs) < _t(4, 'toeFirstMinDeg'));
  }

  int? item5MedialKneePositionIc(LandingKinematics k) {
    final xs = _avail(k.kneeMedialOffsetIc);
    if (xs.isEmpty) return null;
    return _flag(_max([for (final x in xs) _clip0(x)]) > _t(5, 'medialToleranceHipWidths'));
  }

  int? item6LateralTrunkFlexionIc(LandingKinematics k) {
    final x = k.trunkLateralIc;
    return x == null ? null : _flag(x > _t(6, 'maxDeg'));
  }

  int? item7StanceWidthWide(LandingKinematics k) {
    final x = k.stanceWidthIc;
    return x == null ? null : _flag(x > shoulderWidth + _t(7, 'marginShoulderWidths'));
  }

  int? item8StanceWidthNarrow(LandingKinematics k) {
    final x = k.stanceWidthIc;
    return x == null ? null : _flag(x < shoulderWidth - _t(8, 'marginShoulderWidths'));
  }

  int? item9FootPositionToeOut(LandingKinematics k) {
    final xs = _avail(k.footProgressionMax);
    return xs.isEmpty ? null : _flag(_max(xs) > _t(9, 'maxExternalRotationDeg'));
  }

  int? item10FootPositionToeIn(LandingKinematics k) {
    final xs = _avail(k.footProgressionMin);
    return xs.isEmpty ? null : _flag(-_min(xs) > _t(10, 'maxInternalRotationDeg'));
  }

  /// Timing, plus differing toe-first patterns when both foot angles are known.
  int? item11SymmetricFootContact(LandingKinematics k) {
    final off = k.contactOffsetMs;
    if (off == null) return null;
    final a = k.footAngleIc;
    final toeFirst = _t(4, 'toeFirstMinDeg');
    final differ = a['L'] != null && a['R'] != null && ((a['L']! >= toeFirst) != (a['R']! >= toeFirst));
    return _flag(off > _t(11, 'maxContactOffsetMs') || differ);
  }

  int? item12KneeFlexionDisplacement(LandingKinematics k) {
    final x = kneeDisplacement(k);
    return x == null ? null : _flag(x < _t(12, 'minDeg'));
  }

  int? item13HipFlexionDisplacement(LandingKinematics k) {
    final x = hipIncrease(k);
    return x == null ? null : _flag(x <= _t(13, 'minIncreaseDeg'));
  }

  int? item14TrunkFlexionDisplacement(LandingKinematics k) {
    final x = trunkIncrease(k);
    return x == null ? null : _flag(x <= _t(14, 'minIncreaseDeg'));
  }

  int? item15MedialKneeDisplacement(LandingKinematics k) {
    final xs = _avail(k.kneeMedialOffsetMax);
    if (xs.isEmpty) return null;
    return _flag(_max([for (final x in xs) _clip0(x)]) > _t(15, 'medialToleranceHipWidths'));
  }

  /// Soft 0 / average 1 / stiff 2 on trunk + hip + knee displacement, summed in
  /// that order as Python does.
  int? item16JointDisplacement(LandingKinematics k) {
    final parts = [trunkIncrease(k), hipIncrease(k), kneeDisplacement(k)];
    if (parts.contains(null)) return null;
    final total = parts.fold<double>(0, (a, b) => a + b!);
    if (total >= _t(16, 'softMinSumDeg')) return 0;
    return total < _t(16, 'stiffBelowSumDeg') ? 2 : 1;
  }

  /// Item 17 (less_rules.json rule); with MISSING inputs every value they could
  /// take is tried, and the item is scored only if all agree.
  int? item17OverallImpression(Map<int, int?> scores) {
    final rule = less.rule(17);
    final frontal = (rule['frontalTransverseItems']! as List<Object?>).cast<int>();
    final large = rule['largeMotionItem']! as int;

    int score(int joint, Set<int> flagged) {
      final anyFrontal = frontal.any(flagged.contains);
      if (flagged.contains(large) || (joint == 2 && anyFrontal)) return 2;
      return joint == 0 && !anyFrontal ? 0 : 1;
    }

    final joints = scores[16] == null ? [0, 1, 2] : [scores[16]!];
    final known = {
      for (final i in frontal)
        if (scores[i] != null && scores[i]! > 0) i,
    };
    final unknown = [
      for (final i in frontal)
        if (scores[i] == null) i,
    ];
    final outcomes = <int>{};
    for (final j in joints) {
      for (var mask = 0; mask < (1 << unknown.length); mask++) {
        outcomes.add(
          score(j, {
            ...known,
            for (var b = 0; b < unknown.length; b++)
              if (mask & (1 << b) != 0) unknown[b],
          }),
        );
      }
    }
    return outcomes.length == 1 ? outcomes.single : null;
  }

  /// All 17 items, numbered as less_rules.json. Masked items are MISSING.
  Map<int, int?> score(LandingKinematics k) {
    final items = <int, int? Function(LandingKinematics)>{
      1: item1KneeFlexionIc,
      2: item2HipFlexionIc,
      3: item3TrunkFlexionIc,
      4: item4AnklePlantarFlexionIc,
      5: item5MedialKneePositionIc,
      6: item6LateralTrunkFlexionIc,
      7: item7StanceWidthWide,
      8: item8StanceWidthNarrow,
      9: item9FootPositionToeOut,
      10: item10FootPositionToeIn,
      11: item11SymmetricFootContact,
      12: item12KneeFlexionDisplacement,
      13: item13HipFlexionDisplacement,
      14: item14TrunkFlexionDisplacement,
      15: item15MedialKneeDisplacement,
      16: item16JointDisplacement,
    };
    final out = {for (final e in items.entries) e.key: k.maskedItems.contains(e.key) ? null : e.value(k)};
    out[17] = k.maskedItems.contains(17) ? null : item17OverallImpression(out);
    if (out.length != less.itemCount) throw StateError('item count ${out.length} != ${less.itemCount}');
    return out;
  }
}

double? kneeDisplacement(LandingKinematics k) => _mean([
  for (final s in sides)
    if (k.kneeFlexionKfmax[s] != null && k.kneeFlexionIc[s] != null)
      k.kneeFlexionKfmax[s]! - k.kneeFlexionIc[s]!,
]);

double? hipIncrease(LandingKinematics k) {
  final ss = [
    for (final s in sides)
      if (k.hipFlexionIc[s] != null && k.hipFlexionKfmax[s] != null) s,
  ];
  if (ss.isEmpty) return null;
  return _mean([for (final s in ss) k.hipFlexionKfmax[s]!])! -
      _mean([for (final s in ss) k.hipFlexionIc[s]!])!;
}

double? trunkIncrease(LandingKinematics k) {
  final a = k.trunkFlexionKfmax, b = k.trunkFlexionIc;
  return a == null || b == null ? null : a - b;
}

/// Primary "measurable-only" total: sum over measured items (MISSING = no
/// evidence of an error).
int total(Map<int, int?> scores, [Set<int> exclude = const {}]) =>
    scores.entries.where((e) => e.value != null && !exclude.contains(e.key)).fold(0, (a, e) => a + e.value!);

int nMeasured(Map<int, int?> scores, [Set<int> exclude = const {}]) =>
    scores.entries.where((e) => e.value != null && !exclude.contains(e.key)).length;
