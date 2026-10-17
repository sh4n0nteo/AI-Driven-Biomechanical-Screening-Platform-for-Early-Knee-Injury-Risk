# 2026-10-18 Model v1c on GPU-delegate landmarks (D-026 c)

## Question
The app runs pose on the GPU delegate by default (D-020 addendum). v1c is a new model, and each
delegate aligns its two cameras with its own sync lag. Does GPU still meet the pre-registered
delegate rule, and what range and checklist bias will the app show on GPU?

## Method
```
cd ml
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/run_gpu_v1c.py --cpu-only   # thresholds.json (committed ddd8244)
.venv/bin/python spikes/2026-10-15-model-v1/build_features.py --source browser_gpu_aligned
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/compare_matrices.py --source gpu
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/run_gpu_v1c.py               # gpu.json, gpu_results.csv
.venv/bin/python spikes/2026-10-18-model-v1c-aligned/app_range.py
```
- **Model:** v1c's models exactly as trained, on aligned browser-CPU features of the training
  subjects. They are evaluated on GPU-landmark features of the test subjects, aligned by the
  **GPU** sync lag (the app on GPU).
  - Same 20 partitions, same cross-source loop (`run_mismatch.evaluate_cross`).
  - No retraining, no config change.
- **Rows (D-026 c): the v1c CPU-included set ∩ the trials whose GPU sync resolves.** That is
  46 rows, 9 subjects. Two CPU rows are not GPU rows:
  - subject11_DJ5: CPU lag −1; GPU `SYNC_LAGS_DISAGREE`;
  - subject9_DJ1: CPU lag −8; GPU `SYNC_TOO_FEW_TRACKS`.

  No trial resolves on GPU only.
- **Rule, re-applied with thresholds committed before any GPU matrix existed** (`ddd8244`,
  `thresholds.json`). The CPU reference is taken on the same 46 rows, on CPU features:
  D 1.046 ± 0.052, 20 / 20 wins against A0. GPU stays the default only if **both** hold:
  1. D's unrounded mean MAE on GPU features ≤ 1.05 + 0.05 = **1.10**;
  2. D beats A0 on GPU features in **≥ 15 / 20** repeats.
- **Check:** the CPU arm of this run reproduces the committed CPU reference exactly (asserted).
- The GPU single_view matrices are byte-identical to v1b's GPU ones (asserted). Single view
  doesn't sync.

## Numbers

### Rule (fixed in the D-026 addendum before the run; `gpu.json`)
| Condition | Threshold | GPU result | Met |
|---|---|---|---|
| (1) D's mean MAE on GPU features | ≤ 1.10 | **1.0958** | **yes**, by 0.004 |
| (2) D beats A0 | ≥ 15 / 20 repeats | **19 / 20** | **yes** |

**GPU stays the default delegate.** It passes condition 1 by 0.004 points of MAE, well inside
one resampling SD (0.05). The pass is narrow, and it is reported as narrow.

### v1c on CPU vs GPU features (two_view, the same 46 rows, mean ± SD over 20 repeats)
| | CPU features | **GPU features** |
|---|---|---|
| D MAE | 1.05 ± 0.05 (1.046) | **1.10 ± 0.05 (1.096)** |
| D ICC(2,1) | 0.24 ± 0.08 | **0.14 ± 0.08** |
| D BA bias [95 % LoA] | −0.33 [−2.80, +2.15] | **−0.33 [−2.95, +2.29]** |
| D vs A0 (MAE diff; D wins) | −0.13 ± 0.04; 20 / 20 | **−0.08 ± 0.05; 19 / 20** |
| D vs A′ (MAE diff; D wins) | −0.30 ± 0.14; 20 / 20 | −0.39 ± 0.14; 20 / 20 |
| checklist (A) bias | +2.02 | +2.13 |

For v1b, GPU cost nothing measurable (1.066 vs 1.074). For v1c it costs about 0.05 points of
MAE and 0.10 of ICC. Why was not tested. The inputs differ in two ways: the GPU landmarks
themselves, and the GPU lag, which differs from the CPU lag by one frame in 7 of the 48 trials
both resolve (`../lag_checks.json`). This run doesn't separate the two.

### Inputs on GPU vs CPU landmarks (both aligned by their own lag; `gpu.json` `changes`)
- **two_view:** 48 trials are scored on both delegates. Three are scored by CPU only, because
  the GPU sync is unresolved: subject11_DJ5, subject2_DJAsym5 and subject9_DJ1.
- **Items:** at least one checklist item changes in 16 of those 48 trials, and the total in 14.
  By item: 1: 4, 2: 1, 5: 1, 9: 5, 11: 4, 15: 1, 16: 7, 17: 1.
- **Inclusion changes, GPU vs CPU:**
  - **subject2_DJ3**: included on CPU, `LANDING_GAP_GT_3` on GPU (the GPU-shifted lateral gap
    reaches the landing). It is in the pre-registered GPU rows, which are CPU-included ∩
    GPU-resolved, but the app on GPU would refuse it.
  - **subject2_DJAsym1**: `LANDING_GAP_GT_3` on CPU, included on GPU. It is not in the rows.
- **The GPU delegate's own two_view set** (`matrix_changes_gpu.json`): 46 included rows, against
  52 for v1b GPU (unaligned).
  - Lost to the sync: subject11_DJ5, subject2_DJ2, subject8_DJAsym2, subject8_DJAsym3,
    subject9_DJ1.
  - Lost to a moved gap: subject2_DJ3.
  - It is not the same 46 rows as the evaluation set: it has subject2_DJAsym1 and not
    subject2_DJ3.
