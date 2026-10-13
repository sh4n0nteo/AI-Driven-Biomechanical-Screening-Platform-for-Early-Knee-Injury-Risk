/// LESS rule set: every threshold, band, tag and rule parameter the
/// checklist uses.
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
  /// Stated in the cited LESS publication (a number, or a definition such as
  /// "not greater than at initial contact").
  published,

  /// An operational choice. To be recalibrated on expert item-level scores
  /// if they become available.
  provisional,
}

/// An item's status in the rule table.
enum LessItemSource {
  /// The rule is the published criterion.
  published,

  /// The rule needs at least one provisional value (a threshold, tolerance,
  /// margin or band).
  provisional,

  /// The rule is built from the published definition and the other items.
  operationalised,
}

/// Which part of an item's rule is published and which is an operational
/// choice. Shown as the item's source on the Methodology page.
enum LessRuleBasis {
  /// A published numeric criterion.
  numeric,

  /// A published definition with no number to choose (e.g. "not greater
  /// than at initial contact").
  definition,

  /// A published geometric definition with a provisional tolerance.
  definitionTolerance,

  /// A published definition with a provisional margin.
  definitionMargin,

  /// A visual criterion turned into a provisional threshold.
  operational,

  /// A provisional tolerance on a published criterion.
  tolerance,

  /// Provisional bands; no published numbers exist.
  bands,

  /// Built from the published definition and the other items.
  rule,
}

/// Body length frontal-plane distances are divided by.
enum LengthNormaliser {
  /// Hip width in the same frame. Thigh length foreshortens in the front view
  /// as the knee bends; hip width does not.
  hipWidth,
}

class RuleThreshold {
  const RuleThreshold(this.value, this.source, [this.citation]);

  final double value;
  final ThresholdSource source;
  final LessCitation? citation;
}

/// Item 17's definition-based rule: 0 if item 16 is 0 and none of
/// [frontalTransverseItems] is flagged; 2 if [largeMotionItem] is flagged,
/// or item 16 is 2 and any of [frontalTransverseItems] is flagged; else 1.
class OverallImpressionRule {
  const OverallImpressionRule({required this.frontalTransverseItems, required this.largeMotionItem});

  final List<LessItem> frontalTransverseItems;
  final LessItem largeMotionItem;
}

/// One item's entry in the rule set.
class LessItemSpec {
  const LessItemSpec({
    required this.tag,
    required this.basis,
    required this.maxPoints,
    required this.thresholds,
  });

  final LessItemSource tag;
  final LessRuleBasis basis;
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
    required this.lengthNormaliser,
    required this.items,
    required this.overallImpression,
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
    LessItem byNumber(Object? n, String where) =>
        LessItem.values.where((i) => i.number == n).firstOrNull ?? fail('$where: no item $n');

    final root = obj(json, 'root');
    final cutoff = obj(root['cutoff'], 'cutoff');
    if (read<String>(cutoff, 'comparison', 'cutoff') != '>=') fail('cutoff.comparison must be ">="');

    final rawItems = read<List<Object?>>(root, 'items', 'root');
    if (rawItems.length != LessItem.values.length) {
      fail('expected ${LessItem.values.length} items, found ${rawItems.length}');
    }
    final items = <LessItem, LessItemSpec>{};
    OverallImpressionRule? overall;
    for (final (i, raw) in rawItems.indexed) {
      final where = 'items[$i]';
      final o = obj(raw, where);
      final item = byName(LessItem.values, read<String>(o, 'key', where), where);
      if (read<num>(o, 'number', where) != item.number) {
        fail('$where: ${item.name} must be item ${item.number}');
      }
      if (i != item.index) fail('$where: items must be in published order');

      final rawThresholds = obj(o['thresholds'], '$where.thresholds');
      if (!_setEquals(rawThresholds.keys.toSet(), expectedKeys[item]!)) {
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
      final basis = byName(LessRuleBasis.values, read<String>(o, 'basis', where), where);
      final anyProvisional = thresholds.values.any((t) => t.source == ThresholdSource.provisional);
      final consistent = switch (tag) {
        LessItemSource.published =>
          !anyProvisional && (basis == LessRuleBasis.numeric || basis == LessRuleBasis.definition),
        LessItemSource.provisional =>
          anyProvisional &&
              const {
                LessRuleBasis.operational,
                LessRuleBasis.definitionTolerance,
                LessRuleBasis.definitionMargin,
                LessRuleBasis.tolerance,
                LessRuleBasis.bands,
              }.contains(basis),
        LessItemSource.operationalised => basis == LessRuleBasis.rule,
      };
      if (!consistent) fail('$where: tag "${tag.name}" does not match basis "${basis.name}" and its values');

      if (item == LessItem.overallImpression) {
        final rule = obj(o['rule'], '$where.rule');
        final set = [
          for (final n in read<List<Object?>>(rule, 'frontalTransverseItems', '$where.rule'))
            byNumber(n, '$where.rule'),
        ];
        final large = byNumber(rule['largeMotionItem'], '$where.rule');
        if (set.contains(item) || set.contains(LessItem.jointDisplacement) || !set.contains(large)) {
          fail('$where.rule: frontalTransverseItems must exclude 16 and 17 and include largeMotionItem');
        }
        overall = OverallImpressionRule(
          frontalTransverseItems: List.unmodifiable(set),
          largeMotionItem: large,
        );
      } else if (o.containsKey('rule')) {
        fail('$where: only item 17 has a rule block');
      }

      items[item] = LessItemSpec(
        tag: tag,
        basis: basis,
        maxPoints: read<num>(o, 'maxPoints', where).toInt(),
        thresholds: Map.unmodifiable(thresholds),
      );
    }

    // Items 5 and 15 are one geometric rule at two moments: same tolerance.
    double tolerance(LessItem i) => items[i]!.thresholds['medialToleranceHipWidths']!.value;
    if (tolerance(LessItem.medialKneePositionIc) != tolerance(LessItem.medialKneeDisplacement)) {
      fail('items 5 and 15 must share one medial tolerance');
    }

    final normaliser = obj(root['lengthNormaliser'], 'lengthNormaliser');
    return LessRules._(
      version: read<String>(root, 'version', 'root'),
      cutoff: read<num>(cutoff, 'value', 'cutoff').toInt(),
      cutoffCitation: byName(LessCitation.values, read<String>(cutoff, 'citation', 'cutoff'), 'cutoff'),
      sensitivityCutoffs: List.unmodifiable(
        read<List<Object?>>(root, 'sensitivityCutoffs', 'root').map((v) => (v as num).toInt()),
      ),
      lengthNormaliser: byName(
        LengthNormaliser.values,
        read<String>(normaliser, 'value', 'lengthNormaliser'),
        'lengthNormaliser',
      ),
      items: Map.unmodifiable(items),
      overallImpression: overall ?? fail('item 17 needs a rule block'),
    );
  }

