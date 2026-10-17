# D-011 Per-trial video ↔ mocap clock offset (OpenCap dataset artefact)

- **ID:** D-011
- **Date:** 2026-10-14
- **Status:** ACCEPTED (decided and accepted by the project owner on 2026-10-14; SV sign-off pending)

## What changed
OpenCap's `<trial>_syncdWithMocap.avi` files are **not** on the mocap clock. T13b found
that, per trial, the pts axis (frame i ↔ i / 60 s) is offset from the mocap / force-plate
clock by −18 … +11 frames (`ml/spikes/2026-10-14-kinematics-events/`, `sync_check.py`). Every
comparison between video and mocap or force plates **at an instant** (IC vs plates, angles at
IC) needs the offset.

**Estimator (pre-registered before it is run):**
- **References:** OpenCap's own video keypoints (HRNet, 5 cameras, `MarkerData/Video/HRNet/
  5-cameras/<trial>_videoAndMocap.trc`). They are on the mocap clock (T12: contact timing vs
  plates, median residual +7 ms). Each is projected into the camera under test with the
  inventory's H2 projection (`opencap.project_trc`).
- **Tracks:** BlazePose ankle, knee, hip and wrist (both sides) ↔ RAnkle / LAnkle, RKnee / LKnee,
  RHip / LHip, RWrist / LWrist. Image x AND y in pixels. Both cameras (frontal Cam2 and the
  most-lateral camera). The whole clip (drop, landing, rebound). That is 16 tracks per camera,
  32 per trial. BlazePose input = the per-view filtered landmarks (D-009 / D-007).
- **Lag per track:** L such that BlazePose frame i matches the keypoint at time (i − L) / fps,
  by Pearson correlation over every frame where both are finite (≥ 60 frames). The search is
  integer L in −30 … +30, then parabolic sub-frame refinement through the correlation at
  L − 1, L, L + 1. A peak on the search edge is not refined; that track is kept and its edge
  lag counts toward the spread. Correlation is invariant to offset and scale, so the H2
  projection's ~80 px bias at the landing spot (T12) does not move the lag.
- **Trial offset** = median of the track lags.
- **Precision** = IQR of the track lags (robust to one bad track):
  - IQR ≤ 1 frame: resolved.
  - 1 < IQR ≤ 2 frames: kept, flagged `OFFSET_IMPRECISE`, results reported with and without
    these trials. (The owner's rule says "must be ≤ 1" and "excluded over 2"; this band is the
    interpretation of the gap between the two.)
  - IQR > 2 frames: excluded, reason `OFFSET_UNRESOLVED`, logged to
    `data/manifests/exclusions.csv`; the count is reported.
- **No force plates and no IK are used.**

**Validation gate (before any corrected result is computed):** compare the trial offsets
with the IK-based lags already measured (`sync_lag.csv`, `lag_vs_ik`). PASS if Pearson
r ≥ 0.90 AND |median(offset − lag_vs_ik)| ≤ 1 frame, over the trials that are not
`OFFSET_UNRESOLVED`. If it fails, nothing is applied, the failure is reported, and G0 rows 2–3
fall back to option 3 (time-insensitive measures only).

**Applying it:** a BlazePose frame f is placed at mocap time (f − offset) / fps. A
force-plate time t is placed at video frame t · fps + offset (rounded half-up for frame
lookups). The reference series are sampled at (frame − offset) / fps on the video frame axis,
so BlazePose and reference values at one index refer to the same instant.

## Why
Without it, G0 rows 2 and 3 measure the dataset's clock error, not event detection or angle
accuracy (T13b: the mocap-clock floor of the same IC detectors is 99.1 % within ±2 frames; on
video 26–33 %).

**This is a dataset artefact, not a pipeline feature.** The deployed app has one clock (the
video), and force plates and mocap never exist there. Nothing in `aclscreen.pose`,
`aclscreen.kinematics` or `aclscreen.events` uses this offset. It lives in
`aclscreen.data.opencap_sync` and is applied only where video is compared with OpenCap's
mocap or force plates.

## What it invalidates
- The T12 assumption "`_syncdWithMocap.avi` frame i ↔ i / 60 s on the mocap clock" (already
  corrected in the inventory README).
- T13b's pre-registered G0 row 2 and 3 results as measures of the pipeline. They stay in the
  README as the pre-registered numbers, labelled uncorrected.

## Thesis sections to update
Ch3 dataset description (synchronisation); Ch3 evaluation (event and angle accuracy against
mocap use a per-trial offset; trials excluded as `OFFSET_UNRESOLVED`); Ch4 results.

## SV sign-off date
(pending)

## Later
- 2026-10-18: offsets per camera instead of pooled, proposed in [D-025](D-025-per-camera-clock-offsets.md). Nothing above changes.
