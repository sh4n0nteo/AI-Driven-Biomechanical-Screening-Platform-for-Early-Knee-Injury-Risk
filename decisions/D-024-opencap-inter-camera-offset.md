# D-024 OpenCap's two cameras are not on one frame axis: what follows

- **ID:** D-024
- **Date:** 2026-10-18
- **Status:** PROPOSED (for the owner; nothing below has been applied)

Recorded after the D-023 shift test failed its pre-registered criterion
(`ml/spikes/2026-10-17-two-view-sync/README.md`). D-023 requires the change it proposes to be a
new decision. This file is written **after** the results were seen, so nothing in it counts as
pre-registered.

## What was found
- OpenCap's frontal (Cam2) and most-lateral cameras are offset from each other by a per-trial
  amount: −10 … +10 frames, and |offset| ≥ 2 frames in 36 of the 48 trials whose lag resolves.
- Two independent estimators agree to within one frame in 46 / 48 trials (Pearson r = 0.996):
  - the app's sync at k = 0;
  - D-011's per-camera alignment to the mocap-clock keypoints.
- D-011 treated the offset as one per trial. It is per camera. Pooling both cameras' tracks is
  the likely reason D-011 left 37 trials `OFFSET_UNRESOLVED`.

## What it affects (reported; nothing is fixed here)
1. **D-023's criterion.** Its truth ("OpenCap's axis") is wrong in 36 trials. Against that
   truth the sync scores 14.2 % exact (FAIL). Against its own k = 0 lag it is exact for every
   shift up to ±30.
2. **Model v1 / v1b / the shipped D (D-022) inputs.** Every two_view row reads lateral sagittal
   angles at the frontal camera's IC and KFmax frame, on OpenCap's index. That is 33–167 ms
   away from the frontal instant in 36 of the 48 resolvable trials. The labels (mocap) are unaffected. The
   reported errors (MAE, limits of agreement) were measured on these same misaligned rows, so
   they describe that pipeline. Whether aligned inputs would do better or worse is unknown.
3. **D-011.** Its per-trial offset, and its 17 usable trials, mix two cameras with different
   clocks.

## Proposed (owner decides each)
- **A. Re-score the D-023 shift test against a corrected truth.** Truth = k + the D-011
  per-camera offset difference (L_frontal − L_lateral, rounded), on trials where both cameras'
  D-011 track lags are tight (per-camera IQR ≤ 1). Same thresholds as D-023 e. The criterion is
  fixed before the re-score, but labelled post hoc in every report: the D-011 values were seen
  in this spike.
- **B. Real-recording check.** One two-phone recording (two people, a clapper at the start),
  scored before use. This is the only truth independent of OpenCap.
- **C. Training data.**
  - Rebuild the two_view features with the lateral camera aligned, using the app's sync, which
    is exactly what the app does at run time.
  - Re-run the frozen v1b protocol as a new model version (v1c).
  - This changes Python (`two_view` would need an aligned lateral) and the shipped artefact, so
    it needs its own decision and session.
  - Until then the app ships v1b D, trained on misaligned rows, and the thesis states this.
- **D. D-011 per camera.** Re-estimate the clock offset per camera (one IQR per camera) and
  re-run its validation gate. That is a separate ml session.

## Why
CLAUDE.md rule 8: bad results get reported, not fixed. The shift test did what it was built
for: it found that the reference everyone assumed (one frame axis) doesn't hold. A failing
criterion is also how this surfaced. The responses differ in cost (A cheap; C a new model) and
need the owner's choice.

## What it invalidates
- The premise in D-005, D-009 and the T13a / P6 / v1b spikes that the OpenCap cameras share a
  frame axis.
- D-011's "one offset per trial".
- Nothing yet in what the app shows. The mock still serves results, and the provider swap
  hasn't happened.

## Thesis sections to update
Ch3 dataset (synchronisation: per camera, not per trial); Ch4 (the shift test, the inter-camera
offset finding, and its effect on the two_view inputs); Ch5 limitations.

## SV sign-off date

## Owner's choice (2026-10-18)
Order: **D → A → C** (C in a later session); B deferred. D and A are pre-registered in
[D-025](D-025-per-camera-clock-offsets.md). Status stays PROPOSED.
