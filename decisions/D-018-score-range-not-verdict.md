# D-018 App shows an estimated lab-referenced LESS score range, not a binary risk verdict

- **ID:** D-018
- **Date:** 2026-10-15
- **Status:** PROPOSED (owner decision 2026-10-15; SV sign-off pending, asked 2026-10-15)

Recorded after the model v1 result (`ml/spikes/2026-10-15-model-v1/README.md`, commit
`d3875c8`) and **before any app code changes**. It changes what the app shows, not the model,
the labels or the LESS rules. The app stays on the mock pipeline.

## What changed
1. **Output.** The app no longer shows a binary verdict ("elevated-risk landing pattern" /
   "not flagged") or a confidence band. It shows an **estimated mocap-rule LESS total**
   (0–19, one decimal) **with a range**, and one of five states:

   | State | Rule |
   |---|---|
   | below the cut-off | upper end of the range < cut-off |
   | inconclusive | the range contains the cut-off |
   | above the cut-off | lower end of the range ≥ cut-off |
   | checklist only | single-view capture: no estimate is shown |
   | unable to assess | quality gate or landing detection failed (unchanged) |

   The cut-off is `less_rules.json` `cutoff` (5); it is not duplicated in code.
2. **Range.** The 95 % Bland–Altman limits of agreement of model D (two_view) are stored in
   `shared/model_v1_eval.json`. In `ml/src/aclscreen/eval/agreement.py` the difference is
   `estimate − reference`, with limits [−2.47, +2.38]. So, for a new estimate, the
   mocap-rule LESS value lies in **[estimate − upper, estimate − lower] =
   [estimate − 2.38, estimate + 2.47]**. Both ends are clipped to [0, 19]. The range is a
   population-level agreement interval from 9 subjects; it isn't a per-trial prediction
   interval.
3. **Naming (D-015 §3).** The qualifier lives in the card title: "Estimated mocap-rule LESS
   score", with the subtitle "lab-referenced: LESS rules applied to lab motion capture". State
   labels never say plain "LESS": "Below the cut-off (5)", "Inconclusive: range crosses the
   cut-off (5)", "Above the cut-off (5)".
4. **The video checklist** (the frozen rules on BlazePose, model A) is still shown item by
   item. It's labelled "Video checklist: N errors", with its measured bias on test data
   (two_view +2.56, single_view −0.33) directly underneath. Its total is never shown as the
   result.
5. **Explanations** are kept but recaptioned "What moved the estimate". They're in score
   space (base value + attributions = estimate) and carry the caveat that they describe this
   model on 9 people, not established risk factors.
6. **Removed:** the confidence band, the "model and checklist disagree" banner (it only
   existed to cap the band), the calibrated 0–1 score, and the `decisionThreshold` / band
   margins in `screening_config.dart`.

## Why
Model v1 (D, XGBoost depth 2; mean ± SD over 20 stratified subject-wise resamplings, two_view):
- **It barely beats guessing the average.** MAE 1.01 ± 0.05 against 1.14 ± 0.02 for the
  training mean (A0): −0.13 ± 0.06 points, permutation p = 0.015. ICC(2,1) is 0.30 ± 0.08.
- **Its error is wide.** The 95 % limits of agreement are [−2.47, +2.38], which spans most of
  the label range (1–6).
- **It never reaches the cut-off.** It never estimates ≥ 5: 0 TP / 0 FP / 5 FN at ≥ 5 in
  every repeat, and only 5 of 60 labelled trials are ≥ 5.
- **Single view carries nothing.** Single-view D equals the training mean (D vs A0
  +0.00 ± 0.09, wins 10 / 20).

So the model can't support a binary "elevated / not flagged" call at 5, and a confidence band
on a probability it doesn't produce would be invented. What the evidence does support is "the
estimate is X, and the lab value is probably within ±2.4 of it". Showing that range, and
saying whether it crosses the cut-off, reports the result rather than fixing it (CLAUDE.md
rule 8). With these limits, any two-view estimate between 2.62 and 7.38 is inconclusive, and
that's the honest outcome for most trials.

**Rejected alternative:** keep the binary verdict and add a disclaimer. A disclaimer can't
undo a label: "Not flagged" reads as "fine" even when the range runs past the cut-off. And
since the model never estimates ≥ 5, the verdict would be "not flagged" for every trial.

## What it invalidates
- CP1 FR6 "classify the landing HIGH / LOW risk with a probability".
- The confidence-band design (CP1 UI design; app/README "Confidence always written…",
  "Disagreement caps confidence…", "Classifier cut-off selected on validation data").
- CP1 FR13 wording (reduced confidence for single view): single view now shows the checklist
  only, with no estimate.
- D-015 addendum, line "the app flags at predicted total ≥ `cutoff`": the app now compares
  the **range** with the cut-off, not the point estimate.

## Thesis sections to update
- Ch3 requirements table (FR6, FR13).
- Ch3 UI design (results screen, report, session list).
- Ch4 (app evaluation: what is shown and why; v1 numbers).

## SV sign-off date
