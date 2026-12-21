import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
