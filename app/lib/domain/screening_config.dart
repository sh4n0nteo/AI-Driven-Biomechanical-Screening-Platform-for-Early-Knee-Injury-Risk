/// Screening configuration constants shared by the domain, UI and tests.
///
/// Single source of truth: no other file may hard-code these values.
library;

/// LESS cut-off. A trial is flagged when its LESS score is >= this value.
///
/// PUBLISHED: Padua et al. (2015), J Athl Train, elite-youth soccer cohort.
/// Mirrors `LESS_THRESHOLD` in `ml/src/aclscreen/config.py`; keep both in sync.
const int lessThreshold = 5;
const LessCitation lessThresholdCitation = LessCitation.padua2015;

/// Alternative cut-offs reported on the Methodology page as a sensitivity
/// analysis only. Never used to decide a verdict.
const List<int> lessSensitivityThresholds = [4, 6];

/// LESS is an error count: 15 items scored 0/1 plus items 16 (joint
/// displacement) and 17 (overall impression) scored 0/1/2, so 0..19.
const int lessItemCount = 17;
const int lessMaxScore = 19;

/// The one comparison used for the LESS flag. Always `>=`.
bool lessScoreIsFlagged(int score) => score >= lessThreshold;

// -----------------------------------------------------------------------------
// M1: video input validation
// -----------------------------------------------------------------------------

/// Accepted containers (MIME types) for uploaded clips.
const Set<String> acceptedVideoMimeTypes = {'video/mp4', 'video/quicktime', 'video/webm'};

/// A DVJ trial (box drop, landing, rebound) fits in a few seconds; much longer
/// clips usually contain set-up footage that confuses event detection.
const double minClipSeconds = 1.5;
const double maxClipSeconds = 12;

/// Shortest image side in pixels. Below this, knee and ankle landmarks are too
/// few pixels apart for stable angles.
const int minShortSidePx = 480;

/// Initial contact lasts a few frames; 60 fps is recommended, 30 is the floor.
const double recommendedFps = 60;
const double minFps = 30;

// -----------------------------------------------------------------------------
// M2: landmark quality gate (FR10)
// -----------------------------------------------------------------------------

/// A landmark below this visibility is treated as unreliable.
const double landmarkConfidenceGate = 0.5;

/// A joint group fails the gate when it stays below [landmarkConfidenceGate]
/// for at least this many consecutive frames (100 ms at 60 fps).
const int gateMinConsecutiveFrames = 6;

// -----------------------------------------------------------------------------
// M3: landing event detection
// -----------------------------------------------------------------------------

/// Ankle within this fraction of image height of its lowest point = on ground.
const double groundToleranceFraction = 0.006;

/// The foot must first be at least this far (fraction of image height) above
/// the ground for a landing to count (it must come from the box).
const double minDropHeightFraction = 0.04;

/// Peak knee flexion is searched for within this window after contact.
const double kfmaxSearchSeconds = 0.4;

// -----------------------------------------------------------------------------
// LESS item rules (the rule-based checklist)
// -----------------------------------------------------------------------------
//
// These rules score the 17 items from kinematics. The same rules applied to
// marker-based kinematics produce the reference labels (decision D-001), and
// applied to the video features they are the rule-based baseline the
// classifier is compared against. Every item threshold lives here and nowhere
// else, tagged with where it comes from.

/// Publications cited for LESS thresholds. Display text is in strings.dart.
enum LessCitation {
  /// Padua et al. (2009), the LESS item definitions.
  padua2009,

  /// Padua et al. (2015), the LESS >= 5 cut-off.
  padua2015,
}

/// Where a threshold comes from.
enum ThresholdSource {
  /// A numeric criterion stated in the cited LESS publication.
  published,

  /// An operational choice for an item LESS defines visually ("trunk is
  /// flexed", "knees over midfoot"). To be recalibrated on expert item-level
  /// scores if they become available.
  provisional,
}

class RuleThreshold {
  const RuleThreshold.published(this.value, this.citation) : source = ThresholdSource.published;

  const RuleThreshold.provisional(this.value) : source = ThresholdSource.provisional, citation = null;

  final double value;
  final ThresholdSource source;
  final LessCitation? citation;
}

