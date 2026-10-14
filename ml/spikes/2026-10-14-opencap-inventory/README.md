# 2026-10-14 OpenCap inventory (T12)

## Question
What does the OpenCap LabValidation drop-jump data actually contain (subjects, trials,
videos, cameras, markers, force plates), and is it fit for LESS-derived labels from mocap
and BlazePose features from video? Specifically: real n (D-002), camera viewing angles
(D-005), the extrinsics convention, force-plate IC, and video↔mocap sync.

## Method
```
cd ml && .venv/bin/python spikes/2026-10-14-opencap-inventory/run.py
.venv/bin/pytest tests/test_opencap.py
```
Code: `ml/src/aclscreen/data/opencap.py` (discovery, readers, safe unpickler, projection,
viewing angle, force-plate IC, keypoint contact, `build_inventory`). Outputs:
`data/manifests/opencap_{trials,videos,cameras,contacts}.csv`, rows in
`data/manifests/exclusions.csv`, `projection_checks.csv` here, overlays in `renders/`
(gitignored: frames show participants).

Root: `$ACLSCREEN_DATA_ROOT/raw/opencap/LabValidation_withVideos/`. The 20 GB `.zip` next to
it is ignored. Drop-jump trials are discovered by the `DJ` prefix on `MarkerData/Mocap/*.trc`.

## Numbers

### Layout check (the prompt's description vs. what is on disk)
| Claim | Result |
|---|---|
| subject2–11, no subject1 | Confirmed: 10 subjects |
| subject6 has no public video | Confirmed (`VideoData/README.txt`) → `NO_VIDEO_PUBLIC`, kept in the manifests with `has_video = false` |
| Cam0–4, use `<trial>_syncdWithMocap.avi` | Confirmed: 5 cameras × 54 trials = 270 synced videos, none missing |
| 720×1280 portrait, 60 fps, mpeg4 | Confirmed for all 270; no rotation metadata. ~~Last 1–3 frames don't decode with OpenCV~~ **Corrected 2026-10-14 (T13a):** nothing fails to decode; the container has **no packets at pts 1…k** (k = 2–11) in 225 / 270 videos (see "Video frame timing" below) |
| .trc 100 Hz, mm, one knee marker per side | Confirmed: `r_knee` / `L_knee` only, no medial knee or medial ankle markers |
| Forces 2000 Hz, R_ / L_ / third plate | Confirmed. Vertical = `<plate>_ground_force_vy`; CoP in **metres**, same frame as the .trc |
| IK .mot starts late (e.g. 1.25 s) | Confirmed, and it is a **cropped window** around the landing, not just a late start: 0.79–1.39 s long, start 0.54–1.92 s, always 0.29–0.30 s before the earliest force-plate IC (per trial in `opencap_trials.csv`). Every window covers IC + 400 ms |
| IK 1-DOF knee | Confirmed: `knee_angle_r/l` + `knee_angle_r/l_beta` (coupled), no knee adduction/abduction |
| OpenCap markerless results | `OpenSimData/Video/{HRNet,OpenPose_default,OpenPose_highAccuracy}/{2,3,5}-cameras/IK/<trial>.mot`: 9 of 9 combinations for all 60 trials. Not in the prompt: `MarkerData/Video/<same>/<trial>_videoAndMocap.trc` (triangulated keypoints next to the mocap markers), also 9/9 for all 60, **including subject 6** |
| Also present, not used | `OpenSimData/Mocap/{ID,SO,JR,Model}`, `EMGData/`, raw unsynced `.avi`, `extrinsics/extrinsics.avi` |

### Counts
| | Bilateral (DJn) | Asymmetric (DJAsymn) | Total |
|---|---|---|---|
| Trials with mocap + forces + IK | 30 | 30 | **60** (10 subjects) |
| Trials with video | 27 | 27 | **54** (9 subjects × 6) |
| Synced videos | | | 270 |

Every subject has exactly 3 bilateral and 3 asymmetric trials; the numbers differ by subject:

