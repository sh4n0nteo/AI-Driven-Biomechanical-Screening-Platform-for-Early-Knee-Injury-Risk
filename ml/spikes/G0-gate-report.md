# G0 gate report (status 2026-10-14)

Rows 1–4 are judged on OpenCap (9 subjects with video, 54 drop-jump trials; 10 subjects / 60
trials with mocap). The **pre-registered (uncorrected)** results are the numbers committed
before the video ↔ mocap clock problem was found. The **corrected** results apply the per-trial
clock offset of D-011 and exist only for the 17 trials whose offset could be resolved. Both
stay on record. Rows 5–6 are judged on the frozen LESS rules (`5aac48c`) applied to mocap, i.e. **mocap-rule LESS** labels (`f0f7321`, renamed by D-015); they don't depend on the clock offset (labels: mocap + plates, 60 trials; baseline: BlazePose on its own clock, 54 trials).

| Row | Criterion | Pre-registered (uncorrected) | Corrected (D-011) | n (corrected) | Per-camera (addendum, D-025) | n (per-camera) | Verdict | Evidence |
|---|---|---|---|---|---|---|---|---|
| 1 | ≥ 8 subjects with ≥ 2 valid trials | CP1 inclusion over the landing phase, **per-view gate (D-009, primary): 9 / 9** subjects for both two-view (51 / 54 trials) and single-view (54 / 54). Original spec gate: 4 / 9 two-view (15 / 54), 6 / 9 single-view (33 / 54) | Not affected: inclusion is timed on the video's own clock | 54 trials, 9 subjects | Not affected | 54 trials, 9 subjects | **PASS** (per-view gate). FAIL under the original gate, reported alongside | [T13b inclusion](2026-10-14-kinematics-events/inclusion.csv), [T13a survival](2026-10-14-pose-extraction/README.md), [D-009](../../decisions/D-009-per-view-gate.md) |
| 2 | IC vs force plate, ≥ 90 % within ±2 frames | Pre-registered winner CP1 velocity: **33.3 %** (LOSO-corrected, BlazePose frontal, 108 feet) | Winner **impact: 100 %** (34 / 34 feet; ±1 frame 73.5 %; resolved-only 22 / 22). Mocap-marker floor 99.1 % | 17 trials, 34 feet, 7 subjects | Winner **impact: 98.7 %** (77 / 78 feet; ±1 frame 91.0 %) without the frontal check; 98.5 % (65 / 66) with it (partly derived from the sync, not independent); RESOLVED-only 100 % (12 / 12). **PASS** | 39 trials, 78 feet, 8 subjects (no subject 5) | **PASS on the 17 clock-corrected trials**; untestable on the 37 `OFFSET_UNRESOLVED` | [T13b README](2026-10-14-kinematics-events/README.md), [synced events](2026-10-14-kinematics-events/synced/event_summary.csv), [D-004 verdict](../../decisions/D-004-event-detection-algorithm.md), [D-011](../../decisions/D-011-video-clock-offset.md) |
| 3 | Sagittal knee flexion at force-plate IC vs mocap (IK), Pearson r ≥ 0.80 (one value per trial-foot) | two_view r **−0.09** (n 54); single_view r **0.00** (n 108) | two_view r **0.70** (MAE 6.5°, ICC 0.49, bias +6.1° [−3.7, +15.8]; resolved-only r 0.76, n 11); single_view r **0.22** (n 34) | two_view 17 near feet; single_view 34 feet | two_view r **0.66** (MAE 6.5°, ICC 0.44, bias +6.0° [−3.5, +15.4]; KFmax r 0.86); single_view r **0.41** (MAE 9.6°). **FAIL** (both) | two_view 39 near feet; single_view 78 feet | **FAIL** (both configurations, both runs) | [T13b README](2026-10-14-kinematics-events/README.md), [synced angles](2026-10-14-kinematics-events/synced/angle_summary.csv), [obliquity](2026-10-14-kinematics-events/obliquity.csv) |
| 4 | Single-view penalty quantified | Same near feet (n 54): at KFmax MAE 11.3° vs 8.0° (+3.3°), r 0.74 vs 0.90 (−0.16). At IC not interpretable (clock) | Same near feet (n 17): at IC MAE 8.6° vs 6.5° (+2.1°), r 0.005 vs 0.70 (−0.70); at KFmax MAE 7.95° vs 8.39° (−0.4°), r 0.23 vs 0.82 (−0.60) | 17 near feet | Same near feet: at IC MAE 8.8° vs 6.5° (+2.4°), r 0.32 vs 0.66 (−0.34); at KFmax MAE 9.9° vs 8.2° (+1.6°), r 0.21 vs 0.86 (−0.65). **Quantified** | 39 near feet | **Quantified**. Single view loses most of the between-trial agreement at IC; response in [D-013](../../decisions/D-013-single-view-sagittal-at-ic.md) | [T13b README](2026-10-14-kinematics-events/README.md) |
| 5 | Positives at mocap-rule LESS ≥ 5: ≥ 3 positive subjects | 5 / 60 trials (8 %); subjects with any positive trial **3 / 10** (3 of the 5 positives are subject 5); subjects with a majority of positive trials **0 / 10**. At ≥ 4: 25 trials, 8 subjects, 60 % of positives asymmetric | not affected | 60 trials, 10 subjects | Not affected | 60 trials | **FAIL (majority: 0 subjects)** / borderline PASS (any trial: exactly 3 subjects). Response: [D-015](../../decisions/D-015-target-and-label-name.md), continuous mocap-rule LESS total as the primary (regression) target, ≥ 4 descriptive | [T13b labels README](2026-10-14-labels/README.md), [class balance](2026-10-14-labels/class_balance.csv), [labels](../../data/manifests/mocap_rule_less.csv) |
| 6 | Item-level κ, mocap-rule LESS vs BlazePose: reported for every computable item | Reported for all 17 items (two_view, n 50) and the 9 measurable ones (single_view primary, n 54). κ > 0.2 only for items 3 (0.70), 6 (0.66), 2 (0.47), 11 (0.37); undefined for 5, 13, 14 (both raters constant). Total ICC 0.12, bias +2.6; binary at ≥ 5 κ 0.04 | not affected | 54 trials, 9 subjects | Not affected | 54 trials | **Reported** (criterion met); agreement with mocap-rule LESS is poor | [item agreement](2026-10-14-labels/item_agreement.csv), [D-014](../../decisions/D-014-less-labels-operationalisation.md) |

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
- **Per-camera addendum (D-025, 2026-10-18).** OpenCap's two cameras are offset from each other
  (D-024), so D-011's estimator was re-applied per camera. The lateral camera resolves in 54 / 54
  trials, the frontal in 39 / 54 (6 RESOLVED, 33 imprecise). Rows 2–4 are re-run on those 39
  trials (8 subjects; still none from subject 5) with the lateral camera moved onto the frontal
  axis. The pooled columns stay as recorded. The P9 shift-test re-score against these offsets
  (not blind) FAILS criterion 1 (85.2 % exact, 6 trials) and has no confident wrong case.
  [Spike README](2026-10-18-per-camera-offsets/README.md).

