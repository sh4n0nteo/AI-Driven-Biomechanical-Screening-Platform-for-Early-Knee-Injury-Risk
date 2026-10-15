# 2026-10-15 Browser pose parity (T20 part 1)

## Question
Does MediaPipe PoseLandmarker in the browser (`@mediapipe/tasks-vision` 1.1.0 in a Web
Worker, D-019) produce the same landmark sequence as the Python training path
(`aclscreen.pose.extraction`, mediapipe 1.1.0, CPU delegate) on the same OpenCap clips, close
enough that model v1's inputs carry over? Which delegate should be the browser default, and
does it meet CP1's speed targets?

## Method
```
cd ml && .venv/bin/python spikes/2026-10-15-browser-pose-parity/prepare.py   # lossless copies + jobs.json
cd app && tool/build_web.sh
PLAYWRIGHT_MODULE=… node tool/pose_parity.mjs --jobs "$ACLSCREEN_DATA_ROOT/interim/browser_clips/jobs.json" --delegate CPU
PLAYWRIGHT_MODULE=… node tool/pose_parity.mjs --jobs … --delegate CPU --label cpu_repeat --only Cam
PLAYWRIGHT_MODULE=… node tool/pose_parity.mjs --jobs … --delegate GPU
cd ml && .venv/bin/python spikes/2026-10-15-browser-pose-parity/run.py
```
- **Clips:** the 108 videos Python extracted (54 trials × frontal + most-lateral camera,
  `select_videos`). Browsers can't decode MPEG-4 Part 2 in `.avi`, so `prepare.py` writes
  lossless VP9 copies (MP4, time base 1/60, pts passed through, tagged BT.601 limited range)
  and checks each with `ffmpeg -f framemd5`: every frame's pts and MD5 must equal the
  original's. The browser therefore decodes the same YUV planes as OpenCV; only the YUV → RGB
  conversion differs.