| Subject | Sex | Height m | Mass kg | Video | Trials | IK start (s) |
|---|---|---|---|---|---|---|
| subject2 | m | 1.96 | 78.2 | yes | DJ1 DJ2 DJ3 DJAsym1 DJAsym4 DJAsym5 | 0.75–1.25 |
| subject3 | f | 1.69 | 63.5 | yes | DJ1 DJ2 DJ4 DJAsym1 DJAsym2 DJAsym4 | 1.14–1.81 |
| subject4 | f | 1.68 | 62.6 | yes | DJ1 DJ2 DJ3 DJAsym1 DJAsym2 DJAsym3 | 0.99–1.21 |
| subject5 | m | 1.85 | 79.4 | yes | DJ1 DJ2 DJ3 DJAsym1 DJAsym2 DJAsym3 | 0.97–1.19 |
| subject6 | f | 1.65 | 59.0 | **no** | DJ1 DJ2 DJ3 DJAsym1 DJAsym2 DJAsym3 | 0.54–0.96 |
| subject7 | f | 1.68 | 61.2 | yes | DJ2 DJ3 DJ4 DJAsym1 DJAsym2 DJAsym3 | 0.86–1.92 |
| subject8 | f | 1.64 | 59.4 | yes | DJ1 DJ2 DJ3 DJAsym1 DJAsym2 DJAsym3 | 0.99–1.16 |
| subject9 | m | 1.85 | 75.7 | yes | DJ1 DJ2 DJ3 DJAsym1 DJAsym2 DJAsym3 | 0.64–1.12 |
| subject10 | f | 1.60 | 60.0 | yes | DJ1 DJ2 DJ3 DJAsym1 DJAsym2 DJAsym3 | 0.63–0.99 |
| subject11 | m | 1.84 | 92.9 | yes | DJ1 DJ4 DJ5 DJAsym3 DJAsym4 DJAsym5 | 0.88–1.12 |

Sex: with video 5 f / 4 m; all 10: 6 f / 4 m. All cameras are iPhone13,3 (iPhone 12 Pro).
OpenSim model: `LaiArnoldModified2017_poly_withArms_weldMTP_weldHand` for all.

### Video frame timing (correction added 2026-10-14, found in T13a)
The original inventory said the last 1–3 frames of some videos don't decode. That was a
misreading of "OpenCV returns fewer frames than the header's `nb_frames`". The packet list
(`ffprobe -show_entries packet=pts`, time base 1/60) shows:
- **225 / 270 videos (45 / 54 trials) have no packets at pts 1…k**, k = 2–11, always a single
  run directly after frame 0. The end of every file is intact (last pts = `n_frames` − 1).
  k is identical on all 5 cameras of a trial. Per video in `opencap_videos.csv`,
  column `missing_leading_frames` (k counts: 0 × 45, 2 × 35, 3 × 25, 4 × 30, 5 × 5, 6 × 20,
  7 × 20, 8 × 25, 9 × 15, 10 × 15, 11 × 35 videos).
- Reading sequentially and counting frames therefore puts the n-th decoded frame at pts n + k
  from the second frame on: a **2–11 frame (33–183 ms) timing error** against force-plate IC.
- **Rule: frame-to-time mapping always uses the pts** (`opencap.packet_frame_indices`, or
  OpenCV's `CAP_PROP_POS_MSEC` after each read), never a decode counter. Missing pts are rows
  with no image, not frames to skip over. `opencap.missing_leading_frames` raises on any
  other gap pattern.
- **What this touched in the inventory:** only the sanity renders. `run.py`'s `read_frame`
  counted decoded frames, so the at-IC overlays (not the frame-0 ones) showed the image k
  frames after the intended one (subject 2 DJ1: pts 97 instead of 93). Fixed to select by pts.
  No number in this README changes: the projection checks (`projection_checks.csv`) use no
  image pixels, sync used OpenCap's keypoint `.trc` time base, and the B4 conclusion (the
  ~80 px foot offset is not a timing error) was tested over video offsets of −12…+12 frames,
  which covers k ≤ 11. The sync statement in "Sync offset or keypoint noise?" holds with
  frame i meaning pts i.

