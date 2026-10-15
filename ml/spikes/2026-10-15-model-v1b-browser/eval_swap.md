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

## Update 2026-10-16: GPU delegate wins the D-020 addendum rule; ship the GPU JSON
By the pre-registered rule (D-020 addendum, `gpu/README.md`), **GPU becomes the default
delegate**: D's MAE on GPU features is 1.066 ≤ 1.13, and D beats A0 in 20 / 20 repeats. The
displayed range must use the limits measured on the delegate that ships, so the app session
installs **`model_v1b_gpu_eval.json`**, not `model_v1b_eval.json`.

| File | Delegate | D MAE | D limits (estimate − reference) | Range shown | Source README | Use |
|---|---|---|---|---|---|---|
| `model_v1b_gpu_eval.json` | **GPU (ships)** | 1.07 ± 0.05 | −0.16 [−2.69, +2.37] | [estimate − 2.37, estimate + 2.69] | `gpu/README.md` | **install this one** |
| `model_v1b_eval.json` | CPU | 1.07 ± 0.06 | −0.14 [−2.70, +2.42] | [estimate − 2.42, estimate + 2.70] | `README.md` | kept: the right file if the app ever ships CPU |

Both are complete: every number is from the matching README, `version` is `model-v1b-gpu` /
`model-v1b`, and the SHA-256 is pinned. Tried against the app's parity test without app edits,
the GPU JSON passes every assertion except the same hard-coded "Single-view D equals the
training mean" (single-view D is worse than the mean on GPU as well). The 8 literal-number
tests above fail too, checked by running the full suite with the GPU JSON (9 failures, the same tests; GPU ranges: fixture A 0.8 to 5.9, fixture D 0.0 to
4.5; D MAE "1.07 ± 0.05").

**Added to the app session's list:**
- switch `PoseDelegate` to GPU by default, with WASM-CPU as the fallback where WebGL2 isn't
  available (CP1 §3.2.1 allows this for pose);
- install `model_v1b_gpu_eval.json` as `shared/model_v1_eval.json`;
- re-run `tool/network_audit.mjs` with the GPU delegate.

The range for a CPU fallback run is then nominally GPU's, a P6-sized input difference that
was not evaluated for CPU-on-GPU-limits. Say so in the app, or show no estimate on the
fallback; that is the app session's call.
