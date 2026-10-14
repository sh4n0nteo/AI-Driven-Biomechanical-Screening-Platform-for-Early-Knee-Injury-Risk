# 2026-10-14 Pose extraction (T13a)

## Question
Can MediaPipe Pose Landmarker (Heavy) extract usable landmarks from the OpenCap drop-jump
videos (frontal Cam2 + each subject's most-lateral oblique camera), and what fraction of
trials survive the quality gate?

No kinematics, events, features or labels here. The 2D knee angle in the trace plots is a
visual check only.

## Method
```
cd ml && .venv/bin/python spikes/2026-10-14-pose-extraction/run.py      # extract + QC
.venv/bin/pytest tests/test_pose.py
```
- Model: `models/pose_landmarker_heavy.task` (URL and SHA-256 in `models/MODELS.md`),
  MediaPipe Tasks `PoseLandmarker`, VIDEO mode, CPU delegate, `num_poses=1`, one instance per
  video, timestamps `floor(frame·1000/fps + 0.5)` ms.
- Videos: 54 trials × (Cam2 + `most_sagittal_cam` from `opencap_cameras.csv`) = 108
  (`aclscreen.pose.extraction.select_videos`). Cam0 for 7 subjects, Cam4 for subjects 7 and 8.
- **Frame index = container pts.** 45 / 54 trials have no packets at pts 1…k (k = 2–11, the
  T12 correction). These frames are rows with `decoded=False`, not skipped.
- Stage A: decode consistency (transcoding is a no-op unless OpenCV's decoded pts differ from
  the packet list), no rotation, short edge = 720, native fps kept.
- Stage B (`aclscreen.pose.preprocess`): gate (weakest of `REQUIRED_LANDMARKS` ≥ 0.5) → fill
  (cubic spline, interior gaps ≤ 3 frames) → filter (zero-lag Butterworth per NaN-free run).
- Outputs: `$ACLSCREEN_DATA_ROOT/interim/landmarks/<subject>_<trial>_<cam>{,_filtered}.parquet`;
  `qc.csv`, `qc_landing.csv`, `visibility_by_landmark.csv`, `visibility_aligned_to_ic.csv`,
  `summary.json`, `plots/` here; overlay videos in `renders/` (gitignored).

### Pre-registered before any result (2026-10-14)
Written and committed before the 108-video run. Only the spec gate counts; the diagnostics
explain it.
- **Spec gate:** every landmark in `REQUIRED_LANDMARKS` (11, 12, 23–32) has visibility ≥
  `VISIBILITY_GATE`, i.e. min ≥ 0.5 (D-006). It produces the filtered files, exclusions and
  survival.
- **Diagnostic, lateral camera:** shoulders (11, 12) + the near-side leg only (hip, knee, ankle,
  heel, foot index on the side facing the camera, from `opencap_cameras.csv` `side`). Reason:
  at 60–67° the far leg is occluded by the body, so its visibility measures geometry.
- **Diagnostic, frontal camera:** the spec gate without heels (29, 30). Reason: seen from the
  front the heel is behind the foot.
- Both diagnostics report pass %, longest gap, gaps > 3 and the argmin-landmark counts next to
  the spec gate. Changing the real gate (per-view landmark sets matched to the LESS items each
  view serves) would be a later D-file.
- **Visibility at landing:** force-plate IC per foot (`opencap_contacts.csv`), frame =
  `floor(t_IC·60 + 0.5)` on the pts axis, ±3 frames; min and mean visibility of that foot's
  knee, ankle, heel and foot index.
- **Provisional survival:** a trial survives on a camera if no gate gap longer than 3 frames
  overlaps [min(IC_R, IC_L) − 10, max(IC_R, IC_L) + 30] frames (about −170 to +500 ms). Reported
  per camera, for both cameras, per subject, and against G0 row 1 (≥ 8 subjects with ≥ 2 valid
  trials). **This window is a proxy, not the CP1 inclusion rule**, which is defined over the
  landing phase (P3). Also reported: the same with the diagnostic gates, and a stricter
  version (every frame in the window valid after filtering).
- Cause attribution if survival is poor: camera angle (the far-side or heel landmarks are the
  argmin, and the diagnostic gate recovers), motion blur at impact (visibility dips around IC
  and recovers, in the aligned-to-IC plot), or the gate itself (failing frames sit just under
  0.5 while the landmarks look right in the overlay).