Video: 60 fps, 720×1280, mpeg4, rotation 0 for all 270. Frames per clip 129–222 (median 160),
duration 2.15–3.70 s (median 2.67 s). Synced video duration minus .trc duration: 0 to +13 ms
(less than one frame).

### Markers (.trc, 51) and IK coordinates
Markers: r_knee r_shank_antsup r_ankle r_calc r_5meta r_toe (and the L_ equivalents), shank
clusters r_sh2–4 / L_sh2–3, thigh clusters r_thigh1–5 / L_thigh1–4, r.ASIS r.PSIS L.ASIS
L.PSIS, C7, R_/L_Shoulder, R_/L_Sternum, arm markers (humerus, elbow med/lat, forearm, wrist
radius/ulna), R_/L_HJC, R_/L_HJC_reg.

IK (degrees): pelvis_tilt/list/rotation, pelvis_tx/ty/tz, hip_flexion/adduction/rotation,
knee_angle, knee_angle_beta, ankle_angle, subtalar_angle, mtp_angle (each r/l),
lumbar_extension/bending/rotation, arm_flex/add/rot, elbow_flex, pro_sup (r/l).

### Camera pickle (B2)
`cameraIntrinsicsExtrinsics.pickle` keys: `distortion (1,5)`, `intrinsicMat (3,3)`,
`imageSize (2,1)` stored **[h, w] = [1280, 720]**, `rotation (3,3)`, `translation (3,1)` (mm),
`rotation_EulerAngles (3,1)`. The only globals used are `numpy.core.multiarray._reconstruct`,
`numpy.ndarray`, `numpy.dtype`; `SafeUnpickler` allows exactly those (plus the numpy 2
`numpy._core` spelling) and nothing else, not even builtins, because dicts and lists are pickle
opcodes. **All 45 cameras have identical intrinsics** (f ≈ 913/914 px, c = (366, 639)): the
deployed per-model defaults (`overwriteDeployedIntrinsics: false`), not a per-session calibration.

### Extrinsics convention (B4)
- **H1 (failed, reported 2026-10-14):** `R_fromMocap_toVideo · X + 1000·position`, then OpenCV.
  That R sends trc +Y (up) to board −Z (camera depth), so the body collapses onto one image row
  (shoulder and toe within about 35 px, toes above shoulders in Cam2–4).
- **H2 (adopted, from opencap-core):** `X_board = M · (X_trc − 1000·position)`,
  `M = [[0,0,−1],[0,−1,0],[−1,0,0]]` (inverse of the back-wall board rotation
  `{'y': 90, 'z': 180}` OpenCap applies in `utilsDataman.TRCFile.rotate`); then OpenCV
  `rvec = Rodrigues(rotation)`, `tvec = translation`, K, distortion. `R_fromMocap_toVideo` is not
  used: the .trc files are already in OpenCap's OpenSim-oriented video frame and offset only by
  `position`. Checkerboard upside-down test (`rotation[1,1] < 0`): **none** (all ≥ +0.99).
- **Evidence:** at frame 0 and at force-plate IC, for all 9 subjects × 5 cameras, 100 % of
  markers project inside the frame and shoulder → HJC → knee → ankle → toe is ordered
  downward in the image on both sides (`projection_checks.csv`, 0 failures). The subject 2 / DJ1
  frame-0 render puts every marker on the body in all 5 views.
- **But H2 is APPROXIMATE:** at landing, foot markers sit about 80 px (out of 1280) above or
  behind the shoes in Cam2 and toward the box in Cam0. The offset doesn't change with video
  frame offsets of −12 … +12, so it is not a timing error. OpenCap's own triangulated keypoints
  (`DJ1_videoAndMocap.trc`) agree with the mocap toe to about 2–3 cm at IC and project to the
  same misplaced pixels, so the trial pairing is right and the error is in the camera chain
  (most likely the default intrinsics). It grows with distance from the board (the
  participant moves about 970 mm forward, box to landing). H2 is used **only** for camera
  viewing angles (insensitive to this at 3–4 m) and visual sanity renders.

