import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

const _events = LandingEvents(
  left: SideEvents(icFrame: 40, kfmaxFrame: 60),
  right: SideEvents(icFrame: 40, kfmaxFrame: 60),
  fps: 60,
);

/// Scores a feature vector that holds only the given features, so every
/// other item is not measurable.
LessResult _score(Map<FeatureId, double> values) => scoreLess(
  FeatureVector({for (final e in values.entries) e.key: FeatureValue(e.value, MeasurementBasis.measured)}),
  _events,
);

/// A complete, error-free two-view landing; tests change one thing at a time.
Map<FeatureId, double> _clean() => {
  FeatureId.kneeFlexionIcLeft: 40,
  FeatureId.kneeFlexionIcRight: 40,
  FeatureId.hipFlexionIc: 40,
  FeatureId.trunkFlexionIc: 20,
  FeatureId.footAngleIcLeft: 20,
  FeatureId.footAngleIcRight: 20,
  FeatureId.kneeMedialOffsetIc: 0,
  FeatureId.kneeMedialOffsetMax: 0,
  FeatureId.trunkLateralIc: 0,
  FeatureId.stanceWidthIc: 1,
  FeatureId.footProgressionLeft: 5,
  FeatureId.footProgressionRight: 5,
  FeatureId.contactOffset: 0,
  FeatureId.kneeFlexionDisplacement: 60,
  FeatureId.hipFlexionAtPeak: 90,
  FeatureId.trunkFlexionAtPeak: 45,
};

List<int> _flags(LessResult r) => [
  for (final i in r.items)
    if (i.points > 0) i.item.number,
];

