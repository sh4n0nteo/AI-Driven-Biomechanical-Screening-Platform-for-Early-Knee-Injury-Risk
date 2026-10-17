# D-022 Shipped model artefact: final fit of v1b D, exported as XGBoost JSON, evaluated in Dart

- **ID:** D-022
- **Date:** 2026-10-17
- **Status:** PROPOSED

Recorded before any export or model code exists (T20 part 3).

## What changed
### a) Final fit
- Model D's fixed D-017 configuration (`ladder.fit_xgb`, depth 2, `base_score` = mean of y,
  `random_state` = `GLOBAL_SEED`, `n_jobs` 1) is fitted **once** on all browser-CPU two_view
  included rows (`features_v1b_two_view.parquet`, 51 rows). That is v1b's training source
  (D-020).
- Its performance is the cross-validated estimate already reported: the v1b README, and for the
  default GPU delegate `gpu/README.md` (D MAE 1.07 ± 0.05, limits [−2.69, +2.37], app range
  [estimate − 2.37, estimate + 2.69]; D-020 addendum).
- In-sample metrics of the final fit are never computed or reported: it has seen those rows.
  This is standard practice: CV estimates the procedure; the deployed model is the procedure
  applied to all the data.
- No tuning and no new configuration (CLAUDE.md rule 8).

### b) Format: the booster's own JSON, evaluated in Dart
- `Booster.save_model("*.json")`, xgboost 3.2.0 (`ml/uv.lock`); not the text dump. The
  booster's `feature_names` are set to the 46 columns of `feature_dictionary.csv`, in that
  order, which is the order Dart's `featureRow` emits. Keys and targets never reach the input.
- A pure-Dart tree walker evaluates it:
  - every input is cast to float32 before it is compared with a split condition, as xgboost
    does;
  - `x < condition` goes left, and NaN takes `default_left`;
  - the trees are summed in float32 the way xgboost's CPU predictor does, verified against
    xgboost's own output.
- TreeSHAP is computed in Dart from the same file: exact, path-dependent (Lundberg et al.),
  main effects only. Additivity, base value + Σ attributions = raw score within 1e-5 (D-017
  amendment), is asserted on every call. The estimate is clipped to [0, LESS maximum] **after**
  that check, and the result says when the clip changed the value.
- **Why not ONNX Runtime Web (CP1 §3.2.1, M5):**
  - ONNX tree ensembles expose no leaf paths (D-003), so the trees have to ship for TreeSHAP
    anyway;
  - evaluating the estimate from the same file guarantees the explanation adds up to the exact
    number shown;
  - it drops a multi-MB WASM runtime and a dependency;
  - CP1's argument for WASM over WebGL for the classifier (no driver-dependent numerics) still
    holds, because the Dart code runs on the CPU.

### c) Location
- `shared/model_v1b_d.json`, plus `shared/model_v1b_d.json.sha256`. Dart has no SHA-256 in its
  SDK, and the app takes no new runtime dependency, so the hash ships beside the file and tests
  check it.
- It reaches the app through the existing `app/assets/shared` symlink. It is added to
  `pubspec.yaml` at the provider swap, not before.
- `shared/` now also holds the shipped model artefact, not only thresholds and constants. The
  CLAUDE.md repo map says so.
- `models/` is not used: it is gitignored for downloaded binaries, while this file is text,
  small, and must be committed for the app to build.
- Its SHA-256, xgboost version, training-row count and training source are recorded in
  `models/MODELS.md` and in the JSON's `learner.attributes`.
- **Data terms (OPEN ITEM for the owner, not confirmed):**
  - With `tree_method` hist, the split thresholds are quantile cut points taken from the
    training feature values. So the shipped JSON embeds derived kinematic values computed from
    OpenCap participants' videos. They are aggregate per-feature cut points, not per-trial
    records, but some are participants' actual feature values.
  - Whether the OpenCap LabValidation data's licence or SimTK terms permit redistributing a
    model derived from it **could not be confirmed**. No licence or terms text exists in the
    repo or in `$ACLSCREEN_DATA_ROOT` (`raw/opencap/` holds only the data; `data/README.md`
    still has "TODO (owner): copy the exact licence and download date from the SimTK page").
  - The owner checks the SimTK project page, quotes the term here, and records it in
    `data/README.md` before the app ships the file publicly.

### d) Verification
Python vs Dart replaces CP1's Python-vs-ONNX check at the same strictness (1e-6):
- the leaf reached in every tree is identical (via `pred_leaf`);
- the estimate is within 1e-6 (target: bit-equal);
- each attribution is within 1e-5, and additivity within 1e-5.

Synthetic golden vectors are committed with a stale-hash test. The real-data comparison over
all stored feature rows is local only. Results are in `ml/spikes/2026-10-17-model-export/`.

## Why
- **One file, one number.** The app shows an estimate and its explanation. If they came from
  two runtimes (ONNX for the estimate, a trees file for SHAP), they could disagree, and the
  explanation would not add up to what is shown.
- **The float32 trap is real.** Thresholds are float32 cut points at training values. A double
  compared with a float32 threshold flips branches next to it, so the cast is part of the
  model, and the goldens test it explicitly.
- **Less to ship and audit.** No WASM runtime, no new dependency (privacy audit surface,
  `app/pubspec.yaml`).

## What it invalidates
- CP1 §3.2.1 inference layer "ONNX Runtime Web (WASM)"; M5's ONNX export.
- The Python-vs-ONNX 1e-6 check (replaced by Python vs Dart, above).
- D-003's split "M5 returns a probability via ONNX; M6 computes TreeSHAP from trees.json": both
  now come from one booster JSON, and the output is a score, not a probability (D-015, D-018).

## Thesis sections to update
Ch3 §3.2.1 architecture (inference layer); M5 / M6; Ch3 verification.

## SV sign-off date
