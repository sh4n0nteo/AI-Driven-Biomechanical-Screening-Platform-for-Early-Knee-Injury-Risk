# D-005 OpenCap camera configuration

- **ID:** D-005
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
OpenCap has no true sagittal camera: Cam2 is near frontal; the most lateral cameras
are obliques (angles measured in the P1 inventory). CP1's "two-view" configuration
(frontal + sagittal) becomes "frontal + most-lateral oblique" on this dataset, and
side-view accuracy is reported at the measured obliquity. Single-view = frontal
camera + BlazePose depth, as planned.

## Why
The dataset's camera rig doesn't have the configuration CP1 assumed. The measured
angles go here once the P1 inventory has run.

## What it invalidates
Ch3 capture-configuration text, the L2 evaluation description.

## Thesis sections to update
Ch3 capture configuration; L2 evaluation description.

## SV sign-off date