void main() {
  group('rule table (Padua et al., 2015, Table 1)', () {
    test('item numbering', () {
      expect(LessItem.medialKneePositionIc.number, 5);
      expect(LessItem.footPositionToeOut.number, 9);
      expect(LessItem.footPositionToeIn.number, 10);
      expect(LessItem.hipFlexionDisplacement.number, 13);
      expect(LessItem.trunkFlexionDisplacement.number, 14);
      expect(LessItem.medialKneeDisplacement.number, 15);
      expect(LessItem.jointDisplacement.number, 16);
      expect([for (final i in LessItem.values) i.maxPoints], [...List.filled(15, 1), 2, 2]);
      expect(lessMaxScore, 19);
    });

    test('status of every item matches the table', () {
      List<int> withTag(LessItemSource s) => [
        for (final i in LessItem.values)
          if (i.source == s) i.number,
      ];
      expect(withTag(LessItemSource.published), [1, 9, 10, 12, 13, 14]);
      expect(withTag(LessItemSource.provisional), [2, 3, 4, 5, 6, 7, 8, 11, 15, 16]);
      expect(withTag(LessItemSource.operationalised), [17]);
      expect(LessItem.medialKneePositionIc.basis, LessRuleBasis.definitionTolerance);
      expect(LessItem.medialKneeDisplacement.basis, LessRuleBasis.definitionTolerance);
      expect(LessItem.stanceWidthWide.basis, LessRuleBasis.definitionMargin);
      expect(LessItem.hipFlexionDisplacement.basis, LessRuleBasis.definition);
      expect(LessItem.jointDisplacement.basis, LessRuleBasis.bands);
    });

    test('published values and the cut-off', () {
      expect(LessRules.kneeFlexionIcMinDeg.value, 30);
      expect(LessRules.toeOutMaxDeg.value, 30);
      expect(LessRules.toeInMaxDeg.value, 30);
      expect(LessRules.kneeFlexionDisplacementMinDeg.value, 45);
      expect(lessThreshold, 5);
      expect(lessThresholdCitation, LessCitation.padua2015);
      expect(lessSensitivityThresholds, [4, 6]);
    });

    test('items 5 and 15 share one tolerance, in hip widths', () {
      expect(LessRules.medialKneeTolerance.value, LessRules.medialKneeDisplacementTolerance.value);
      expect(LessRules.medialKneeTolerance.source, ThresholdSource.provisional);
      expect(LessRules.current.lengthNormaliser, LengthNormaliser.hipWidth);
    });
  });

  group('item rules', () {
    test('a clean landing scores 0', () => expect(_score(_clean()).score, 0));

    test('1: knee flexion at contact below 30 degrees', () {
      expect(_flags(_score({..._clean(), FeatureId.kneeFlexionIcLeft: 29.9})), [1]);
      expect(_flags(_score({..._clean(), FeatureId.kneeFlexionIcLeft: 30})), isEmpty);
    });

    test('5 and 15: knee medial to the hip-midfoot line beyond the tolerance', () {
      final t = LessRules.medialKneeTolerance.value;
      expect(
        _flags(_score({..._clean(), FeatureId.kneeMedialOffsetIc: t, FeatureId.kneeMedialOffsetMax: t})),
        isEmpty,
      );
      // At contact and at maximum excursion: items 5 and 15, and 15 makes item 17 = 2.
      final both = _score({
        ..._clean(),
        FeatureId.kneeMedialOffsetIc: t + 0.01,
        FeatureId.kneeMedialOffsetMax: t + 0.02,
      });
      expect(_flags(both), [5, 15, 17]);
      expect(both.score, 4);
      // Only at maximum excursion.
      expect(_flags(_score({..._clean(), FeatureId.kneeMedialOffsetMax: t + 0.01})), [15, 17]);
    });

    test('7 and 8: stance width beyond the margin either side of shoulder width', () {
      final wide = 1 + LessRules.stanceWideMargin.value;
      final narrow = 1 - LessRules.stanceNarrowMargin.value;
      expect(_flags(_score({..._clean(), FeatureId.stanceWidthIc: wide + 0.01})), [7]);
      expect(_flags(_score({..._clean(), FeatureId.stanceWidthIc: wide})), isEmpty);
      expect(_flags(_score({..._clean(), FeatureId.stanceWidthIc: narrow - 0.01})), [8]);
    });

    test('9 and 10: foot rotated out or in by more than 30 degrees', () {
      expect(_flags(_score({..._clean(), FeatureId.footProgressionLeft: 31})), [9, 17]);
      expect(_flags(_score({..._clean(), FeatureId.footProgressionLeft: 30})), isEmpty);
      expect(_flags(_score({..._clean(), FeatureId.footProgressionRight: -31})), [10, 17]);
      expect(_flags(_score({..._clean(), FeatureId.footProgressionRight: -30})), isEmpty);
    });

    test('11: contact timing beyond the tolerance, or different foot-strike patterns', () {
      final tol = LessRules.contactOffsetMaxMs.value;
      expect(_flags(_score({..._clean(), FeatureId.contactOffset: tol + 1})), [11]);
      expect(_flags(_score({..._clean(), FeatureId.contactOffset: tol})), isEmpty);
      // Left toe-first, right flat: patterns differ (and item 4 flags the flat foot).
      expect(_flags(_score({..._clean(), FeatureId.footAngleIcRight: 0})), [4, 11]);
    });

    test('13 and 14: hip or trunk flexion at peak not greater than at contact', () {
      expect(_flags(_score({..._clean(), FeatureId.hipFlexionAtPeak: 40})), contains(13));
      expect(_flags(_score({..._clean(), FeatureId.hipFlexionAtPeak: 40.5})), isNot(contains(13)));
      expect(_flags(_score({..._clean(), FeatureId.trunkFlexionAtPeak: 19})), contains(14));
    });

    test('16: summed trunk, hip and knee displacement in bands', () {
      int points(double knee) => _score({
        ..._clean(),
        FeatureId.kneeFlexionDisplacement: knee,
      }).of(LessItem.jointDisplacement).points;
      // Clean landing: trunk 25 + hip 50 = 75 before the knee.
      expect(points(LessRules.jointSoftMinSumDeg.value - 75), 0);
      expect(points(LessRules.jointSoftMinSumDeg.value - 75.1), 1);
      expect(points(LessRules.jointStiffBelowSumDeg.value - 75), 1);
      expect(points(LessRules.jointStiffBelowSumDeg.value - 75.1), 2);
      final r = _score({FeatureId.kneeFlexionDisplacement: 60});
      expect(r.of(LessItem.jointDisplacement).state, LessItemState.notMeasurable);
    });
  });

  group('17: overall impression, from the published definition', () {
    int overall(Map<FeatureId, double> v) => _score(v).of(LessItem.overallImpression).points;
    final stiff = {..._clean(), FeatureId.kneeFlexionDisplacement: 0.0};
    final average = {..._clean(), FeatureId.kneeFlexionDisplacement: 50.0};

    test('0: soft landing and no frontal or transverse error', () => expect(overall(_clean()), 0));
    test('0 is not affected by sagittal errors', () {
      expect(overall({..._clean(), FeatureId.kneeFlexionIcLeft: 10, FeatureId.hipFlexionIc: 10}), 0);
    });
    test('1: a soft landing with a frontal or transverse error', () {
      expect(overall({..._clean(), FeatureId.trunkLateralIc: 20}), 1);
    });
    test('1: an average or stiff landing with no frontal or transverse error', () {
      expect(overall(average), 1);
      expect(overall(stiff), 1);
    });
    test('2: medial knee displacement (item 15), whatever the landing', () {
      expect(overall({..._clean(), FeatureId.kneeMedialOffsetMax: 0.5}), 2);
    });
    test('2: a stiff landing with any frontal or transverse error', () {
      final r = _score({...stiff, FeatureId.footProgressionLeft: 40});
      expect(r.of(LessItem.overallImpression).points, 2);
      // Items 9 (1), 12 (1), 16 (2) and 17 (2).
      expect(_flags(r), [9, 12, 16, 17]);
      expect(r.score, 6);
    });
    test('1: an average landing with a frontal or transverse error other than 15', () {
      expect(overall({...average, FeatureId.trunkLateralIc: 20}), 1);
    });

    test('is scored without item 16 only when item 16 could not change it', () {
      final single = {..._clean()}
        ..remove(FeatureId.hipFlexionAtPeak)
        ..remove(FeatureId.hipFlexionIc);
      expect(_score(single).of(LessItem.overallImpression).state, LessItemState.notMeasurable);
      final withLarge = _score({...single, FeatureId.kneeMedialOffsetMax: 0.5});
      expect(withLarge.of(LessItem.overallImpression).points, 2);
    });
  });

  group('model and checklist agreement', () {
    LessResult lessOf(int score) => LessResult([
      for (final i in LessItem.values)
        LessItemResult(
          item: i,
          state: i.number <= score ? LessItemState.flagged : LessItemState.notFlagged,
          points: i.number <= score ? 1 : 0,
        ),
    ]);

    test('agreement follows the LESS cut-off, not a separate threshold', () {
      expect(checklistAgrees(Verdict.elevatedPattern, lessOf(lessThreshold)), isTrue);
      expect(checklistAgrees(Verdict.elevatedPattern, lessOf(lessThreshold - 1)), isFalse);
      expect(checklistAgrees(Verdict.noElevatedPattern, lessOf(lessThreshold)), isFalse);
      expect(checklistAgrees(Verdict.noElevatedPattern, lessOf(0)), isTrue);
      expect(checklistAgrees(Verdict.unableToAssess, lessOf(lessThreshold)), isTrue);
    });

    test('disagreement caps confidence at moderate and never raises it', () {
      ConfidenceBand band(double score, {required bool agrees}) => confidenceFor(
        score: score,
        config: CaptureConfig.twoView,
        minimumLandmarkConfidence: 0.95,
        checklistAgrees: agrees,
      );
      expect(band(0.95, agrees: true), ConfidenceBand.high);
      expect(band(0.95, agrees: false), ConfidenceBand.moderate);
      expect(band(0.52, agrees: true), ConfidenceBand.low);
      expect(band(0.52, agrees: false), ConfidenceBand.low);
    });
  });
}
