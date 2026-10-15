# 2026-10-15 Model v1: regression on mocap-rule LESS from BlazePose

## Question
Does a model on BlazePose features estimate the mocap-rule LESS total (D-015) better than the
video checklist (the frozen rules on BlazePose)? Do combinations (depth ≥ 2) add anything
beyond an additive model (depth 1)? Pre-registered in D-016 (inputs) and D-017 (ladder,
configs, validation).

## Commit order (the evidence)
| Commit | Content |
|---|---|
| `5a7256c` | D-015 SV sign-off + addendum, D-016 inputs, D-017 ladder / configs / validation |
| `791c66b` | Feature matrix v1 + tests |
| **`54bcfab`** | **FREEZE: harness + baselines A0 / A / A′ and their results**, before any ridge / XGBoost code |
| `908811b` | Models B–E, TreeSHAP; D-017 amendments (SHAP tolerance, D-vs-C caveat), made on synthetic data before any real-data model run |
| this commit | Model results, permutation, SHAP, single view, verdict |

`run_models.py` asserts the frozen baseline numbers reproduce exactly on the same partitions.

## Method
```
cd ml && .venv/bin/python spikes/2026-10-15-model-v1/build_features.py   # matrices
.venv/bin/python spikes/2026-10-15-model-v1/run_baselines.py              # frozen baselines
.venv/bin/python spikes/2026-10-15-model-v1/run_models.py                 # ladder, permutation, SHAP
.venv/bin/pytest tests/test_features.py tests/test_cv.py tests/test_model.py
```
Target y = `mocap_rule_less_total` (range 1–6, mean 3.06 in the two_view set). Ladder, configs
and validation exactly as D-017: stratified subject-wise 3-fold × 20 distinct partitions,
metrics on the pooled out-of-fold predictions per repeat, mean ± SD over repeats. No tuning, no
early stopping.

Matrix (`matrix_report.json`, `feature_dictionary.csv`): two_view 50 included rows / 54 (subject
2 has 2), single_view 54; 9 subjects; 46 input columns, i.e. more than rows / 2 (and more than
the ~33 training rows per fold). Constant in two_view: items 5, 10, 13, 14 and n_measured. In
single_view, 20 columns are all NaN by design (D-013, D-014 §4) and item 17 is NaN in 76 %.

Folds: 20 distinct stratified subject partitions (`partitions.json`), drawn on two_view and
applied unchanged to single_view.

## Numbers

### Baselines (frozen, `baseline_results.csv`), mean ± SD over 20 repeats

| View | Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] | ≥ 5: TP / FP, κ |
|---|---|---|---|---|---|---|
| two_view | A0 training mean | 1.14 ± 0.02 | 1.33 ± 0.02 | −0.05 ± 0.02 | 0.00 [−2.62, +2.63] | 0 / 0, 0 |
| two_view | A checklist | 2.64 ± 0 | 3.19 ± 0 | 0.12 ± 0 | +2.56 [−1.20, +6.32] | 4 / 30, 0.04 |
| two_view | A′ checklist + bias | 1.75 ± 0.08 | 2.02 ± 0.09 | 0.24 ± 0.02 | +0.04 [−3.96, +4.03] | 2 / 6.9, 0.18 |
| single_view | A0 | 1.11 ± 0.01 | 1.31 ± 0.01 | −0.04 ± 0.01 | 0.00 [−2.59, +2.59] | 0 / 0, 0 |
| single_view | A | 1.37 ± 0 | 1.77 ± 0 | 0.13 ± 0 | −0.33 [−3.78, +3.11] | 1 / 5, 0.09 |
| single_view | A′ | 1.43 ± 0.04 | 1.83 ± 0.05 | 0.11 ± 0.01 | 0.00 [−3.62, +3.62] | 1 / 5, 0.09 |

5 trials are positive at ≥ 5 in both included sets (subject 5 × 3, subject 8, subject 9), so
the ≥ 5 columns are descriptive only (D-015). A has SD 0 by construction (nothing is fitted).

**Already a finding:** the null model A0 beats the bias-corrected checklist A′ on MAE in
every repeat (two_view +0.61 ± 0.09 points, single_view +0.33 ± 0.04; `baseline_paired.csv`).
The checklist's trial-to-trial variation carries more noise than signal about mocap-rule LESS.
A learned model must beat **A0**, not only A or A′, to show it learned anything.

