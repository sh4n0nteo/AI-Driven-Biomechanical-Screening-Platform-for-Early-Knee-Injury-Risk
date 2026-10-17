# Spike 2026-10-18: per-camera clock offsets (D-025; D-024 options D, then A)

## Question
D-024 found that OpenCap's frontal and lateral cameras are offset from each other per trial.
D-011 had pooled both cameras' tracks into one offset per trial. This spike asks:
1. What does D-011's estimator give **per camera**, and how many trials does that make usable?
2. Does the app's sync pass D-023's unchanged criterion against a truth built from those
   per-camera offsets?
3. What do G0 rows 2–4 look like with each camera on its own clock?
4. How much would the two_view training rows move if the lateral camera were read at the
   aligned instant? (Report only; v1c is a later decision.)

## Commit order (the evidence)
| Commit | Content |
|---|---|
| `227f67b` | D-025 (PROPOSED), before any script or run |
| `aeaa470` | `per_camera.py`, `feature_shift.py`, `run.py --per-camera`, before they ran |
| this commit | results, this README, the G0 column, `exclusions.csv` rows |

One run attempt happened between the two commits: a `git add` from the wrong directory left the
scripts uncommitted, and `per_camera.py` was started. It crashed in its first data step (a
pandas bug, `c.shift` instead of `c["shift"]`) before it computed or printed anything. The fix is
in `aeaa470`; no number was seen before the scripts were committed.

## Method
```
cd ml
.venv/bin/python spikes/2026-10-18-per-camera-offsets/per_camera.py              # D-025 a-d, steps 1-2
.venv/bin/python spikes/2026-10-14-kinematics-events/run.py --per-camera --control-pooled   # control (b)
.venv/bin/python spikes/2026-10-14-kinematics-events/run.py --per-camera         # step 3 -> synced_per_camera/
.venv/bin/python spikes/2026-10-14-kinematics-events/run.py --synced             # control (a)
.venv/bin/python spikes/2026-10-18-per-camera-offsets/feature_shift.py           # step 5
```
- **Per-camera offsets:** D-011's estimator, unchanged, with the median and IQR taken over each
  camera's 16 tracks instead of all 32. They are recomputed from the stored per-track lags
  (`clock_offset_tracks.csv`, 2026-10-14) with `opencap_sync.combine`. Edge lags are kept
  (D-011); nothing is re-estimated.
- **Inter-camera offset:** d = L_f − L_l, in D-023's lag convention (lateral frame j shows
  frontal frame j + d). Wherever an integer is needed it is rounded half-up.
- **G0 re-run:** the T13b code (`run.py`). The lateral table is moved onto the frontal axis
  by round(d) (`shift_lateral`, D-023 c 6). Every video source then uses L_f, as D-011 did with
  the pooled offset. Row 2 / single_view need a usable frontal offset; two_view / row 4 need
  both cameras.
- **Training-data deltas:** each two_view row is rebuilt with `build_features`' path
  (`from_blazepose` + `feature_row`) on the browser-CPU landmarks model D was fit on, with the
  GPU rows as a second column. The lateral camera is shifted by the app sync's k = 0 lag
  (primary: what the app does at run time) or by round(d).

### Controls
| Control | Result |
|---|---|
| `shift_lateral` analytic (known shifts on a 5-frame table, gaps, SYNC_NO_OVERLAP) | pass |
| (a) `run.py --synced` re-run after the change | `synced/` byte-identical (`git diff` empty) |
| (b) `--per-camera --control-pooled` (pooled offset on both cameras, d = 0) | reproduces `synced/` byte for byte: angles, events, summaries, inclusion, waveforms |
| Re-score, d = 0 trials | new error = P9's own error (asserted) |
| Step 5, shift 0 | reproduces every stored `features_v1b` / `_gpu` two_view row exactly (asserted) |
| Step 5, shift ≠ 0 | changes rows (asserted; positive control) |
| Step 5 GPU, sync lag vs P9's Dart pipeline (`max_feature_delta` at k = 0) | 48 / 48 trials agree, max difference 2.7e-12: the Python shift reproduces the app's `alignLateral` |

## 1. Per-camera offsets (`per_camera_offsets.csv`, `per_camera_validation.json`)
| Status | Frontal (Cam2) | Lateral | Pooled (D-011) |
|---|---|---|---|
| RESOLVED (IQR ≤ 1) | 6 | **54** | 11 |
| OFFSET_IMPRECISE (1–2) | 33 | 0 | 6 |
| OFFSET_UNRESOLVED (> 2) | 15 | 0 | 37 |

- **The lateral camera resolves in every trial.** The frontal camera is the weak one: its
  tracks scatter more, as D-011 already reported. Every per-camera exclusion is a frontal one
  (15, logged as `clock_offset_per_camera`).
