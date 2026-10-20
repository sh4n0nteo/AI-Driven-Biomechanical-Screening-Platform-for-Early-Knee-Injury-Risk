# 2026-10-18 Model v1c: v1b's frozen protocol on camera-aligned two-view rows (D-026)

## Question
OpenCap's frontal and lateral cameras are offset per trial (D-024, D-025). So every two_view row
behind v1, v1b and the shipped D read the lateral camera at the wrong instant. The app aligns the
two cameras with its own sync (D-023) before `two_view`. Pre-registered in D-026:
1. Retrained on rows aligned exactly as the app aligns them, with nothing else changed, does
   aligning the cameras change what the model can do?
2. Does v1c still beat the training mean, and is it significant?
3. What range and checklist bias will the app show?

This README holds the browser-CPU results (training source, D-020). The GPU evaluation and the
re-applied delegate rule are in `gpu/README.md`.

## Commit order (the evidence)
| Commit | Content |
|---|---|
| `dd6f5fa` | D-026 (owner decision), before any lag table, matrix or result |
| `1cc6f5a` | Alignment option and its gates (`tests/test_v1c.py`); the app sync's lag tables. The v1 / v1b reproduction gate passed, before any v1c matrix |
| `ddd8244` | D-026 addendum: the GPU-rule thresholds, from the CPU reference on the GPU rows, before any v1c GPU matrix or number |
| this commit | v1c matrices, CPU and GPU results, like-for-like check, export, eval JSON, READMEs |

## Method
```
# lags: the app's own Dart sync, unmodified harness, once per landmark source
cd app && ACLSCREEN_DATA_ROOT=$ROOT SYNC_SHIFT_CSV=../ml/spikes/2026-10-18-model-v1c-aligned/shift_cases_browser_gpu.csv \
  flutter test test/pipeline/sync_shift_test.dart
# browser_cpu / python: the same, with ACLSCREEN_DATA_ROOT=$TMP_<source>, where
#   $TMP_<source>/processed/pipeline_parity/browser_gpu -> $ROOT/processed/pipeline_parity/<source>
cd ml
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/make_lags.py           # sync_lags.csv, lag_checks.json
.venv/bin/pytest tests/test_v1c.py tests/test_v1b.py                        # gates (see below)
.venv/bin/python spikes/2026-10-15-model-v1/build_features.py --source browser_cpu_aligned   # also python_aligned
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/compare_matrices.py --source cpu        # also gpu, python
.venv/bin/python spikes/2026-10-15-model-v1/run_models.py --source browser_cpu_aligned
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/run_gpu_v1c.py --cpu-only               # thresholds (committed)
.venv/bin/python spikes/2026-10-15-model-v1/build_features.py --source browser_gpu_aligned
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/run_gpu_v1c.py                          # gpu/README.md
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/like_for_like.py                        # not pre-registered
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/app_range.py
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/export_v1c.py
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/make_tables.py                          # every table below
```
- **Alignment = the app's sync (D-023 c) at k = 0**, in integer frames:
  - The lag comes from the app's own `estimateLag`, run by the unmodified
    `sync_shift_test.dart` once per landmark source.
  - Each source uses its own lag: browser_cpu (training), browser_gpu (GPU evaluation) and
    python (reference only).
  - For browser_cpu and python, the harness reads a temporary data root whose
    `pipeline_parity/browser_gpu` folder is a symlink to that source's parity files. No app/
    file changed.
  - The harness's positive controls held on every source: forced lag 0 reproduces the stored
    row in 54 / 54, and forced lag +7 changes it in 54 / 54.
  - The GPU run is **byte-identical** to P9's committed `shift_cases.csv` (asserted).
