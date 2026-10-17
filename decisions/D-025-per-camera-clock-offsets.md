# D-025 Per-camera video ↔ mocap clock offsets (D-024 option D, then A)

- **ID:** D-025
- **Date:** 2026-10-18
- **Status:** PROPOSED (the owner chose D-024's order D → A → C, B deferred; SV sign-off pending)

Written **after** D-024's finding and after `ml/spikes/2026-10-17-two-view-sync/diagnose_k0.py`
compared the per-camera median lags with the app sync's k = 0 lag (r 0.996, 46 / 48 within one
frame). Not yet computed when this is committed: the per-camera IQRs and statuses, the
validation checks, the P9 re-score, the G0 re-run and the training-data deltas. Everything
below is fixed before any of those runs (`ml/spikes/2026-10-18-per-camera-offsets/`).

A new decision, not an addendum: D-011 is accepted, and its pooled numbers stay on record
unchanged (`clock_offsets.csv`, `synced/`, the "Corrected (D-011)" G0 column).

## What changed

### a) Estimator: D-011, per camera
- **Unchanged from D-011:** tracks (BlazePose ankle, knee, hip, wrist, both sides, image x
  and y, against the HRNet keypoints projected with H2), lag search and parabolic refinement,
  the edge rule (an edge lag is kept and counts toward the spread), the `clock_offset_*`
  constants, offset = median, precision = IQR with the same bands (≤ 1 RESOLVED,
  ≤ 2 `OFFSET_IMPRECISE`, else `OFFSET_UNRESOLVED`).
- **Changed:** the median and IQR are taken over **each camera's 16 tracks** instead of all
  32: L_f for the frontal camera (Cam2) and L_l for the most-lateral camera, each with its
  own IQR and status.
- The per-track lags don't depend on pooling, so they are read from the stored
  `clock_offset_tracks.csv` (2026-10-14, unchanged) and combined with
  `aclscreen.data.opencap_sync.combine`. Nothing is re-estimated.

### b) Outputs per trial
L_f, IQR_f, status_f, L_l, IQR_l, status_l, and the **inter-camera offset
d = L_f − L_l**, in D-023's lag convention: lateral frame j shows the instant of frontal frame
j + d (d > 0: the lateral camera started later). Derivation: D-011 frame i of a camera shows
mocap time (i − L_cam) / fps, so lateral frame j and frontal frame j + L_f − L_l coincide.
Where an integer is needed, d is rounded half-up: round_half_up(d) = floor(d + 0.5), D-011's
frame-lookup rounding.

### c) Use 1: re-scoring the P9 shift test (D-023 e)
- **Label, everywhere it is reported:** "independent reference method, not blind: the k = 0
  agreement (r 0.996) was seen before this was pre-registered". Only D-024 B (a real two-phone
  recording) is a blind test.
- **The truth contains no output of the sync in any form.** It is built from the per-camera
  D-011 offsets and selected by their own per-camera statuses only. No trial is kept or
  dropped by agreement with the sync.
- **Trials:** status_f = status_l = RESOLVED (both per-camera IQR ≤ 1).
- **Truth per case:** k + round_half_up(d).
- **Criterion, unchanged from D-023 e**, over all cases of those trials (9 shifts each):
  1. ≥ 90 % of cases resolved **and** exact (recovered lag = truth); unresolved cases count
     as not exact;
  2. ≤ 1 % of cases resolved but wrong by more than 1 frame.
- **Input:** `shift_cases.csv` as committed in `33e8d0e`. No Dart re-run, no SYNC_* change.
- Every resolved-but-wrong case is listed by trial and shift.
- The pre-registered FAIL stays in D-023, D-024 and the sync spike README.

### d) Validation checks (before any corrected G0 number)
- **Lateral, independent:** L_l vs `sync_lag.csv` `lag_vs_ik` (lateral knee flexion vs IK; no
  HRNet, no plates), over trials with status_l ≠ UNRESOLVED. D-011's gate: Pearson r ≥ 0.90 and
  |median(L_l − lag_vs_ik)| ≤ 1 frame. **If it fails, no two-view row is corrected.**
