# Eval-JSON swap (D-020): not committed, owed to an app session

**Outcome (2026-10-16): the app still shows model v1's numbers, knowingly.**

`model_v1b_eval.json` here is the v1b version of `shared/model_v1_eval.json`:
- `version: model-v1b`;
- every number from this spike's README: A0, A, A′, D, D's limits [−2.70, +2.42], the checklist
  bias +2.57 / −0.22, and single view;
- `source` pointing to this README and its SHA-256.

With it copied into `shared/`, `flutter test` failed in 9 tests, so per D-020 the swap was not
committed. `shared/model_v1_eval.json` is unchanged, and with it the app's suite is green
(235 / 235).

## Failing tests with the v1b JSON (no app edits)
| Test | Why it fails |
|---|---|
| `test/policy/model_eval_parity_test.dart`: single view: D equals the training mean, so no estimate is shown | Asserts the README contains "Single-view D equals the training mean". That was v1's result; v1b's single-view D is **worse** than the training mean (README says so). A v1 conclusion is hard-coded in the test |
| `test/data/mock_pipeline_test.dart`: fixture A: … range 0.8 to 5.7: inconclusive | Expected range built from v1's limits; v1b gives 0.8 to 5.9 |
| `test/data/mock_pipeline_test.dart`: fixture D: … range 0.0 to 4.3: below the cut-off | v1b gives 0.0 to 4.5 |
| `test/features/report_test.dart`: scored trial: two A4 pages … | Report text "3.2 (range 0.8 to 5.7)" |
| `test/features/report_test.dart`: below the cut-off: state and range in the report | "1.8 (range 0.0 to 4.3)" |
| `test/features/app_flow_test.dart`: A: inconclusive, estimate with its range on the scale … | Semantics label with v1's range |
| `test/features/app_flow_test.dart`: D: below the cut-off, estimate 1.8 with its range | "1.8 (range 0.0 to 4.3)" |
| `test/features/app_flow_test.dart`: methodology states provenance and the cut-offs at 1440 px | Looks for "1.01 ± 0.05" (v1's D MAE) |
| `test/features/app_flow_test.dart`: methodology states provenance and the cut-offs at 390 px | Same |

The parity test passes on everything else: the README's tables parse, every JSON number matches
the README, the SHA matches, and the cohort / "C, D, E | 0 / 0 / 5 in every repeat" checks hold.

## What the follow-up app session must do
1. Copy `model_v1b_eval.json` to `shared/model_v1_eval.json`. If this README changed since,
   recompute `readme_sha256` and re-check the numbers.
2. **Parity test:** replace the hard-coded "Single-view D equals the training mean" with an
   assertion that doesn't encode a result. For example, single view shows no estimate
   (`singleViewEstimateShown == false`) whatever the single-view numbers are.
3. **The other 8 tests:** derive the expected ranges and MAE text from `ModelEval.current`
   instead of v1 literals, or update the literals to v1b (fixture A: 0.8 to 5.9; fixture D:
   0.0 to 4.5; D MAE "1.07 ± 0.06").
4. **App text:** "model v1" → "model v1b" (Methodology title "How well this works (model v1)",
   ladder label "Model v1 (this app)", the range explanation, doc comments in `model_eval.dart`
   and `main.dart`). Also state, where the app describes performance, that v1b's advantage over
   the training mean is not significant at the subject level (p = 0.065, this README).
