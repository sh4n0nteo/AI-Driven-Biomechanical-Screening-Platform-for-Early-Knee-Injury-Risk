/// M5: risk output and confidence.
library;

import 'capture.dart';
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
/// single-view capture and one for weak landmark quality.
ConfidenceBand confidenceFor({
  required double score,
  required CaptureConfig config,
  required double minimumLandmarkConfidence,
}) {
  final margin = (score - decisionThreshold).abs();
  var level = margin >= highConfidenceMargin
      ? 2
      : margin >= moderateConfidenceMargin
      ? 1
      : 0;
  if (config == CaptureConfig.singleViewFrontal) level--;
  if (minimumLandmarkConfidence < fullConfidenceQuality) level--;
  return ConfidenceBand.values[level.clamp(0, 2)];
}

/// Verdict for a calibrated score.
Verdict verdictFor(double score) =>
    score >= decisionThreshold ? Verdict.elevatedPattern : Verdict.noElevatedPattern;
