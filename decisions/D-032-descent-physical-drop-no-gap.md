# D-032 A descent needs a physical drop and never bridges an unfilled gap

- **ID:** D-032
- **Date:** 2026-10-20
- **Status:** PROPOSED (owner decision 2026-10-20; SV sign-off pending). Stays PROPOSED until
  the dataset audit (step 2) is done. The threshold was set from the box-height measurement
  (step 1) before any detector or evaluation result was looked at.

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
- Possibly the v1c feature rows and evaluation numbers (step 2 reports both).

## Thesis sections to update
- Ch3 §3.4.2 (IC operationalisation), Ch3 exclusion codes table (`DESCENT_GAP`).
- Ch4 (if step 2 changes any number: old and new).

## SV sign-off date
Pending.
