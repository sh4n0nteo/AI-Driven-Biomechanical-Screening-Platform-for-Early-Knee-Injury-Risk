# Landing score and checklist review

## Question and data

Can an item-by-item model improve the estimated motion-capture-rule LESS score, and can a second reading identify landings worth inspecting frame by frame? The target is the total obtained by applying this project's LESS rules to laboratory motion capture. The data contain no subsequent injury outcomes.

The analysis pairs camera-derived items from the archived, aligned browser CPU evaluation with independent labels in the mocap manifest. The two-view analysis includes 48 complete trials from nine participants. Four reference scores reached five points, three from the same participant. The single-view analysis includes 54 trials from nine participants, with five reference scores reaching five across three participants.

## Evaluation

Each of the 20 archived three-fold partitions holds out whole participants. The same participants and trials appear across repetitions. Standard deviations describe variation across those partitions. There is no external test cohort. All thresholds follow the existing rule file. This exploratory follow-up was designed after the earlier model results were known.

The candidate estimates reference points for each video checklist item. Each participant contributes equal total weight in training. For each observed item category, one participant-equivalent of the training marginal shrinks its conditional mean. Missing or previously unseen categories use the training marginal. The total is the sum of the expected points across the 17 items. Every conditional mean, marginal and checklist offset used during evaluation was fitted to that fold's training participants. The existing tree uses additional continuous kinematics. Its figures below come from the archived evaluation on the identical cohort and partitions. The script refits the new candidate and reproduces the archived checklist and training-mean figures.

## Results

Counts are means ± sample SD per repeat at the existing five-point cut-off. Error is mean absolute error in LESS points. The four two-view reference-high and 44 reference-below trials are the denominators for the last two columns.

| Two-view method | Mean absolute error | Reference-high flagged | Reference-below flagged |
| --- | ---: | ---: | ---: |
| Training mean | 1.164 ± 0.021 | 0 ± 0 | 0 ± 0 |
| Unadjusted video checklist | 2.125 ± 0.000 | 3 ± 0 | 26 ± 0 |
| Bias-corrected checklist | 1.357 ± 0.136 | 3 ± 0 | 3.40 ± 0.94 |
| Per-item model | 1.096 ± 0.017 | 0 ± 0 | 0 ± 0 |
| Existing XGBoost point estimate | 1.028 ± 0.051 | 0 ± 0 | 0 ± 0 |

On the 54 single-view trials, mean absolute error was 1.115 ± 0.019 for the per-item candidate, 1.179 ± 0.090 for the existing tree and 1.107 ± 0.013 for the training mean. The app shows the measurable checklist items for this capture setup. See the accompanying CSV for all methods, RMSE, cutoff confusion counts, sensitivity and specificity.

## Release decision

Use XGBoost for the two-view numerical estimate, its measured limits of agreement and TreeSHAP explanation. A separate review cue uses the bias-corrected two-view checklist. It prompts inspection of individual pose frames even if the tree estimate is below five. This decision addresses a missed-review pattern. It is not evidence that the tree's numerical accuracy increased.

For future eligible CPU recordings the full-cohort fitted excess is 94 points across 48 trials. Subtract 94/48 from the raw checklist, bound the result to the score scale and compare the full-precision value against the shared cut-off. For example, a seven-point checklist gives 5.0417 and prompts review. Require successful screening, two actual CPU runs and all 17 items measured. Demo, single-view, incomplete and mixed/GPU runs do not use this calibration. The agreement interval applies to the tree estimate only. Absence of a cue gives no clearance.

Independent participants, especially higher-scoring landings, are needed to establish how often this workflow would miss or unnecessarily flag new recordings.

## Reproduce

From the project root, in the project's Python environment, run the following commands. All inputs are bundled aggregate or previously exported trial measurements. No video or external data directory is required.

```sh
PYTHONPATH=ml/src python ml/spikes/2026-11-27-checklist-review/evaluate.py
```

The command checks the saved aggregate results, archived baselines and both bundled copies of the full-cohort offset. Passing `--write` regenerates the CSV.
