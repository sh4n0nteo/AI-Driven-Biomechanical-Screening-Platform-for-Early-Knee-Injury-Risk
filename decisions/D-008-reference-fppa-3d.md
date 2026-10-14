# D-008 Reference FPPA/KASR in 3D on the anatomical frontal plane

- **ID:** D-008
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
The reference (label-side) frontal-plane projection angle (FPPA) and knee-to-ankle
separation ratio (KASR) are computed in 3D from the mocap markers, projected onto the
participant's **anatomical frontal plane**, not into Cam2's image. The plane is vertical, and its
normal is the horizontal pelvis facing direction (mean ASIS − mean PSIS over the frames before
force-plate IC), the same vector the P1 inventory uses for camera viewing angles
(`aclscreen.data.opencap.facing_direction`).

The BlazePose (classifier-input) FPPA/KASR stays a 2D image measure from the frontal camera.

## Why
- **Camera projection is unreliable at landing.** The OpenCap camera chain (default intrinsics,
  identical across all 45 cameras) puts mocap foot markers about 80 px (out of 1280) off the
  shoes at the landing spot in Cam2, while it is accurate on the box (P1 inventory,
  `ml/spikes/2026-10-14-opencap-inventory/README.md`, B4). A reference computed through that
  projection would carry a camera-calibration error into every label.
- **The anatomical plane is the definition we want.** FPPA is meant to describe knee valgus
  relative to the body, not relative to wherever a camera happened to stand.
- **Obliquity goes where it belongs.** Cam2 is 0.7–7.0° off frontal. Computed this way, that
  obliquity shows up in the BlazePose-vs-mocap disagreement, which RQ2 is meant to measure,
  instead of being hidden inside the reference.

Known limitation (stated in the inventory): there is one lateral knee marker per side, so the 3D
knee centre is biased laterally unless a documented offset model is used. That is a
reference-accuracy issue, reported, not tuned.

## What it invalidates
Any CP1 text that defines the reference FPPA/KASR as measured in the frontal camera's image.

## Thesis sections to update
Ch3 label derivation (FPPA/KASR definitions for LESS items); Ch3 L2/RQ2 evaluation description
(the error now includes camera obliquity).

## SV sign-off date