- **Applying the lag.**
  - Each view is preprocessed on its own full clip.
  - `shift_lateral` (T13b `run.py`; shown equal to the app's `alignLateral` in D-025 step 5)
    moves the lateral table and its gaps onto the frontal axis. Uncovered frames become
    `SYNC_NO_OVERLAP` gaps.
  - This feeds the features (`build_features.py --source *_aligned`) **and** the checklist and
    inclusion (the labels spike's `baseline_scores(..., lags=...)`), because the matrix is
    asserted equal to them.
  - An unresolved sync excludes the trial from two_view with the sync's reason code (stage
    `features_v1c`, `exclusions.csv`), as the app refuses it.
- **Gates, all passed before any v1c number** (`tests/test_v1c.py`, `tests/test_v1b.py`):
  - with alignment off, the v1 and v1b matrices and v1b's `baseline_scores` rebuild byte for
    byte;
  - with every lag 0, v1b's matrices and checklist come out byte for byte (analytic identity);
  - with lag +7, two_view changes and single view doesn't (positive control);
  - v1's and v1b's `run_models.py` outputs reproduce byte for byte, with all 200 permutations
    each;
  - re-running v1b's GPU arm (`run_gpu.py`) leaves its `gpu/` outputs unchanged;
  - `make_reference.py`'s defaults still write v1b's `near_threshold.json` unchanged.
- **Unchanged (D-026 b):** labels (D-015), features (D-016), browser-CPU training source
  (D-020), the ladder, configs and metrics (D-017), and **`partitions.json`, not redrawn**.
- **Single view isn't aligned.** It reads the frontal camera only. The rebuilt single_view
  matrices are byte-identical to v1b's on every source (asserted in `compare_matrices.py`), so
  v1c's single-view numbers are v1b's.

## Numbers

### Lags (`sync_lags.csv`, `lag_checks.json`)
| | browser_cpu | browser_gpu | python |
|---|---|---|---|
| resolved at k = 0 | 51 / 54 | 48 / 54 | 51 / 54 |
| unresolved | subject2_DJ2 (TOO_FEW_TRACKS), subject8_DJAsym2, subject8_DJAsym3 (LAGS_DISAGREE) | the CPU three + subject11_DJ5, subject2_DJAsym5 (LAGS_DISAGREE), subject9_DJ1 (TOO_FEW_TRACKS) | subject2_DJ2, subject2_DJAsym5, subject8_DJAsym3 |

- **CPU vs GPU lag:** on the 48 trials both resolve, 41 are exact and **48 / 48 are within one
  frame** (max |Δ| 1). No trial resolves on GPU only. Python vs GPU: 42 / 48 exact, 48 / 48
  within one frame.
- **Cross-check against D-025's per-camera offsets** (round(d), both cameras usable):
  - CPU lag: 27 / 36 exact, 36 / 36 within one frame, r 0.994;
  - GPU lag: 27 / 34 exact, 34 / 34 within one frame, r 0.995.

### Inputs: v1b → v1c matrices (`matrix_changes.json`, `column_deltas.csv`)
| | v1b (browser CPU) | v1c (browser CPU, aligned) |
|---|---|---|
| two_view rows included | 51 | **48** |
| subjects | 9 | 9 (subject 2: 2 rows; subject 8: 4) |
| included trials at ≥ 5 | 5 | **4** (subject 5 × 3, subject9_DJAsym1) |
| single_view rows included | 54 | 54 (byte-identical) |
| constant columns, two_view | items 4, 5, 13, 14, n_measured | items 4, 5, **10**, 13, 14, n_measured |

**Inclusion changes, all of them:** three, two_view only, all from the sync and none from a moved
gap:
- subject2_DJ2: `SYNC_TOO_FEW_TRACKS`;
- subject8_DJAsym2: `SYNC_LAGS_DISAGREE`;
- **subject8_DJAsym3 (y = 5)**: `SYNC_LAGS_DISAGREE`.

Of the 60 labelled trials, 5 trials are positive at ≥ 5 (D-015). 4 of them are in v1c's 48
two-view rows, because the app's sync can't align subject8_DJAsym3. No subject and no test fold
is lost; the partitions are v1's.

**What alignment moved,** on the 48 trials included in both (median |Δ| / v1b SD; 30 of 46
columns change in at least one row):

| Column | Rows changed | Median \|Δ\| | P90 \|Δ\| | Median \|Δ\| / SD |
|---|---|---|---|---|
| item1 (knee flexion at IC) | 25 / 48 | 1 | 1 | 2.00 |
| time_to_kfmax_ms | 41 | 58 ms | 150 ms | 0.72 |
| hip_flex_ic | 42 | 10.1° | 32.0° | 0.56 |
| checklist_total | 27 | 1 | 2.3 | 0.53 |
| hip_flex_disp | 42 | 9.4° | 32.0° | 0.52 |
| knee_flex_ic | 42 | 11.0° | 45.9° | 0.51 |
| foot_angle_ic | 42 | 3.9° | 11.5° | 0.44 |
| knee_flex_disp | 42 | 11.0° | 45.7° | 0.43 |
| hip_flex_kfmax / knee_flex_kfmax | 12 | 0 | 5.3° / 4.0° | 0.00 |

As D-025 step 5 found, the IC-instant sagittal angles move a lot and the KFmax angles barely
move.

### Baselines
v1c, browser CPU, mean ± SD over 20 repeats (two_view: 48 rows; single_view: 54 rows, = v1b):

| View | Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] | ≥ 5: TP / FP, κ |
|---|---|---|---|---|---|---|
| two_view | A0 training mean | 1.16 ± 0.02 | 1.35 ± 0.02 | −0.05 ± 0.03 | −0.00 [−2.68, +2.67] | 0 / 0, 0 |
| two_view | A checklist | 2.12 ± 0.00 | 2.50 ± 0.00 | 0.26 ± 0.00 | +1.96 [−1.12, +5.04] | 3 / 26, 0.04 |
| two_view | A′ checklist + bias | 1.36 ± 0.14 | 1.68 ± 0.11 | 0.43 ± 0.04 | +0.03 [−3.30, +3.37] | 3 / 3.4, 0.53 |
| single_view | A0 training mean | 1.11 ± 0.01 | 1.31 ± 0.01 | −0.04 ± 0.01 | −0.00 [−2.59, +2.59] | 0 / 0, 0 |
| single_view | A checklist | 1.26 ± 0.00 | 1.69 ± 0.00 | 0.13 ± 0.00 | −0.22 [−3.53, +3.09] | 2 / 5, 0.25 |
| single_view | A′ checklist + bias | 1.35 ± 0.05 | 1.75 ± 0.05 | 0.11 ± 0.02 | +0.00 [−3.47, +3.47] | 1.7 / 4.85, 0.21 |