- **Usable trials** (frontal usable; the lateral always is): **39**, against 17 pooled.
  - 23 of the 37 pooled `OFFSET_UNRESOLVED` trials become usable (3 of them RESOLVED on both
    cameras).
  - One pooled RESOLVED trial is lost: subject4_DJAsym1, frontal IQR 2.20.
  - Subjects: 8 (subject 7 now has 5 trials). **Subject 5 still has none**: all 6 of its
    trials are frontal UNRESOLVED.
- **Inter-camera offset d** (39 trials with both cameras usable): median +1.15 frames, IQR
  [−0.28, +3.71], range −10.25 … +10.82. |round(d)| ≥ 2 in 25 / 39.
- **Agreement with the app sync's k = 0 lag** (diagnostic only; never used to choose the
  re-score's truth). These are the medians already compared in `diagnose_k0.py`, now with
  D-011's edge rule:
  | Trials | n | Pearson r | median (sync − d) | within 1 frame |
  |---|---|---|---|---|
  | both cameras usable, sync resolved | 34 | 0.996 | −0.10 | 97.1 % (33 / 34) |
  | both cameras RESOLVED | 6 | 0.989 | +0.02 | 83.3 % (5 / 6) |

### Validation checks (D-025 d)
| Check | n | r | median diff | Verdict |
|---|---|---|---|---|
| Lateral L_l vs `lag_vs_ik` (**independent**) | 54 | 0.997 | −0.13 frames | **PASS** (two_view rows corrected) |
| Frontal L_f vs `lag_vs_ik` + sync lag(k = 0) (**partly derived from the sync, not independent**) | 34 | 0.997 | −0.10 frames | PASS; 33 trials agree within 1 frame |

## 2. P9 shift test, re-scored (`rescore.json`, `rescore_cases.csv`)
**Independent reference method, not blind: the k = 0 agreement (r 0.996) was seen before this
was pre-registered.** Only D-024 B (a real two-phone recording) is a blind test.

The truth contains no sync output: truth = k + round_half_up(d), with d from the per-camera
D-011 offsets, on the trials whose two cameras are both RESOLVED by their own IQR rule.

- **Trials:** 6. subject10_DJ1 (d = 0), subject10_DJAsym1 (+2), subject11_DJAsym4 (+10),
  subject2_DJ1 (+2), subject2_DJAsym4 (+3), subject4_DJ1 (0). Four have d ≠ 0.
- **Cases:** 54 (9 shifts each).

| Shift k | n | Resolved | Exact | Off by 1 | Wrong > 1 |
|---|---|---|---|---|---|
| −60 | 6 | 6 | 6 | 0 | 0 |
| −30, −7, −1, 0, +1, +7, +30, +60 (each) | 6 | 6 | 5 | 1 | 0 |
| **all** | 54 | **100 %** | **85.2 %** (46) | 14.8 % (8) | **0 %** (0) |

**Verdict against the unchanged D-023 e criterion: FAIL.**
- Criterion 1 (≥ 90 % resolved and exact): 85.2 %. **Not met.**
- Criterion 2 (≤ 1 % resolved but wrong by > 1 frame): 0 / 54. **Met.**

**Resolved but wrong by more than 1 frame: none.**

All 8 off-by-one cases are **subject2_DJAsym4** (d = +3.12 → 3). The sync finds +2 at 8 shifts
and +3 at −60. The P9 README already showed this trial wavering between 2 and 3, and subject 2 is
the trial set with known frontal tracking problems (T13a, D-009).

Read with these limits:
- n = 6 trials (3 subjects). One trial decides the verdict.
- The FAIL comes from a 1-frame disagreement between two estimators. The dangerous case, a
  confident wrong sync, does not occur against this truth.
- The pre-registered FAIL against OpenCap's axis (14.2 % exact) stays on record in D-023, D-024
  and `2026-10-17-two-view-sync/README.md`.

## 3. G0 rows 2–4, pooled (D-011) vs per camera (D-025) (`synced_per_camera/`)
`OFFSET_IMPRECISE` is kept and flagged. "RESOLVED only" means every camera the row uses is
RESOLVED.

### Row 2: IC vs force plate, BlazePose frontal, LOSO-corrected (criterion ≥ 90 % within ±2 frames)
| Run | Trials / feet | Winner (pre-registered rule) | Impact median | Impact ±1 fr | **Impact ±2 fr** |
|---|---|---|---|---|---|
| Pooled (D-011) | 17 / 34 | impact | +1.1 ms | 73.5 % | **100 %** |
| Pooled, RESOLVED only | 11 / 22 | impact | | 90.9 % | 100 % |
| **Per camera, without the frontal check** (free of the sync) | 39 / 78 | impact | +0.1 ms | 91.0 % | **98.7 %** (77 / 78) |
| Per camera, **with** the frontal check (partly derived from the sync, not independent) | 33 / 66 | impact | | 92.4 % | 98.5 % (65 / 66) |
| Per camera, RESOLVED only | 6 / 12 | impact | | 91.7 % | 100 % |

