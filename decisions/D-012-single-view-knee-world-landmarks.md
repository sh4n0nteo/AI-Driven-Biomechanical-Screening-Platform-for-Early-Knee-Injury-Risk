# D-012 Single-view knee flexion from BlazePose world landmarks

- **ID:** D-012
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
In single-view capture (frontal camera only, D-005), the app estimates knee flexion with
`FrontalKneeFlexionEstimator` (`app/lib/domain/kinematics.dart`). It calibrates thigh and shank
image heights on standing frames and converts foreshortening into flexion. The proposal is to
replace it with the 3D hip–knee–ankle angle from BlazePose **world landmarks** (metres), as the
Python reference does (`aclscreen.kinematics.sources.single_view`). The app change is made
later, in an app session, after this is accepted.

## Why
T13b (`ml/spikes/2026-10-14-kinematics-events/README.md`), against IK knee flexion, at the
force-plate-based KFmax (time-insensitive), n = 108 trial-feet:

| Method | MAE | Bias | r |
|---|---|---|---|
| App foreshortening estimator (faithful port) | 46.0° | −46.0° | 0.88 |
| World landmarks | 11.1° | −9.8° | 0.74 |

The foreshortening estimator underestimates peak knee flexion by about 46°. Its correlation is
high, but its absolute error makes it unusable for LESS thresholds (e.g. item 12, knee flexion
displacement ≥ 45°). World landmarks are D-005's "frontal + BlazePose depth" and the method
already validated in Python. Results at IC are left out of this comparison because they were
confounded by the dataset's clock offset (D-011); they will be re-reported after D-011 is
applied.

## What it invalidates
The app's single-view knee-flexion method (`FrontalKneeFlexionEstimator`) and its synthetic
test tolerance (within 7° of the side view), which was set on synthetic data only.

## Thesis sections to update
Ch3 single-view kinematics (method); Ch4 single-view results.

## SV sign-off date
