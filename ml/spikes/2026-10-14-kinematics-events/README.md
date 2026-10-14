# 2026-10-14 Kinematics and landing events: the Python reference ("oracle") vs ground truth (T13b)

## Question
How accurately do the reference implementations of landing events (three D-004 IC
candidates) and joint angles (two-view, single-view) agree with force plates and mocap on
OpenCap? Answers G0 rows 2–4. No LESS rules, labels or features here.

## Method
```
cd ml && .venv/bin/python spikes/2026-10-14-kinematics-events/run.py
.venv/bin/pytest tests/test_geometry.py tests/test_events.py tests/test_sources.py \
    tests/test_normalise.py tests/test_agreement_accuracy.py
```
Code: `aclscreen.kinematics.{geometry,sources,normalise}`, `aclscreen.events.{detect,accuracy}`,
`aclscreen.eval.agreement`. Inputs: T13a raw landmarks re-run through gate → fill → filter
with the **D-009 per-view gate** (`<subject>_<trial>_<cam>_filtered_perview.parquet`; the T13a
`_filtered` files stay as the original-gate record), mocap `.trc` / IK `.mot`, force-plate IC
from `opencap_contacts.csv`. Frame ↔ time uses pts throughout (T12 correction).

### Pre-registered before any result (2026-10-14)
Committed before the run. Parameters are in `shared/pipeline_config.json` (D-010).

**Events (G0 row 2, D-004)**
- Sources: BlazePose frontal (Cam2, both feet), BlazePose lateral (near foot only; D-009),
  mocap ankle markers resampled to the 60 fps pts grid and low-passed like BlazePose (the
  floor; candidates (i) and (iii) only, because the app port's image-height fractions have
  no mocap equivalent).
- Error per foot = detected time − force-plate IC time of that foot (ms; + = late).
  Reported: median and mean bias, IQR, % within ±1 and ±2 frames (16.7 / 33.3 ms), raw and
  leave-one-subject-out (LOSO) corrected (median of the other subjects' errors, whole
  frames; `events.accuracy`).
- **Winner (D-004 verdict):** the candidate with the highest % within ±2 frames after
  correction on **BlazePose frontal**, because both deployment configurations detect events on
  the frontal camera, as the app does. Tie → higher % within ±1 → smaller |median|.
- **G0 row 2 PASS** if the winner reaches ≥ 90 % within ±2 frames (corrected, BlazePose
  frontal, all feet with a force-plate IC).
- L/R contact offset (LESS item 11 input): detected IC_L − IC_R vs plate, per trial, frontal.

**Angles (G0 rows 3, 4)**
- Configurations: two_view (frontal-plane measures from Cam2; sagittal from the lateral near
  leg) and single_view (Cam2; sagittal from world landmarks; app foreshortening estimator as
  the secondary knee).
- (A) pure angle error: BlazePose and reference at the frame of the force-plate IC of each
  foot (`floor(t·60 + 0.5)`, same instant on both sides). KFmax(A): peak knee flexion in
  `KFMAX_WINDOW_MS` after that frame, each source its own peak value.
- (B) deployment error: BlazePose at the winner's corrected IC (frontal) vs the reference at
  force-plate IC; KFmax(B) searched after the detected IC.
- Metrics per measure: MAE, RMSE, Pearson r, ICC(2,1), Bland–Altman bias and 95 % limits;
  pooled (one value per trial-foot, or per trial for trial-level measures) and per subject
  (subject 2 flagged in every table: the frontal-camera tracking issue from T13a); bilateral
  vs asymmetric.
- Waveforms: force-plate IC → reference KFmax (latest side), 101 points; r and RMSE **per
  trial**, summarised as median [IQR] across trials. Point-pooled numbers are labelled and not
  judged.
- **G0 row 3 PASS** if knee flexion at force-plate IC (A), pooled one value per trial-foot,
  has Pearson r ≥ 0.80 against IK. Judged separately for two_view (near feet) and
  single_view (world landmarks, all feet). MAE, ICC(2,1) (CP1 target ≥ 0.75) and
  Bland–Altman are reported beside it, because r is range-limited at IC. KFmax and waveform r
  are reported, not judged.
