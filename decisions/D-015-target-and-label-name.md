# D-015 Modelling target and label name: continuous "mocap-rule LESS"

- **ID:** D-015
- **Date:** 2026-10-14
- **Status:** ACCEPTED (owner decision 2026-10-14; SV sign-off 2026-10-15)

Recorded after the T13b labels result (`ml/spikes/2026-10-14-labels/`) and **before any
modelling**. It applies the recovery plan's pre-written response to a G0 row 5 failure. No item
definition, threshold or rule changes: the rules stay frozen at `5aac48c`.

## What changed
**Trigger.** G0 row 5 FAILS on the majority reading. Only 5 / 60 mocap trials are positive at
LESS ≥ 5, and 0 subjects are positive in a majority of their trials. It passes only on the "any
trial positive" reading, with exactly 3 subjects, 3 of the 5 positives from subject 5. A binary
classifier at ≥ 5 can't be trained or evaluated with subject-wise splits (CLAUDE.md rule 5).

1. **Primary target:** the continuous mocap-rule LESS total (0–19, measurable-only: MISSING
   counts 0, D-014 §7), modelled as **regression**.
   - Primary metrics against the labels: ICC(2,1), MAE and Bland–Altman (bias, 95 % limits).
   - The binary agreement of the **predicted** total at ≥ 5 (the app's flag; κ, sensitivity,
     specificity, confusion matrix) is reported **descriptively**.
   - As before, results are exported as mean ± SD over repeated resamplings (rule 6).
2. **Secondary:** binary at ≥ 4, **descriptive only**. No claims at this number of positives
   (25 trials, 8 subjects, 60 % of them asymmetric trials).
3. **Name.** The labels are renamed everywhere to **"mocap-rule LESS"**: code, column names,
   READMEs, the G0 report. Results are worded as "agreement with mocap-rule LESS", never as
   "LESS".
   - The file becomes `data/manifests/mocap_rule_less.csv`, with columns `mocap_rule_less_total`,
     `mocap_rule_less_total_prorated`, `mocap_rule_less_total_excl_5_15` and
     `mocap_rule_less_ge{4,5,6}`.
   - Its values are identical to the frozen labels (`f0f7321`).
4. **Sensitivity analysis.** The pre-registered "items 5 and 15 excluded" variant (D-014 §5)
   applies to the continuous target too: `mocap_rule_less_total_excl_5_15`, with the same
   metrics, reported alongside.
5. **Item definitions are not revised.** Items 1, 5, 7 and 12–15 are reported as a **finding**:
   exact-timing kinematic operationalisations of visual LESS items systematically differ from
   rater scoring. CP1 limitation 2, now measured, with this evidence:
   - **Item 1 (knee flexion at IC):** 97 % positive vs 4 % in rater-scored youth data. Knee
     flexion is read at force-plate IC (true contact, 20 N), where reference flexion spans about
     9–37°. A rater judges contact visually, probably later, with the knee more flexed (not
     tested).
   - **Item 7 (stance wide):** 95 % positive vs 1 % in rater-scored data. The shoulder markers
     are 292 mm apart (median, at IC) against 409 mm between the lateral malleoli, so stance width
     in shoulder widths sits above 1.2 in almost every trial. Item 8 is its mirror (0 % vs 77 %).
   - **Items 5 and 15 (knee valgus):** 0 % vs 15 % / 58 %. The only knee markers are lateral
     epicondyle markers, which place the reference knee about 0.38 hip widths lateral of the
     BlazePose knee (T13b).
   - **Items 12–14 (displacements):** 0 % vs 28–41 %. Measured displacements always clear the
     published 45° and 0° thresholds; raters apply visual judgement.

## Why
- **The binary target doesn't hold up.** With 5 positives, most subject-wise test folds have no
  positive at all, so κ, sensitivity and specificity would be undefined or rest on one subject.
- **A continuous total keeps the evidence.** It uses all 60 trials and the full 1–6 spread of
  totals, and it keeps the app's flag (≥ 5) as a reported read-out.
- **The name says what the labels are.** They measure agreement with a rule set applied to mocap.
  The finding above shows that rule set differs from rater-scored LESS, so calling the labels
  "LESS" would overstate them.
- **Revising items now would be post-hoc tuning** (CLAUDE.md rule 8). The mismatch is itself a
  result for the thesis.

## What it invalidates
- CP1's binary LESS ≥ 5 classification target as the primary RQ3 outcome, and its
  classification metrics as primary.
- Any wording that calls the T13b labels "LESS" without qualification (the spike README, the G0
  report, the label CSV's name and columns).

## Thesis sections to update
- Ch1 §1.4.3 (RQ3 wording: "agreement with mocap-rule LESS", regression target).
- Ch3: label derivation (name), modelling (regression; metrics), evaluation (predicted-total flag
  at ≥ 5 descriptive; ≥ 4 secondary).
- Ch4: label distribution; the item-operationalisation finding.
- Ch5: limitation 2, now measured.

## Addendum (2026-10-15, with the SV sign-off; before any model code)
The supervisor approved this target on 2026-10-15. Recorded here rather than in a new D-file,
because the target itself is unchanged. What the addendum makes explicit:
- **Model output = a predicted mocap-rule LESS total**, clipped to [0, 19]. The binary flags at
  4 / 5 / 6 (`less_rules.json` cutoff and sensitivity cut-offs) are derived by thresholding the
  **predicted** total and reported descriptively only (5 positives at >= 5).
- **The model's job:** estimate the mocap-rule LESS total from consumer video (BlazePose only),
  i.e. compensate for video measurement error and use combinations of measurements the additive
  checklist can't. Inputs: D-016. Model ladder, configs and validation: D-017.
- **Further invalidations** (beyond the list above):
  - CP1's classifier framing: recall as the primary metric, Platt calibration of a probability,
    and selection of a decision threshold tau. There is no probability and no tau to choose:
    the cut-offs are the published / sensitivity ones applied to the predicted total.
  - D-003's "M5 returns a probability" and the ONNX TreeEnsembleClassifier: the model is a
    regressor. The export format is decided in the session that does the export (not this one).
  - The app's `decisionThreshold` 0.5 placeholder (D-006 list): the app flags at predicted total
    >= `cutoff`. Changed in an app session.
- **Thesis sections (added):** Ch1 RQ3 wording; Ch3 §3.3.2, §3.4.3 (no calibration, no tau),
  §3.6 (regression metrics primary).

## SV sign-off date
2026-10-15 (supervisor approval of the regression target, reported by the project owner)