### Camera viewing angle (B5)
Facing = horizontal mean(ASIS) − mean(PSIS) over all .trc frames before the earliest
force-plate IC (pelvis yaw SD in that window: median 1.9°, max 5.0°). Camera direction =
horizontal vector from the mean pelvis at IC to the camera centre (−Rᵀt mapped back through H2).
0° = in front, 90° = pure side, 180° = behind. Classes from `pipeline_config.json`
(frontal < 20°, sagittal > 70°). Per-subject value = median over the 6 trials (trial-to-trial
spread ≤ 4°, in `opencap_cameras.csv`).

| Subject | Cam0 | Cam1 | Cam2 | Cam3 | Cam4 | Best frontal | Most sagittal | Its side | Occluded knee |
|---|---|---|---|---|---|---|---|---|---|
| subject2 | 67.2 R | 36.5 R | 7.0 | 30.4 L | 53.6 L | Cam2 | Cam0 | right | L |
| subject3 | 63.0 R | 32.4 R | 1.0 | 35.5 L | 60.4 L | Cam2 | Cam0 | right | L |
| subject4 | 63.0 R | 32.5 R | 1.9 | 35.7 L | 59.0 L | Cam2 | Cam0 | right | L |
| subject5 | 62.1 R | 31.4 R | 2.3 | 36.2 L | 59.8 L | Cam2 | Cam0 | right | L |
| subject7 | 60.3 R | 30.4 R | 3.1 | 38.1 L | 61.7 L | Cam2 | Cam4 | left | R |
| subject8 | 60.0 **L** | 35.5 **L** | 0.7 | 32.7 **R** | 63.6 **R** | Cam2 | Cam4 | right | L |
| subject9 | 66.4 R | 35.5 R | 1.9 | 32.8 L | 57.5 L | Cam2 | Cam0 | right | L |
| subject10 | 65.5 R | 35.0 R | 2.7 | 31.7 L | 56.0 L | Cam2 | Cam0 | right | L |
| subject11 | 65.6 R | 35.0 R | 2.5 | 32.8 L | 56.5 L | Cam2 | Cam0 | right | L |

(R / L = participant's right / left side. Cam2's side is not meaningful at 1–7° and flips between subjects.)

- **Cam2 is frontal** for every subject (0.7–7.0°). **Every other camera is oblique**; the most
  lateral reach 60.0–67.2°. **No camera is sagittal** and **none is behind the participant**
  (max 67.2°), so no view mirrors L/R.
- This **confirms the subject-2 visual expectation**: Cam2 frontal, Cam0 (67.2°) and Cam4 (53.6°)
  the most lateral obliques.
- **Subject 8's rig is mirrored**: Cam0/Cam1 are on the participant's left and Cam3/Cam4 on
  the right, the opposite of the other 8 subjects. Camera numbers don't identify a side; use the
  `side` column per subject.
- **What the most-sagittal angle (60–67°) means.**
  - *Sagittal knee/hip/trunk flexion from 2D:* the camera sees the sagittal plane foreshortened
    by about cos(90° − θ) = 0.87–0.92, and part of the frontal-plane motion leaks in. 2D flexion
    angles will be biased (mostly underestimated near full flexion) and must be validated
    against mocap at the measured obliquity, not assumed sagittal.
  - *FPPA / KASR from 2D:* these need a frontal view. Only Cam2 qualifies; at 60–67° the knee's
    medial-lateral motion is mostly hidden. From the obliques they are not measurable.
  - *Occlusion:* in 8 of 9 subjects the most lateral camera is on the participant's right, so
    the **left knee** is the far, occluded one. Subject 7 is the exception (Cam4 on the left, so
    the right knee is occluded).

### Force plates (B6)
- **IC** = first sample above `FORCE_CONTACT_THRESHOLD_N` (20 N), per foot (`opencap_contacts.csv`).
- **Baseline:** pre-landing |Fy| = 0.0 N exactly on both plates in all 60 trials, so the
  threshold isn't triggered by noise. The third plate never registers contact (the box is not on it).
