/// Screening configuration constants shared by the domain, UI and tests.
///
/// Single source of truth: no other file may hard-code these values.
library;

import 'less_rules.dart';

// LESS values (cut-off, sensitivity cut-offs, item thresholds and tags) are
// not defined here: they live in shared/less_rules.json and are read through
// LessRules. These getters are the shorthand the rest of the app uses.

/// LESS cut-off. A trial is flagged when its LESS score is >= this value.
/// Published: Padua et al. (2015); see shared/less_rules.json.
int get lessThreshold => LessRules.current.cutoff;
LessCitation get lessThresholdCitation => LessRules.current.cutoffCitation;

/// Alternative cut-offs reported on the Methodology page as a sensitivity
/// analysis only. Never used to decide a verdict.
List<int> get lessSensitivityThresholds => LessRules.current.sensitivityCutoffs;

/// LESS is an error count over 17 items; most score 0/1, items 16 (joint
/// displacement) and 17 (overall impression) score 0/1/2, so 0..19.
const int lessItemCount = 17;
int get lessMaxScore => LessRules.current.items.values.fold(0, (sum, i) => sum + i.maxPoints);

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

/// Version of the installed LESS rule set (from shared/less_rules.json).
String get rulesVersion => LessRules.current.version;

/// App build shown in the footer and on reports.
const String appVersion = '0.3.0';