The aligned checklist is less biased: two-view +1.96, against v1b's +2.57. That is the item-1 /
item-16 shift above.

### Ladder, two_view
v1c (browser CPU, aligned, 48 rows), mean ± SD over 20 repeats:

| Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] |
|---|---|---|---|---|
| A0 training mean | 1.16 ± 0.02 | 1.35 ± 0.02 | −0.05 ± 0.03 | −0.00 [−2.68, +2.67] |
| A checklist | 2.12 ± 0.00 | 2.50 ± 0.00 | 0.26 ± 0.00 | +1.96 [−1.12, +5.04] |
| A′ checklist + bias | 1.36 ± 0.14 | 1.68 ± 0.11 | 0.43 ± 0.04 | +0.03 [−3.30, +3.37] |
| B ridge | 1.59 ± 0.16 | 2.15 ± 0.24 | 0.09 ± 0.17 | −0.34 [−4.51, +3.83] |
| C XGB depth 1 | 1.05 ± 0.06 | 1.28 ± 0.07 | 0.23 ± 0.09 | −0.26 [−2.74, +2.22] |
| D XGB depth 2 (primary) | 1.03 ± 0.05 | 1.28 ± 0.07 | 0.25 ± 0.08 | −0.33 [−2.76, +2.11] |
| E XGB depth 3 | 1.03 ± 0.05 | 1.27 ± 0.07 | 0.25 ± 0.07 | −0.33 [−2.75, +2.10] |

**Binary read-out at ≥ 5 (descriptive only; 4 positive rows, 3 from subject 5):**