  final String version;

  /// LESS score at or above which the checklist flags a landing.
  final int cutoff;
  final LessCitation cutoffCitation;

  /// Reported on the Methodology page only; never decide a verdict.
  final List<int> sensitivityCutoffs;
  final LengthNormaliser lengthNormaliser;
  final Map<LessItem, LessItemSpec> items;
  final OverallImpressionRule overallImpression;

  /// The threshold names each item's rule reads. The parser rejects a file
  /// whose items carry other names, so a renamed or missing key fails loudly.
  static const Map<LessItem, Set<String>> expectedKeys = {
    LessItem.kneeFlexionIc: {'minDeg'},
    LessItem.hipFlexionIc: {'inLineMaxDeg'},
    LessItem.trunkFlexionIc: {'uprightMaxDeg'},
    LessItem.anklePlantarFlexionIc: {'toeFirstMinDeg'},
    LessItem.medialKneePositionIc: {'medialToleranceHipWidths'},
    LessItem.lateralTrunkFlexionIc: {'maxDeg'},
    LessItem.stanceWidthWide: {'marginShoulderWidths'},
    LessItem.stanceWidthNarrow: {'marginShoulderWidths'},
    LessItem.footPositionToeOut: {'maxExternalRotationDeg'},
    LessItem.footPositionToeIn: {'maxInternalRotationDeg'},
    LessItem.symmetricFootContact: {'maxContactOffsetMs'},
    LessItem.kneeFlexionDisplacement: {'minDeg'},
    LessItem.hipFlexionDisplacement: {'minIncreaseDeg'},
    LessItem.trunkFlexionDisplacement: {'minIncreaseDeg'},
    LessItem.medialKneeDisplacement: {'medialToleranceHipWidths'},
    LessItem.jointDisplacement: {'softMinSumDeg', 'stiffBelowSumDeg'},
    LessItem.overallImpression: <String>{},
  };

  static bool _setEquals(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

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
  static RuleThreshold get hipInLineMaxDeg => _t(LessItem.hipFlexionIc, 'inLineMaxDeg');
  static RuleThreshold get trunkUprightMaxDeg => _t(LessItem.trunkFlexionIc, 'uprightMaxDeg');
  static RuleThreshold get toeFirstMinDeg => _t(LessItem.anklePlantarFlexionIc, 'toeFirstMinDeg');
  static RuleThreshold get medialKneeTolerance =>
      _t(LessItem.medialKneePositionIc, 'medialToleranceHipWidths');
  static RuleThreshold get trunkLateralIcMaxDeg => _t(LessItem.lateralTrunkFlexionIc, 'maxDeg');
  static RuleThreshold get stanceWideMargin => _t(LessItem.stanceWidthWide, 'marginShoulderWidths');
  static RuleThreshold get stanceNarrowMargin => _t(LessItem.stanceWidthNarrow, 'marginShoulderWidths');
  static RuleThreshold get toeOutMaxDeg => _t(LessItem.footPositionToeOut, 'maxExternalRotationDeg');
  static RuleThreshold get toeInMaxDeg => _t(LessItem.footPositionToeIn, 'maxInternalRotationDeg');
  static RuleThreshold get contactOffsetMaxMs => _t(LessItem.symmetricFootContact, 'maxContactOffsetMs');
  static RuleThreshold get kneeFlexionDisplacementMinDeg => _t(LessItem.kneeFlexionDisplacement, 'minDeg');
  static RuleThreshold get hipMinIncreaseDeg => _t(LessItem.hipFlexionDisplacement, 'minIncreaseDeg');
  static RuleThreshold get trunkMinIncreaseDeg => _t(LessItem.trunkFlexionDisplacement, 'minIncreaseDeg');
  static RuleThreshold get medialKneeDisplacementTolerance =>
      _t(LessItem.medialKneeDisplacement, 'medialToleranceHipWidths');
  static RuleThreshold get jointSoftMinSumDeg => _t(LessItem.jointDisplacement, 'softMinSumDeg');
  static RuleThreshold get jointStiffBelowSumDeg => _t(LessItem.jointDisplacement, 'stiffBelowSumDeg');
}