### Ladder, two_view (`results.csv`), mean ± SD over 20 repeats
| Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] |
|---|---|---|---|---|
| A0 training mean | 1.14 ± 0.02 | 1.33 ± 0.02 | −0.05 ± 0.02 | +0.00 [−2.62, +2.63] |
| A checklist | 2.64 ± 0 | 3.19 ± 0 | 0.12 ± 0 | +2.56 [−1.20, +6.32] |
| A′ checklist + bias | 1.75 ± 0.08 | 2.02 ± 0.09 | 0.24 ± 0.02 | +0.04 [−3.96, +4.03] |
| B ridge | 1.49 ± 0.15 | 1.86 ± 0.17 | 0.13 ± 0.16 | −0.20 [−3.79, +3.39] |
| C XGB depth 1 | 1.01 ± 0.04 | 1.22 ± 0.07 | 0.31 ± 0.07 | −0.01 [−2.42, +2.40] |
| **D XGB depth 2 (primary)** | **1.01 ± 0.05** | **1.23 ± 0.08** | **0.30 ± 0.08** | −0.05 [−2.47, +2.38] |
| E XGB depth 3 | 1.01 ± 0.06 | 1.23 ± 0.08 | 0.29 ± 0.09 | −0.05 [−2.48, +2.38] |

y has SD 1.30 points; 95 % limits of ±2.4 points span most of its 1–6 range.

**Binary read-out at ≥ 5 (descriptive only, 5 positive trials, 3 from subject 5):**

| Model | TP / FP / FN | Sensitivity | Specificity | κ |
|---|---|---|---|---|
| A | 4 / 30 / 1 | 0.80 | 0.33 | 0.04 |
| A′ | 2 / 6.9 / 3 | 0.40 | 0.85 | 0.18 |
| B | 0.85 / 3.4 / 4.15 (± 1.1 / 2.5 / 1.1) | 0.17 ± 0.23 | 0.92 ± 0.05 | 0.09 ± 0.22 |
| C, D, E | 0 / 0 / 5 in every repeat | 0 | 1 | 0 |

The tree models never predict ≥ 5: they shrink toward the training mean, and when subject 5
(the only subject with mean y ≥ 5) is in the test fold no training subject is that high. At
≥ 4, D's κ is 0.16 ± 0.11; at ≥ 6, 0.

### Paired comparisons, same folds (`paired.csv`): MAE difference (first − second)
| Comparison | two_view | first model wins | single_view | wins |
|---|---|---|---|---|
| **D vs A′ (primary)** | **−0.74 ± 0.08** | 20 / 20 | −0.32 ± 0.11 | 20 / 20 |
| D vs A0 | −0.13 ± 0.06 | 20 / 20 | +0.00 ± 0.09 | 10 / 20 |
| D vs A | −1.63 ± 0.06 | 20 / 20 | −0.26 ± 0.09 | 19 / 20 |
| D vs C | +0.00 ± 0.04 | 9 / 20 | +0.00 ± 0.02 | 8 / 20 |
| E vs D | +0.00 ± 0.02 | 7 / 20 | – | – |
| B vs A′ | −0.25 ± 0.15 | 19 / 20 | – | – |
| A0 vs A′ | −0.61 ± 0.09 | 20 / 20 | −0.33 ± 0.04 | 20 / 20 |

### Permutation test for D (`permutation.json`)
200 subject-level permutations (whole subjects' targets swapped, matched by trial variant and
rank; full outer scheme rerun each time). True mean MAE **1.008**; null 1.28 ± 0.12 (5th
percentile 1.08). **p = 0.015** (2 of 200 permutations at or below the true MAE).

### Bilateral vs asymmetric (two_view)
| Model | Bilateral MAE | ICC | Asymmetric MAE | ICC |
|---|---|---|---|---|
| A0 | 1.21 ± 0.01 | −0.05 | 1.07 ± 0.03 | −0.05 |
| A′ | 1.34 ± 0.05 | 0.55 ± 0.02 | 2.19 ± 0.12 | −0.20 ± 0.03 |
| D | **0.90 ± 0.07** | **0.50 ± 0.09** | 1.12 ± 0.09 | −0.08 ± 0.16 |

Whatever D gets right, it gets right in bilateral trials. In asymmetric trials it is no better
than the training mean (ICC ≈ 0).