| Model | TP / FP / FN | Sensitivity | Specificity | κ |
|---|---|---|---|---|
| A | 3 / 26 / 1 | 0.75 ± 0.00 | 0.41 ± 0.00 | 0.04 ± 0.00 |
| A′ | 3 / 3.4 / 1 | 0.75 ± 0.00 | 0.92 ± 0.02 | 0.53 ± 0.07 |
| B | 1.15 / 2.75 / 2.85 | 0.29 ± 0.27 | 0.94 ± 0.04 | 0.19 ± 0.22 |
| C, D, E | 0 / 0 / 4 in every repeat | 0 | 1 | 0 |

### v1b vs v1c side by side (two_view, browser CPU)
| | v1b (unaligned, 51 rows) | **v1c (aligned, 48 rows)** |
|---|---|---|
| D MAE | 1.07 ± 0.06 | **1.03 ± 0.05** |
| D RMSE | 1.30 ± 0.07 | 1.28 ± 0.07 |
| D ICC(2,1) | 0.22 ± 0.10 | **0.25 ± 0.08** |
| D BA bias [95 % LoA] | −0.14 [−2.70, +2.42] | **−0.33 [−2.76, +2.11]** |
| D vs A0 (MAE diff; D wins) | −0.08 ± 0.06; 19 / 20 | **−0.14 ± 0.04; 20 / 20** |
| D vs A′ (MAE diff; D wins) | −0.54 ± 0.06; 20 / 20 | −0.33 ± 0.13; 20 / 20 |
| permutation p (200, subject level) | 0.065 | **0.035** |
| checklist (A) bias, two_view / single_view | +2.57 / −0.22 | +1.96 / −0.22 |
| A′ MAE | 1.62 ± 0.08 | 1.36 ± 0.14 |
| top SHAP features | hip_flex_kfmax, knee_flex_kfmax, trunk_lateral_ic | hip_flex_kfmax, knee_flex_disp, trunk_lateral_ic |
| D at ≥ 5 (TP / FP / FN) | 0 / 0 / 5 | 0 / 0 / 4 |

### Paired comparisons, same folds (`paired.csv`)
| Comparison | two_view MAE diff (first − second) | first model wins | single_view | wins |
|---|---|---|---|---|
| **D vs A′ (primary)** | −0.33 ± 0.13 | 20 / 20 | −0.18 ± 0.11 | 19 / 20 |
| D vs A0 | −0.14 ± 0.04 | 20 / 20 | +0.07 ± 0.08 | 3 / 20 |
| D vs A | −1.10 ± 0.05 | 20 / 20 | −0.08 ± 0.09 | 17 / 20 |
| D vs C | −0.02 ± 0.04 | 13 / 20 | +0.01 ± 0.03 | 4 / 20 |
| B vs A′ | +0.23 ± 0.18 | 2 / 20 | – | – |
| E vs D | +0.00 ± 0.02 | 7 / 20 | – | – |
| A0 vs A′ | −0.19 ± 0.14 | 20 / 20 | −0.25 ± 0.05 | 20 / 20 |

- Ridge (B) is now worse than the bias-corrected checklist (it beat it in v1 and v1b).
- The training mean still beats A′.

### Permutation test for D (`permutation.json`)
200 subject-level permutations: whole subjects' targets swapped, matched by trial variant and
rank, with the full outer scheme rerun each time. True mean MAE **1.028**; null 1.28 ± 0.13
(5th percentile 1.063). **p = 0.035**: 6 of 200 permutations at or below the true MAE.
v1b had p = 0.065.

### Alignment vs row change: like for like (descriptive, NOT pre-registered)
v1c differs from v1b in two ways: alignment, and 3 dropped rows (one of them y = 5).
`like_for_like.py`, written after the results above were seen, runs the same ladder and the same
200-permutation test on the **same 48 trials**: v1b's unaligned features against v1c's aligned
ones, same partitions, same code. The only difference between the arms is the alignment.