Other candidates, per camera (78 feet): CP1 velocity 47.4 %, app port 61.1 % (6 failed).
**Row 2: PASS on 39 trials** (8 subjects), with or without the frontal check.

### Row 3: knee flexion vs IK (criterion: A at plate IC, r ≥ 0.80)
| Config | Point | Pooled n | Pooled MAE / r / ICC | Per-camera n | Per-camera MAE / r / ICC | Per-camera BA bias [95 % LoA] |
|---|---|---|---|---|---|---|
| two_view | **A: plate IC** | 17 | 6.5° / **0.70** / 0.49 | 39 | 6.5° / **0.66** / 0.44 | +6.0° [−3.5, +15.4] |
| two_view, RESOLVED only | A: plate IC | 11 | 5.4° / 0.76 / 0.48 | 6 | 5.5° / 0.62 / 0.41 | +5.4° [−3.1, +13.9] |
| two_view, included | A: plate IC | 16 | 5.9° / 0.70 / 0.48 | 37 | 6.3° / 0.65 / 0.44 | +5.8° [−3.8, +15.3] |
| two_view | B: detected IC | 17 | 8.0° / 0.58 / 0.36 | 39 | 7.2° / 0.54 / 0.34 | +6.7° [−4.6, +18.0] |
| two_view | A: KFmax | 17 | 8.4° / 0.82 / 0.56 | 39 | 8.2° / **0.86** / 0.62 | −8.1° [−17.6, +1.4] |
| single_view (world) | **A: plate IC** | 34 | 9.6° / **0.22** / 0.16 | 78 | 9.6° / **0.41** / 0.30 | +6.5° [−11.8, +24.7] |
| single_view, RESOLVED only | A: plate IC | 22 | 10.6° / 0.14 / 0.05 | 12 | 8.0° / 0.67 / 0.54 | +4.7° [−12.3, +21.8] |
| single_view | A: KFmax | 34 | 7.9° / 0.38 / 0.34 | 78 | 9.4° / 0.33 / 0.26 | −6.8° [−28.7, +15.2] |
| single_view, app foreshortening | A: plate IC | 34 | 23.8° / – / 0.00 | 78 | 23.6° / 0.41 / 0.04 | −23.6° [−40.7, −6.5] |

- **Like for like.** On the pooled run's own trials (16 of the 17 are usable per camera),
  per-camera two_view at IC gives r 0.60 (n 16, MAE 6.3°) against the pooled 0.70. At KFmax it
  gives 0.82 (same as pooled).
  - On those trials d is small: −1.5 … +1.8 frames, round(d) −2 … +2. The pooled IQR could only
    resolve when the cameras nearly agreed. So the two runs differ by L_f vs the pooled median,
    and by a lateral shift of at most 2 frames.
- **Other sagittal measures at plate IC, per camera, two_view (n 39):**
  - hip flexion r 0.83, MAE 6.9°;
  - trunk flexion r 0.90, MAE 4.0°, ICC 0.75;
  - waveform r (knee, IC → KFmax): median 0.99 (two_view), 0.97 (single_view).

**Row 3: FAIL** (both configurations, both runs). two_view r 0.66 (n 39); single_view r 0.41
(n 78). The bias at IC stays about +6°: obliquity predicts −7° (T13b), so the bias isn't the
camera angle.

### Row 4: single-view penalty, same near feet
| Point | Pooled (n 17): ΔMAE / Δr / ΔICC | Per camera (n 39): ΔMAE / Δr / ΔICC |
|---|---|---|
| A: plate IC | +2.1° / −0.70 / – | **+2.4° / −0.34 / −0.27** (8.8° vs 6.5°; r 0.32 vs 0.66) |
| A: KFmax | −0.4° / −0.60 / – | **+1.6° / −0.65 / −0.44** (9.9° vs 8.2°; r 0.21 vs 0.86) |

**Row 4: Quantified.** On 39 trials the single view loses about half of the between-trial
agreement at IC and nearly all of it at KFmax.

## 5. Training-data impact: features_v1b two_view with the lateral camera aligned (report only)
`feature_shift_rows.csv` (per trial and feature), `feature_shift_rank.csv`.

- **Offset per trial:** the sync's k = 0 lag, 48 trials; median |lag| 58 ms, IQR 29–104 ms, max
  167 ms. 46 of model D's 51 included rows have a sync lag. The per-trial list in ms (sync and
  round(d)) is in `feature_shift_rows.csv` (`lag_ms`).
- **Ranking:** sagittal features, browser-CPU rows (what D was fit on), sync lag, included rows
  (n 46), ranked by median |Δ| / SD. ★ = model D's top-10 SHAP feature (`shap_main.csv`).

