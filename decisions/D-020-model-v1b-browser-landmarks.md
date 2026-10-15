# D-020 Model v1b: the frozen v1 protocol on browser-CPU landmarks

- **ID:** D-020
- **Date:** 2026-10-15
- **Status:** ACCEPTED (owner decision 2026-10-15; SV sign-off pending)

Recorded before any v1b feature matrix, model run or result exists.

## Why now
The browser runs PoseLandmarker on exactly the frames and timestamps Python uses (D-019), but its
landmarks differ systematically from Python's. On the CPU delegate the difference is 0.66 px
median and 3.4 px at p95. A video-checklist item changes in 14 of 54 two-view trials, and one
trial's inclusion changes (`ml/spikes/2026-10-15-browser-pose-parity/`). Model v1 was trained
on Python landmarks, so the app would feed it inputs it never saw during training.

## What changed
### Landmark source
- **Training and evaluation inputs** come from browser WASM-CPU landmarks:
  `$ACLSCREEN_DATA_ROOT/interim/browser_landmarks/cpu/`. These are from Chrome 155 on Apple M4,
  with `@mediapipe/tasks-vision` 1.1.0 and the D-019 default delegate. A second run on all 108
  clips (`cpu_repeat`) was bit-identical.
- They are converted, without changing any value, to the Python raw parquet schema in
  `$ACLSCREEN_DATA_ROOT/interim/browser_cpu/landmarks/`. Missing pts 1…k stay as
  `decoded = False` rows, exactly as in `extraction.py`.
- **GPU is not a training source.** CP1 §3.2.1 (System Architecture, inference layer) argues
  for WASM over WebGL *for the classifier*: "WASM avoids driver-dependent numerical and
  availability variance that WebGL has across devices". The same argument applies to the pose
  landmarks once they become model inputs. In addition:
  - D-007 train/serve parity requires the training landmarks to come from the backend the app
    runs;
  - the GPU delegate was further from Python on every measure in the parity spike (P6);
  - a model trained on one GPU's output can't be checked against another vendor's GPU with
    the one machine available here.

### Unchanged
- **Labels:** mocap-rule LESS (D-015).
- **Features:** definitions and encoding (D-016).
- **Protocol (D-017):** the ladder, fixed configurations, `partitions.json` and metrics.
  `partitions.json` is subject-level and drawn once, so it is reused, not redrawn, even
  though subject 2 DJ3 enters the browser two-view set.
- **Preprocessing** and the per-view gate (D-007, D-009).
- **Same code:** the feature matrix is built by the same `build_features.py` with a landmark
  source parameter. The labels spike's `per_view` / `baseline_scores` get a `root` argument
  whose default is the old path. A byte-identical test on the v1 matrices proves that the
  default path is unchanged.
- **Inclusion** (D-014 §7) is recomputed on the browser landmarks with the same code, and every
  difference from v1 is listed. Exclusions go to `data/manifests/exclusions.csv` under stage
  `features_v1b`.

### Two analyses, on the same 20 partitions
- **(a) Cost of the mismatch: what shipping v1 as is would do.** Every v1 configuration
  (A0, A, A′, B–E) is trained on the **Python**-landmark features of the training subjects and
  evaluated on the **browser**-landmark features of the test subjects. Two test-row sets:
  - **primary:** the rows included on browser landmarks (what the app would process);
  - **secondary:** rows included under both sources, which separates the feature shift from the
    inclusion change.
- **(b) Browser-native v1b:** the full ladder trained and tested on browser-CPU features, with:
  - the 200-permutation subject-level test for D;
  - SHAP main effects and pairs (D-017 stability rule);
  - the bilateral vs asymmetric split;
  - single view.
- **Before (a) or (b) runs,** v1's frozen results must reproduce exactly on the Python
  matrices: `results.csv`, `paired.csv`, `shap_main.csv`, `shap_pairs.csv` and
  `permutation.json`. Any difference stops the session.

### Committed in advance: what ships
- **The app ships browser-native D (v1b), whatever its numbers.** It is the only model trained
  on what the app sees. If v1b D no longer beats A0, that is the finding, and the app shows it.
- **Every number in `shared/model_v1_eval.json` comes from v1b**, not just D's limits: A0, A,
  A′, D, the checklist bias, single view and the cohort counts. Otherwise the app would mix
  two models. The file name stays (renaming it needs `app/` edits), and `"version"` becomes
  `"model-v1b"`. Its `source` points to the v1b README.