abstract final class LessRules {
  /// Item 1: error when knee flexion at initial contact is below this (deg).
  static const kneeFlexionIcMinDeg = RuleThreshold.published(30, LessCitation.padua2009);

  /// Item 2: error when hip flexion at initial contact is below this (deg).
  static const hipFlexionIcMinDeg = RuleThreshold.provisional(30);

  /// Item 3: error when trunk flexion at initial contact is below this (deg).
  static const trunkFlexionIcMinDeg = RuleThreshold.provisional(10);

  /// Item 4: error when the foot is flatter than this at contact (deg of
  /// plantar flexion), i.e. not landing toe to heel.
  static const footAngleIcMinDeg = RuleThreshold.provisional(5);

  /// Item 5: error when the frontal-plane projection angle at initial
  /// contact exceeds this (deg, medial positive), i.e. knee not over midfoot.
  static const fppaIcMaxDeg = RuleThreshold.provisional(8);

  /// Item 6: error when lateral trunk lean at initial contact exceeds this.
  static const trunkLateralIcMaxDeg = RuleThreshold.provisional(7);

  /// Items 7 and 8: stance width in shoulder widths. LESS compares with
  /// shoulder width by eye; the margins either side of 1.0 are operational.
  static const stanceWideMaxRatio = RuleThreshold.provisional(1.4);
  static const stanceNarrowMinRatio = RuleThreshold.provisional(0.9);

  /// Items 9 and 10: error when the foot is rotated in or out by more than
  /// this (deg).
  static const toeInMaxDeg = RuleThreshold.published(30, LessCitation.padua2009);
  static const toeOutMaxDeg = RuleThreshold.published(30, LessCitation.padua2009);

  /// Item 11: error when the feet land more than this far apart in time (ms).
  static const contactOffsetMaxMs = RuleThreshold.provisional(20);

  /// Item 12: error when knee flexion displacement is below this (deg).
  static const kneeFlexionDisplacementMinDeg = RuleThreshold.published(45, LessCitation.padua2009);

  /// Item 13: error when hip flexion at peak knee flexion is below this.
  static const hipFlexionAtPeakMinDeg = RuleThreshold.provisional(60);

  /// Item 14: error when trunk flexion at peak knee flexion is below this.
  static const trunkFlexionAtPeakMinDeg = RuleThreshold.provisional(25);

  /// Item 15: error when the projection angle increases by more than this
  /// from initial contact to peak flexion (deg).
  static const valgusDisplacementMaxDeg = RuleThreshold.provisional(6);

  /// Item 16, joint displacement, approximated as a 0-2 band on peak knee
  /// flexion: at or above [softLandingMinDeg] is soft (0), below
  /// [stiffLandingMaxDeg] is stiff (2), between is average (1).
  static const softLandingMinDeg = RuleThreshold.provisional(85);
  static const stiffLandingMaxDeg = RuleThreshold.provisional(60);

  /// Item 17, overall impression, approximated from the number of items
  /// 1-16 flagged: at or above [overallPoorMinFlags] is poor (2), at or
  /// above [overallAverageMinFlags] is average (1), otherwise excellent (0).
  static const overallAverageMinFlags = RuleThreshold.provisional(2);
  static const overallPoorMinFlags = RuleThreshold.provisional(5);
}

// -----------------------------------------------------------------------------
// M5: risk output
// -----------------------------------------------------------------------------

/// Calibrated score at or above which the classifier flags the landing.
///
/// The classifier's cut-off is selected on validation data to maximise
/// recall at a minimum precision. The demo model has no validation set, so
/// this value is a placeholder until the trained model ships its own.
const double decisionThreshold = 0.5;

/// Distance of the calibrated score from [decisionThreshold] for each
/// confidence band, before downgrades for single-view capture or quality.
const double highConfidenceMargin = 0.3;
const double moderateConfidenceMargin = 0.15;

/// Minimum landing-window landmark confidence that does not cost a band.
const double fullConfidenceQuality = 0.85;

// -----------------------------------------------------------------------------
// Provenance
// -----------------------------------------------------------------------------

const String rulesVersion = 'less-rules 0.2';

/// App build shown in the footer and on reports.
const String appVersion = '0.3.0';
