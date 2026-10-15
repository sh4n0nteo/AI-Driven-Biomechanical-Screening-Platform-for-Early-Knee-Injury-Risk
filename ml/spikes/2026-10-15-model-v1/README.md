# 2026-10-15 Model v1: regression on mocap-rule LESS from BlazePose

## Question
Does a model on BlazePose features estimate the mocap-rule LESS total (D-015) better than the
video checklist (the frozen rules on BlazePose)? Do combinations (depth ≥ 2) add anything
beyond an additive model (depth 1)? Pre-registered in D-016 (inputs) and D-017 (ladder,
configs, validation).

## Baseline freeze (before any learned-model code)
The harness (`aclscreen.eval.cv`), the baselines (`aclscreen.model.baselines`) and the results
below were committed before any ridge or XGBoost code existed; the freeze commit's hash is
recorded in the next commit. `git log` order is the evidence that the baselines weren't tuned
after the model.

Run:
```
cd ml && .venv/bin/python spikes/2026-10-15-model-v1/build_features.py
.venv/bin/python spikes/2026-10-15-model-v1/run_baselines.py
```

Matrix (`matrix_report.json`, `feature_dictionary.csv`): two_view 50 included rows / 54 (subject
2 has 2), single_view 54; 9 subjects; 46 input columns, i.e. more than rows / 2 (and more than
the ~33 training rows per fold). Constant in two_view: items 5, 10, 13, 14 and n_measured. In
single_view, 20 columns are all NaN by design (D-013, D-014 §4) and item 17 is NaN in 76 %.

Folds: 20 distinct stratified subject partitions (`partitions.json`), drawn on two_view and
applied unchanged to single_view.

**Baselines, pooled out-of-fold per repeat, mean ± SD over 20 repeats** (`baseline_results.csv`):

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
