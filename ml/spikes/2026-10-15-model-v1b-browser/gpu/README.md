# 2026-10-16 Model v1b on GPU-delegate landmarks (D-020 addendum)

## Question
What does running the app's pose on the GPU delegate cost model v1b? GPU is bit-identical run to
run and 4.6× faster (15.9 vs 73 ms/frame), and CPU's portability argument is gone (Firefox and
WebKit CPU differ from Chrome CPU by about 0.7 px). Pre-registered, with the decision rule, in
the D-020 addendum (`0aea695`) before any GPU-feature run.

## Method
```
cd ml
.venv/bin/pytest tests/test_v1b.py                      # gates: v1 matrices, v1 and v1b results byte for byte
.venv/bin/python spikes/2026-10-15-model-v1b-browser/convert_browser.py --label gpu --root browser_gpu
.venv/bin/python spikes/2026-10-15-model-v1/build_features.py --source browser_gpu
.venv/bin/python spikes/2026-10-15-model-v1b-browser/run_gpu.py
```
- **Gates (passed before the GPU features were built):** the v1 matrices rebuild byte for
  byte, and v1's and v1b's `run_models.py` outputs reproduce byte for byte, including all
  200 permutations each.
- **GPU landmarks:** the P6 Chrome GPU run (`interim/browser_landmarks/gpu`, bit-identical to
  two later runs), with frame indices checked against Python in all 108 clips. They go through
  the same `build_features.py` (`--source browser_gpu`) and the labels spike's
  `baseline_scores()`.
- **Model:** v1b's models **exactly as trained**, on browser-CPU features of the training
  subjects, evaluated on GPU features of the test subjects. Same 20 partitions, same
  cross-source loop as analysis (a) (`run_mismatch.evaluate_cross`, tested equal to
  `cv.evaluate`). **Primary rows:** v1b's browser-CPU included set (51 two-view trials) with
  their GPU features. No retraining, no config change.
- **Check:** the "cpu" arm (the same loop on CPU features) reproduces v1b's own numbers
  exactly: two_view D 1.07 ± 0.06, LoA [−2.70, +2.42]; single view D 1.18 ± 0.09.
- **Descriptive only (not part of the rule):** C, E and single view, so that the eval JSON
  below is complete.

## Numbers

### v1b on CPU vs GPU features (two_view, 51 rows, mean ± SD over 20 repeats)
| | v1b on CPU features (as evaluated) | **v1b on GPU features** |
|---|---|---|
| D MAE | 1.07 ± 0.06 (1.074) | **1.07 ± 0.05 (1.066)** |
| D ICC(2,1) | 0.22 ± 0.10 | 0.23 ± 0.07 |
| D BA bias [95 % LoA] | −0.14 [−2.70, +2.42] | **−0.16 [−2.69, +2.37]** |
| D vs A0 (MAE diff; D wins) | −0.08 ± 0.06; 19 / 20 | **−0.09 ± 0.05; 20 / 20** |
| D vs A′ (MAE diff; D wins) | −0.54 ± 0.06; 20 / 20 | −0.69 ± 0.07; 20 / 20 |
| checklist (A) bias | +2.57 | +2.63 |
| two-view trials with ≥ 1 checklist item changed vs CPU | – | **15 / 54** (totals change in 13). Items 1:1, 2:2, 3:2, 4:2, 5:1, 9:4, 11:5, 15:1, 16:6, 17:2 |
| single-view trials with ≥ 1 item changed vs CPU | – | 11 / 54 (items 5, 9, 11, 15, 17) |
| inclusion changes vs CPU | – | **two_view: subject 2 DJAsym1** (CPU `LANDING_GAP_GT_3`, GPU included; not in the primary rows, which are CPU's set). Single view: none |

### Rule (fixed in the addendum before the run)
| Condition | Threshold | GPU result | Met |
|---|---|---|---|
| (1) D's mean MAE on GPU features | ≤ 1.07 + 0.06 = 1.13 | 1.066 | **yes** |
| (2) D beats A0 | ≥ 15 / 20 repeats | 20 / 20 | **yes** |

**GPU becomes the default delegate.**

### Baselines (GPU features, v1b models as trained), mean ± SD over 20 repeats
| View | Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] | ≥ 5: TP / FP, κ |
|---|---|---|---|---|---|---|
| two_view | A0 training mean | 1.15 ± 0.01 | 1.34 ± 0.01 | −0.04 ± 0.02 | −0.00 [−2.65, +2.65] | 0 / 0, 0 |
| two_view | A checklist | 2.71 ± 0.00 | 3.29 ± 0.00 | 0.13 ± 0.00 | +2.63 [−1.29, +6.55] | 4 / 29, 0.05 |
| two_view | A′ checklist + bias | 1.75 ± 0.09 | 2.08 ± 0.10 | 0.27 ± 0.02 | +0.09 [−4.02, +4.20] | 3 / 6.0, 0.35 |
| single_view | A0 | 1.11 ± 0.01 | 1.31 ± 0.01 | −0.04 ± 0.01 | −0.00 [−2.59, +2.59] | 0 / 0, 0 |
| single_view | A | 1.33 ± 0.00 | 1.82 ± 0.00 | 0.16 ± 0.00 | −0.19 [−3.76, +3.39] | 2 / 7, 0.19 |
| single_view | A′ | 1.41 ± 0.05 | 1.88 ± 0.05 | 0.14 ± 0.01 | +0.04 [−3.69, +3.76] | 1.85 / 6.85, 0.17 |

