import 'package:acl_screening/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

/// Analytic ground truth for the score range and state (D-018). Limits are
/// signed (estimate − reference), so the reference lies in
/// [estimate − upper, estimate − lower].
void main() {
  // Binary-exact limits (multiples of 1/8), so the edges are exact in floating
  // point and "at the cut-off" really is equal to it.
  const limits = AgreementLimits(bias: -0.125, lower: -2.5, upper: 2.25);
  const cutoff = 5;
  const max = 19;
  ScoreEstimate at(double raw, {AgreementLimits l = limits}) =>
      scoreEstimateFor(raw, limits: l, cutoff: cutoff, maxScore: max);

  group('range = [estimate − upper, estimate − lower], clipped to 0..19', () {
    test('asymmetric limits are inverted, not added', () {
      final s = at(3);
      expect(s.estimate, 3);
      expect(s.lower, 0.75); // 3 − 2.25
      expect(s.upper, 5.5); // 3 + 2.5
    });

    test('clipped at both ends of the scale', () {
      expect(at(1).lower, 0);
      expect(at(1).upper, 3.5);
      expect(at(18).upper, max);
      expect(at(-1).estimate, 0);
      expect(at(25).estimate, max);
      expect(at(25).rawEstimate, 25);
    });
  });

  group('upper edge of the range against the cut-off (upper < cutoff = below)', () {
    // upper = estimate + 2.5, so it reaches the cut-off at estimate 2.5.
    test('just below: upper 4.875 < 5 is below the cut-off', () {
      final s = at(2.375);
      expect(s.upper, 4.875);
      expect(s.state, ScoreState.belowCutoff);
    });
    test('at the cut-off: upper 5 is inconclusive', () {
      final s = at(2.5);
      expect(s.upper, 5);
      expect(s.state, ScoreState.inconclusive);
    });
    test('just above: upper 5.125 is inconclusive', () {
      expect(at(2.625).state, ScoreState.inconclusive);
    });
  });

  group('lower edge of the range against the cut-off (lower >= cutoff = above)', () {
    // lower = estimate − 2.25, so it reaches the cut-off at estimate 7.25.
    test('just below: lower 4.875 is inconclusive', () {
      final s = at(7.125);
      expect(s.lower, 4.875);
      expect(s.state, ScoreState.inconclusive);
    });
    test('at the cut-off: lower 5 is above the cut-off', () {
      final s = at(7.25);
      expect(s.lower, 5);
      expect(s.state, ScoreState.aboveCutoff);
    });
    test('just above: lower 5.125 is above the cut-off', () {
      expect(at(7.375).state, ScoreState.aboveCutoff);
    });
  });

  test('the estimate alone never decides: an estimate of 4.9 is inconclusive, not below', () {
    expect(at(4.9).state, ScoreState.inconclusive);
    expect(at(5).state, ScoreState.inconclusive);
  });

  for (final d in PoseDelegate.values) {
    test('with the installed ${d.wire} limits, estimates land where D-018 says', () {
      final l = ModelEval.current.limitsFor(d);
      ScoreEstimate at(double raw) => scoreEstimateFor(raw, limits: l, cutoff: cutoff, maxScore: max);
      // In estimate terms the inconclusive band is [5 + lower, 5 + upper).
      expect(at(5 + l.lower - 0.01).state, ScoreState.belowCutoff);
      expect(at(5 + l.lower + 0.01).state, ScoreState.inconclusive);
      expect(at(5 + l.upper - 0.01).state, ScoreState.inconclusive);
      expect(at(5 + l.upper + 0.01).state, ScoreState.aboveCutoff);
    });
  }

  test('checklist-only and unable-to-assess carry no estimate', () {
    for (final s in const [
      ScoreEstimate.checklistOnly(cutoff: cutoff),
      ScoreEstimate.unableToAssess(cutoff: cutoff),
    ]) {
      expect(s.hasEstimate, isFalse);
      expect(s.lower, isNull);
      expect(s.upper, isNull);
    }
  });
}
