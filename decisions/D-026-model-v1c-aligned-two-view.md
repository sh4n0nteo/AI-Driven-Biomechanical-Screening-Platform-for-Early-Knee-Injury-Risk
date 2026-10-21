# D-026 Model v1c: v1b's frozen protocol on camera-aligned two-view rows

- **ID:** D-026
- **Date:** 2026-10-18
- **Status:** ACCEPTED (owner decision 2026-10-18; SV sign-off pending)

Recorded before any v1c lag table, feature matrix, model run or result exists. It is D-024's
option C, which the owner chose (D-024 "Owner's choice": D → A → C). The spike is
`ml/spikes/2026-10-18-model-v1c-aligned/`.

## Why now
OpenCap's frontal and lateral cameras are offset from each other per trial: median +1.15
frames, range −10.3 … +10.8 (D-024, D-025). Every two_view row behind model v1, v1b and the
shipped D (D-022) reads the lateral camera at the frontal camera's frame index, so in most trials
it reads the lateral camera at the wrong instant. D-025 step 5 measured the effect on v1b's rows:
- features read at the frontal IC move a lot (knee flexion at IC: median 14°, 0.67 SD);
- hip flexion at IC (SHAP rank 5) and foot angle at IC (rank 9) move too;
- checklist item 1 and the checklist total change in about half the rows;
- the top two features (hip and knee flexion at KFmax) barely move.

The app aligns the cameras with its own sync (D-023) before `two_view`. So a model trained on
misaligned rows would be served aligned ones.

## What changed

### a) Alignment = the app's own sync, exactly as deployed
- **Lag.** The D-023 c sync lag at k = 0 (the clips as published), in integer frames.
  - It is estimated by the app's own Dart `estimateLag`
    (`app/lib/pipeline/pose/sync.dart`, constants `shared/capture_sync.json`), run unmodified
    through `app/test/pipeline/sync_shift_test.dart`.
  - That harness reads `$ACLSCREEN_DATA_ROOT/processed/pipeline_parity/browser_gpu`. For the
    other sources, a temporary data root whose `browser_gpu` folder is a symlink to that
    source's parity folder is passed in. **No app/ file changes.**
  - Fallback, only if that is impractical: the GPU lag for every source, said so in the README.
- **Each source uses its own lag**, estimated on its own landmarks, as the app would on that
  delegate:
  - browser_cpu: training and CPU evaluation;
  - browser_gpu: GPU evaluation;
  - python: reference only.
  - The GPU lags must reproduce the committed P9 `shift_cases.csv` (asserted).
- **Applying it** (D-023 c 6):
  - each view is preprocessed on its own full clip (gate, fill, filter; unchanged);
  - the lateral table is moved onto the frontal frame axis by the lag
    (`shift_lateral`, `ml/spikes/2026-10-14-kinematics-events/run.py`, already shown equal to
    the app's `alignLateral` to 2.7e-12 in D-025 step 5);
  - the lateral's gaps move with it, and uncovered frames become `SYNC_NO_OVERLAP` gaps.
- **Alignment reaches everything two_view computes:** the features, the video checklist and the
  D-014 §7 inclusion. The inclusion rule is unchanged, so a landing phase touching
  `SYNC_NO_OVERLAP` excludes the trial as `LANDING_SYNC_NO_OVERLAP`, as in the app.
- **Unresolved sync = excluded from two_view**, as the app refuses such a trial ("unable to
  assess", D-023 d). Reason codes `SYNC_TOO_FEW_TRACKS` / `SYNC_LAGS_DISAGREE`. Each one is
  listed in the README and logged to `data/manifests/exclusions.csv` under the new stages
  `features_v1c` (browser_cpu), `features_v1c_gpu` and `features_v1c_python`.
- **Single view is unaffected:** it reads the frontal camera only. It is recomputed by the same
  code only as a check and must equal v1b's single_view matrices byte for byte. Its numbers are
  therefore v1b's.
- **Not the alignment source: the per-camera D-011 offsets (D-025).** The app can't compute
  them, because they need OpenCap's mocap-clock keypoints. They cover fewer trials (both cameras
  usable in 39 of 54, against 48 for the sync), and the frontal camera is RESOLVED in only 6.
  They are reported as a cross-check:
  - sync lag vs round_half_up(d);
  - CPU vs GPU sync lag: exact, within 1 frame, resolved on one delegate only.

### b) Unchanged
- **Labels:** mocap-rule LESS (D-015).
- **Features and encoding:** D-016.
- **Training source:** browser-CPU landmarks (D-020).
- **Protocol (D-017):** the ladder A0, A, A′, B–E, the fixed configs, the metrics, and the
  20 partitions in `ml/spikes/2026-10-15-model-v1/partitions.json`. **They are never redrawn.**
  If an exclusion empties a test fold or removes a subject, that is reported as is.
- **Final-fit rule (D-022 a):** model D fitted once on all included aligned browser-CPU two_view
  rows, with no in-sample metric.
- **Gates before any v1c number:**
  - with the alignment option off, the v1 and v1b matrices rebuild byte for byte;
  - v1b's stored results (`run_models.py` outputs including all 200 permutations, and the GPU
    arm) reproduce exactly.
  - Any difference stops the session.