### Per subject (two_view, mean over repeats; MAE / bias)
| Subject | mean y | A0 | A′ | D |
|---|---|---|---|---|
| 2 (2 trials) | 2.0 | 1.02 / +1.02 | 1.02 / −0.62 | 0.30 / +0.17 |
| 3 | 3.3 | 0.93 / −0.13 | 1.50 / +0.48 | 0.75 / +0.33 |
| 4 | 2.7 | 0.75 / +0.45 | 1.74 / +1.28 | 0.97 / +0.32 |
| 5 | 5.0 | 2.10 / −2.10 | 1.36 / +0.76 | 1.23 / −0.99 |
| 7 | 2.0 | 1.11 / +1.10 | 1.15 / +0.41 | 1.03 / +0.97 |
| 8 | 2.7 | 1.07 / +0.43 | 2.23 / +1.34 | 0.95 / +0.25 |
| 9 | 3.8 | 1.11 / −0.75 | 2.24 / −2.24 | 1.06 / −0.85 |
| 10 | 3.2 | 0.86 / −0.19 | 2.13 / −2.08 | 1.27 / −0.98 |
| 11 | 2.2 | 1.22 / +0.90 | 1.86 / +0.57 | 1.04 / +0.50 |

D underestimates subject 5 by 1 point on average (regression to the mean).

### SHAP for D (`shap_main.csv`, `shap_pairs.csv`, `shap_items.csv`)
Additivity asserted on every fold of every repeat (|base + Σ attributions − prediction| ≤ 1e-5,
the float32 tolerance of the D-017 amendment).

**Main effects (mean |SHAP|, points):** hip flexion at KFmax **0.41 ± 0.05**, knee flexion at
KFmax 0.15, hip flexion at IC 0.11, lateral trunk lean 0.10, |L − R| medial knee offset at IC
0.08, trunk flexion at IC 0.07. All 27 raw measurements rank above all 19 checklist columns. The checklist
total is 0.005 and every item ≤ 0.004.

- **The model ignores the checklist.** It was given the checklist's items and total (D-016) so it
  could start from the baseline and correct it. It doesn't. Each item's effective weight (mean
  SHAP when scored 1 minus when scored 0) is |w| ≤ 0.008 points, against 1 point in the
  checklist, i.e. **every item is overridden to ≈ 0**. That is consistent with the baselines:
  even bias-corrected, the checklist predicts worse than the mean (A0 beats A′).
- **The top feature is mostly a subject trait.** 77 % of the variance of hip flexion at KFmax is
  between subjects (y: 51 %). Correlation with y is −0.56 across trials but only −0.22 within
  subjects. Ordered by it, subject 5 has the least hip flexion (75.9° vs 89–118°) and the
  highest y. The direction is plausible (less hip and knee flexion at peak = stiffer landing;
  mocap items 2 and 16 correlate 0.65 and 0.62 with y). But with 9 subjects, "this person lands
  stiffly" can't be separated from "this person's video gives a low hip angle" (body shape,
  camera rig). Read it as a between-subject association, not a trial-level measurement.

**Interaction pairs, top 10 by mean |interaction| (2|φij|, points):**

| Pair | mean \|int\| | top-5 share | Stable? | Plausible? |
|---|---|---|---|---|
| hip_flex_kfmax × knee_medial_offset_ic_asym | 0.027 | 80 % | stable | **Artefact.** \|L − R\| knee offset at IC is 2× higher in asymmetric trials (median 0.10 vs 0.05 hip widths): a proxy for the scripted trial variant |
| hip_flex_kfmax × foot_prog_max_worse | 0.022 | 85 % | stable | **Artefact.** BlazePose foot rotation is unusable (T13b: r 0.24, LoA about ±52°); the model splits on noise |
| hip_flex_kfmax × knee_medial_offset_ic_worse | 0.019 | 55 % | stable | **Not interpretable.** Absolute medial offset is biased against the reference (+0.39 hip widths, ICC 0.05) and never validated; only its change validated |
| knee_flex_ic × hip_flex_kfmax | 0.017 | 60 % | stable | Plausible direction (low knee flexion at IC with a stiff hip = a sagittal-stiff pattern, the LESS items 1 / 16 construct), but small |
| hip_flex_kfmax × fppa_ic_worse | 0.014 | 40 % | unstable | – |
| knee_flex_kfmax × trunk_flex_disp | 0.013 | 25 % | unstable | – |
| hip_flex_ic × hip_flex_kfmax | 0.011 | 30 % | unstable | – |
| hip_flex_kfmax × stance_width_ic | 0.011 | 20 % | unstable | – |
| hip_flex_kfmax × foot_prog_min_worse | 0.011 | 15 % | unstable | – |
| knee_flex_kfmax × foot_prog_min_worse | 0.010 | 20 % | unstable | – |