- **G0 row 4** (single-view penalty, "quantified"): on the same trial-feet (lateral near feet),
  single_view minus two_view for knee flexion at IC and at KFmax (A): ΔMAE, Δr, ΔICC.
- Subsets: **all** trial-feet with finite values (primary for G0 rows 3, 4, so the angle
  error is not confounded with the inclusion rule) and **included** (CP1 inclusion rule
  passed under the per-view gate, deployment landing phase). The spec-gate inclusion is
  reported alongside.

**Inclusion (CP1 §3.3.1 + D-006 + D-009).** Landing phase = deployment IC (earliest foot,
winner corrected, frontal) → latest KFmax of that configuration's knee series. Excluded if a
gate gap > 3 frames, an edge gap or an unfilterable run overlaps it. Two-view needs both
cameras to pass; single-view the frontal camera. The force-plate-based phase is reported
alongside. Exclusions are logged to `data/manifests/exclusions.csv` (stage
`landing_inclusion_per_view` / `_spec`).

**Before blaming BlazePose:**
- **Timing:** B − A for knee flexion at IC.
- **Camera obliquity:** the reference knee projected orthographically onto each lateral
  camera's image plane (the vertical plane perpendicular to the pelvis → camera direction) gives
  the error a *perfect* 2D tracker on that camera would have, against IK.
- **Lateral knee marker:** IK knee vs the 3-marker knee angle (lateral knee marker) at IC. The
  reference FPPA sign bias is shown by its distribution at IC.

## Numbers
54 trials (9 subjects), 108 trial-feet. All 54 trials processed. No
`DegenerateGeometryError` on real data. The lateral camera's assumed forward axis matched the
direction of travel off the box in 54 / 54 trials.

### Events vs force plates (`event_summary.csv`, all feet)
| Source | Candidate | Raw median (ms) | Raw ±2 fr | LOSO-corrected median [IQR] (ms) | Corr. ±1 fr | **Corr. ±2 fr** | Failed |
|---|---|---|---|---|---|---|---|
| BlazePose frontal | (i) CP1 velocity | +184.8 | 2.8 % | +1.5 [−74.2, +55.8] | 13.9 % | **33.3 %** | 0 / 108 |
| BlazePose frontal | (ii) app port | +139.2 | 9.8 % | −8.0 [−74.2, +679.0] | 7.8 % | 19.6 % | 6 / 108 |
| BlazePose frontal | (iii) impact | +76.1 | 18.5 % | +1.2 [−62.2, +73.3] | 19.4 % | 25.9 % | 0 / 108 |
| BlazePose lateral (near) | (i) | +151.7 | 7.4 % | +1.7 [−60.5, +82.4] | 13.0 % | 18.5 % | 0 / 54 |
| BlazePose lateral (near) | (ii) | +93.8 | 22.0 % | +15.6 [−74.8, +160.5] | 6.0 % | 22.0 % | 4 / 54 |
| BlazePose lateral (near) | (iii) | +72.2 | 27.8 % | +13.9 [−60.6, +54.8] | 5.6 % | 20.4 % | 0 / 54 |
| Mocap ankle marker (floor) | (i) | +58.8 | 10.2 % | −7.3 [−17.9, +8.7] | 52.8 % | 81.5 % | 0 / 108 |
| Mocap ankle marker (floor) | (iii) | +31.9 | 52.8 % | −1.4 [−13.2, +8.0] | 75.0 % | **99.1 %** | 0 / 108 |

LOSO offsets (whole frames) were stable across held-out subjects: frontal (i) 10–11, (ii) 7–9,
(iii) 4–5; mocap (i) 3–4, (iii) 2. The winner by the pre-registered rule is **(i) CP1 velocity**
(33.3 % within ±2 frames on BlazePose frontal).

**L/R contact offset** (`lr_offset.csv`, frontal, detected IC_L − IC_R vs plates; per trial):
(iii) impact: median error −2.2 ms, **83 % of trials within one frame**; (ii) app port 63 %;
(i) CP1 velocity 30 %. Both feet come from the same video, so this comparison is immune to the
video ↔ mocap clock problem below.

