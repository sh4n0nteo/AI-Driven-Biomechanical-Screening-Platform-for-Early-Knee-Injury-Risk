/// LESS rule set: every threshold, band and tag the checklist uses.
///
/// The values live in `shared/less_rules.json` at the repository root, the
/// one file the app and the Python pipeline both read. This file only parses
/// and validates it; it holds no threshold of its own. The app bundles the
/// JSON as an asset and installs it before the first frame (no network).
library;

import 'less.dart';

/// Publications cited for LESS thresholds. Display text is in strings.dart.
enum LessCitation {
  /// Padua et al. (2009), the LESS item definitions.
  padua2009,

  /// Padua et al. (2015), the LESS cut-off for a flagged landing.
  padua2015,
}

/// Where a single threshold value comes from.
enum ThresholdSource {
  /// A numeric criterion stated in the cited LESS publication.
  published,

  /// An operational choice for a criterion LESS states visually. To be
  /// recalibrated on expert item-level scores if they become available.
  provisional,
}

/// How faithfully an item's automated rule follows the published item.
enum LessItemSource {
  /// Every threshold the rule uses is a published LESS criterion.
  published,

  /// The rule turns a visual criterion into a provisional threshold.
  provisional,

  /// The item is a rater's judgement; the rule approximates it from a
  /// related measurement.
  approximated,

  /// The rule follows the published definition, built from the other items'
  /// measurements.
  operationalised,
}

class RuleThreshold {
  const RuleThreshold(this.value, this.source, [this.citation]);

  final double value;
  final ThresholdSource source;
  final LessCitation? citation;
}

/// One item's entry in the rule set.
class LessItemSpec {
  const LessItemSpec({required this.tag, required this.maxPoints, required this.thresholds});

  final LessItemSource tag;
  final int maxPoints;

  /// Keyed by the names used in the JSON (e.g. `minDeg`).
  final Map<String, RuleThreshold> thresholds;
}

/// Raised when the rule file does not match the expected shape. The app
/// refuses to start rather than score with a partial rule set.
class LessRulesFormatException implements Exception {
  const LessRulesFormatException(this.message);

  final String message;

  @override
  String toString() => 'LessRulesFormatException: $message';
}

class LessRules {
  const LessRules._({
    required this.version,
    required this.cutoff,
    required this.cutoffCitation,
    required this.sensitivityCutoffs,
    required this.items,
  });

  factory LessRules.fromJson(Object? json) {
    Never fail(String m) => throw LessRulesFormatException(m);
    Map<String, Object?> obj(Object? o, String where) =>
        o is Map<String, Object?> ? o : fail('$where must be an object');
    T read<T>(Map<String, Object?> o, String key, String where) {
      final v = o[key];
      return v is T ? v : fail('$where.$key is missing or not a $T');
    }

    T byName<T extends Enum>(List<T> values, String name, String where) =>
        values.where((v) => v.name == name).firstOrNull ?? fail('$where: unknown value "$name"');

    final root = obj(json, 'root');
    final cutoff = obj(root['cutoff'], 'cutoff');
    if (read<String>(cutoff, 'comparison', 'cutoff') != '>=') fail('cutoff.comparison must be ">="');

    final rawItems = read<List<Object?>>(root, 'items', 'root');
    if (rawItems.length != LessItem.values.length) {
      fail('expected ${LessItem.values.length} items, found ${rawItems.length}');
    }
    final items = <LessItem, LessItemSpec>{};
    for (final (i, raw) in rawItems.indexed) {
      final where = 'items[$i]';
      final o = obj(raw, where);
      final item = byName(LessItem.values, read<String>(o, 'key', where), where);
      if (read<num>(o, 'number', where) != item.number) {
        fail('$where: ${item.name} must be item ${item.number}');
      }
      if (i != item.index) fail('$where: items must be in published order');

      final rawThresholds = obj(o['thresholds'], '$where.thresholds');
      if (rawThresholds.keys.toSet().difference(expectedKeys[item]!).isNotEmpty ||
          expectedKeys[item]!.difference(rawThresholds.keys.toSet()).isNotEmpty) {
        fail('$where.thresholds must be exactly ${expectedKeys[item]}');
      }
      final thresholds = <String, RuleThreshold>{};
      for (final MapEntry(:key, :value) in rawThresholds.entries) {
        final t = obj(value, '$where.thresholds.$key');
        final source = byName(ThresholdSource.values, read<String>(t, 'source', key), key);
        final citation = t['citation'] == null
            ? null
            : byName(LessCitation.values, read<String>(t, 'citation', key), key);
        if ((source == ThresholdSource.published) != (citation != null)) {
          fail('$where.thresholds.$key: published values need a citation, provisional ones none');
        }
        thresholds[key] = RuleThreshold(read<num>(t, 'value', key).toDouble(), source, citation);
      }

      final tag = byName(LessItemSource.values, read<String>(o, 'tag', where), where);
      final allPublished = thresholds.values.every((t) => t.source == ThresholdSource.published);
      if (tag == LessItemSource.published && !allPublished) {
        fail('$where: tagged published but uses provisional values');
      }
      if (tag == LessItemSource.provisional && allPublished) {
        fail('$where: tagged provisional but fully published');
      }

      items[item] = LessItemSpec(
        tag: tag,
        maxPoints: read<num>(o, 'maxPoints', where).toInt(),
        thresholds: Map.unmodifiable(thresholds),
      );
    }

    return LessRules._(
      version: read<String>(root, 'version', 'root'),
      cutoff: read<num>(cutoff, 'value', 'cutoff').toInt(),
      cutoffCitation: byName(LessCitation.values, read<String>(cutoff, 'citation', 'cutoff'), 'cutoff'),
      sensitivityCutoffs: List.unmodifiable(
        read<List<Object?>>(root, 'sensitivityCutoffs', 'root').map((v) => (v as num).toInt()),
      ),
      items: Map.unmodifiable(items),
    );
  }

