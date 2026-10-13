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

void main() {
  group('threshold provenance', () {
    test('items 1, 9, 10 and 12 use published criteria (Padua et al., 2009)', () {
      final published = LessItem.values
          .where((i) => i.source == LessItemSource.published)
          .map((i) => i.number);
      expect(published, [1, 9, 10, 12]);
      for (final i in LessItem.values.where((i) => i.source == LessItemSource.published)) {
        expect(i.citation, LessCitation.padua2009);
      }
    });

    test('published values match the LESS definitions', () {
      expect(LessRules.kneeFlexionIcMinDeg.value, 30);
      expect(LessRules.toeInMaxDeg.value, 30);
      expect(LessRules.toeOutMaxDeg.value, 30);
      expect(LessRules.kneeFlexionDisplacementMinDeg.value, 45);
      expect(lessThresholdCitation, LessCitation.padua2015);
    });

    test('items 16 and 17 are approximated; every other item is provisional', () {
      final approximated = LessItem.values.where((i) => i.source == LessItemSource.approximated);
      expect(approximated.map((i) => i.number), [16, 17]);
      final provisional = LessItem.values.where((i) => i.source == LessItemSource.provisional);
      expect(provisional.map((i) => i.number), [2, 3, 4, 5, 6, 7, 8, 11, 13, 14, 15]);
      for (final i in provisional) {
        expect(i.citation, isNull);
      }
    });
  });

  group('item rules', () {
    LessItemState toeIn(double progression) => _score({
      FeatureId.footProgressionLeft: progression,
      FeatureId.footProgressionRight: 5,
    }).of(LessItem.footPositionToeIn).state;

    test('toe-in is an error only beyond 30 degrees of internal rotation', () {
      expect(toeIn(-29), LessItemState.notFlagged);
      expect(toeIn(-30), LessItemState.notFlagged);
      expect(toeIn(-31), LessItemState.flagged);
    });

    test('knee flexion at contact below 30 degrees is an error', () {
      LessItemState at(double deg) => _score({
        FeatureId.kneeFlexionIcLeft: deg,
        FeatureId.kneeFlexionIcRight: 60,
      }).of(LessItem.kneeFlexionIc).state;
      expect(at(29.9), LessItemState.flagged);
      expect(at(30), LessItemState.notFlagged);
    });

    test('item 17 is derived from the number of items 1-16 flagged', () {
      int overallFor(Map<FeatureId, double> values) => _score(values).of(LessItem.overallImpression).points;
      // One flag (knee flexion at contact): excellent.
      expect(overallFor({FeatureId.kneeFlexionIcLeft: 10, FeatureId.kneeFlexionIcRight: 10}), 0);
      // Two flags: average.
      expect(
        overallFor({
          FeatureId.kneeFlexionIcLeft: 10,
          FeatureId.kneeFlexionIcRight: 10,
          FeatureId.trunkLateralIc: 20,
        }),
        1,
      );
      // Five flags: poor.
      expect(
        overallFor({
          FeatureId.kneeFlexionIcLeft: 10,
          FeatureId.kneeFlexionIcRight: 10,
          FeatureId.trunkLateralIc: 20,
          FeatureId.hipFlexionIc: 5,
          FeatureId.trunkFlexionIc: 0,
          FeatureId.contactOffset: 60,
        }),
        2,
      );
    });

    test('item 17 is marked estimated when other items are not measurable', () {
      final r = _score({FeatureId.kneeFlexionIcLeft: 10, FeatureId.kneeFlexionIcRight: 10});
      expect(r.of(LessItem.overallImpression).basis, MeasurementBasis.estimated);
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