### Angles (`angle_summary.csv`; "all" subset; one value per trial-foot or per trial)
Knee flexion (reference = IK):
| Config | Point | n | MAE | r | ICC(2,1) | BA bias [95 % LoA] |
|---|---|---|---|---|---|---|
| two_view (near feet) | **A: plate IC** | 54 | 13.4° | **−0.09** | −0.05 | +10.1° [−31.6, +51.9] |
| two_view | A: KFmax | 54 | 8.0° | **0.90** | 0.74 | −7.7° [−18.2, +2.8] |
| two_view | B: detected IC | 53 | 14.2° | −0.07 | −0.04 | +10.8° [−25.5, +47.1] |
| two_view | B: KFmax | 54 | 9.0° | 0.86 | 0.67 | −8.8° [−21.0, +3.4] |
| single_view (world) | **A: plate IC** | 108 | 15.3° | **0.00** | 0.00 | +11.8° [−22.2, +45.8] |
| single_view (world) | A: KFmax | 108 | 11.1° | 0.74 | 0.58 | −9.8° [−31.1, +11.4] |
| single_view, app foreshortening | A: plate IC | 108 | 22.1° | −0.01 | 0.00 | −19.9° [−47.6, +7.9] |
| single_view, app foreshortening | A: KFmax | 108 | **46.0°** | 0.88 | 0.18 | **−46.0°** [−73.8, −18.3] |

The "included" subset (CP1 rule, per-view gate) gives the same picture (two_view A IC r −0.10,
KFmax r 0.91; n 51). Median |error| at IC: two_view 6.6° (A) / 7.5° (B); single_view 12.1° /
12.5°.

Other measures at plate IC (A):
| Measure | Config | MAE | r | ICC | BA bias [LoA] |
|---|---|---|---|---|---|
| Hip flexion (trunk–thigh) | two_view | 11.8° | 0.33 | 0.30 | +6.6° [−25.4, +38.6] |
| Hip flexion | single_view | 16.7° | 0.36 | 0.26 | −11.9° [−42.9, +19.1] |
| Trunk flexion | two_view | 5.1° | 0.79 | 0.76 | −2.7° [−14.0, +8.6] |
| Trunk flexion | single_view | 8.8° | 0.41 | 0.39 | −3.0° [−24.0, +17.9] |
| Lateral trunk lean | both (Cam2) | 1.5° | 0.83 | 0.82 | −0.5° [−4.2, +3.2] |
| FPPA | both (Cam2) | 14.2° | 0.46 | 0.10 | **+13.9°** [+3.3, +24.6] |
| KASR | both | 0.10 | 0.52 | 0.42 | −0.04 [−0.28, +0.20] |
| Medial knee offset (hip widths) | both | 0.39 | 0.43 | 0.05 | **+0.39** [+0.15, +0.62] |
| Stance width (shoulder widths) | both | 0.62 | 0.66 | 0.11 | **−0.62** [−0.94, −0.29] |
| Foot rotation (estimate) | both | 24.3° | 0.24 | 0.07 | −19.6° [−72.1, +32.8] |

Waveforms, plate IC → reference KFmax, per-trial r, median [IQR] (`window_metrics.csv`): knee
flexion two_view 0.92 [0.76, 0.99], single_view 0.78 [0.60, 0.89]; hip 0.95 / 0.86; trunk
0.93 / 0.89; FPPA 0.65; KASR 0.31; stance width −0.11; foot rotation 0.09.

Per subject, knee flexion MAE at plate IC (two_view / single_view; `angle_by_subject.csv`):
s2 (flagged) 5.9 / 6.7°, s3 21.5 / 27.6°, s4 13.3 / 15.5°, s5 30.6 / 20.8°, s7 3.4 / 9.6°,
s8 4.4 / 11.3°, s9 25.4 / 20.8°, s10 8.2 / 14.7°, s11 8.5 / 10.6°. Subject 2 is among the
best at IC, so its frontal tracking issue (T13a) does not show in sagittal knee flexion.
Bilateral vs asymmetric splits are in `angle_summary.csv` (`variant` column).

### Inclusion (CP1 §3.3.1, `inclusion.csv`, landing phase from the deployment IC)
| Config | Per-view gate (D-009) | Original spec gate |
|---|---|---|
| two_view (both cameras) | 51 / 54 | 15 / 54 |
| single_view (Cam2) | 54 / 54 | 33 / 54 |

