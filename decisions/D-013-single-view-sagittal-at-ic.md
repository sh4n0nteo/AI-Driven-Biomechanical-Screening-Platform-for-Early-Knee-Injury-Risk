# D-013 Single view: sagittal angles at IC are "not measurable from one camera"

- **ID:** D-013
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
In single-view capture (frontal camera only, D-005), the app no longer estimates LESS items
that need a **sagittal angle at initial contact**. It shows them as **"not measurable from one
camera"**:
- item 1: knee flexion at IC;
- item 2: hip (trunk–thigh) flexion at IC;
- item 3: trunk flexion at IC;
- item 4: ankle plantar flexion at IC (toe-to-heel).

These items are not scored, not imputed and not shown as zero. The LESS total, and anything
derived from it, must carry the fact that it was computed from a reduced item set in single-view
mode. How it carries that (e.g. a "partial LESS" flag, or the items listed as missing) is
decided with the app change. The app change is made later, together with D-012.

## Why
T13b, single view (world landmarks, D-012) against mocap at force-plate IC
(`ml/spikes/2026-10-14-kinematics-events/`):

| Item | Measure at IC | Clock-corrected (17 trials, 34 feet) | Uncorrected (pre-registered, 108 feet) |
|---|---|---|---|
| 1 | Knee flexion | r 0.22, ICC 0.16, MAE 9.6°; on the same near feet as two-view: **r 0.005** (two-view 0.70) | r 0.00, ICC 0.00 |
| 2 | Hip flexion (trunk–thigh) | r 0.75 but ICC 0.29, bias **−16.4°** (LoA −29 … −4) | r 0.36, ICC 0.26 |
| 3 | Trunk flexion | r 0.60, ICC 0.47, MAE 7.0° (two-view: r 0.96, ICC 0.83) | r 0.41, ICC 0.39 |
| 4 | Ankle plantar flexion | not validated; needs the heel, which the frontal view does not gate (D-009) | – |

- **Items 1 and 3 have thresholds near the values being measured** (30° and 10°), so an error of
  this size flips the item.
- **Item 2 isn't usable either:** its bias exceeds its threshold.
- **Why not estimate anyway:** an estimated item with r ≈ 0 against the reference would add
  noise to the score while looking like a measurement. Saying "not measurable" is honest and
  keeps the flag's agreement with LESS interpretable.

Out of scope here: the displacement items (12–14, 16) and KFmax. Single-view knee flexion at
KFmax had r 0.38 (corrected), 0.74 (uncorrected), so those need their own decision once the
displacement features are evaluated (P4).

## What it invalidates
Any CP1 text or app behaviour that scores items 1–4 in single-view capture. It doesn't change
two-view capture, where these items are measured from the lateral camera's near leg.

## Thesis sections to update
Ch3 single-view configuration (which LESS items are scored); Ch4 single-view results
(reduced item set); Ch5 limitations.

## SV sign-off date
