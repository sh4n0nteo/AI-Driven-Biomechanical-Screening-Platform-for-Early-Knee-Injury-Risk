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
(filled in from `summary.json` after the runs)

## Verdict
(after the numbers)
