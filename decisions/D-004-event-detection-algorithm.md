# D-004 Initial-contact detection algorithm

- **ID:** D-004
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
CP1 specifies the ankle vertical-velocity zero-crossing held for k frames. The app's
Dart detector (`app/lib/domain/landing_events.dart`) uses a ground-position
tolerance (`groundToleranceFraction`), tuned on synthetic data. Decide by evidence:
in P3, run both against force-plate initial contact on OpenCap; the one with more
trials within ±2 frames becomes the spec, and the other implementation is changed
to match. Until then neither is "correct".

Scoring (P1 inventory, 2026-10-14): each candidate's error is measured against
**force-plate IC (true contact)**, because the deployed app has no force plate; never against
a kinematic control. Report bias (median, mean) and spread (IQR, % of trials within ±1 and
±2 frames). The same detector run on mocap markers is reported alongside as its floor, not as
the target. For scale: a velocity-zero-crossing detector on OpenCap's 3D keypoints is +38 ms
(median) late against the plates, and +30 ms even on mocap markers (0 % within ±1 frame, 76 %
within ±2 frames; `ml/spikes/2026-10-14-opencap-inventory/README.md`).

**Pre-registered 2026-10-14, before any BlazePose result exists:**
- **Third candidate:** peak vertical deceleration of the ankle/heel (the impact spike), searched
  within the descent (after peak downward velocity, before the first upward movement).
- **Bias correction:** each candidate may carry one constant bias correction (ms), estimated on
  the training folds only and applied unchanged to the evaluation fold. Never estimated on, or
  tuned with, evaluation folds (CLAUDE.md rule 8).
- **G0 is unreachable for velocity zero-crossing:** even on mocap markers it is +30 ms late
  (median) and only 76 % of feet are within ±2 frames (P1 inventory). CP1's G0 criterion
  (≥ 90 % within ±2 frames) cannot be met by that family without the bias correction, and the
  marker floor shows the limit even with perfect positions.
- **P3 reports all three candidates** (CP1 velocity zero-crossing, the app's ground-position
  tolerance, peak deceleration), each raw and bias-corrected, against force-plate IC: median and
  mean bias, IQR, and % within ±1 and ±2 frames, plus the marker-control floor for each.

## Why
The spec and the implementation already disagree, and the app's value was tuned only
on synthetic data. Force-plate contact on OpenCap is an independent reference that
can settle it.

IC timing error matters directly for labels and features: at ~500–800°/s knee flexion
velocity during landing, 30 ms of IC lag is about 15–25° of knee-flexion error at IC, enough to
flip LESS item 1 (knee flexion < 30° at IC). Labels (D-001) therefore use force-plate IC.

## Verdict (2026-10-14, T13b, recorded by the project owner)
**The impact detector (candidate iii: peak upward acceleration of the ankle within the D-010
descent window) becomes the IC spec.** Evidence (`ml/spikes/2026-10-14-kinematics-events/`),
against force-plate IC, % of feet within ±2 frames after LOSO bias correction:

| Input | (i) CP1 velocity | (ii) app ground tolerance | **(iii) impact** |
|---|---|---|---|
| BlazePose frontal, D-011 clock-corrected (17 trials, 34 feet) | 38.2 % | 20.0 % (4 feet failed) | **100 %** (±1 frame: 73.5 %) |
| Mocap ankle markers, the floor (54 trials, 108 feet) | 81.5 % | n/a | **99.1 %** |
| BlazePose frontal, uncorrected (pre-registered; video off the mocap clock) | 33.3 % | 19.6 % | 25.9 % |

- **Left/right contact offset** (clock-free, uncorrected, 54 trials): impact is within one frame
  in 83 % of trials, the app rule in 63 %, CP1 velocity in 30 %.
- The pre-registered rule ("highest corrected % within ±2 frames on BlazePose frontal") picked
  CP1 velocity on the uncorrected data. That ranking rested on the dataset's clock error (D-011);
  on clock-corrected data the same rule picks impact.
- **G0 row 2 (≥ 90 % within ±2 frames): PASS** on the 17 clock-corrected trials. It can't be
  tested on the other 37 (`OFFSET_UNRESOLVED`).
- **Bias correction:** the impact detector's LOSO offset on clock-corrected video is 0 frames.
  The correction covers a constant offset only. Per this decision it is estimated on training
  folds, never on evaluation folds (CLAUDE.md rule 8).

**Open item (not explained):** raw, the impact detector is +1.1 ms against the plates on
clock-corrected video but +38 ms on mocap ankle markers (about 2 frames apart).
- Candidate causes: the BlazePose ankle decelerates earlier than the lateral-malleolus marker
  (different points, both filtered alike), or the D-011 offsets carry about 2 frames of bias.
- The offsets agree with the independent IK-based lags to −0.27 frames (median), which argues
  against the second.
- A constant difference of this kind is what the LOSO bias correction absorbs. It affects
  deployment only if it is not constant across people or cameras.

**Consequence for the app:** its ground-position detector (candidate ii) is not the spec and
can land on the rebound (D-010). The app adopts the impact detector, with the D-010 descent
window, in an app session.

## What it invalidates
Ch3 §3.4.2: the CP1 velocity zero-crossing is replaced by the impact (peak deceleration)
detector. The app's `detectLandingEvents` ground-tolerance rule is replaced too.

## Thesis sections to update
Ch3 §3.4.2.

## SV sign-off date