All per-view exclusions are `LANDING_GAP_GT_3`; they are logged in `exclusions.csv`. The
force-plate-based phase gives 53 / 54 for both configurations (per-view).

### Before blaming BlazePose (`obliquity.csv`, near foot at plate IC, against IK knee)
| Reference-side geometry | Mean error vs IK [range] |
|---|---|
| Markers projected onto the lateral camera's image plane (a *perfect* 2D tracker there) | −7.7° [−29.4, +2.0] (median −6.7°) |
| Markers projected onto the true sagittal plane (a perfect sagittal camera) | −4.7° [−19.3, +6.0] |
| 3-marker 3D knee (lateral knee marker) vs IK | +4.3° [−6.8, +10.8] |

## Found after the run: the synced videos are not on the mocap clock (`sync_check.py`, `sync_lag.csv`)
Not pre-registered; diagnostic only, nothing applied. Knee flexion at plate IC had r ≈ 0 while
KFmax had r = 0.90, and the outliers were smooth, high-visibility tracks with the knee already
at 60–107° at the plate's IC frame. Per trial, the lag that best aligns a BlazePose trace (pts
axis, frame i ↔ i / 60 s) with a mocap-clock reference:

| | Median | Range | Notes |
|---|---|---|---|
| Lateral knee flexion vs IK | +3.5 frames | **−18 … +11 frames** (−300 … +183 ms) | Aligned r 0.97–1.00 in every trial |
| Frontal ankle height vs OpenCap HRNet ankle keypoint (no mocap, no plates) | +3.5 | −25 … +11 | Aligned r 0.88–0.97 |

- The two independent estimates agree: correlation 0.70, median difference 0 frames, SD 5.0
  frames.
- **Not the missing leading frames:** correlation with k is 0.07.
- **Strongly related to a late start of OpenCap's keypoint `.trc`:** `kp_t0` = 0.02–0.42 s in
  10 trials; correlation with the lag −0.79.
- Trials with |lag| > 6 frames have median knee |error| at IC 13.4° (n = 17) vs 5.7° for the
  rest (n = 37).
- The 18 trials with |lag| ≤ 2 frames give knee flexion at IC: MAE 6.4°, r 0.58, ICC 0.42, bias
  +5.9°.
- There is no sync metadata next to the videos (only the unsynced `.avi`, and
  `mocapToVideoTransform.yaml` with geometry).

**This corrects T12.** The inventory *assumed* `_syncdWithMocap.avi` frame i ↔ i / 60 s on the
mocap clock. Its sync check used OpenCap's keypoint time base, never the avi. The assumption is
false per trial, by up to 300 ms.

## Verdict
| G0 row | Criterion | Result | Pass |
|---|---|---|---|
| 2 | IC vs force plate, ≥ 90 % within ±2 frames | Winner (i) CP1 velocity: 33.3 % (corrected, BlazePose frontal) | **FAIL** |
| 3 | Sagittal knee flexion at plate IC vs mocap, r ≥ 0.80 | two_view r −0.09 (n 54); single_view r 0.00 (n 108); ICC ≈ 0 | **FAIL** |
| 4 | Single-view penalty quantified | At KFmax (same near feet): MAE 11.3° vs 8.0° (+3.3°), r 0.74 vs 0.90 (−0.16), ICC 0.59 vs 0.74. At IC: not interpretable (sync) | **Quantified** (at KFmax) |

**Read with the sync finding.** As measured, rows 2 and 3 fail, and the numbers stay as they
are. But both are judged at an instant on the mocap clock, and the video is off that clock by
a different −300 … +183 ms in each trial. Before blaming BlazePose:
- **Timing is the dominant error, and most of it is sync, not detection.**
  - The same detectors on mocap markers, which share the plates' clock, reach 99.1 % (impact)
    and 81.5 % (CP1) within ±2 frames after correction. On video they reach 26–33 %.
  - L/R contact offset needs no clock and is right within one frame in 83 % of trials (impact).
  - For knee flexion at IC, B − A is small (median |error| 6.6° → 7.5°), so detection adds
    little. Most of A's error sits in the badly synced trials (13.4° vs 5.7°).
  - Time-insensitive measures agree well: knee flexion at KFmax r 0.90 (two_view), waveform r
    0.92.
  - So G0 rows 2 and 3 **cannot be judged on this dataset until the per-trial video ↔ mocap
    offset is known**.