None of the top 10 is an item × its own raw measure ("re-thresholding"). Every pair contains
the dominant main effect. The largest interaction (0.027) is 7 % of that main effect, and D's
MAE equals C's (depth 1, no interactions possible). With the synthetic control
(`tests/test_model.py`) in mind, these are the dominant feature's splits being refined, not
combinations that change predictions.

### Single view (`results.csv`; same partitions; items 1–4, 12–14, 16 and their raw features MISSING)
| Model | MAE | ICC(2,1) | Penalty vs two_view (MAE) |
|---|---|---|---|
| A0 | 1.11 ± 0.01 | −0.04 | (different rows: subject 2 has 6) |
| A | 1.37 ± 0 | 0.13 | −1.27 (A two_view is biased by +2.56) |
| A′ | 1.43 ± 0.04 | 0.11 ± 0.01 | −0.32 |
| C | 1.11 ± 0.09 | 0.05 ± 0.13 | +0.10 |
| D | 1.11 ± 0.09 | 0.04 ± 0.13 | **+0.10** |

Single-view D equals the training mean (D vs A0: +0.00 ± 0.09, wins 10 / 20). Without the
sagittal features (hip and knee flexion at KFmax), the model has nothing.

## Verdict
**(1) Does the AI beat the checklist on video?** Against the checklist, yes, in every repeat:
D's MAE is 1.01 vs 2.64 (A) and 1.75 (A′, bias-corrected), ICC 0.30 vs 0.12 / 0.24. But the
checklist is a weak bar: **predicting every trial at the training mean (A0) already beats the
bias-corrected checklist** (MAE 1.14 vs 1.75). Against that null model, D is better by
0.13 ± 0.06 points (20 / 20 repeats; permutation p = 0.015). The gain is real on this data
and small: 0.13 points on a 0–19 scale whose labels span 1–6. Limits of agreement stay at
±2.4 points, ICC 0.30 is poor agreement, and D never flags a single trial at ≥ 5. The gain
lives in bilateral trials (MAE 0.90, ICC 0.50) and is absent in asymmetric ones (ICC ≈ 0).
The model does not "start from the checklist and correct it": it ignores the checklist
entirely and predicts from raw sagittal angles at peak flexion.

**(2) Did combinations add anything beyond depth 1?** **No.** D − C = +0.00 ± 0.04 MAE (D wins
9 / 20), E − D = +0.00 ± 0.02. Four interaction pairs are stable, but all are small (≤ 7 % of
the main effect) and hang off one dominant feature. Two are data artefacts (trial-variant proxy,
noisy foot rotation), one is not interpretable (unvalidated absolute knee offset), and one is
plausible but too small to matter. This is the CP1 C8 outcome: the depth-2 model adds nothing
over an additive model on this data.

**(3) What do 9 subjects allow us to claim?**
- *Can claim:* on OpenCap (9 adults, 50 two-view trials), a fixed, untuned XGBoost on BlazePose
  features agrees with mocap-rule LESS slightly better than the training mean and clearly better
  than the BlazePose checklist (mean ± SD over 20 stratified subject-wise resamplings; subject-level
  permutation p = 0.015). The rule-based checklist on video is worse than no measurement at all
  for estimating mocap-rule LESS. Single view carries no usable information about it.
- *Cannot claim:*
  - generalisation to other people, cameras or ages;
  - anything about flagging at ≥ 5 (5 positives, 3 from one subject; the model never predicts it);
  - that the model detects landing quality within a person (its main feature is 77 %
    between-subject);
  - that combinations of measurements matter;
  - anything about rater-scored LESS or injury (labels are mocap-rule LESS, D-015).
- With 9 subjects, the test folds hold 3 people. The SDs above are spread over resamplings of the
  same 9 people, not sampling error for the population; the population uncertainty is larger.