### c) GPU evaluation and the delegate rule (D-020 addendum, re-applied)
- **Method (unchanged):** v1c's models exactly as trained on browser-CPU features, evaluated on
  GPU-landmark features of the test subjects. Same 20 partitions, same cross-source loop
  (`run_mismatch.evaluate_cross`), no retraining.
- **Rows:** the v1c browser-CPU included set **∩ the trials whose GPU sync resolves**, i.e.
  what the app on the GPU delegate would score. Every trial that differs between the
  CPU-included set and this intersection is listed, with why: resolved on one delegate and not
  the other, or a different inclusion.
- **Rule (re-applied).** GPU stays the default delegate only if **both** hold:
  1. D's unrounded mean MAE on GPU features ≤ round(m, 2) + round(s, 2), where m ± s is D's
     MAE (mean ± SD over the 20 repeats) **on CPU features of the same intersection rows**;
  2. D beats A0 on GPU features (same rows, same folds) in **≥ 15 of 20** repeats.

  The formula is the D-020 addendum's (1.07 + 0.06 = 1.13 there). The CPU reference is taken
  on the intersection so that CPU and GPU are compared on the same rows.
- **Order:**
  1. the CPU reference on the intersection rows is computed first;
  2. the numeric thresholds are committed as an addendum to this file;
  3. only then is any GPU feature matrix built or scored.

  Defining the intersection needs only whether each trial's GPU lag resolves, which is not a
  GPU result.
- **If GPU fails the rule,** this file records that CPU becomes the default delegate. Switching
  it is the app session's job; nothing is applied here.
- **Either way,** the app's displayed range uses D's limits measured on the delegate that
  ships, and the CPU fallback keeps its own limits (D-020 app implementation).
- **Also reported:**
  - D on CPU features over the **full CPU-included set**: the headline v1c result, with the
    permutation test, SHAP, the variant split and per subject;
  - the Bland–Altman limits and checklist bias on each delegate.

### d) Committed in advance: what ships
- **v1c replaces v1b as the shipped model, whatever its numbers.** It is the only model trained
  on what the app computes (aligned rows).
  - If v1c no longer beats A0, or loses significance, that is the finding, and the app shows it.
- **Model v1b's results stay on record, unchanged:**
  - `ml/spikes/2026-10-15-model-v1b-browser/`;
  - `shared/model_v1b_d.json` until the app session replaces it.
- **This session exports to the spike folder only, never to `shared/` or `app/`:**
  - `model_v1c_d.json` + `.sha256`;
  - the MODELS.md row as text;
  - the Python reference outputs;
  - a ready-made `model_v1c_eval.json` in the shape of `shared/model_v1_eval.json`.
  - Installing them is the next, app-side session.
  - The row is not added to `models/MODELS.md` now: the build's `check_hashes` resolves its
    `shared/` rows, and the file isn't in `shared/` yet.

## Why
- **Train/serve parity (D-007).** The app always aligns the cameras before `two_view`. A model
  trained on unaligned rows learns from inputs the app never produces:
  - the IC-instant sagittal angles are off by up to 167 ms;
  - the checklist moves with them.

  Training through the deployment alignment path (same estimator, same constants, same
  per-delegate landmarks) removes that difference instead of estimating it.
- **Why the sync and not the D-011 offsets:** what matters is what the app computes. It runs
  the sync, it can't run D-011, and the sync covers more trials.
- **Re-applying the delegate rule:** GPU was chosen for v1b by a pre-registered rule on v1b's
  numbers. v1c is a new model and alignment uses each delegate's own lag, so the GPU's cost has
  to be measured again by the same rule. The threshold is fixed before any GPU number exists.

## What it invalidates
- **Model v1b / D-022's `shared/model_v1b_d.json` as the shipped model,** and every number in
  `shared/model_v1_eval.json` (replaced in the app session). D-020's "the app ships v1b" and
  D-024 C's "until then the app ships v1b D".
- **The D-020 addendum's outcome** (GPU default) as it applies to the shipped model: re-decided
  by c) above.
- **The premise of v1, v1b and D-022 that two_view rows are on one instant.** Their results stay
  on record as the misaligned-rows results.
