# D-016 Model inputs: BlazePose kinematics plus the video checklist's own output

- **ID:** D-016
- **Date:** 2026-10-15
- **Status:** ACCEPTED (owner decision 2026-10-15; SV sign-off pending)

Recorded before any feature matrix or model exists.

## What changed
The model's inputs (one row per BlazePose video trial) are:
1. **Kinematic features** from the CP1 feature table, as the app's `FeatureId` enum implements
   it (`app/lib/domain/features.dart`), plus total sagittal displacement, time to KFmax and the
   frontal-plane asymmetries. Every column names the LESS item it feeds or the ACL-loading
   literature it rests on; a column without a justification is excluded.
2. **The video checklist's item results 1–17** (0 / 1 / 2) from the frozen rules (`5aac48c`) on
   the BlazePose adapter (`from_blazepose`), **MISSING encoded as NaN, never 0**.
3. **The video checklist total** (measurable-only, D-014 §7) and the **count of measured items**.

Encoding rules:
- **Source.** Every input column is computed from BlazePose landmarks on the video's own clock
  (`source = "blazepose"`). Nothing from mocap, force plates or the D-011 clock offsets. A test
  fails loudly otherwise (CLAUDE.md rule 9, D-001).
- **NaN, not 0.** XGBoost learns a default branch for missing values; 0 would claim "no error
  observed". Ridge (D-017) imputes medians fitted on the training fold only.
- **Laterality.** two_view sees sagittal angles on the lateral camera's near leg only, which is
  the right leg for 8 of 9 subjects (D-005). Anatomical L / R sagittal columns would make "left
  leg present" identify subject 7. So:
  - sagittal per-leg features use the D-014 §2 one-leg aggregation (the same value the item's rule
    uses: worst for knee flexion at IC, mean for hip and knee displacement);
  - frontal per-leg features (both legs from the frontal camera) are encoded as **worse leg** plus
    **|L − R|**, so no column depends on which anatomical side was measured.
- **Keys, never inputs:** subject_id, trial_id, trial_variant (bilateral / asymmetric), view,
  included. The trial variant is a scripted task condition, not something the app would know.
- **single_view** uses the same columns. Items 1–4 and 12–14, 16 and the raw features behind
  them are NaN (D-013, D-014 §4 primary).

## Why
- **Trees approximate sums poorly.** The checklist total is an additive score over 17 items; a
  depth-2 tree ensemble on ~33 training rows would have to rebuild that sum from the raw angles.
  Giving it the checklist's own output lets the model start from the baseline and learn
  corrections (video measurement error, e.g. the +2.6-point two_view bias) and combinations on
  top.
- **Not circular.** The labels are the same rules on **mocap** kinematics (D-001); the inputs are
  the rules on **BlazePose** kinematics. Model A (D-017) measures exactly how far apart those
  two are.

## What it invalidates
CP1 Table 3.8 feature list: additions only (checklist items, checklist total, item count,
total sagittal displacement, time to KFmax, |L − R| asymmetries, worse-leg encoding).

## Thesis sections to update
Ch3 feature table (Table 3.8) and feature-encoding paragraph (NaN, laterality); Ch3 modelling.

## SV sign-off date
