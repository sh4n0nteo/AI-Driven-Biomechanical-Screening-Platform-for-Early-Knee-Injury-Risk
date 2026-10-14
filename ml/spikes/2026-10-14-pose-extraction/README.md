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

## Numbers
Run 2026-10-14 on an Apple M4 (10 cores, 16 GB), macOS 26.6.2, Python 3.11.17, mediapipe
1.1.0, model SHA-256 `64437af8…cbc7b`. All 108 videos have a raw and a filtered parquet
(`test_every_selected_video_has_raw_and_filtered_landmarks`).

### Extraction
| | Value |
|---|---|
| Frames run through the model | 16,784 (+ 568 `decoded=False` rows for missing pts 1…k, in 90 / 108 videos) |
| CPU time per frame | **16.2 ms median** (IQR 16.1–16.4), 4.9 min in total, single process, CPU delegate |
| Pose detected (of decoded frames) | frontal 100 % in every video; lateral median 100 %, min 97.4 % (subject 9 DJAsym1) |
| Determinism | subject11 DJAsym4 Cam0 extracted twice: **identical** (max abs diff 0.0) |
| L/R swap on the frontal camera (left hip x < right hip x) | median 0 % of frames, max 0.6 % in one video |
| Stage A | no transcoding needed (OpenCV's decoded pts equal the packet list in all 108), rotation 0, short edge 720, 60 fps kept |

### Gate (whole clip, % of decoded frames; median [min–max] over 54 videos)
| | Frontal (Cam2) | Lateral (Cam0/Cam4) |
|---|---|---|
| Spec gate pass | 80.6 % [48.6–100] | 52.1 % [0.0–89.9] |
| Diagnostic gate pass (frontal no-heel / lateral near-side) | 100 % [75.7–100] | 100 % [57.2–100] |
| Spec gate pass inside the survival window | 97.6 % [15.6–100] | 61.9 % [0.0–100] |
| Longest gate gap, spec / diagnostic (frames) | 20.5 / 6 | 40 / 8.5 |
| Valid after filtering | 75.6 % [37.9–100] | 48.1 % [0.0–89.7] |

Exclusions logged to `data/manifests/exclusions.csv` (stage `pose_extraction`, spec gate):
264 `GAP_GT_3` (frontal 115, lateral 149; 44 of them are the leading missing-pts run), 103
`RUN_LE_PADLEN` (44 are the lone frame 0 before that run), 90 `MISSING_PTS`, 3 `GAP_AT_EDGE`.

**Which landmark is weakest** (argmin of the gate's landmarks, % of detected frames):
| | Spec gate, all frames | Spec gate, failing frames inside the survival window | Diagnostic gate, all frames |
|---|---|---|---|
| Frontal | L heel 57.6, R heel 42.3, other 0.1 | **L heel 83.9, R heel 16.1** | L knee 32.4, R knee 22.4, L ankle 20.8, R foot index 18.6 |
| Lateral | L knee 83.6, R knee 6.4, L ankle 4.1, R heel 3.9 | **far side 831 / 831 frames**; far knee 94 % | near heel 99.5 % |

### Per-landmark visibility, all detected frames (`visibility_by_landmark.csv`)
Median [p10] visibility; % of frames ≥ 0.5.
| Landmark | Frontal | Lateral, near side | Lateral, far side |
|---|---|---|---|
| Shoulders, hips | 1.00 [1.00]; 100 % | 1.00; 100 % | 1.00; 100 % |
| Knee | 0.94–0.95 [0.74–0.78]; 98–99 % | 0.95 [0.78–0.80]; 97.5–100 % | **L 0.49 [0.19]; 48 %** (8 subjects) · R 0.67 [0.52]; 94 % (subject 7) |
| Ankle | 0.94–0.95 [0.77–0.81]; 98–99 % | 0.95–0.96; 98–99 % | L 0.68 [0.32]; 78 % · R 0.71 [0.47]; 87 % |
| Heel | **0.69–0.70 [0.45]; 83–85 %** | 0.82–0.86 [0.56–0.57]; 92–94 % | 0.71–0.72 [0.44–0.47]; 85–87 % |
| Foot index | 0.94–0.95 [0.77–0.79]; 98–99 % | 0.95–0.96; 98–100 % | 0.82 [0.50–0.57]; 90–94 % |

The far side is the participant's **left** for 8 subjects (lateral camera on their right) and
the **right** for subject 7 (Cam4 on their left). Subject 8's lateral camera is Cam4 but still
on the right: rig mirrored, as the inventory found.

### Visibility at landing (force-plate IC ± 3 frames, `qc_landing.csv`)
Median over trial-feet of the window minimum; % of trial-feet with the window minimum ≥ 0.5
(n = 54 per lateral row: the near or far foot of each trial).
| | Knee | Ankle | Heel | Foot index |
|---|---|---|---|---|
| Frontal (both feet, n = 108) | 0.93; 100 % | 0.93; 100 % | **0.66; 87 %** | 0.92; 100 % |
| Lateral, near foot | 0.95; 100 % | 0.95; 100 % | 0.81; 100 % | 0.94; 100 % |
| Lateral, far foot | **0.52; 57 %** | 0.67; 76 % | 0.71; 89 % | 0.83; 94 % |

Frontal: all four landmarks of a foot ≥ 0.5 in the IC window for **87 %** of trial-feet; without
the heel, **100 %**.

### Time course around IC (`plots/visibility_aligned_to_ic.png`, median over 54 trials)
| Frames from earliest IC | −40 | −20 | −5 | 0 | +5 | +10 | +20 | +30 | +60 |
|---|---|---|---|---|---|---|---|---|---|
| Frontal, spec weakest | 0.79 | 0.69 | 0.68 | 0.67 | 0.64 | 0.65 | 0.61 | 0.55 | 0.49 |
| Frontal, no-heel weakest | 0.97 | 0.92 | 0.92 | 0.90 | 0.90 | 0.91 | 0.87 | 0.82 | 0.79 |
| Lateral, spec weakest (= far knee) | 0.50 | 0.46 | 0.52 | 0.57 | 0.57 | 0.57 | 0.59 | 0.64 | 0.45 |
| Lateral, near-side weakest (= near heel) | 0.73 | 0.73 | 0.80 | 0.84 | 0.88 | 0.89 | 0.92 | 0.94 | 0.84 |

There is **no dip at impact** in any curve. Frontal heels decline steadily from the box to the
deep squat (+30 frames); the lateral curves rise through the landing.

### Provisional survival (no gate gap > 3 frames in [IC − 10, IC + 30])
| Subject | Lateral cam (near side) | Frontal spec | Frontal no-heel | Lateral spec | Lateral near-side | Both spec | Both diag |
|---|---|---|---|---|---|---|---|
| subject2 | Cam0 (right) | 0/6 | 1/6 | 0/6 | 6/6 | 0/6 | 1/6 |
| subject3 | Cam0 (right) | 4/6 | 6/6 | 3/6 | 6/6 | 2/6 | 6/6 |
| subject4 | Cam0 (right) | 4/6 | 6/6 | 2/6 | 5/6 | 1/6 | 5/6 |
| subject5 | Cam0 (right) | 5/6 | 6/6 | 0/6 | 6/6 | 0/6 | 6/6 |
| subject7 | Cam4 (left) | 4/6 | 6/6 | 3/6 | 6/6 | 3/6 | 6/6 |
| subject8 | Cam4 (right) | 0/6 | 6/6 | 2/6 | 6/6 | 0/6 | 6/6 |
| subject9 | Cam0 (right) | 5/6 | 6/6 | 0/6 | 4/6 | 0/6 | 4/6 |
| subject10 | Cam0 (right) | 1/6 | 6/6 | 2/6 | 6/6 | 0/6 | 6/6 |
| subject11 | Cam0 (right) | 4/6 | 6/6 | 2/6 | 6/6 | 1/6 | 6/6 |
| **Trials** | | **27/54** | **49/54** | **14/54** | **51/54** | **7/54** | **46/54** |
| Subjects with ≥ 2 | | 6/9 | 8/9 | 6/9 | 9/9 | 2/9 | 8/9 |
| G0 row 1 (≥ 8) | | **not met** | met | **not met** | met | **not met** | met |

- By variant (spec): frontal 16 bilateral / 11 asymmetric; lateral 5 bilateral / 9 asymmetric.
  Diagnostic: frontal 25 / 24, lateral 25 / 26.
- The stricter version (every frame in the window valid after filtering) gives the same counts
  as the spec row (27, 14, 7).
- **Diagnostic failures:** frontal: 5 trials, all subject 2 (the weakest landmarks are L knee,
  L ankle and R foot index; longest gap 14–36 frames). Lateral: 3 trials, subject 4 DJAsym3 and
  subject 9 DJ1/DJ3, near heel (R heel) in every one.
- Subject 2 frontal is not a framing problem (feet at y ≈ 0.80 of the frame, like the others);
  the participant stands left of centre (hip x ≈ 0.39 vs 0.43–0.52). A frame at IC + 10 has
  every lower-limb landmark visually on the body (visibility 0.62–0.93). See the follow-up
  check below.

### Follow-up: subject 2, frontal camera (one check, nothing fixed)
`check_subject2.py` → `plots/subject2_frontal_check.png`, `subject2_frontal_check.csv`. Medians
over each subject's 6 trials; frame-position values are taken inside the survival window.

| Subject | Height m | Cam2 angle | Feet, lowest y (frame fraction) | Hip x | Shoulder→heel per m height | Knee/ankle vis in window |
|---|---|---|---|---|---|---|
| **subject2** | **1.96** | **7.0°** | 0.798 | **0.389** | **0.128** | **0.851** |
| others (8) | 1.60–1.85 | 0.7–3.1° | 0.758–0.851 | 0.434–0.522 | 0.128–0.148 | 0.874–0.970 |

- **Time course:** before IC, subject 2's knees and ankles sit at ≈ 0.9, slightly below the
  others (0.95–0.99). From about IC + 15 they fall, the **left side most**: L ankle to ≈ 0.38
  around IC + 35–40, L knee to 0.48 at IC + 50. The right side bottoms out at ≈ 0.64. No other
  subject's median knee or ankle drops below ≈ 0.5, and most stay above 0.65.
- **Not cropping:** subject 2's feet sit at the same height in the frame as everyone else's.
  **Not small in the frame either:** apparent size per metre of height ties with subject 7, who
  passes.
- **What sets subject 2 apart:** the tallest participant (1.96 m), the most oblique "frontal"
  camera (7.0° against 0.7–3.1° for the rest), and standing left of the image centre (hip x 0.39).
- **Hypothesis (untested):** the loss comes from where subject 2 stands relative to the camera,
  not from tracking quality. With Cam2 7° off and subject 2 off-centre, the left shank
  probably overlaps the right leg in the deep squat, and the model marks the overlapped
  joints as low visibility.
- **Alternative hypothesis, which matters more:** the loss is caused by the landing movement
  itself (for example the knees moving medially until they overlap in the frontal view). If
  so, the gate preferentially drops the landings LESS would score worst: selection bias in
  attrition, not just a camera artefact.
- **How to tell them apart in P3:** compare subject 2's mocap knee separation (and the D-008
  reference FPPA) after IC with the other subjects'. Nothing is changed or excluded because of
  this check.

### Plots (`plots/`, seeded from GLOBAL_SEED)
`trace_subject9_DJ3.png`, `trace_subject4_DJAsym2.png`, `trace_subject11_DJAsym4.png`: raw (dots)
vs filtered (line) ankle y and 2D knee flexion (pixels) on both cameras, plate IC marked, gate
failures as grey ticks. Overlay videos for subject9 DJ3 and subject4 DJAsym2 (both cameras) are
in `renders/` (gitignored). In the subject 4 DJAsym2 trace (the one inspected), the filter
follows the raw points without visible lag or overshoot, and segments break at unfilled gaps as
specified. In that trial the frontal
ankle reaches the floor about 4–5 frames after plate IC, consistent with the inventory's
+30–38 ms "foot stops moving" lag. Not analysed further here (events are P3).

## Verdict
- **Extraction works.** Heavy finds a pose on 100 % of frontal frames and ≥ 97.4 % of lateral
  frames, needs no transcoding, is deterministic on CPU, runs at 16 ms/frame on an M4 (5 min for
  108 videos), and almost never swaps L/R on the frontal camera (max 0.6 % of frames).
- **The spec gate fails most trials.** Provisional survival is 27/54 frontal, 14/54 lateral,
  **7/54 on both cameras**. **G0 row 1 is not reachable with the spec gate**: 6/9 subjects on
  each camera alone and 2/9 on both have ≥ 2 surviving trials, against the 8 required.
- **The cause is the gate's landmark set against camera geometry, not tracking or motion blur.**
  Evidence:
  - Every failing frame inside the window has as its weakest landmark the heel (frontal: 100 %) or
    a far-side landmark (lateral: 831 / 831 frames, 94 % the far knee).
  - Excluding just those landmarks (the pre-registered diagnostics) raises survival to 49/54
    frontal, 51/54 lateral, 46/54 both. G0 row 1 is then met (8/9 both, 9/9 lateral).
  - There is no visibility dip at IC in any median curve, so motion blur at impact is not the
    driver.
  - The frontal heels sit near the threshold (median 0.69, p10 0.45 over all frames) and drift
    down into the deep squat (median 0.61 at IC + 20, 0.55 at IC + 30). With the weakest landmark
    deciding, a heel hovering around 0.5 is enough to open > 3-frame gaps while knees, ankles
    and toes stay at ≈ 0.9. So the frontal losses come from the gate rule applied to a landmark
    the frontal view can't see well, not from tracking failure.
- **Weakest landmarks at landing:** lateral far knee (median window min 0.52; ≥ 0.5 in 57 % of
  trials), lateral far ankle (0.67; 76 %), frontal heels (0.66; 87 %). Every near-side landmark on the
  lateral camera is ≥ 0.5 at IC in 100 % of trials.
- **Frontal feet at IC:** with heels, all four foot landmarks pass in 87 % of trial-feet; without
  heels (knee, ankle, foot index), **100 %**. Contact-timed LESS items that need the foot
  position in the frontal view are measurable from ankle + foot index. Items that need the heel
  specifically (ankle plantar flexion at IC, toe-to-heel landing, item 4) should come from the lateral camera's near foot (heel
  ≥ 0.5 at IC in 100 % of trials), not from Cam2.
- **What this does not change by itself:** the spec gate stays as it is. A per-view landmark set
  (frontal without heels; lateral = shoulders + near-side leg, matched to which LESS items each
  view serves) is a D-file decision for the supervisor, made on this evidence and the LESS item
  map, not tuned on survival counts. Subject 2 frontal and the 3 near-heel lateral failures stay
  failures under either rule. The window is a proxy; the CP1 inclusion rule is applied in P3.
