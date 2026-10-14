# G0 gate report (status 2026-10-14)

Rows 1–4 are judged on OpenCap (9 subjects with video, 54 drop-jump trials; 10 subjects / 60
trials with mocap). The **pre-registered (uncorrected)** results are the numbers committed
before the video ↔ mocap clock problem was found. The **corrected** results apply the per-trial
clock offset of D-011 and exist only for the 17 trials whose offset could be resolved. Both
stay on record. Rows 5–6 are pending P4.

| Row | Criterion | Pre-registered (uncorrected) | Corrected (D-011) | n (corrected) | Verdict | Evidence |
|---|---|---|---|---|---|---|
| 1 | ≥ 8 subjects with ≥ 2 valid trials | CP1 inclusion over the landing phase, **per-view gate (D-009, primary): 9 / 9** subjects for both two-view (51 / 54 trials) and single-view (54 / 54). Original spec gate: 4 / 9 two-view (15 / 54), 6 / 9 single-view (33 / 54) | Not affected: inclusion is timed on the video's own clock | 54 trials, 9 subjects | **PASS** (per-view gate). FAIL under the original gate, reported alongside | [T13b inclusion](2026-10-14-kinematics-events/inclusion.csv), [T13a survival](2026-10-14-pose-extraction/README.md), [D-009](../../decisions/D-009-per-view-gate.md) |
| 2 | IC vs force plate, ≥ 90 % within ±2 frames | Pre-registered winner CP1 velocity: **33.3 %** (LOSO-corrected, BlazePose frontal, 108 feet) | Winner **impact: 100 %** (34 / 34 feet; ±1 frame 73.5 %; resolved-only 22 / 22). Mocap-marker floor 99.1 % | 17 trials, 34 feet, 7 subjects | **PASS on the 17 clock-corrected trials**; untestable on the 37 `OFFSET_UNRESOLVED` | [T13b README](2026-10-14-kinematics-events/README.md), [synced events](2026-10-14-kinematics-events/synced/event_summary.csv), [D-004 verdict](../../decisions/D-004-event-detection-algorithm.md), [D-011](../../decisions/D-011-video-clock-offset.md) |
| 3 | Sagittal knee flexion at force-plate IC vs mocap (IK), Pearson r ≥ 0.80 (one value per trial-foot) | two_view r **−0.09** (n 54); single_view r **0.00** (n 108) | two_view r **0.70** (MAE 6.5°, ICC 0.49, bias +6.1° [−3.7, +15.8]; resolved-only r 0.76, n 11); single_view r **0.22** (n 34) | two_view 17 near feet; single_view 34 feet | **FAIL** (both configurations, both runs) | [T13b README](2026-10-14-kinematics-events/README.md), [synced angles](2026-10-14-kinematics-events/synced/angle_summary.csv), [obliquity](2026-10-14-kinematics-events/obliquity.csv) |
| 4 | Single-view penalty quantified | Same near feet (n 54): at KFmax MAE 11.3° vs 8.0° (+3.3°), r 0.74 vs 0.90 (−0.16). At IC not interpretable (clock) | Same near feet (n 17): at IC MAE 8.6° vs 6.5° (+2.1°), r 0.005 vs 0.70 (−0.70); at KFmax MAE 7.95° vs 8.39° (−0.4°), r 0.23 vs 0.82 (−0.60) | 17 near feet | **Quantified**. Single view loses most of the between-trial agreement at IC; response in [D-013](../../decisions/D-013-single-view-sagittal-at-ic.md) | [T13b README](2026-10-14-kinematics-events/README.md) |
| 5 | (as defined in CP1) | – | – | – | **Pending P4** | – |
| 6 | (as defined in CP1) | – | – | – | **Pending P4** | – |

## Context that applies to every row
- **Clock (D-011).** OpenCap's synced videos are off the mocap clock by −25 … +11 frames per
  trial. Only 17 / 54 trials have a resolved offset (11 resolved + 6 kept as imprecise;
  subjects 5 and 7 have none). These 17 are the RQ2 instant-level set. Labels (mocap +
  plates, all 60 trials) and classifier inputs (BlazePose on its own clock, all 54 trials)
  don't need D-011.
- **Row 3 failing is not explained by camera obliquity.** A perfect 2D tracker on the 60–67°
  lateral camera would read knee flexion at IC about 7° *low*; BlazePose two-view reads about 6°
  *high*. The reference definition contributes: IK vs the 3-marker knee is +4.3°. r at IC is
  also range-limited (reference spans about 9–37°). At KFmax and over the landing waveform
  agreement is high (two-view per-trial waveform r median 1.00, KFmax r 0.82).
- **Frontal valgus.** Absolute FPPA / medial knee offset can't be validated (the lateral knee
  marker biases the reference). The medial-knee-offset change IC → KFmax (LESS item 15)
  validates on the corrected set: r 0.86, ICC 0.82, bias +0.04 hip widths. Not a G0 row;
  reported.
- **Small n.** Rows 2–4 rest on 17 trials from 7 subjects.

## Decisions this report depends on
D-004 (IC spec = impact detector), D-009 (per-view gate), D-010 (CP1 IC operationalisation),
D-011 (clock offset), D-012 (single-view knee from world landmarks, proposed), D-013
(single-view sagittal-at-IC items not measurable, proposed).
