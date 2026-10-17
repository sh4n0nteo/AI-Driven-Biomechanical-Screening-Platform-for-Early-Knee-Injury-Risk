# Spike 2026-10-17: two-view clip synchronisation, OpenCap shift test (D-023)

## Question
A user's two phones start recording at different moments, so their clips don't share a frame
axis. Python's `two_view` requires one, and OpenCap's clips were assumed to share it. The app's
new sync step (`app/lib/pipeline/pose/sync.dart`, D-023 c) estimates the lag between the views
from five vertical tracks and moves the lateral clip onto the frontal clip's axis.

**Does it recover a known lag without confident wrong answers, and does the pipeline then
reproduce the stored feature rows?**

## Method (fixed in D-023 before the run; harness committed before the run in `29eab50`)
- **Data:** stored browser-GPU landmarks (the shipped delegate) of all 54 two-view trials,
  from the dart-parity files (`processed/pipeline_parity/browser_gpu/`).
- **Shifts:** k ∈ {−60, −30, −7, −1, 0, +1, +7, +30, +60}, 486 cases.
  - k > 0: the first k frames of the lateral clip are cropped.
  - k < 0: the first |k| frames of the frontal clip are cropped.
  - True lag = k **on OpenCap's frame axis**.
- **Per case:**
  1. each view is preprocessed on its own;
  2. `estimateLag` estimates the lag;
  3. if it resolves, `alignLateral` + `buildViews` (the P7 pipeline) produce the two_view row;
  4. that row is compared with the stored v1b-GPU row.
- **Constants:** `shared/capture_sync.json`, untouched since the decision commit (`a9a2aea`).
- **Positive controls (asserted):**
  - with the lag forced to 0, every stored row is reproduced (54 / 54);
  - with the lag forced to +7, every row changes (54 / 54).
- **Edge-affected:** the crop's first retained original frame ≥ stored IC − 27 frames
  (3 · padlen).

```
cd app && ACLSCREEN_DATA_ROOT=... SYNC_SHIFT_CSV=../ml/spikes/2026-10-17-two-view-sync/shift_cases.csv \
  flutter test test/pipeline/sync_shift_test.dart
python3 ml/spikes/2026-10-17-two-view-sync/diagnose_k0.py      # diagnostic below (stdlib only)
```

## Results: the pre-registered table (truth = OpenCap's frame axis)

| Shift k | n | Resolved | Exact | Off by 1 | Wrong > 1 | Unresolved reasons | Shift-consistent |
|---|---|---|---|---|---|---|---|
| −60 | 54 | 88.9 % | 14.8 % | 7.4 % | 66.7 % (36) | TOO_FEW_TRACKS 5, LAGS_DISAGREE 1 | 75.9 % |
| −30 | 54 | 90.7 % | 14.8 % | 9.3 % | 66.7 % (36) | LAGS_DISAGREE 3, TOO_FEW_TRACKS 2 | 88.9 % |
| −7 | 54 | 88.9 % | 13.0 % | 9.3 % | 66.7 % (36) | LAGS_DISAGREE 4, TOO_FEW_TRACKS 2 | 88.9 % |
| −1 | 54 | 88.9 % | 13.0 % | 9.3 % | 66.7 % (36) | LAGS_DISAGREE 4, TOO_FEW_TRACKS 2 | 88.9 % |
| 0 | 54 | 88.9 % | 13.0 % | 9.3 % | 66.7 % (36) | LAGS_DISAGREE 4, TOO_FEW_TRACKS 2 | 88.9 % |
| +1 | 54 | 88.9 % | 13.0 % | 9.3 % | 66.7 % (36) | LAGS_DISAGREE 4, TOO_FEW_TRACKS 2 | 88.9 % |
| +7 | 54 | 88.9 % | 13.0 % | 9.3 % | 66.7 % (36) | LAGS_DISAGREE 4, TOO_FEW_TRACKS 2 | 88.9 % |
| +30 | 54 | 90.7 % | 14.8 % | 9.3 % | 66.7 % (36) | LAGS_DISAGREE 3, TOO_FEW_TRACKS 2 | 88.9 % |
| +60 | 54 | 88.9 % | 18.5 % | 7.4 % | 63.0 % (34) | TOO_FEW_TRACKS 5, LAGS_DISAGREE 1 | 75.9 % |
| **all** | 486 | 89.3 % | **14.2 %** | 8.8 % | **66.3 % (322)** | TOO_FEW_TRACKS 24, LAGS_DISAGREE 28 | 86.0 % |