| Same 48 trials | unaligned (v1b features) | aligned (v1c) |
|---|---|---|
| D MAE | 1.12 ± 0.06 | **1.03 ± 0.05** |
| D ICC(2,1) | 0.16 ± 0.10 | 0.25 ± 0.08 |
| D BA bias [95 % LoA] | −0.19 [−2.80, +2.42] | −0.33 [−2.76, +2.11] |
| D vs A0 (MAE diff; D wins) | −0.05 ± 0.06; 16 / 20 | −0.14 ± 0.04; 20 / 20 |
| D vs A′ | −0.46 ± 0.07; 20 / 20 | −0.33 ± 0.13; 20 / 20 |
| C MAE | 1.11 ± 0.06 | 1.05 ± 0.06 |
| A′ MAE | 1.58 ± 0.09 | 1.36 ± 0.14 |
| permutation p (200) | 0.124 | 0.035 |

Dropping the 3 rows made the **unaligned** model worse (1.07 on 51 rows → 1.12 on these 48), not
better. The gain from v1b to v1c is therefore not explained by the row change. On identical
trials, alignment lowers D's MAE by about 0.09 points and moves the permutation p from 0.124 to
0.035. Both runs use the same 9 people, and the gain is about 1.5 resampling SDs.

### Bilateral vs asymmetric (two_view, mean MAE / ICC over repeats)
| Model | v1b bilateral | v1c bilateral | v1b asymmetric | v1c asymmetric |
|---|---|---|---|---|
| A0 | 1.22 / −0.05 | 1.23 / −0.05 | 1.07 / −0.04 | 1.09 / −0.06 |
| A′ | 1.19 / 0.67 | 1.30 / 0.58 | 2.09 / −0.31 | 1.42 / 0.05 |
| D | 1.02 / 0.37 | **0.93 / 0.43** | 1.13 / −0.06 | 1.15 / −0.07 |

D's gain is in bilateral trials again. Asymmetric trials stay at the training mean (ICC ≈ 0).

### Per subject (two_view, mean over repeats; MAE / bias)
| Subject | A0 | A′ | D (v1c) | D (v1b) |
|---|---|---|---|---|
| 2 (2 rows) | 1.49 / +1.49 | 0.68 / −0.58 | 0.68 / +0.63 | 0.69 / +0.57 |
| 3 | 0.95 / −0.18 | 0.99 / +0.36 | 0.91 / −0.53 | 0.88 / −0.12 |
| 4 | 0.72 / +0.37 | 1.09 / +1.07 | 0.85 / −0.14 | 1.06 / +0.07 |
| 5 | 2.18 / −2.18 | 1.25 / +1.23 | 1.51 / −1.49 | 1.29 / −1.17 |
| 7 | 1.04 / +1.02 | 1.13 / +1.10 | 0.89 / +0.66 | 1.02 / +0.89 |
| 8 (4 rows) | 1.07 / +1.07 | 0.99 / +0.97 | 0.51 / +0.50 | 1.05 / +0.42 |
| 9 | 1.15 / −0.81 | 1.92 / −1.91 | 1.18 / −1.12 | 1.21 / −0.97 |
| 10 | 0.87 / −0.28 | 2.32 / −2.32 | 1.26 / −1.05 | 1.26 / −1.06 |
| 11 | 1.19 / +0.82 | 1.27 / +0.27 | 1.06 / +0.50 | 1.00 / +0.47 |

- Subject 8's improvement is mostly the lost y = 5 row.
- **Subject 5, the only subject with mean y ≥ 5, is underestimated more:** bias −1.49 against
  −1.17. Shrinkage toward the mean is stronger.
- D's overall bias moves from −0.14 to −0.33.

### SHAP for D, v1b vs v1c (`shap_main.csv`, `shap_pairs.csv`)
Additivity asserted on every fold of every repeat (1e-5).