- **Browser:** the release build's unlinked `/#/dev/pose` route, installed Google Chrome
  driven by Playwright, **headed** (headless Chromium's GPU is SwiftShader), one fresh page
  and landmarker per clip, on the same Apple M4 as T13a. Frames come from WebCodecs
  `VideoDecoder` with the app's own MP4 demuxer (D-019 amendment); frame index = container
  pts, `timestamp_ms = floor(frame · 1000 / fps + 0.5)`.
- **Runs:** `cpu` (default delegate), `cpu_repeat` (all 108 again: browser determinism floor),
  `gpu`. Plus one rotation fixture (subject 2 DJ1 Cam2, pixels turned 90°, rotation tag
  undoing it).
- **Comparison (`run.py`):** frame indices, timestamps and `detected` must be identical (any
  difference stops the run: a bug, not a result). Per clip and pooled, for REQUIRED_LANDMARKS
  (11, 12, 23–32): |Δ| in pixels at 720 × 1280 (median, p95, max), |Δ visibility|, world
  |Δ| in mm. Frames whose weakest-landmark gate (≥ `VISIBILITY_GATE`) flips, per-view set
  (D-009) and the original set. Inclusion (D-014 §7) and the video checklist (17 items, model
  A's output and part of model v1's inputs, D-016) recomputed on the browser landmarks with
  the labels spike's own functions, for `two_view` and `single_view_primary`; the Python side
  is first checked against the stored `baseline_scores.csv`.
- **Timing:** `detectForVideo` wall time per frame inside the worker (median, IQR) against
  CP1's < 40 ms/frame (Heavy); end to end from file chosen to result, also scaled to a
  3 s / 60 fps clip (model load + 180 × per-frame time) against NFR3 < 15 s.

### Pre-registered verdict criteria (written before the 108-clip runs)
Disclosure: one clip (subject 2 DJ1 Cam2, CPU) was run during development: frames identical,
|Δ| 0.72 px median, 3.2 px p95, 8.7 px max, 72.8 ms/frame.
- **Model v1's inputs carry over** only if, on the CPU run, (1) frame identity is exact,
  (2) per-view inclusion is unchanged for all 54 trials in both configurations, and (3) no
  checklist item changes in any trial. Anything else is reported as "does not carry over
  as-is", with the trials and items named.
- Landmark deltas are judged against the browser's own CPU-vs-CPU repeat (the floor) and
  against the pixel scale of the features (a knee-angle error of 1° at a 200 px thigh is
  about 3.5 px).
- **Default delegate:** CPU stays the default unless GPU is (a) not further from Python than
  CPU on every criterion above, and (b) the only one meeting a speed target. Speed alone does
  not change the default.
- **Speed:** pass/fail against 40 ms/frame and 15 s as stated, no rounding.

## Numbers
Run 2026-10-15 on an Apple M4 (10 cores, 16 GB), macOS 26.6.2, Google Chrome 155.0.8059.79
(headed, Playwright), tasks-vision 1.1.0, model SHA-256 `64437af8…cbc7b`. Python reference:
the T13a raw parquets (mediapipe 1.1.0, CPU delegate). All three runs completed 109 / 109
jobs (108 clips + the rotation fixture), with 0 external requests and no page errors. Files
here: `per_clip.csv`, `per_landmark.csv`, `inclusion.csv`, `summary.json`.

**Deviation from the pre-registration, disclosed.** The method listed `detected` (pose
found in the frame) with frame indices and timestamps as "must be identical". The first
analysis stopped on it, in 1–4 frames of 7 clips. That was a category error on my part:
frame index and timestamp are fixed by the container, while `detected` is model output and
depends on the backend like any landmark. It is reported below as a measurement. Frame
indices and timestamps are identical in every clip of every run.

### Identity and determinism
| | Result |
|---|---|
| Lossless copies (framemd5: pts + per-frame MD5 vs original) | 108 / 108 identical |
| Frame indices and timestamps, browser vs Python | **identical**, 108 / 108 clips, all three runs (16,784 frames each, missing pts 1…k included) |
| Browser CPU vs browser CPU repeat | **identical** (max \|Δ\| 0.0 over all values, 108 clips): the browser is deterministic, so every difference from Python below is systematic |
| Rotation fixture (pixels turned 90°, tag undoing it) vs upright clip | **identical** (0.0 px): rotation is applied correctly |

### Landmarks, browser vs Python (REQUIRED_LANDMARKS, frames where both found a pose)
| | CPU (default) | GPU |
|---|---|---|
| \|Δ\| px at 720 × 1280: median / p95 / max | **0.66 / 3.37 / 461** | 1.30 / 4.03 / 467 |
| median of per-clip median \|Δ\|, frontal / lateral | 0.49 / 0.89 px | 1.10 / 1.45 px |
| median of per-clip p95 \|Δ\|, frontal / lateral | 1.78 / 3.57 px | 2.49 / 4.28 px |
| landmark-frames with \|Δ\| > 20 px | 643 of 201,192 (0.32 %); 31 clips have one; L/R swap explains 82 | (not split) |
| \|Δ visibility\|: median / p95 / max | 0.0016 / 0.029 / 0.82 | 0.0098 / 0.075 / 0.89 |
| world \|Δ\|: median of clip medians / max | 6.0 mm / 1219 mm | 7.0 mm / 1485 mm |
| frames where `detected` differs (Python only / browser only) | 8 / 5, in 7 clips (all lateral) | 7 / 10, in 8 clips |
| frames whose per-view gate (D-009) flips | 141 of 16,784 | 420 |
| frames whose original-set gate flips | 555 | 1,876 |

The large deltas are concentrated, not spread: e.g. subject 11 DJ5 Cam0 (p95 327 px; the
model loses and re-acquires the far leg differently), subject 8 DJAsym3 Cam4 (max 357 px),
subject 9 DJ3 Cam0 (max 257 px). These are all lateral clips, and mostly the ones where
`detected` also differs: the tracker restarts at a different point and follows a different
hypothesis for several frames.

### Inclusion and the video checklist (54 trials, recomputed with the labels spike's functions)
The recomputed Python inclusion matches `baseline_scores.csv` for every trial and both
configurations (checked before any browser comparison).
| | CPU two_view | CPU single_view_primary | GPU two_view | GPU single_view_primary |
|---|---|---|---|---|
| included, Python → browser | 50 → 51 | 54 → 54 | 50 → 52 | 54 → 54 |
| trials whose inclusion changes | **1** (subject 2 DJ3: Python `LANDING_GAP_GT_3`, browser included) | 0 | 2 (+ subject 2 DJAsym1) | 0 |
| trials with ≥ 1 checklist item changed | **14** | **8** | 19 | 13 |
| items that change (item: trials) | 2:1, 3:1, 4:1, 9:4, 10:2, 11:4, 16:4, 17:3 | 9:2, 11:4, 15:2, 17:2 | 1–5, 9:4, 10:2, 11:7, 15, 16:6, 17:3 | 5, 9:5, 11:7, 15, 17 |
| checklist total changes, trials included on both sides | 12 / 50: −2…+3 | 8 / 54: −3…+3 | 17 / 50 | 13 / 54 |
| checklist total crosses the cut-off (≥ 5) | 3 | 3 | 4 | 3 |

Items 9/10 (foot rotation), 11 (symmetric foot contact) and 16 (joint displacement) change
most. These are the items scored from small angles or frame-level timing, where a 1–3 px shift
or a one-frame change in the detected contact moves the result across a threshold. Item 17 is
derived from the others.

### Timing (Apple M4, Chrome 155, headed)
| | Python CPU (T13a) | Browser CPU | Browser GPU | Target |
|---|---|---|---|---|
| `detectForVideo` ms/frame: median [IQR] | 16.2 [16.1–16.4] | **73.0 [72.8–76.1]** | **15.9 [15.7–16.7]** | CP1 < 40: CPU **fails**, GPU passes |
| model + wasm load | — | 109 ms | 108 ms | |
| end to end per clip (120–222 frames): median / max | — | 11.8 / 16.5 s | 2.9 / 7.7 s | |
| end to end scaled to 180 frames: median / max | — | 13.4 / 16.6 s | 3.4 / 10.0 s | NFR3 < 15: CPU **passes at the median, fails in 5 / 108 clips** (0 / 108 in the repeat run: it sits at the line); GPU passes |
| end-to-end ms/frame minus inference | — | ~1 ms | ~2.4 ms | decode + transfer are not the bottleneck |

WASM CPU inference is about 4.5× slower than native XNNPACK in Python on the same machine.

## Verdict
- **Frames: yes.** The browser feeds the model exactly the frames Python did, with the same
  indices and timestamps, deterministically, and handles rotation correctly. rVFC could not do
  this (D-019 amendment); WebCodecs with the app's own demuxer can.
- **Model v1's inputs do not carry over as-is.** By the pre-registered rule this is a no:
  on the CPU delegate the checklist changes in 14 / 54 two-view trials (8 / 54 single view),
  by up to 3 points, crossing the cut-off in 3 trials, and one trial's inclusion changes.
  Model v1's MAE is 1.01, so input shifts of 1–3 checklist points are not negligible. The
  typical landmark difference is small (0.66 px median, 3.4 px p95, 0.002 visibility), but the
  checklist items sit on thresholds, and a minority of lateral frames diverge by tens to
  hundreds of pixels after tracking diverges. Since the browser is deterministic, this is a
  fixed property of WASM vs native inference (plus colour conversion), not noise that
  averages out.
- **What follows (not done here):** either (a) regenerate model v1's inputs from browser
  landmarks (`interim/browser_landmarks/cpu`) and re-evaluate, so training and deployment use
  the same backend, or (b) accept and report the skew with these numbers. (a) moves the
  training path onto the deployment backend, the direction D-007 already prefers ("parity from
  landmarks onward"). That is a decision for the owner. The separation of colour conversion
  from backend (feeding the browser OpenCV's RGB frames) has not been measured; it is the next
  check if (a) is not chosen.
- **Default delegate: CPU stays**, by the pre-registered rule: GPU is further from Python on
  every parity measure (2× the median px, 3× the gate flips, 19 vs 14 trials with checklist
  changes, 2 inclusion changes). **But CPU fails CP1's 40 ms/frame (73 ms) and only just meets
  NFR3** (13.4 s median for a 3 s clip, over 15 s in up to 5 / 108 clips). GPU meets both
  easily (15.9 ms/frame, 3.4 s). If (a) above is chosen, the backend that produces the
  training landmarks can be the fast one, and that would remove the reason to keep CPU. This
  conflict is reported, not resolved here.
