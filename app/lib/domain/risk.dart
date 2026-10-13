/// M5: risk output and confidence.
library;

import 'capture.dart';
import 'less.dart';
import 'screening_config.dart';

/// The screening outcome. Never a statement about injury: it reports whether
/// the landing shows the pattern the screen looks for.
enum Verdict { elevatedPattern, noElevatedPattern, unableToAssess }

enum ConfidenceBand { low, moderate, high }

class RiskOutput {
  const RiskOutput({
    required this.verdict,
    required this.score,
    required this.logit,
    required this.band,
    this.threshold = decisionThreshold,
  });

  const RiskOutput.unableToAssess()
    : verdict = Verdict.unableToAssess,
      score = null,
      logit = null,
      band = null,
      threshold = decisionThreshold;

  final Verdict verdict;

  /// Calibrated score, 0..1; null when unable to assess.
  final double? score;

  /// Model output in logit space; what the SHAP attributions sum to.
  final double? logit;
  final ConfidenceBand? band;
  final double threshold;
}

/// Confidence from the score's distance to the threshold, reduced one band for
/// single-view capture and one for weak landmark quality. When the classifier
/// and the rule-based LESS checklist disagree, the band is capped at moderate:
/// a cap, not a blend, because there is no principled way to average a
/// calibrated score with a rule count.
ConfidenceBand confidenceFor({
  required double score,
  required CaptureConfig config,
  required double minimumLandmarkConfidence,
  bool checklistAgrees = true,
}) {
  final margin = (score - decisionThreshold).abs();
  var level = margin >= highConfidenceMargin
      ? 2
      : margin >= moderateConfidenceMargin
      ? 1
      : 0;
  if (config == CaptureConfig.singleViewFrontal) level--;
  if (minimumLandmarkConfidence < fullConfidenceQuality) level--;
  if (!checklistAgrees && level > ConfidenceBand.moderate.index) level = ConfidenceBand.moderate.index;
  return ConfidenceBand.values[level.clamp(0, 2)];
}

/// Verdict for a calibrated score.
Verdict verdictFor(double score) =>
    score >= decisionThreshold ? Verdict.elevatedPattern : Verdict.noElevatedPattern;

/// Whether the classifier's verdict and the rule-based LESS checklist
/// (score >= [lessThreshold]) point the same way. A trial that could not be
/// assessed has nothing to disagree about.
bool checklistAgrees(Verdict verdict, LessResult less) =>
    verdict == Verdict.unableToAssess || (verdict == Verdict.elevatedPattern) == less.flagged;