- **Plate mapping:** the CoP at each plate's peak force is 9–101 mm from the same-side foot
  centre (calc, toe, 5meta) and 224–592 mm from the other foot, in all 60 trials. **R plate = right
  foot for every subject; no swaps.**
- **L/R contact offset** (ic_offset_ms = IC_L − IC_R), in absolute value:

  | Variant | Median | Mean ± SD | Max | Trials > 1 video frame (16.7 ms) |
  |---|---|---|---|---|
  | Bilateral | 2.5 ms | 4.2 ± 4.2 | 15.5 | 0 / 30 |
  | Asymmetric | 15.5 ms | 20.6 ± 17.1 | 66.5 | 14 / 30 |

  LESS item 11 (asymmetric initial contact) works at 60 fps only if the offset spans whole
  frames. Every bilateral trial is within one frame, and about half the asymmetric ones exceed it.

### Sync (B6, projection-free)
Foot contact from position alone. In the 5-camera `videoAndMocap.trc`, each foot point's
vertical position is low-passed with the pipeline filter, and contact is the first
zero-crossing of vertical velocity after the peak downward velocity, searched before that
plate's first take-off. Video contact = the earlier of RHeel / RBigToe (HRNet keypoints).

Columns in `opencap_contacts.csv` (per foot, suffix `_R` / `_L`; ms; positive = later than the plate):
- `video_contact_lag` = video-keypoint contact − force-plate IC.
- `marker_control_lag` = the same detector on the mocap calc / toe markers − force-plate IC.
  The markers share the plate's clock, so this is the detector's own lag (its floor).
- `sync_residual` = `video_contact_lag` − `marker_control_lag`: the part due to video vs mocap
  timing (same trial, foot and detector).
- `sync_ok` (per trial) = |`sync_residual`| ≤ 16.7 ms (one 60 fps frame) for both feet.

| Subject | video_contact_lag, median (range) | marker_control_lag | sync_residual |
|---|---|---|---|
| subject2 | 42.7 (36.2 – 87.7) | 33.2 (28.6 – 40.6) | 9.1 (3.1 – 55.9) |
| subject3 | 35.8 (30.1 – 50.3) | 28.4 (25.2 – 30.9) | 8.7 (1.7 – 23.3) |
| subject4 | 32.0 (22.6 – 44.3) | 27.9 (26.5 – 29.5) | 4.9 (−6.3 – 15.8) |
| subject5 | 44.1 (31.4 – 47.8) | 38.1 (27.5 – 54.1) | 6.5 (−9.3 – 17.9) |
| subject6 | 34.9 (26.7 – 49.3) | 29.1 (26.6 – 31.6) | 5.2 (−1.3 – 18.5) |
| subject7 | 32.0 (28.6 – 61.5) | 30.1 (26.7 – 31.2) | 2.4 (0.1 – 30.6) |
| subject8 | 35.6 (29.0 – 45.0) | 29.3 (27.9 – 42.4) | 6.4 (−13.4 – 15.4) |
| subject9 | 49.5 (34.1 – 189.8) | 37.6 (33.0 – 100.6) | 12.3 (0.9 – 89.1) |
| subject10 | 38.0 (24.5 – 53.3) | 23.2 (18.5 – 34.4) | 11.5 (0.2 – 34.8) |
| subject11 | 46.2 (36.1 – 108.0) | 32.6 (30.6 – 43.5) | 12.7 (2.5 – 76.7) |
| **All (120 feet)** | **38.0** (22.6 – 189.8) | **30.3** (18.5 – 100.6) | **7.2** (−13.4 – 89.1) |

**`sync_ok`: 43 / 60 trials (HRNet).** Keypoint source sensitivity (median [IQR] ms):