- **The swap is committed only if `flutter test` stays green without app edits.**
  `app/test/policy/model_eval_parity_test.dart` hard-codes three v1 conclusions:
  `'Single-view D equals the training mean'`, `'| C, D, E | 0 / 0 / 5 in every repeat |'` and
  `modelTrialsAtOrAboveCutoff == 0`.
  - **If the tests go red,** the v1b JSON and the list of failing assertions go into the spike
    folder, and the app **knowingly keeps showing model v1's numbers** until a follow-up app
    session makes the swap. This is recorded in the spike README and in this file's follow-up
    section.
- **Model v1's results stay on record, unchanged** (`ml/spikes/2026-10-15-model-v1/`).

### Information only (not an input to any decision)
- **GPU determinism:** two GPU runs on every clip, compared with each other and with the P6
  GPU run.
- **Other browser engines:** the CPU delegate in Playwright Firefox and Playwright WebKit on
  every clip, compared with Chrome CPU. Playwright WebKit is not identical to Safari. x86 CPUs
  are untested (only an Apple M4 is available), so whether WASM-CPU landmarks are the same on
  other hardware is a stated limitation.

## Outcome of the eval-JSON swap (added 2026-10-16, after the v1b results)
**Not committed. The app knowingly still shows model v1's numbers** until a follow-up app
session makes the swap. With the v1b JSON in `shared/`, `flutter test` failed in 9 tests:
- one is the parity test's hard-coded v1 conclusion, "Single-view D equals the training mean"
  (v1b's single-view D is worse than the mean);
- eight are app tests with v1's ranges and MAE written in as literals.

The v1b JSON and the list of failing tests are in
`ml/spikes/2026-10-15-model-v1b-browser/eval_swap.md` / `model_v1b_eval.json`. Results:
`ml/spikes/2026-10-15-model-v1b-browser/README.md`.

## Follow-up (owed regardless of the outcome)
- **App session:** the app's text still says "model v1": the Methodology title, the
  "Model v1 (this app)" ladder label, the range explanation, and doc comments in
  `model_eval.dart` / `main.dart`. That session also makes the JSON swap if this one couldn't,
  and updates any parity-test assertions that encode v1-specific conclusions.

## What it invalidates
- **Model v1 as the shipped model.** Its numbers in `shared/model_v1_eval.json`, and therefore
  D-018's displayed range, are replaced by v1b's.
- **D-016's implicit assumption** that the training landmarks are Python MediaPipe's output.
  The feature definitions are unchanged; their landmark source is the browser.
- **CP1 §3.2.1's pose-backend wording** (pose on an accelerated backend, WASM as a fallback).
  CPU-only pose, for both training and deployment, is a deviation from CP1.
- **Nothing in v1's record.** Model v1's results remain the Python-landmark result and are
  reported next to v1b.

## Thesis sections to update
- **Ch3 data:** the landmark source for modelling is the browser runtime (WASM-CPU), with the
  parity evidence (P6).
- **Ch3 system architecture (§3.2.1):** CPU-only pose and the reason.
- **Ch3 model:** v1b, the same protocol on browser landmarks, and the cost-of-mismatch analysis.
- **Ch4:** v1 vs v1b side by side; the cost of shipping v1 as is; inclusion changes; GPU and
  engine determinism (information only).

## SV sign-off date

## Addendum 2026-10-16: GPU delegate for model v1b (pre-registered, before any GPU-feature run)
**Question.** What does running the app's pose on the GPU delegate cost model v1b?

**Why ask.**
- GPU is bit-identical run to run (three runs, 108 clips) and 4.6× faster: 15.9 vs 73 ms/frame.
  It meets CP1's 40 ms/frame target and NFR3; CPU doesn't meet the first and only just meets
  the second.
- CPU's portability argument is gone: Playwright Firefox and WebKit CPU differ from Chrome CPU
  by about 0.7 px median, as much as Chrome CPU differs from Python (v1b README).

**Method (fixed now).**
- Model: v1b's D exactly as trained, on browser-CPU features of the training subjects.
- Data: evaluated on GPU-landmark features of the test subjects, on the same 20 partitions.
  - The GPU features come from the P6 Chrome GPU run (`interim/browser_landmarks/gpu`,
    bit-identical to both later GPU runs), through the same `build_features.py` with
    `--source browser_gpu`.
  - **Primary rows:** the browser-CPU included set (the v1b evaluation rows), with their GPU
    features.
  - Any inclusion difference between GPU and CPU landmarks is listed.
- **No retraining, no new model, no config change.** The cross-source fold loop is
  `run_mismatch.evaluate_cross`, which is tested equal to `cv.evaluate`.
- **Gates first:** the v1 and v1b results must reproduce byte for byte before the GPU features
  are built.

**Rule (fixed now).** GPU becomes the default delegate only if **both** hold:
1. D's mean MAE on GPU features is within one resampling SD of v1b's own MAE, i.e.
   **≤ 1.07 + 0.06 = 1.13**. The unrounded GPU mean MAE is compared with 1.13.
2. D still beats A0 (same rows, same folds) in **≥ 15 of 20** repeats.

Otherwise CPU stays. Either way, the app's displayed range uses the Bland–Altman limits
measured on the delegate that ships: v1b's own limits if CPU ships, D's limits on GPU features
if GPU ships.

**Known limitation, outside the rule.** GPU determinism and these numbers come from one Apple
M4 GPU. Other GPUs and drivers are untested, so whether GPU output carries over to other
devices is as open as it is for CPU.

**Outcome (2026-10-16, after the run; `ml/spikes/2026-10-15-model-v1b-browser/gpu/README.md`).**
Both conditions are met:
1. D's MAE on GPU features is **1.066 ≤ 1.13**: 1.07 ± 0.05, against 1.07 ± 0.06 (1.074) on
   CPU features.
2. D beats A0 in **20 / 20** repeats (−0.09 ± 0.05).

**GPU becomes the default delegate.** The model is unchanged: v1b as trained on browser-CPU
features.
- **Displayed range:** GPU's limits −0.16 [−2.69, +2.37], i.e. **[estimate − 2.37,
  estimate + 2.69]**. The ready-made `model_v1b_gpu_eval.json` is in the spike folder
  (`eval_swap.md`).
