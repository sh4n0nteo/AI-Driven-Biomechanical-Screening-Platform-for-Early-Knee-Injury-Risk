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

The counts (9 subjects, 54 trials) are still unverified; the P1 OpenCap inventory
confirms or corrects them.

## What it invalidates
Ch3 §3.3.3, §3.4.3 tuning, Table 3.11.

## Thesis sections to update
Ch3 §3.3.3, §3.4.3 (Table 3.11).

## SV sign-off date
