/// Screening configuration constants shared by the domain, UI and tests.
///
/// Single source of truth: no other file may hard-code these values.
library;

/// LESS cut-off. A trial is flagged when its LESS score is >= this value.
///
/// Source: Padua et al. (2015), J Athl Train, elite-youth soccer cohort.
/// Mirrors `LESS_THRESHOLD` in `ml/src/aclscreen/config.py`; keep both in sync.
const int lessThreshold = 5;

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
// M5: risk output
// -----------------------------------------------------------------------------

/// Calibrated score at or above which the landing is flagged.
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

const String rulesVersion = 'less-rules 0.1';

/// App build shown in the footer and on reports.
const String appVersion = '0.3.0';