| Source | video_contact_lag | sync_residual | sync_ok |
|---|---|---|---|
| HRNet | 38.0 [33.5, 44.8] | 7.2 [3.1, 13.8] | 43 / 60 |
| OpenPose_default | 41.7 [31.5, 55.5] | 11.7 [0.4, 25.0] | 25 / 60 |
| OpenPose_highAccuracy | 33.0 [29.0, 37.4] | 1.8 [−1.4, 7.0] | 51 / 60 |

Nothing was adjusted. Reading it:
- The video-specific timing (`sync_residual`) has a median of +7 ms (HRNet) and +2 ms
  (OpenPose_highAccuracy), within half a frame. 7 of 120 feet exceed 30 ms. Only one of them
  (subject 9 DJAsym1 L, `marker_control_lag` 100.6 ms) is a detector failure; the other six come
  from the keypoints (residual 31–77 ms: s2 DJAsym5 L, s7 DJAsym2 L, s10 DJAsym3 R, s11 DJ1 R,
  DJ5 L, DJAsym3 L). 5 of the 7 are asymmetric trials. They look like keypoint trajectory errors
  at landing, not a clock offset: an offset would shift every trial of a session alike.
- The keypoints are in OpenCap's time base. That this alignment equals the `_syncdWithMocap.avi`
  frame timing (frame i ↔ i / 60 s) is assumed, supported by matching durations (0–13 ms).
  Here **i is the frame's pts**, not its position in decode order (see "Video frame timing").
  **Corrected 2026-10-14 (T13b): this assumption is false.** Per trial, the avi's pts axis is
  offset from the mocap clock by −18 … +11 frames (−300 … +183 ms), measured independently
  against IK and against these keypoints (`ml/spikes/2026-10-14-kinematics-events/`,
  `sync_check.py`, `sync_lag.csv`). Equal durations do not imply equal start times. The sync
  numbers above concern the keypoint time base only and still stand.

### Sync offset or keypoint noise?
A real sync offset belongs to a session (one per subject), so it would show up as the same
per-subject shift in every keypoint set. Noise from the keypoints differs between sets.

Median `sync_residual` per subject (ms, both feet, 12 per cell):

| Subject | HRNet | OpenPose_default | OpenPose_highAccuracy |
|---|---|---|---|
| subject2 | 9.1 | −0.6 | 2.8 |
| subject3 | 8.7 | 27.7 | 4.2 |
| subject4 | 4.9 | 28.9 | −0.2 |
| subject5 | 6.5 | 13.3 | −6.8 |
| subject6 | 5.2 | 14.2 | 2.4 |
| subject7 | 2.4 | 15.3 | −0.3 |
| subject8 | 6.4 | 18.9 | 2.2 |
| subject9 | 12.3 | 5.9 | 3.8 |
| subject10 | 11.5 | 5.8 | 10.8 |
| subject11 | 12.7 | 0.4 | −2.4 |

- **Subject medians don't agree across keypoint sets.** Spearman ρ between sets: HRNet vs
  OpenPose_default −0.72, HRNet vs OpenPose_highAccuracy 0.32, OpenPose_default vs
  OpenPose_highAccuracy −0.08. A per-session offset would make these strongly positive.
- **Large per-foot residuals (> 30 ms) are set-specific.** Per-foot ρ between sets is 0.02–0.37.
  Of the 30 feet above 30 ms in any set, 28 exceed it in one set only and none in all three
  (e.g. subject 9 DJAsym1 L: +89 HRNet, −69 OpenPose_default, +14 OpenPose_highAccuracy).
  Subject 10's right foot in DJAsym2 and DJAsym3 is the only case above 20 ms in all three sets.
- **Verdict: keypoint noise, not a sync offset.** No subject shows a shift of one frame or more
  that is consistent across sets. Subject 10 is the only candidate for a small consistent shift
  (+6 to +12 ms in all three, under one frame), worth a look but not actionable. Each set's
  overall bias (HRNet +7, OpenPose_default +12, OpenPose_highAccuracy +2 ms median) is a property
  of that keypoint model's landing trajectory, not of the session clock.

