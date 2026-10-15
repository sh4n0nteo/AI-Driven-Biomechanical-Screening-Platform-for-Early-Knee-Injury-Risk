# D-017 Model ladder, fixed configurations and validation (pre-registered)

- **ID:** D-017
- **Date:** 2026-10-15
- **Status:** ACCEPTED (owner decision 2026-10-15; SV sign-off pending)

Everything here is stated **before any result exists**. Nothing is tuned (CLAUDE.md rule 8).

## What changed
### Target and data
- y = `mocap_rule_less_total` (D-015). Binary flags at 4 / 5 / 6 are thresholds of the predicted
  total, descriptive only. The items-5/15-excluded total (D-014 §5) is identical to y on all 60
  trials (items 5 and 15 are 0 everywhere), so it is reported as identical, not rerun.
- Primary rows: the D-014 §7 included set (two_view 50 trials, single_view 54), 9 subjects.
  Inputs: D-016.

### Ladder (identical folds for every model)
| Model | What | Fitted on the training fold |
|---|---|---|
| A0 | Training-fold mean of y (null model) | the mean |
| A | Video checklist total (frozen rules on BlazePose) | nothing |
| A′ | Checklist total + training-fold mean of (y − checklist total) | one constant (the kind of correction D-004 allows) |
| B | Ridge, alpha = 1.0, on standardised features; median imputation | imputer, scaler, coefficients |
| C | XGBoost depth 1 (additive, no combinations) | trees |
| **D** | **XGBoost depth 2: PRIMARY** | trees |
| E | XGBoost depth 3: secondary | trees |

D is primary and E secondary; this is never swapped after results.

**Shared fixed config, C–E:** objective `reg:squarederror`, `n_estimators` 200, `learning_rate`
0.05, `min_child_weight` 3, `subsample` 0.8, `colsample_bytree` 0.8, `reg_lambda` 5,
`reg_alpha` 0, `missing` = NaN, `base_score` = training-fold mean of y, `n_jobs` 1, seed from
`GLOBAL_SEED`. Small steps and strong regularisation suit ~33 training rows; identical settings
mean the only difference between C, D and E is depth, i.e. whether combinations are allowed.
No early stopping. All predictions are clipped to [0, 19].

A0 and A′ were added by the owner (2026-10-15) to the CP1 / prompt ladder: A is biased by
+2.6 points (T13b), so any model that learns the mean beats A on MAE without learning anything
about the landing. **D vs A′ is the primary comparison.**

### Outer validation (no inner loop, no fixed test set, D-002)
- **Subject-wise 3-fold, stratified, × 20 repeats.** The 9 subjects are split into tertiles of
  their mean y (ties broken by subject id); each fold gets one subject from each tertile. That
  gives 36 distinct partitions; 20 distinct ones are drawn with a generator seeded from
  `GLOBAL_SEED`. Stratification follows D-002 ("stratified"); it keeps subject 5 (the only
  subject with mean y ≥ 5) from sharing a test fold with the next-highest subjects. y is used
  only to assign subjects to folds.
- Every split function takes `groups` and asserts no subject is in two partitions.
- **Metrics per repeat on the pooled out-of-fold predictions** (each row is predicted exactly
  once per repeat), then **mean ± SD over the 20 repeats** (rule 6). Never one split.
  Model A has no training, so its SD is 0 by construction.
- Metrics vs y: MAE (points), RMSE, ICC(2,1), Bland–Altman bias and 95 % limits; at ≥ 5 the
  confusion matrix (counts), sensitivity, specificity, κ; at 4 and 6 the same, descriptive.
  Reported overall, by trial variant (bilateral / asymmetric) and per subject.

### Paired comparisons, permutation, SHAP
- Per repeat (same folds): D vs A′ (primary), D vs A0, D vs A, D vs C, B vs A′. Reported:
  mean ± SD of the MAE difference and the share of the 20 repeats where the first model wins.
- **Permutation test for D:** 200 permutations of the 9 video subjects; subject s's rows get the
  targets of π(s), matched by (trial variant, trial rank within variant), from the label file
  (all 3 + 3 trials exist for every subject). The full outer scheme is rerun per permutation.
  p = (1 + #{permuted mean MAE ≤ true mean MAE}) / 201.
- **SHAP for D:** TreeSHAP main effects and interaction values from XGBoost itself
  (`pred_contribs`, `pred_interactions`) on every outer test fold. Additivity asserted (base +
  attributions = unclipped prediction within 1e-6). Pair ranking by mean |interaction|; a pair
  in the top 5 in < 50 % of repeats is **unstable** and not reported as a finding. An
  interaction between an item and the raw measure behind that item is labelled
  "re-thresholding", not a combination. Correlated inputs share credit arbitrarily, so main
  effects are reported as "where the model put credit", not as causes.
- **Single view:** A0, A, A′, C, D on the single_view matrix, same folds; penalty vs two_view.

## Amendments (2026-10-15, before any result on real data)
- **SHAP additivity tolerance 1e-6 -> 1e-5.** XGBoost computes attributions and predictions in
  float32 (eps 1.2e-7); on the synthetic test the sum was off by 2.9e-6, i.e. rounding, not a
  wrong attribution. 1e-6 is below float32 precision for this model size.
- **"D beats C" is not evidence of combinations by itself.** The synthetic control
  (`tests/test_model.py`) shows depth 2 also beats depth 1 on a purely additive target under
  the fixed 200-tree budget (it fits sums faster). Evidence for combinations = stable SHAP
  interaction pairs; the D vs C comparison is reported with this caveat.

## Why
At 9 subjects a fixed test split leaves 3 subjects and any tuning loop overfits the folds
(D-002). Fixing the ladder, the configs and the comparisons before results is the only way the
comparison means anything. The depth ladder is the test of "combinations": if depth 2 does not
beat depth 1, the checklist's additive form loses nothing on this data.

## What it invalidates
CP1 §3.4.3 tuning (TPE), Table 3.11 hyperparameter search, the classifier ladder; D-002's
"≤ 20-point grid" option (not used).

## Thesis sections to update
Ch3 §3.3.3 (validation), §3.4.3 (models, fixed configs), §3.6 (metrics, comparisons,
permutation, SHAP stability rule); Ch4 results.

## SV sign-off date