**Pre-registered verdict: FAIL.**
- Resolved and exact: 69 / 486 (14.2 %); the criterion needs ≥ 90 %.
- Resolved and wrong by more than 1 frame: 322 / 486 (66.3 %); the criterion needs ≤ 1 %.

No SYNC_* constant was changed.

## Why it failed: OpenCap's two cameras are not on one frame axis
In 36 trials the sync returns the **same** offset from OpenCap's axis at every shift (the
per-trial list is below). The method follows each shift exactly; what it finds is a different
truth.

**Independent check (diagnostic, not pre-registered; `diagnose_k0.py`).** D-011 aligned each
camera separately with OpenCap's HRNet keypoints on the mocap clock (`clock_offset_tracks.csv`,
x and y tracks, computed on 2026-10-14 and not changed since). The lateral-vs-frontal offset that
implies, L_frontal − L_lateral (the D-023 lag convention), was compared with the sync's lag at
k = 0:

| Trials | n | Pearson r | median (sync − D-011) | \|sync − D-011\| ≤ 1 frame |
|---|---|---|---|---|
| all with both estimates | 48 | **0.996** | −0.18 frames | **46 / 48** |
| D-011 resolved / imprecise only | 13 | 0.896 | −0.12 frames | 13 / 13 |

Two independent estimators agree to within a frame. They use different references (the other
camera, and the mocap-clock keypoints) and different tracks (5 vertical tracks, and 16 x/y
tracks per camera). The offsets between OpenCap's cameras are real: up to ±10 frames (167 ms),
and |offset| ≥ 2 frames in 36 of the 48 trials whose lag resolves at k = 0. The premise "the training data's two cameras were
pre-synced" holds, to within one frame, for 12 of those 48 trials.

This also explains D-011's 37 `OFFSET_UNRESOLVED` trials. D-011 pooled both cameras' tracks into
one IQR. When the two cameras disagree by several frames, the pooled IQR exceeds 2 frames even
if each camera on its own is tight. In every trial D-011 resolved, the sync finds an offset of
−1 to +1.

### Shift-consistency (pre-declared diagnostic): recovered(k) − recovered(0) = k
This is measured on the 48 trials whose lag resolves at k = 0. It measures the sync without
using OpenCap's axis as the truth.

| Shift k | Resolved | Consistent | Off by 1 | Off by > 1 |
|---|---|---|---|---|
| −60 | 47 / 48 | 41 | 6 | 0 |
| −30 … +30 (each of 7 shifts) | 48 / 48 | **48** | 0 | 0 |
| +60 | 46 / 48 | 41 | 4 | 1 (subject11_DJ5: −4) |

- For |k| ≤ 30, every resolved case is exact relative to k = 0 (336 / 336).
- At ±60 the clips are 69–162 frames long:
  - 10 cases are off by one frame;
  - one is off by four (subject11_DJ5, +60);
  - 3 more trials become unresolved.

### Unresolved trials
Six trials are unresolved at k = 0, under every shift or nearly every shift:
- `SYNC_LAGS_DISAGREE` (IQR 2): subject11_DJ5, subject2_DJAsym5, subject8_DJAsym2,
  subject8_DJAsym3;
- `SYNC_TOO_FEW_TRACKS`: subject2_DJ2, subject9_DJ1.

D-009 already lists subject 2's frontal knee and ankle visibility drops and subject 9 DJ1's
lateral near-heel failure.

## Feature rows vs the stored v1b-GPU two_view rows (resolved cases)
| Group | Cases | max \|Δ\| ≤ 1e-6 | Median max \|Δ\| | Max \|Δ\| | NaN pattern changed | Inclusion changed |
|---|---|---|---|---|---|---|
| Lag exact, not edge-affected | 62 | 62 | 3.1e-13 | 2.7e-12 | 0 | 0 |
| Lag exact, edge-affected | 7 | 7 | 6.7e-11 | 1.45e-7 | 0 | 0 |
| Lag ≠ OpenCap axis | 365 | 0 | 67 | 300 | 8 | 8 |

- When the recovered lag equals OpenCap's axis, the synced pipeline reproduces the stored row,
  edge-affected crops included (the largest edge effect is 1.45e-7). Preprocessing each view on
  its own shorter clip changes nothing that reaches a feature in these cases.