| Rank | Feature | Rows changed | Median \|Δ\| | P90 \|Δ\| | Max \|Δ\| | Median \|Δ\| / SD | SHAP rank |
|---|---|---|---|---|---|---|---|
| 1 | time_to_kfmax_ms | 38 / 46 | 58 ms | 150 ms | 300 ms | 0.73 | 17 |
| 2 | knee_flex_ic | 39 | 14.3° | 46.4° | 64.5° | 0.67 | 16 |
| 3 | hip_flex_disp | 39 | 10.5° | 33.0° | 68.0° | 0.58 | 27 |
| 4 | **hip_flex_ic** ★ | 39 | 10.1° | 33.0° | 62.2° | 0.57 | 5 |
| 5 | knee_flex_disp | 39 | 14.3° | 46.4° | 60.7° | 0.55 | 24 |
| 6 | sagittal_disp_total | 39 | 22.6° | 89.5° | 164.1° | 0.49 | 23 |
| 7 | **foot_angle_ic** ★ | 39 | 3.8° | 10.5° | 21.6° | 0.43 | 9 |
| 8 | **trunk_flex_ic** ★ | 39 | 1.8° | 8.5° | 28.1° | 0.18 | 4 |
| 9 | trunk_flex_disp | 39 | 1.6° | 10.7° | 35.4° | 0.15 | 18 |
| 10 | **hip_flex_kfmax** ★ | 11 | 0 | 4.6° | 31.9° | 0.00 | **1** |
| 11 | **knee_flex_kfmax** ★ | 11 | 0 | 4.4° | 11.3° | 0.00 | **2** |
| 12 | trunk_flex_kfmax | 11 | 0 | 4.0° | 25.7° | 0.00 | 19 |

- **The two features model D leans on most hardly move** (hip and knee flexion at KFmax, SHAP 1
  and 2).
  - KFmax is searched on the lateral knee series itself, so the peak moves with the shift and
    its value stays.
  - They change only where the shift moves the peak across the search window's edge (11 rows).
- **The features read at the frontal camera's IC frame move a lot:** knee and hip flexion at IC,
  the displacements built from them, foot angle at IC (SHAP 9) and trunk flexion at IC (SHAP 4).
  `time_to_kfmax_ms` moves by the lag itself.
- **Non-sagittal columns that move** (frontal-plane values read in the window ending at the
  lateral KFmax):
  - `fppa_change` and `fppa_kfmax_worse`: 38 rows, median 1.4–1.6°;
  - `kasr_kfmax`: 38 rows;
  - `foot_prog_min_worse` (SHAP 14): 25 rows, median 4.5°;
  - `knee_medial_offset_change` (SHAP 8): 21 rows, median 0, P90 0.07 hip widths.
- **The frozen checklist moves too:** item 1 (knee flexion at IC) changes in 24 / 46 rows,
  item 16 in 23, and `checklist_total` in 25 (median |Δ| 1 point, max 4).
- **The other three columns** (browser-GPU rows; round(d) instead of the sync lag, n 36 CPU /
  37 GPU) give the same ranking and the same pattern. Under round(d) the KFmax features change in
  3 rows.

This feeds D-024 C (v1c). **No decision is made here**, and model D stays as shipped (trained on
the misaligned rows, D-022).

## Verdict
| Item | Result |
|---|---|
| Per-camera offsets | Lateral 54 / 54 RESOLVED; frontal 39 / 54 usable (6 RESOLVED, 33 IMPRECISE). Usable for G0: **39 trials** vs 17 pooled. Lateral check (independent) PASS; frontal check (partly derived from the sync) PASS |
| P9 re-score (not blind) | **FAIL** on criterion 1 (85.2 % exact, n 6 trials, one trial off by 1); criterion 2 met (0 wrong by > 1) |
| G0 row 2 | **PASS** per camera: impact 98.7 % within ±2 frames, 39 trials, 78 feet (98.5 % with the frontal check, 33 trials) |
| G0 row 3 | **FAIL**: two_view r 0.66 (n 39), single_view r 0.41 (n 78) |
| G0 row 4 | Quantified: single view −0.34 r at IC, −0.65 r at KFmax (n 39) |
| Training rows | IC-instant sagittal features move by 0.4–0.7 SD; model D's top two SHAP features (KFmax) barely move |

- **The pooled run's 17-trial results are confirmed on 39 trials.** Row 2 still passes. Row 3
  still fails, with two_view r a little lower (0.66 vs 0.70) and single_view r higher (0.41 vs
  0.22).
- None of these numbers depends on the sync, except the "with the frontal check" row and the
  step-5 primary lag.
- **Not shown:**
  - a blind test of the sync (D-024 B);
  - subject 5 (no usable frontal offset);
  - whether aligned training rows change model D's performance (D-024 C).