| Rank | v1b main effect (mean \|SHAP\|) | v1c main effect |
|---|---|---|
| 1 | hip_flex_kfmax 0.31 | hip_flex_kfmax **0.26** |
| 2 | knee_flex_kfmax 0.19 | **knee_flex_disp 0.18** (v1b rank > 10) |
| 3 | trunk_lateral_ic 0.14 | trunk_lateral_ic 0.18 |
| 4 | trunk_flex_ic 0.10 | knee_flex_kfmax 0.09 |
| 5 | hip_flex_ic 0.10 | **knee_flex_ic 0.08** |
| 6 | knee_medial_offset_ic_worse 0.08 | trunk_flex_ic 0.08 |
| 7 | knee_medial_offset_ic_asym 0.07 | hip_flex_ic 0.07 |
| 8 | knee_medial_offset_change 0.06 | stance_width_ic 0.06 |

- With the cameras aligned, the model puts credit on the **knee flexion at IC and the knee
  displacement from IC to KFmax**. These are the IC-instant measures that alignment corrected
  (rank 2 and 5).
- Hip flexion at KFmax still leads. The checklist columns still carry almost nothing.
- **Interaction pairs:** one stable pair, `hip_flex_kfmax × knee_medial_offset_ic_asym`
  (0.017, top-5 share 75 %). That is v1's trial-variant proxy artefact.
- v1b's other stable pair (`knee_flex_ic × hip_flex_kfmax`) is no longer stable.
- **Combinations still add nothing:** D − C = −0.02 ± 0.04 (D wins 13 / 20), E − D =
  +0.00 ± 0.02.

### Single view
Same partitions; v1c's single-view matrices are byte-identical to v1b's (not aligned: one
camera):

| Model | MAE | ICC(2,1) |
|---|---|---|
| A0 | 1.11 ± 0.01 | −0.04 ± 0.01 |
| A | 1.26 ± 0.00 | 0.13 ± 0.00 |
| A′ | 1.35 ± 0.05 | 0.11 ± 0.02 |
| C | 1.17 ± 0.07 | −0.01 ± 0.13 |
| D | 1.18 ± 0.09 | −0.02 ± 0.14 |

Single-view D is worse than the training mean (D vs A0 +0.07 ± 0.08, wins 3 / 20), unchanged
from v1b. The app shows no single-view estimate (D-018).

### Attrition (two_view, browser CPU; `exclusions.csv` stage `features_v1c`)
| Step | Trials | Lost (reason) |
|---|---|---|
| OpenCap two-view trials | 54 | |
| app sync resolves (k = 0) | 51 | subject2_DJ2 `SYNC_TOO_FEW_TRACKS`; subject8_DJAsym2, subject8_DJAsym3 `SYNC_LAGS_DISAGREE` |
| D-014 §7 inclusion on aligned rows | **48** | subject2_DJAsym1, DJAsym4, DJAsym5 `LANDING_GAP_GT_3` (all three also excluded in v1b) |

GPU and Python attrition are in `gpu/README.md` and `python/matrix_report.json`.
- Python (reference only, `matrix_changes_python.json`): 49 rows included, against v1's 50.
  - subject2_DJ2 (`SYNC_TOO_FEW_TRACKS`) and subject8_DJAsym3 (`SYNC_LAGS_DISAGREE`) leave.
  - subject2_DJAsym1 enters: v1's `LANDING_GAP_GT_3` gap moves out of the landing.

### Shipped artefact (`export_v1c.py`; D-022 a final-fit rule)
- `model_v1c_d.json`: model D's fixed D-017 config, fitted once on all **48** aligned browser-CPU
  two_view rows. No in-sample metric is computed.
- Size 139,576 B. SHA-256 `992cd099…4d9cad` (`model_v1c_d.json.sha256`).
- Re-running the export gives the same bytes.
- `model_version` attribute `model-v1c-d`.
- `MODELS_row.md` holds the `models/MODELS.md` row for the app session. It can't be added before
  the file is in `shared/`, because `check_hashes` resolves those rows.
- **Python reference for the app's Dart parity:**
  - xgboost's raw score, contribs and leaves for every stored v1c row (gpu 102, cpu 105,
    python 105), in `$ACLSCREEN_DATA_ROOT/processed/model_parity_v1c/` (local only);
  - near-threshold counts in `near_threshold.json`.
  - The committed synthetic goldens (`tests/data/model_golden`) pin `shared/` and are
    regenerated when the app session installs the file.
