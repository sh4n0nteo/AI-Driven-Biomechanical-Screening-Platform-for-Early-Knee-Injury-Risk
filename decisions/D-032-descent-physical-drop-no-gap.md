# D-032 A descent needs a physical drop and never bridges an unfilled gap

- **ID:** D-032
- **Date:** 2026-10-20
- **Status:** ACCEPTED (owner decision 2026-10-20, after the dataset audit; SV sign-off
  pending). The threshold was set from the box-height measurement (step 1) before any
  detector or evaluation result was looked at.

Recorded before any code. It changes the event detector (D-010's "descent", used by IC
candidates (i) and (iii), so by the real pipeline's IC), in Python
(`ml/src/aclscreen/events/detect.py`) and in its Dart port
(`app/lib/pipeline/events/detect.dart`) together.

## Why
Two failures found on synthetic trials (2026-10-19), each giving an IC to a foot that never
made contact, while the jumper was still standing on the box:

1. **Jitter is a descent.** `descent_window` has no minimum fall. A foot that stays on the
   box, with about 2 px of landmark jitter, passes "start > lowest" and the midpoint
   crossing of its own noise: IC = frame 2. That frame becomes the trial IC (the earliest
   foot), so hip, trunk and stance-width items are measured on the box.
2. **A gap is bridged.** When the frontal landmarks are below the gate from descent through
   contact (an unfilled gap, D-006), the midpoint test takes the first frame after the gap
   as the crossing. The module's own rule says a crossing is never accepted across missing
   data. IC lands on the box (frames 6 and 9; true contact about 30), and a single-view trial
   is scored (5 errors on 9 items) because its window ends just before the gap.

## What changes
1. **Minimum drop.** A foot's descent counts only if its ankle falls at least
   `MIN_DESCENT_DROP_LEG_FRACTION` leg lengths from its starting height to its lowest height.
   Otherwise: no IC for that foot, reason `NO_DESCENT` (detail: the drop in leg lengths).
   - **Leg length** = that leg's hip-to-ankle image distance at the descent's first valid
     frame (standing on the box, leg extended). A ratio of two image lengths of the same
     leg, so it does not depend on camera distance, zoom or resolution. The app's
     `minDropHeightFraction` (4 % of image height, D-004) depends on framing and is not used.
   - **Value: half the smallest drop measured in the dataset's protocol**, in leg lengths
     (step 1). Half, so that every protocol drop clears it at least twice over, while
     landmark jitter (about 0.005 leg lengths) stays far below it.
2. **No gap bridging.** If any frame from the descent's first valid frame to the end of
   its window is an unfilled gap (NaN after D-006 gap filling), that foot has no IC, reason
   **`DESCENT_GAP`** (new code). Filled frames (gaps of at most `MAX_GAP_FRAMES`) count as
   valid, as everywhere else.
3. Everything else in D-010 is unchanged (midpoint fraction, window end, impact search).

## How the value is chosen (before any result is looked at)
**Step 1, box-height measurement.** The OpenCap LabValidation documentation does not state a
box or drop height: the methods do not, the SimTK project page defers to a README in the
download, and the only README in `LabValidation_withVideos.zip` is subject 6's video
notice (checked 2026-10-20). Limroongreungrat's dataset does not go through this detector
(it is not used anywhere in the repo). So the drop is measured from the **mocap** markers,
which measures the protocol, not any detector or model result (allowed before choosing,
owner 2026-10-20):

- per trial and foot, from the `.trc` (mm, Y up): box level = median ankle-marker height
  over the first 0.2 s (standing on the box; checked to be still), floor level = median of
  the lowest 10 % of ankle heights over the trial (standing on the floor), drop = box −
  floor; leg length = median 3D distance hip joint centre (`*_HJC_reg`) → ankle marker over
  the same first 0.2 s;
- script: `ml/spikes/2026-10-20-descent-d032/box_height.py` (runs on its own; the owner runs
  it locally, since this session does not read the dataset).

**Pre-committed outlier rule** (set by the owner before seeing the results): if the smallest
drop is below 50 % of the median drop (in leg lengths), it is treated as an outlier.

**Results of step 1** (owner's run, 2026-10-20; `ml/spikes/2026-10-20-descent-d032/box_height.csv`):

| | Value |
|---|---|
| Trial-feet | 120: 119 used, **1 measurement exclusion** (subject2 DJAsym4 R, `NOT_STILL`: not standing still in the first 0.2 s) |
| Drop, mm | median 304, min 287.7, max 312.9 |
| Drop by variant | bilateral n = 60, median 304.2 mm; asymmetric n = 59, median 304.0 mm |
| Drop, leg lengths | median 0.3752, min 0.2916, max 0.4161 |
| Smallest (leg lengths) | subject2 DJAsym1 R: 291.0 mm = **0.2916** leg lengths |
| Outlier rule | 0.2916 / 0.3752 = 78 % ≥ 50 %: **no outlier** |

The protocol's drop is about 30 cm, matching the LESS protocol box (Padua et al., 2009).
The `NOT_STILL` foot is excluded from this measurement only; it is not a pipeline exclusion
and is not logged in `data/manifests/exclusions.csv` unless the detector itself later
excludes that trial.

**Value:** `MIN_DESCENT_DROP_LEG_FRACTION` = 0.5 × 0.2916 = **0.1458** leg lengths (no
rounding; the CSV stores drop_leg to 4 decimals; the script's summary printed 0.146 to 3).
In `shared/pipeline_config.json` (source: operational, this decision). Never tuned on
evaluation folds (rule 8).

## Evidence kept reproducible
The frozen v1 / v1b / v1c reproductions (`tests/test_v1b.py`, `tests/test_v1c.py`) keep
the D-010 descent through a pinned `descent_rule="d010"`; the default becomes `"d032"`.
The audit (step 2, same spike) re-runs **both** the rule-based baseline and the model under
`d032`, so baseline vs model is always compared under one detector, and reports old (d010)
and new (d032) numbers side by side. Nothing shipped (`model_v1c_d.json`,
`model_v1_eval.json`) changes without a further decision.

## What it invalidates
- D-010's descent definition: two more conditions (minimum drop, no gap).
- D-021 #8 in practice: a foot that stays on the box now gets `NO_DESCENT` instead of a
  jitter IC, so the one-foot path (D-027) is reached; how it is reported is D-033.
- The v1c GPU evaluation numbers and, through D-026 c, the default delegate (outcome below).
  The v1 and v1c CPU numbers are unchanged.

## Thesis sections to update
- Ch3 §3.4.2 (IC operationalisation), Ch3 exclusion codes table (`DESCENT_GAP`).
- Ch4: the GPU evaluation, old (d010) and new (d032), and the delegate rule's new outcome;
  the CPU and v1 numbers are unchanged.
- Ch5 limitations: CPU default fails CP1's 40 ms/frame target.

## Outcome (2026-10-20, step 2: dataset audit; `ml/spikes/2026-10-20-descent-d032/audit/`)
- **Events.** 1,296 trial × configuration × landmark-source rows (54 trials; Python, browser
  CPU and GPU, aligned and not). 8 change, all one trial, **subject5_DJ1, on the GPU
  landmarks only** (`browser_gpu`, `browser_gpu_aligned`, 4 configurations each): d010 gave
  IC 94 / 96 and scored it; d032 gives `DESCENT_GAP` on both feet (an unfilled gap inside the
  fall), so `NO_EVENTS`. Logged in `data/manifests/exclusions.csv` (stage `d032_<source>`).
  No other trial, and no Python or CPU row, changes.
- **Labels:** recomputed from mocap, 0 of 60 trials differ (the labels never used the video
  detector).
- **Python (v1) and browser CPU (v1c, the shipped model's source):** feature matrices
  identical, and every evaluation number identical under d010 and d032, for the rule-based
  baselines (A0, A, A′) and the models (B to E). v1c two-view D: MAE 1.03 ± 0.05 vs A0
  1.16 ± 0.02, D beats A0 in 20 / 20, permutation p = 0.035, limits −0.33 [−2.76, +2.11].
  v1: D 1.01 ± 0.05 vs A0 1.14 ± 0.02, p = 0.015. The d010 re-runs reproduce the committed
  results exactly.
- **v1c GPU evaluation (D-026 c method, unchanged; `gpu/README.md` there):**

  | Two-view, GPU features, 46 rows | d010 (pre-fix) | d032 |
  |---|---|---|
  | D MAE | 1.0958 ± 0.0514 | 1.1049 ± 0.0492 |
  | D ICC(2,1) | 0.14 ± 0.08 | 0.12 ± 0.07 |
  | D limits (bias [95 % LoA]) | −0.33 [−2.95, +2.29] | −0.34 [−3.00, +2.32] |
  | D beats A0 | 19 / 20 | 19 / 20 |
  | A′ MAE / ICC | 1.49 ± 0.13 / 0.39 ± 0.04 | 1.59 ± 0.13 / 0.22 ± 0.03 |
  | A MAE / ICC | 2.26 / 0.23 | 2.33 / 0.11 |
  | checklist bias, two-view / single view | +2.13 / −0.19 | +1.93 / −0.28 |

  - **Why the GPU numbers move.** The pre-registered GPU rows are the CPU-included trials
    whose GPU sync resolves (D-026 c), so subject5_DJ1 stays in them. Under d032 its GPU
    feature row is that of an excluded trial: checklist total 0 (9 under d010) and no
    kinematic feature, against a reference LESS of 6. The rule-based baselines read its
    checklist total as 0:
    A′ two-view ICC falls 0.39 → 0.22 and A 0.23 → 0.11. Model D is robust to it: +0.009 MAE,
    within one SD (0.05). The trial is not lost from the rows; it is scored from an empty
    row, as subject2_DJ3 was in the committed run. The method is pre-registered and is not
    changed after the result (rule 8). The app on GPU would refuse this trial.
- **D-026 c rule under d032:** condition 1 **fails**, D's GPU MAE 1.1049 > 1.10, by 0.005,
  well inside one resampling SD (0.049); condition 2 holds (19 / 20). As pre-committed, the
  rule is applied as written: **CPU becomes the default delegate** (D-026 amendment
  2026-10-20). CPU meets both conditions under d032 on its own rows: D MAE 1.03 ≤ 1.10, and
  D beats A0 in 20 / 20.
- **What ships changes (by D-026 c, not by a new choice):** `shared/model_v1_eval.json` takes
  its default, ladder, cohort and single-view numbers from the CPU evaluation (48 rows), and
  the app's range is the CPU limits (two-view −2.76 to +2.11; single view shows no estimate,
  D-018). GPU runs only when the page address asks for it (`?delegate=gpu`), with the d032
  GPU limits above. The d010 GPU values (−0.33 [−2.95, +2.29], bias +2.13 / −0.19) are kept
  here as pre-fix numbers only. `model_v1c_d.json` doesn't change.
- **Speed (the cost of the switch).** Measured before, on this machine, on 108 real clips
  (`2026-10-15-browser-pose-parity`): pose inference CPU 73.0 ms/frame vs GPU 15.9 ms/frame
  (4.6×); a 3 s clip end to end 13.4 s vs 3.4 s (median). CPU **fails CP1's < 40 ms/frame
  target** and sits at NFR3's 15 s (over it in up to 5 / 108 clips). The detector doesn't
  change pose inference, so these numbers hold. A release-build check on a generated
  test-pattern clip (no person, so the landmark model barely runs; 2 runs each, Chrome, M4):
  CPU 3.19 / 3.14 s, GPU 2.76 / 2.74 s; it understates the gap and isn't the speed result.

## Known deviations from the CP1 spec (owner decision 2026-10-20: CPU stays the default)
The owner kept CPU as the default delegate, as D-026 c says, knowing its speed. Two speed
requirements of the spec of record are **not met** on the default path:

1. **CP1 pose inference < 40 ms/frame (BlazePose Heavy): not met.** WASM-CPU takes
   **73.0 ms/frame** (median, IQR 72.8–76.1; 108 clips, Apple M4, Chrome), 1.8× the target.
   GPU met it (15.9 ms/frame).
2. **NFR3, a 3 s clip end to end in ≤ 15 s: not met in every case.** CPU's median is 13.4 s,
   but it was **over 15 s in up to 5 of 108 clips** (0 of 108 in a repeat run: it sits at the
   limit). A two-view screening has two clips. Parallel pose (below) changes the two-view
   wall time, not the per-frame cost.

**Why accuracy was put first.** The landmarks the model was trained on are browser-CPU
landmarks (D-020: GPU is not a training source, and it was further from Python on every
parity measure). The rule for using GPU anyway was fixed before any GPU number existed
(D-020 addendum, re-applied in D-026 c), and it says speed alone doesn't change the default.
Under d032, GPU costs the model more agreement than the rule allows (D's MAE 1.1049 > 1.10),
so the app runs the delegate the model was trained and evaluated on, and is slower than the
spec asks. `?delegate=gpu` remains for checks and shows the GPU limits.

## Parallel pose for two-view (recorded before the code)
The real pipeline ran pose on the frontal clip, then the lateral clip, one fresh worker each.
Both now start at once, still one fresh worker per clip, with the same model, frames and
settings, and their outcomes are handled in the old order (frontal first). So failure
precedence and the delegate whose limits apply are unchanged. The only change is that the
two workers overlap in time. Requirement: byte-identical landmarks and results.
- **App test (VM):** every pipeline golden through a runner forced to one clip at a time and
  through one with both in flight (lateral finishing first). The result payloads, the same
  JSON the browser harness reads, must be equal byte for byte, and a positive control shows the
  comparison catches a changed landmark.
- **Browser, real clips (owner; dataset clips aren't used in this session):** the e2e harness
  on CPU, `--dump`, on the sequential commit and on the parallel one, payloads compared.
- No lighter pose model; nothing else changes.

**Results so far (2026-10-20).**
- App test: all 12 pipeline goldens give byte-identical payloads one-at-a-time and in
  parallel (both runs confirmed in flight together), and so do the failure cases (both fail,
  frontal wins; only one fails). The positive control (a different lateral clip) is caught.
- Timing, release build, Chrome, M4, CPU, two-view, generated test-pattern clips (3 s,
  720 × 1280, 60 fps), Run to Results: sequential **3,246 / 3,135 ms**, parallel
  **3,513 / 3,372 ms**. **No gain, about 7 % slower.** This clip can't show the effect
  that matters: with no person in it the landmark model barely runs (about 3 s for 360
  frames in all, against 73 ms of inference per frame on a real clip), so the run is fixed
  costs (two model loads, decoding) that the two workers share. Real clips are what count, and they
  can't be used in this session. Until the owner's run below, **parallel pose has no
  measured benefit.** If it shows none on real clips either, it should be reverted
  rather than kept.

**Owner's run on real clips (the identity check).** The first attempt (2026-10-20/21) didn't
complete: swapping in `a97cec8`'s `real_pipeline.dart` no longer fits the current code ("Run
screening" stayed disabled), and `--delegate cpu` needs `--out`. Both builds now come from the
current code; the sequential one adds `--dart-define=ACLSCREEN_SEQUENTIAL_POSE=true`, which
runs the two clips through pose one after the other (tested: `parallel_pose_test`, the flag
group). The e2e hook records which build ran, and `compare_dumps.mjs` refuses to compare
unless A is the sequential build and B the parallel one. One script does it all and was
dry-run on two generated clip pairs (`SYNTHETIC=`) before the overnight run:
```bash
cd app
caffeinate -dims tool/identity_check.sh 2>&1 | tee ~/d032_identity.log   # about 1.5 h
```
Pass: the last line reads `54 / 54 trials byte-identical -> PASS`. `e2e_parity.mjs`'s own
MISMATCH lines are expected with `--delegate cpu`: it compares pose against the stored CPU
landmarks, then everything after pose against GPU-built references (lags, feature rows,
exclusions). In the first attempt's parallel run no trial mismatched at pose; the first
mismatch was always a later stage (40 feature row, 10 sync, 1 inclusion, 3 none).

**Owner's timing run (2026-10-20/21) and the rule applied.**
- **Rule (owner, set before reading the numbers):** keep parallel pose only if real two-view
  wall time is at least 20 % shorter than sequential; otherwise revert `96f9410`.
- **Run:** `e2e_parity.mjs --delegate cpu --nfr subject7_DJAsym3 --runs 10`, Chrome
  155.0.8059.85, Apple M4, CPU, release e2e build. Every run used CPU and gave the same state
  (below the cut-off).

  | Two-view, Run to Results | median | min | max |
  |---|---|---|---|
  | sequential (`a97cec8` pipeline) | 27,385 ms | 27,311 | 27,873 |
  | parallel (`96f9410`) | 14,247 ms | 14,180 | 14,305 |

- **Result: 48.0 % shorter (1.92× faster). The rule passes: parallel pose stays.** On a
  real clip the two workers each spend about 13 s in inference, which overlaps; on the
  test pattern there was nothing to overlap.
- NFR3 is unchanged by this (it is per clip), and the CP1 per-frame target is still not met.
- **Still required before merging:** the 54-trial identity check above (`compare_dumps.mjs`
  must print 54 / 54 byte-identical). The timing run's sequential build swapped in
  `a97cec8`'s pipeline file; it ran, but later runs use the flag.

## SV sign-off date
Pending.