### Contact-detector error vs force-plate IC (input for D-004)
The deployed app has no force plate, so a detector's error is measured against **force-plate IC
(true contact)**, not against the marker control. The control is shown alongside as the floor:
what this detector does even with perfect, mocap-clock positions. Both feet, n = 120.

| Detector input | Median bias | Mean bias | IQR | Within ±1 frame (16.7 ms) | Within ±2 frames (33.3 ms) |
|---|---|---|---|---|---|
| Video keypoints (HRNet, 3D, 100 Hz) | +38.0 ms | +42.2 ms | [33.5, 44.8] | 0 % | 24 % |
| Mocap markers (control / floor) | +30.3 ms | +31.9 ms | [28.5, 33.3] | 0 % | 76 % |

This is the inventory's velocity-zero-crossing detector on triangulated 3D points, not one of the
two D-004 candidates (which run on 2D BlazePose landmarks). It shows the scale of the problem:
even on mocap, "foot stops moving" is about 2 frames after "foot touches the plate". At
500–800°/s knee flexion velocity, 30 ms of IC lag is about 15–25° of knee flexion error at IC
(D-004). Labels (D-001) therefore use force-plate IC.

## What this dataset cannot give us
- **No true sagittal camera.** The most lateral camera is 60–67°; the sagittal flexion angles are
  oblique-view estimates (D-005).
- **No frontal-plane knee angle in IK.** The knee is 1-DOF (`knee_angle` + coupled `_beta`). Knee
  valgus has to come from markers (D-008), not IK.
- **One lateral knee marker per side** (`r_knee`, `L_knee`), no medial knee or medial ankle
  markers. A knee joint centre from markers alone is biased laterally by about half the knee
  width. That biases the reference FPPA (toward varus for the stance limb) unless the centre is
  offset with a documented model (e.g. the `_study` markers in `videoAndMocap.trc` include
  `r_mknee_study`, but those come from video, so using them would break D-001).
- **n with video = 9 subjects, 54 trials** (27 bilateral, 27 asymmetric); 10 / 60 for mocap-only
  checks. A 70/15/15 split leaves 1–2 test subjects (D-002).
- **LESS-positive labels may come mostly from DJAsym trials.** Asymmetric landings are scripted;
  14 / 30 asymmetric vs 0 / 30 bilateral trials exceed one frame of L/R contact offset (item 11).
  A classifier could learn "asymmetric task" rather than landing quality. Report bilateral and
  asymmetric separately, and check the label distribution per variant before training.
- **Camera projection is approximate at landing.** H2 with the default intrinsics is about 80 px
  off at the landing spot in Cam2, so marker-to-image overlays cannot be the reference for any 2D
  angle. The reference FPPA/KASR is computed in 3D (D-008).
- **The IK window is cropped** (0.79–1.39 s per trial, starting 0.3 s before IC). It covers
  IC + 400 ms in all 60 trials, but has nothing earlier than 0.3 s before IC; anything
  pre-landing has to come from the .trc.
- **Intrinsics are uncalibrated defaults**, identical across 45 cameras.

## Verdict
- Usable for P1–P3: 60 mocap trials (10 subjects) for labels, 54 with video (9 subjects).
  Plates map correctly, contact is clean (0 N baseline), IK covers every landing window.
- Camera configuration (D-005): Cam2 frontal (0.7–7.0°); most-lateral oblique 60–67° (Cam0 or
  Cam4, per subject: use the `side` column, subject 8 is mirrored). No sagittal camera exists.
- Projection (H2) is approximate. It is used for viewing angles and sanity renders only, and the
  reference FPPA/KASR moves to 3D (D-008).
- Sync: `sync_ok` (|sync_residual| ≤ 1 frame, both feet) = 43 / 60 trials (HRNet; 51 / 60
  OpenPose_highAccuracy). The median residual is +7 ms. No offset is applied.
- Contact detection: even the mocap-marker velocity detector is +30 ms (about 2 frames) late
  against force-plate IC, so D-004 candidates must be scored against the force plate, and labels
  use force-plate IC.