- `model_v1c_eval.json`: the ready-made eval JSON (see `gpu/README.md`, verdict).

## Verdict
**(1) Did aligning the cameras change what the model can do? Yes, a little, and for the better.**
- Trained and tested on rows aligned as the app aligns them, D's MAE is **1.03 ± 0.05**. That
  compares with 1.07 ± 0.06 for v1b and ICC 0.25 against 0.22.
- On the same 48 trials, alignment alone takes D from 1.12 to 1.03 (descriptive, not
  pre-registered). The 3 rows the sync can't align don't explain the gain.
- The model also changes what it uses:
  - knee flexion at IC and the knee displacement from IC to KFmax become its 2nd and 5th
    inputs;
  - these are exactly the measures misalignment had corrupted.
- **What doesn't change:**
  - hip flexion at KFmax (largely a between-subject trait, v1 README) still dominates;
  - combinations still add nothing (D ≈ C);
  - asymmetric trials stay at the training mean;
  - D still never estimates ≥ 5;
  - single view is unchanged and worse than the mean.
- **What is worse:**
  - the bias is −0.33 against −0.14: v1c underestimates more;
  - it underestimates subject 5, the highest scorer, by 1.5 points;
  - the lower limit of agreement widens to −2.76.

**(2) Does v1c still beat the training mean, and is it significant? Yes on both counts, just.**
- D's MAE is 1.03 against A0's 1.16: −0.14 ± 0.04, in **20 / 20** repeats.
- The subject-level permutation test gives **p = 0.035** (200 permutations), under 0.05. v1b's
  p was 0.065.
- The margin is small: 0.14 points on a 0–19 scale whose labels span 1–6. Six of 200 label
  shuffles did as well, and all of it rests on 9 people.
- D beats the bias-corrected checklist (A′) by 0.33 ± 0.13 in 20 / 20 repeats.
- The training mean still beats A′. Alignment made the checklist better (bias +1.96 vs +2.57,
  A′ MAE 1.36 vs 1.62), but not better than guessing the mean.

**(3) What range and checklist bias will the app show?**
- **Delegate:** GPU stays the default by the re-applied rule (`gpu/README.md`). So the app's
  range and numbers are GPU's: limits [−2.95, +2.29], range **[estimate − 2.29,
  estimate + 2.95]**, two-view checklist bias +2.13.
- **CPU fallback** (this README's numbers):
  - limits −0.33 [−2.76, +2.11], so the mocap-rule LESS value lies in **[estimate − 2.11,
    estimate + 2.76]**, clipped to [0, 19];
  - checklist bias two-view **+1.96**, single view **−0.22**;
  - D-018 states: below the cut-off (5) when the estimate < 2.24, above when ≥ 7.11,
    inconclusive between;
  - of v1c's 960 out-of-fold CPU estimates (48 rows × 20, range 1.42–4.84), 263 (27 %) would
    show "below", 697 "inconclusive" and none "above" (`app_range.json`).
- **Claims:** the v1 README's can-claim / cannot-claim list stands, with these changes:
  - the shipped model is v1c, trained on rows aligned by the app's own sync;
  - "slightly lower MAE than the training mean, significant at the subject level
    (p = 0.035, CPU features)" replaces v1b's "not significant (p = 0.065)";
  - 4 of v1c's 48 two-view rows are at ≥ 5, and none is estimated there;
  - one of the 5 positives, subject8_DJAsym3, can't be aligned and is unable to assess in the
    app.

## Addendum 2026-10-20: the app's default-delegate source (D-032)
Under the d032 event detector the GPU delegate fails the D-026 c rule (D's GPU MAE 1.1049 >
1.10; `../2026-10-20-descent-d032/gpu/README.md`), so CPU is the app's default delegate and
`shared/model_v1_eval.json` takes its cohort, ladder, single-view and significance numbers from
this README. Cohort: 9 subjects, the 48 two-view rows above. d032 changes none of this README's
numbers: every CPU result row is identical under d010 and d032 (`../2026-10-20-descent-d032/`).