- **Frontal, partly derived from the sync, not independent:** there is no IK-based frontal lag,
  `lag_vs_keypoints` uses the estimator's own HRNet reference, and force plates would make row 2
  circular. The check is L_f vs `lag_vs_ik` + sync lag(k = 0), over trials with
  status_f ≠ UNRESOLVED and a resolved sync lag: r and median difference reported against
  D-011's thresholds.
  - Per trial, **agrees** = |L_f − (lag_vs_ik + sync lag(k = 0))| ≤ 1 frame.
  - **This check is never used for Use 1.**

### e) Use 2: G0 rows 2–4 with each camera on its own clock
- **One frame axis: the frontal camera's.**
  - The lateral landmarks are moved onto it before anything else: row i = lateral row
    i − round_half_up(d), NaN where the lateral has no such row; lateral gaps move by the same
    amount and uncovered frames are gaps with code `SYNC_NO_OVERLAP` (D-023 c 6).
  - The lateral is preprocessed on its own full clip first (unchanged, D-009).
  - Then everything uses L_f, exactly as D-011 applied the pooled offset: plate time t → frame
    t · fps + L_f; reference sampled at (f − L_f) / fps; every video event (frontal and
    lateral) placed on mocap time (f − L_f) / fps.
  - The rounding of d leaves ≤ 0.5 frame (≤ 8 ms) on the lateral camera. No sub-frame
    resampling of landmarks (new numerics, no oracle).
- **Analysis unchanged from T13b:** same events (LOSO correction, winner rule), A and B points,
  metrics (r, MAE, ICC(2,1), Bland–Altman), waveforms, inclusion rule and G0 thresholds
  (row 2 ≥ 90 % within ±2 frames; row 3 r ≥ 0.80).
- **Trials per row:**
  - row 2 and single_view: status_f ≠ UNRESOLVED;
  - two_view and row 4: status_f ≠ UNRESOLVED and status_l ≠ UNRESOLVED (and the lateral check
    passed).
  - `OFFSET_IMPRECISE` is kept and flagged; results are reported with and without it (D-011).
  - **Row 2 is reported twice:** without the frontal check (all trials above) and with it
    (only trials whose frontal offset agrees, d). The first is the one free of the sync.
- **Side by side** with the pooled D-011 column, with n per row. Pooled outputs are not
  overwritten (`synced_per_camera/`, a new G0 column).
- **Exclusions:** a camera with `OFFSET_UNRESOLVED` is logged to
  `data/manifests/exclusions.csv` with stage `clock_offset_per_camera` and the camera in the
  detail. D-011's `clock_offset` rows stay.

### f) Training-data impact (report only)
Per two-view trial: d in ms, and the change of every `features_v1b` two_view column when the
lateral camera is read at the aligned instant (lateral shifted by the app sync's k = 0 lag,
primary, which is what the app does at run time; by round_half_up(d), secondary). Built with
the same `from_blazepose` + `feature_row` on the browser-CPU landmarks model D was fit on
(GPU rows as a second column; the lags were estimated on GPU landmarks). Sagittal features
ranked by how much they move; model D's top SHAP features marked. **No v1c decision here**
(D-024 C, its own session).

## Why
- D-024 found the offset is per camera. Pooling two cameras with different clocks inflates the
  IQR and mixes two instants in one offset.
- Recomputing from stored track lags keeps the estimator byte-for-byte D-011's; only the
  grouping changes.
- Keeping the sync out of the P9 truth: a truth selected by agreement with the method under
  test biases the re-score toward a pass.
- Putting the lateral camera on the frontal axis mirrors what the app does (D-023 c 6) and what
  `two_view` requires, and keeps IC and the descent on the frontal camera, untouched.

## What it invalidates
- Nothing is overwritten. D-011's pooled offsets, its gate and the "Corrected (D-011)" G0
  column stay as recorded.
- If the per-camera re-run differs, the G0 report carries both.

## Thesis sections to update
Ch3 dataset (synchronisation per camera), Ch3 evaluation (per-camera offsets, the partly derived
frontal check), Ch4 (G0 rows 2–4 per camera, the P9 re-score labelled not blind), Ch5
limitations (no blind test until D-024 B).

## SV sign-off date
(pending)
