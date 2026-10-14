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