- **Possibly the count of included trials at ≥ 5.**
  - The 5 positives are included in v1b.
  - One of them, subject8_DJAsym3 (y = 5), doesn't resolve with the GPU sync (P9).
  - The README states the count on each row set as it is.

## Thesis sections to update
- **Ch3 data:**
  - two_view rows are camera-aligned by the app's sync;
  - sync-unresolved trials are excluded, as the app excludes them;
  - attrition per delegate.
- **Ch3 model:** v1c, the same protocol on aligned rows; the delegate rule re-run.
- **Ch4:**
  - v1b vs v1c side by side;
  - the change in what the model uses;
  - the GPU rule outcome;
  - the ≥ 5 count;
  - the app's range and checklist bias per delegate.
- **Ch5:** no blind test of the sync on real two-phone recordings (D-024 B).

## SV sign-off date

## Addendum 2026-10-18: delegate-rule thresholds (committed before any GPU matrix or number)
Computed by `run_gpu_v1c.py --cpu-only` (`gpu/thresholds.json`,
`gpu/cpu_reference_results.csv`). At this commit no v1c GPU feature matrix has been built,
and no GPU number has been computed.
- **Rows:** the v1c browser-CPU included set has 48 two_view rows. The intersection with the
  GPU-resolved trials has **46 rows, 9 subjects**. Two trials are in the CPU set only:
  - subject11_DJ5: CPU lag −1; GPU sync unresolved, `SYNC_LAGS_DISAGREE`;
  - subject9_DJ1: CPU lag −8; GPU sync unresolved, `SYNC_TOO_FEW_TRACKS`.
- **CPU reference on those 46 rows:** D's MAE is 1.046 ± 0.052, and D beats A0 in 20 / 20
  repeats.
- **Rule thresholds (fixed now):**
  1. D's unrounded mean MAE on GPU features ≤ **1.05 + 0.05 = 1.10**;
  2. D beats A0 on GPU features in **≥ 15 / 20** repeats.

## Outcome (2026-10-18, after the run; `ml/spikes/2026-10-18-model-v1c-aligned/`, `89ff7cf`)
- **v1c (CPU, 48 aligned rows):**
  - D MAE 1.03 ± 0.05 vs A0 1.16 ± 0.02 (−0.14 ± 0.04, 20 / 20);
  - permutation p = 0.035;
  - limits −0.33 [−2.76, +2.11].
  - v1b had 1.07 ± 0.06, p = 0.065, on 51 rows.
- **Like for like** (descriptive, not pre-registered): on the same 48 trials, unaligned D gets
  1.12 (p = 0.124) and aligned D 1.03.
- **Rule: GPU stays the default delegate.**
  - D's GPU MAE 1.0958 ≤ 1.10, and D beats A0 in 19 / 20 repeats.
  - The pass on condition 1 is narrow (0.004).
  - App range on GPU: [estimate − 2.29, estimate + 2.95]. Checklist bias +2.13 two-view,
    −0.19 single view. CPU fallback: [estimate − 2.11, estimate + 2.76], +1.96 / −0.22.
- **Positives:** 4 of the 5 labelled positives are in the v1c rows. subject8_DJAsym3 doesn't
  sync on either delegate.
- **Ready for the app session, in the spike folder (not installed):**
  - `model_v1c_d.json` (+ `.sha256`);
  - `MODELS_row.md`;
  - `model_v1c_eval.json`;
  - the Python reference outputs.

## Amendment 2026-10-20: the delegate rule under the d032 detector (D-032)
The text above is unchanged; this records a later outcome of its rule (section c).
- D-032 changed the event detector. Re-run with the same method, rows, partitions and
  committed thresholds (`ml/spikes/2026-10-20-descent-d032/gpu/README.md`), D's GPU MAE is
  **1.1049 > 1.10**: condition 1 fails, by 0.005, well inside one resampling SD (0.049).
  Condition 2 holds (19 / 20). The d010 outcome above (1.0958, GPU default) is kept as the
  pre-fix result.
- **Applied as written** (owner's pre-commitment, 2026-10-20): **CPU is the default delegate.**
  The app's range uses the CPU limits, −0.33 [−2.76, +2.11] (unchanged by d032); GPU runs only
  when the page address asks for it, with its d032 limits, −0.34 [−3.00, +2.32].
- Cost, known when this rule was set (D-020 addendum): CPU pose inference is 73 ms/frame
  against CP1's < 40 ms/frame target (GPU 15.9), and a 3 s clip takes about 13.4 s end to end.
- Details, including why subject5_DJ1 moves the GPU numbers: D-032 "Outcome".
