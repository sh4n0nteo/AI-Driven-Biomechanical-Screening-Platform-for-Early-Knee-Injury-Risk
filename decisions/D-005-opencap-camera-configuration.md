# D-005 OpenCap camera configuration

- **ID:** D-005
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
OpenCap has no true sagittal camera: Cam2 is near frontal (0.7–7.0°); the most lateral
cameras are obliques at 60–67° (measured in the P1 inventory, table below). CP1's "two-view" configuration
(frontal + sagittal) becomes "frontal + most-lateral oblique" on this dataset, and
side-view accuracy is reported at the measured obliquity. Single-view = frontal
camera + BlazePose depth, as planned.

## Why
The dataset's camera rig doesn't have the configuration CP1 assumed.

Measured in the P1 inventory (2026-10-14, `ml/spikes/2026-10-14-opencap-inventory/`).
Angle between the participant's facing direction (pelvis, before landing) and the direction to
the camera at initial contact: 0° = front, 90° = side. Median over 6 trials per subject;
classes from `shared/pipeline_config.json` (frontal < 20°, sagittal > 70°).

| Camera | Median across 9 subjects | Range | Class |
|---|---|---|---|
| Cam2 | 2.3° | 0.7–7.0° | frontal (best frontal for all 9) |
| Cam1 | 35.0° | 30.4–36.5° | oblique |
| Cam3 | 32.8° | 30.4–38.1° | oblique |
| Cam4 | 59.0° | 53.6–63.6° | oblique |
| Cam0 | 63.0° | 60.0–67.2° | oblique |

- No camera is sagittal (max 67.2°) and none is behind the participant (no L/R mirroring).
- The most-lateral oblique is Cam0 for 7 subjects and Cam4 for subjects 7 and 8, at 60.3–67.2°.
- Subject 8's rig is mirrored (Cam0/1 on the participant's left), so the camera side comes from
  the per-subject `side` column in `data/manifests/opencap_cameras.csv`, never from the camera
  number.
- The most-lateral camera sees the right side in 8 of 9 subjects (left knee occluded); in
  subject 7 it sees the left side (right knee occluded).

## What it invalidates
Ch3 capture-configuration text, the L2 evaluation description.

## Thesis sections to update
Ch3 capture configuration; L2 evaluation description.

## SV sign-off date