- **Camera obliquity:** a *perfect* 2D tracker on the 60–67° lateral camera would read knee
  flexion at IC about 7° low (median −6.7°); a perfect sagittal camera about 5° low. That much of
  any 2D underestimate is geometry, not BlazePose.
- **Lateral knee marker:** the 3-marker knee with the lateral marker reads +4.3° above IK at IC.
  In the frontal plane the marker explains the sign and size of the FPPA (+13.9°) and medial-offset
  (+0.39 hip widths) biases: the reference knee sits lateral, i.e. varus. Stance width (−0.62
  shoulder widths) mixes acromion vs joint-centre shoulders and malleolus vs joint-centre ankles.
  **The frontal valgus measures are not validatable against this reference as it stands** (D-008's
  known limitation). KASR (r 0.52, bias −0.04) and lateral trunk lean (ICC 0.82, MAE 1.5°) are the
  only frontal measures that agree reasonably.
- **Detector choice:**
  - On mocap the impact candidate is clearly best (99.1 %).
  - On video the pre-registered rule picks CP1 velocity, but the video ranking rests on
    sync-contaminated errors.
  - The app's detector port fails on 6 / 108 frontal feet and has the widest spread.
  - D-004's verdict should wait for the sync fix.
- **Single-view method:** the app's current foreshortening estimator is unusable (KFmax bias
  −46°, MAE 46°). World landmarks are far better (KFmax MAE 11.1°, r 0.74). Per the owner's
  answer, a D-file should switch the app to world landmarks.
- **Inclusion:** the per-view gate keeps 51 / 54 (two-view) and 54 / 54 (single-view) trials,
  against 15 / 54 and 33 / 54 under the original gate.

## Addendum, pre-registered before the corrected re-run (D-011, D-012)
Everything above is the pre-registered, **uncorrected** result and stays as it is. Before any
corrected number is computed:

1. **Clock offset (D-011).** Per-trial offset from BlazePose vs OpenCap HRNet 5-camera keypoints
   projected into the same camera (H2): ankles, knees, hips, wrists, x and y, both cameras,
   whole clip. Median of the track lags; precision = IQR. IQR ≤ 1 resolved, 1–2
   `OFFSET_IMPRECISE` (results with and without), > 2 `OFFSET_UNRESOLVED` (excluded, logged).
   No plates, no IK. Output: `clock_offsets.csv`.
2. **Validation gate:** offsets vs `sync_lag.csv` `lag_vs_ik`: Pearson r ≥ 0.90 and
   |median difference| ≤ 1 frame. **If this fails, nothing is applied** and rows 2–3 fall back
   to time-insensitive measures (option 3).
3. **Corrected re-run** (only if the gate passes): the same pre-registered analysis (events with
   LOSO correction and the same winner rule, angles at A and B, waveforms, G0 rows 2–4), with
   video frame f placed at mocap time (f − offset) / fps. The mocap-marker floor is unchanged
   (already on the mocap clock). Outputs go to `synced/`. The G0 verdicts use the corrected run;
   the uncorrected verdict above stays visible, labelled.
4. **Valgus as change (both runs).** The lateral knee marker shifts the reference FPPA and medial
   knee offset by a roughly constant amount, which a change cancels. For FPPA and medial knee
   offset (per foot, A and B points), also report: **IC → KFmax change** (value at KFmax − value
   at IC) and **peak − IC** (maximum over [IC, KFmax] − value at IC). These are the quantities of
   LESS item 15 (`medialKneeDisplacement`; item 16 in `less_rules.json` is the sagittal
   `jointDisplacement`). Item 5 (valgus at contact) is absolute and stays judged on the absolute
   values. No G0 row is attached to the change measures; they are reported.
5. **Single-view knee (D-012):** world landmarks vs the app's foreshortening estimator are
   re-reported at IC after correction.