- **Inputs on GPU vs CPU:** at least one checklist item changes in 15 / 54 two-view trials,
  and subject 2 DJAsym1 would be included on GPU (not in the primary rows).
- **Not measured on GPU features:** the permutation test (p = 0.065 stays the CPU-feature
  figure).
- **Supersedes D-019 c)** (CPU default). The app session switches the delegate and installs
  the GPU JSON. Until then the app runs CPU and shows model v1's numbers.

## App implementation 2026-10-16
**Installed:** `shared/model_v1_eval.json` now holds model v1b (`"version": "model-v1b"`,
same file name). Every block names the README that measured it, with that README's SHA-256:
- the ladder, cohort and single-view numbers come from `gpu/README.md`, the shipped delegate's
  evaluation;
- each delegate's limits and checklist bias come from its own README;
- p = 0.065 comes from the CPU README.

`model_eval_parity_test` checks every number against its README. It hard-codes no result:
where the app states a comparison or a count, the test checks that the text says what the
numbers say.

**Per-delegate limits** (estimate − reference), with the range each one shows:

| Delegate | Limits | Range shown | Checklist bias (two-view / single view) |
|---|---|---|---|
| GPU (default) | −0.16 [−2.69, +2.37] | [estimate − 2.37, estimate + 2.69] | +2.63 / −0.19 |
| CPU (fallback) | −0.14 [−2.70, +2.42] | [estimate − 2.42, estimate + 2.70] | +2.57 / −0.22 |

**Delegate.** `BrowserPoseEstimator` defaults to GPU and falls back to WASM-CPU when:
- the browser has no WebGL2;
- the GPU landmarker fails to start;
- the page address asks for CPU (`?delegate=cpu`).

What happened is recorded on each run as `DelegateChoice` (delegate + fallback reason) and
shown in Runtime details, on the results quality card and on the report.

**The CPU fallback always uses the CPU-measured limits and checklist bias, never GPU's.** The
same holds for demo (mock) runs, which record the browser's delegate and are labelled "demo
data: no pose model ran". Unit-tested: the fallback path, limits selection, and the
CPU-fallback mock run on screen.

**Uploads.** HEVC and AV1 are detected from the MP4/MOV header at upload validation and get a
specific fix. An H.264 .mov (what iPhone "Most Compatible" produces) passes validation, demuxes
(`mov_h264_test`), and decodes in Chrome on both delegates (15 / 15 frames, checked through
`/#/dev/pose`).

**Verification.**
- `flutter analyze`: clean.
- `flutter test`: 277 passed.
- `tool/build_web.sh`: built.
- `network_audit.mjs`: 0 external requests, with the GPU delegate running.