- **single_view:** at least one item changes in 11 / 54 trials. No inclusion change.

### Baselines
v1c's models, GPU features. Two_view: the 46 rows above. Single view: 54 rows, = v1b.
Mean ± SD over 20 repeats:

| View | Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] | ≥ 5: TP / FP, κ |
|---|---|---|---|---|---|---|
| two_view | A0 training mean | 1.17 ± 0.02 | 1.36 ± 0.02 | −0.06 ± 0.03 | −0.00 [−2.71, +2.70] | 0 / 0, 0 |
| two_view | A checklist | 2.26 ± 0.00 | 2.69 ± 0.00 | 0.23 ± 0.00 | +2.13 [−1.14, +5.40] | 3 / 26, 0.03 |
| two_view | A′ checklist + bias | 1.49 ± 0.13 | 1.80 ± 0.12 | 0.39 ± 0.04 | +0.20 [−3.34, +3.73] | 2.8 / 4.45, 0.43 |
| single_view | A0 training mean | 1.11 ± 0.01 | 1.31 ± 0.01 | −0.04 ± 0.01 | −0.00 [−2.59, +2.59] | 0 / 0, 0 |
| single_view | A checklist | 1.33 ± 0.00 | 1.82 ± 0.00 | 0.16 ± 0.00 | −0.19 [−3.76, +3.39] | 2 / 7, 0.19 |
| single_view | A′ checklist + bias | 1.41 ± 0.05 | 1.88 ± 0.05 | 0.14 ± 0.01 | +0.04 [−3.69, +3.76] | 1.85 / 6.85, 0.17 |

**Cohort:**
- 9 subjects, mean ± SD over 20 repeats.
- Of the 60 labelled trials, 5 trials are positive at ≥ 5 (D-015). 4 of them are in these 46
  GPU rows: subject 5 × 3 and subject9_DJAsym1. subject8_DJAsym3 can't be aligned on either
  delegate.
- The ≥ 5 columns are descriptive only (D-015).

### Ladder, two_view
GPU features, v1c models as trained:

| Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] |
|---|---|---|---|---|
| A0 training mean | 1.17 ± 0.02 | 1.36 ± 0.02 | −0.06 ± 0.03 | −0.00 [−2.71, +2.70] |
| A checklist | 2.26 ± 0.00 | 2.69 ± 0.00 | 0.23 ± 0.00 | +2.13 [−1.14, +5.40] |
| A′ checklist + bias | 1.49 ± 0.13 | 1.80 ± 0.12 | 0.39 ± 0.04 | +0.20 [−3.34, +3.73] |
| C XGB depth 1 | 1.10 ± 0.06 | 1.36 ± 0.07 | 0.14 ± 0.09 | −0.27 [−2.91, +2.36] |
| D XGB depth 2 (primary) | 1.10 ± 0.05 | 1.37 ± 0.07 | 0.14 ± 0.08 | −0.33 [−2.95, +2.29] |
| E XGB depth 3 | 1.11 ± 0.05 | 1.38 ± 0.06 | 0.13 ± 0.08 | −0.32 [−2.97, +2.32] |

| Model | TP / FP / FN at ≥ 5 |
|---|---|
| C, D, E | 0 / 0 / 4 in every repeat |

### Single view
| Model | MAE | ICC(2,1) |
|---|---|---|
| A0 | 1.11 ± 0.01 | −0.04 ± 0.01 |
| A | 1.33 ± 0.00 | 0.16 ± 0.00 |
| A′ | 1.41 ± 0.05 | 0.14 ± 0.01 |
| C | 1.18 ± 0.08 | −0.03 ± 0.13 |
| D | 1.20 ± 0.10 | −0.04 ± 0.15 |

Single-view D is worse than the training mean (D vs A0 +0.09 ± 0.09, wins 1 / 20). These are v1b's
GPU single-view numbers: the matrices are identical.

## Verdict
- **GPU stays the default delegate,** by the rule fixed before the run:
  - D's MAE on GPU features is 1.0958 ≤ 1.10;
  - D beats A0 in 19 / 20 repeats (≥ 15).
  - Condition 1 passes by 0.004, a margin far smaller than the resampling SD, so the pass is
    narrow.
- **Unlike v1b, v1c pays for GPU.** On the same 46 rows, MAE is 1.10 against 1.05 on CPU
  features, and ICC 0.14 against 0.24. D still beats the training mean on GPU features, by
  0.08 ± 0.05 (19 / 20).
  - **The permutation test was not run on GPU features** (not pre-registered). p = 0.035 is the
    CPU figure.
- **The range the app shows (GPU):**
  - limits −0.33 [−2.95, +2.29] (estimate − reference), so the mocap-rule LESS value lies in
    **[estimate − 2.29, estimate + 2.95]**, clipped to [0, 19];
  - below the cut-off (5) when the estimate < 2.05, above when ≥ 7.29, inconclusive between;
  - of the 920 out-of-fold GPU estimates (46 rows × 20 repeats, range 1.44–4.82), 121 (13 %)
    would show "below the cut-off", the rest "inconclusive", and none "above"
    (`../app_range.json`). v1b on GPU: 22 % "below".
- **Checklist bias on GPU:** two-view **+2.13** (v1b +2.63); single view **−0.19** (unchanged).
- **Limitations:**
  - one Apple M4 GPU;
  - no blind test of the sync (D-024 B);
  - 9 subjects.
