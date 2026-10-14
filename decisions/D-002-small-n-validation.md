# D-002 Validation at small n

- **ID:** D-002
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
Use repeated (×20) subject-wise stratified K-fold as the estimate (satisfies C5/C6),
with no fixed test partition. Replace 100-trial TPE with a fixed shallow config
(depth 2–3, strong regularisation) or a ≤ 20-point grid inside inner
leave-one-subject-out. Report bilateral and asymmetric trials separately.

## Why
OpenCap gives 9 subjects with video (54 drop-jump trials). A fixed 70/15/15 subject
split leaves 1–2 test subjects.

Verified by the P1 inventory (2026-10-14, `ml/spikes/2026-10-14-opencap-inventory/`):
- 10 subjects with mocap, force plates and IK: 60 drop-jump trials (30 bilateral, 30
  asymmetric), exactly 3 + 3 per subject. Trial numbers differ by subject.
- 9 subjects with video (subject 6 did not share video): **54 trials, 27 bilateral +
  27 asymmetric**, 5 cameras each (270 synced videos).
- Sex with video: 5 female, 4 male (all 10: 6 female, 4 male).
- L/R force-plate contact offset exceeds one 60 fps frame in 14 / 30 asymmetric and
  0 / 30 bilateral trials, so LESS-positive labels may concentrate in asymmetric trials.
  This is another reason to report the two variants separately.

## What it invalidates
Ch3 §3.3.3, §3.4.3 tuning, Table 3.11.

## Thesis sections to update
Ch3 §3.3.3, §3.4.3 (Table 3.11).

## SV sign-off date