- In the other 365 cases the difference is **the stored rows' misalignment, not a sync error**.
  The stored v1b rows read the lateral camera at OpenCap's index. In 36 trials that index is
  2–10 frames away from the instant the frontal camera shows.

## Resolved but wrong by more than 1 frame against OpenCap's axis: all 322, by trial
Each entry is shift:(recovered − true). The full rows are in `shift_cases.csv`.

| Trial | Cases | Shift:error |
|---|---|---|
| subject10_DJ2 | 9 | all shifts −4 |
| subject10_DJ3 | 9 | all shifts −4 |
| subject10_DJAsym1 | 9 | all shifts +2 |
| subject10_DJAsym2 | 9 | all shifts +6 |
| subject10_DJAsym3 | 9 | all shifts −4 |
| subject11_DJ1 | 8 | all shifts except +60: +10 |
| subject11_DJ5 | 1 | +60: −4 |
| subject11_DJAsym3 | 9 | all shifts +9 |
| subject11_DJAsym4 | 9 | all shifts +10 |
| subject11_DJAsym5 | 9 | all shifts −3 |
| subject2_DJ1 | 9 | all shifts +2 |
| subject2_DJ3 | 8 | all shifts except +60: +3 |
| subject2_DJAsym1 | 9 | all shifts +3 |
| subject2_DJAsym4 | 9 | −60: +3; others +2 |
| subject3_DJAsym1 | 9 | all shifts +6 |
| subject3_DJAsym2 | 9 | all shifts +7 |
| subject4_DJ2 | 9 | all shifts +9 |
| subject4_DJAsym2 | 9 | all shifts +4 |
| subject4_DJAsym3 | 9 | all shifts −10 |
| subject5_DJ1 | 9 | all shifts +3 |
| subject5_DJ2 | 9 | all shifts +9 |
| subject5_DJ3 | 9 | ±60: +7; others +6 |
| subject5_DJAsym1 | 9 | all shifts −8 |
| subject5_DJAsym2 | 9 | all shifts +7 |
| subject5_DJAsym3 | 9 | all shifts −5 |
| subject7_DJ2 | 9 | all shifts +2 |
| subject7_DJ3 | 9 | all shifts +3 |
| subject7_DJ4 | 9 | all shifts +4 |
| subject7_DJAsym1 | 9 | all shifts +2 |
| subject7_DJAsym2 | 9 | all shifts +3 |
| subject7_DJAsym3 | 9 | all shifts +4 |
| subject8_DJ3 | 9 | all shifts +5 |
| subject8_DJAsym1 | 9 | all shifts +6 |
| subject9_DJ2 | 7 | −30 … +30: −9 |
| subject9_DJ3 | 1 | −60: −2 |
| subject9_DJAsym1 | 9 | all shifts −10 |
| subject9_DJAsym2 | 9 | ±60: +2; others +3 |
| subject9_DJAsym3 | 9 | ±60: −6; others −7 |

36 of the 38 trials carry a constant offset that D-011 confirms. The two exceptions are
subject11_DJ5 (+60) and subject9_DJ3 (−60). They are the only cases inconsistent with the
trial's own k = 0 lag by more than one frame.

## Verdict
- **The pre-registered criterion: FAIL** (14.2 % exact, 66.3 % resolved-but-wrong), reported as
  is.
- **The failure is in the reference, not the method.**
  - The criterion's truth was "OpenCap's frame axis". That axis is off by 2–10 frames in 36 of
    the 48 resolvable trials, and two independent estimators agree on this (r = 0.996).
  - Measured against itself, the sync recovers every shift up to ±30 frames exactly on the
    trials it resolves, with no confident wrong answer.
  - At ±60 it has 1 confident error > 1 frame out of 93 resolved cases.
- **Not shown:**
  - lags beyond ±60 frames, or real recordings from two phones;
  - the method's accuracy against an independent truth. This needs either a corrected reference
    (pre-registered before it is scored) or a real two-phone recording with a clapper.
- **A bigger consequence, reported and not fixed (CLAUDE.md rule 8).**
  - Every two_view feature row used by model v1, v1b and the shipped D (D-022) takes events
    from the frontal camera and sagittal angles from the lateral camera at OpenCap's index.
  - In 36 of the 48 resolvable trials that reads the lateral camera 33–167 ms away from the frontal instant.
  - The labels (mocap) are unaffected.
- **Proposed next step:** `decisions/D-024-opencap-inter-camera-offset.md` (PROPOSED). Nothing
  in ml/, the model or the app's thresholds was changed.