  final String version;

  /// LESS score at or above which the checklist flags a landing.
  final int cutoff;
  final LessCitation cutoffCitation;

  /// Reported on the Methodology page only; never decide a verdict.
  final List<int> sensitivityCutoffs;
  final Map<LessItem, LessItemSpec> items;

  /// The threshold names each item's rule reads. The parser rejects a file
  /// whose items carry other names, so a renamed or missing key fails loudly.
  static const Map<LessItem, Set<String>> expectedKeys = {
    LessItem.kneeFlexionIc: {'minDeg'},
    LessItem.hipFlexionIc: {'minDeg'},
    LessItem.trunkFlexionIc: {'minDeg'},
    LessItem.anklePlantarFlexionIc: {'minFootAngleDeg'},
    LessItem.kneeValgusIc: {'maxFppaDeg'},
    LessItem.lateralTrunkFlexionIc: {'maxDeg'},
    LessItem.stanceWidthWide: {'maxShoulderWidths'},
    LessItem.stanceWidthNarrow: {'minShoulderWidths'},
    LessItem.footPositionToeOut: {'maxExternalRotationDeg'},
    LessItem.footPositionToeIn: {'maxInternalRotationDeg'},
    LessItem.symmetricFootContact: {'maxContactOffsetMs'},
    LessItem.kneeFlexionDisplacement: {'minDeg'},
    LessItem.hipFlexionAtPeak: {'minDeg'},
    LessItem.trunkFlexionAtPeak: {'minDeg'},
    LessItem.kneeValgusDisplacement: {'maxFppaIncreaseDeg'},
    LessItem.jointDisplacement: {'softMinSumDeg', 'stiffBelowSumDeg'},
    LessItem.overallImpression: {'averageMinFlags', 'poorMinFlags'},
  };

  // ---------------------------------------------------------------------------
  // The installed rule set
  // ---------------------------------------------------------------------------

  static LessRules? _current;

  /// The rule set in force. The app installs it at start-up from the bundled
  /// asset; tests install it from the same file.
  static LessRules get current =>
      _current ?? (throw StateError('LESS rules not loaded: call LessRules.install first'));

  static void install(LessRules rules) => _current = rules;

  RuleThreshold threshold(LessItem item, String key) => items[item]!.thresholds[key]!;

  static RuleThreshold _t(LessItem item, String key) => current.threshold(item, key);

  static RuleThreshold get kneeFlexionIcMinDeg => _t(LessItem.kneeFlexionIc, 'minDeg');
  static RuleThreshold get hipFlexionIcMinDeg => _t(LessItem.hipFlexionIc, 'minDeg');
  static RuleThreshold get trunkFlexionIcMinDeg => _t(LessItem.trunkFlexionIc, 'minDeg');
  static RuleThreshold get footAngleIcMinDeg => _t(LessItem.anklePlantarFlexionIc, 'minFootAngleDeg');
  static RuleThreshold get fppaIcMaxDeg => _t(LessItem.kneeValgusIc, 'maxFppaDeg');
  static RuleThreshold get trunkLateralIcMaxDeg => _t(LessItem.lateralTrunkFlexionIc, 'maxDeg');
  static RuleThreshold get stanceWideMaxRatio => _t(LessItem.stanceWidthWide, 'maxShoulderWidths');
  static RuleThreshold get stanceNarrowMinRatio => _t(LessItem.stanceWidthNarrow, 'minShoulderWidths');
  static RuleThreshold get toeOutMaxDeg => _t(LessItem.footPositionToeOut, 'maxExternalRotationDeg');
  static RuleThreshold get toeInMaxDeg => _t(LessItem.footPositionToeIn, 'maxInternalRotationDeg');
  static RuleThreshold get contactOffsetMaxMs => _t(LessItem.symmetricFootContact, 'maxContactOffsetMs');
  static RuleThreshold get kneeFlexionDisplacementMinDeg => _t(LessItem.kneeFlexionDisplacement, 'minDeg');
  static RuleThreshold get hipFlexionAtPeakMinDeg => _t(LessItem.hipFlexionAtPeak, 'minDeg');
  static RuleThreshold get trunkFlexionAtPeakMinDeg => _t(LessItem.trunkFlexionAtPeak, 'minDeg');
  static RuleThreshold get valgusDisplacementMaxDeg =>
      _t(LessItem.kneeValgusDisplacement, 'maxFppaIncreaseDeg');
  static RuleThreshold get jointSoftMinSumDeg => _t(LessItem.jointDisplacement, 'softMinSumDeg');
  static RuleThreshold get jointStiffBelowSumDeg => _t(LessItem.jointDisplacement, 'stiffBelowSumDeg');
  static RuleThreshold get overallAverageMinFlags => _t(LessItem.overallImpression, 'averageMinFlags');
  static RuleThreshold get overallPoorMinFlags => _t(LessItem.overallImpression, 'poorMinFlags');
}
