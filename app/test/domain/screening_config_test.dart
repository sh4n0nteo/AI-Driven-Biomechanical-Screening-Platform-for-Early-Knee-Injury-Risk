import 'package:acl_screening/domain/screening_config.dart';
import 'package:acl_screening/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LESS threshold (Padua et al., 2015)', () {
    test('cut-off is 5 and mirrors ml/src/aclscreen/config.py', () {
      expect(lessThreshold, 5);
    });

    test('a score of exactly 5 is flagged', () {
      expect(lessScoreIsFlagged(5), isTrue);
    });

    test('a score of 4 is not flagged', () {
      expect(lessScoreIsFlagged(4), isFalse);
    });

    test('bounds: 0 is not flagged, the maximum (19) is flagged', () {
      expect(lessScoreIsFlagged(0), isFalse);
      expect(lessScoreIsFlagged(lessMaxScore), isTrue);
      expect(lessMaxScore, 19);
    });

    test('sensitivity thresholds are reported only, and bracket the cut-off', () {
      expect(lessSensitivityThresholds, [4, 6]);
      expect(lessSensitivityThresholds.first, lessThreshold - 1);
      expect(lessSensitivityThresholds.last, lessThreshold + 1);
    });

    test('UI copy is derived from the constant', () {
      expect(S.stateBelow, 'Below the cut-off (5)');
      expect(S.stateInconclusive, 'Inconclusive: range crosses the cut-off (5)');
      expect(S.stateAbove, 'Above the cut-off (5)');
      // Inconclusive names the end of the range that crosses the cut-off, on both sides of it.
      expect(
        S.stateInconclusiveBody('3.2', '1.1', '6.0', 5),
        contains('below the cut-off, but the lab value could be as high as 6.0'),
      );
      expect(
        S.stateInconclusiveBody('5.6', '3.2', '8.1', 5),
        contains('at or above the cut-off, but the lab value could be as low as 3.2'),
      );
      expect(S.lessCutoffCitation, contains('$lessThreshold'));
      expect(S.lessItems, hasLength(lessItemCount));
    });
  });
}