- **Labels (rows 5–6): mocap-rule LESS (D-015).** The labels compute for all 60 trials but are dominated by two
  near-constant items (1 knee flexion at IC, 7 stance wide, ≈ 96 %), and 8 items never fire (5,
  8, 9, 10, 12–15). Against the Limroongreungrat et al. (2022) raters, 13 of 15 comparable items
  are > 2× off; items 1, 5, 7, 8, 12–15 look broken. Causes are reference definitions (true-contact
  IC, shoulder vs malleolus markers, the lateral knee marker, thresholds that measured kinematics
  always clear). Reported as a finding, not fixed (rules frozen at `5aac48c`; D-015: exact-timing
  kinematic operationalisations of visual LESS items differ systematically from rater scoring,
  CP1 limitation 2, now measured).

## Decisions this report depends on
D-004 (IC spec = impact detector), D-009 (per-view gate), D-010 (CP1 IC operationalisation),
D-011 (clock offset), D-012 (single-view knee from world landmarks, proposed), D-013
(single-view sagittal-at-IC items not measurable, proposed), D-014 (LESS labels and baseline operationalisation, proposed), D-015 (continuous mocap-rule LESS target and label name, accepted by the owner; SV sign-off pending), D-024 (OpenCap inter-camera offset, proposed), D-025 (per-camera clock offsets, proposed).
