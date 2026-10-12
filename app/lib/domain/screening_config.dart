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