5 trials are positive at ≥ 5 in both included sets (the same 5 as v1 and v1b), so the ≥ 5
columns are descriptive only (D-015). Cohort: 9 subjects, mean ± SD over 20 repeats.

### Ladder, two_view
GPU features, v1b models as trained:
| Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] |
|---|---|---|---|---|
| A0 training mean | 1.15 ± 0.01 | 1.34 ± 0.01 | −0.04 ± 0.02 | −0.00 [−2.65, +2.65] |
| A checklist | 2.71 ± 0.00 | 3.29 ± 0.00 | 0.13 ± 0.00 | +2.63 [−1.29, +6.55] |
| A′ checklist + bias | 1.75 ± 0.09 | 2.08 ± 0.10 | 0.27 ± 0.02 | +0.09 [−4.02, +4.20] |
| C XGB depth 1 | 1.06 ± 0.04 | 1.28 ± 0.05 | 0.24 ± 0.08 | −0.13 [−2.64, +2.38] |
| D XGB depth 2 (primary) | 1.07 ± 0.05 | 1.29 ± 0.06 | 0.23 ± 0.07 | −0.16 [−2.69, +2.37] |
| E XGB depth 3 | 1.06 ± 0.05 | 1.28 ± 0.06 | 0.23 ± 0.06 | −0.15 [−2.67, +2.37] |

| Model | TP / FP / FN at ≥ 5 |
|---|---|
| C, D, E | 0 / 0 / 5 in every repeat |

### Single view
| Model | MAE | ICC(2,1) |
|---|---|---|
| A0 | 1.11 ± 0.01 | −0.04 |
| A | 1.33 ± 0.00 | 0.16 |
| A′ | 1.41 ± 0.05 | 0.14 ± 0.01 |
| C | 1.18 ± 0.08 | −0.03 ± 0.13 |
| D | 1.20 ± 0.10 | −0.04 ± 0.15 |

Single-view D is worse than the training mean on GPU features too: D vs A0 +0.09 ± 0.09, D wins
1 / 20 (CPU: +0.07, 3 / 20). Over the 20 repeats it estimates ≥ 5 for trials below 5 four times in
total (FP 0.2 ± 0.52 per repeat). The app shows no single-view estimate (D-018).

## Verdict
- **The GPU delegate costs v1b nothing measurable.** v1b's D, trained on CPU features, gets
  MAE 1.066 on GPU features against 1.074 on the CPU features it was evaluated on, with ICC
  0.23 vs 0.22. It beats the training mean in 20 / 20 repeats (CPU: 19 / 20), by 0.09 ± 0.05.
  The difference is well inside one resampling SD, in GPU's favour, and it is noise, not an
  improvement.
- **This happens even though the inputs change.** GPU landmarks change at least one checklist
  item in 15 of 54 two-view trials and would include one more trial (subject 2 DJAsym1). D
  barely uses the checklist (v1/v1b SHAP), and its main inputs, the sagittal angles at peak
  flexion, move little.
- **By the pre-registered rule, GPU becomes the default delegate.** D's MAE 1.066 ≤ 1.13, and
  it wins 20 / 20 ≥ 15. The model is still v1b as trained on CPU features: nothing is
  retrained.
- **The range the app shows is GPU's:** limits [−2.69, +2.37] (estimate − reference), so the
  mocap-rule LESS value lies in **[estimate − 2.37, estimate + 2.69]**, clipped to [0, 19].
  - **Below the cut-off (5):** estimate < 2.31.
  - **Inconclusive:** 2.31 ≤ estimate < 7.37.
  - **Above:** estimate ≥ 7.37.
  - Of the 1,020 out-of-fold GPU estimates (51 rows × 20 repeats, range 1.30–4.56), 220 (22 %)
    would show "below the cut-off", the rest "inconclusive", and none "above".
- **Not changed by this:**
  - v1b's weak evidence: the permutation p of 0.065 was measured on CPU features; no
    permutation test was run on GPU features (not pre-registered);
  - single view, which is worse than the mean on either delegate;
  - the 9-subject limits.
- **Limitation:** GPU numbers and GPU determinism come from one Apple M4 GPU. Other GPUs and
  drivers are untested.
- **Consequences:**
  - D-019 c) (CPU default) is superseded by the D-020 addendum's rule outcome. The app session
    switches `PoseDelegate` to GPU (with CPU as the fallback when WebGL2 is unavailable) and
    ships `model_v1b_gpu_eval.json` (`eval_swap.md`).
  - Timing on this machine with GPU: 15.9 ms/frame (CP1 < 40 ms: met), 3.4 s for a 3 s clip
    (NFR3 < 15 s: met), from P6.
