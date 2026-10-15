# D-019 Browser pose runtime: frame access, timestamps, delegate, vendoring

- **ID:** D-019
- **Date:** 2026-10-15
- **Status:** PROPOSED

Recorded before any browser pose code (T20 part 1). The goal: the browser runs the same
PoseLandmarker on the same frames, with the same frame indices and timestamps, as the
Python training path (`ml/src/aclscreen/pose/extraction.py`), so that model v1's inputs can
carry over. How close it gets is measured in
`ml/spikes/2026-10-15-browser-pose-parity/`, not assumed.

## What changed

### a) Frame access: `<video>` + `requestVideoFrameCallback`
The clip plays from an in-memory `blob:` URL in a muted, off-screen `HTMLVideoElement` at a
reduced `playbackRate`. Each `requestVideoFrameCallback` (rVFC) turns the presented frame into
an `ImageBitmap` and transfers it to a Web Worker. At most 2 frames are in flight: the video
pauses when the cap is reached and resumes when a result comes back.

**Dropped-frame check: against the container's frame list, not "+1".** In 45 / 54 OpenCap
trials the container has no packets at pts 1…k (T12 correction), so a correct run legitimately
goes from frame 0 straight to k+1. A "must advance by exactly one frame" rule would fail all
of them. Instead the app reads the expected frame list from the container (see b), and every
callback's frame index, `round_half_up(mediaTime · fps)`, must equal the next expected index.
Anything else fails the run: `DROPPED_FRAME` (an expected frame was skipped, including at the
end of the clip) or `UNEXPECTED_FRAME` (an index that isn't in the list, or a repeat).

rVFC is supported in all four target browsers: Chrome and Edge 83+, Safari 15.4+, Firefox
132+ (caniuse, web.dev; checked 2026-10-15).

**Rejected alternative: WebCodecs `VideoDecoder` + a demuxer.** Frame-exact by construction
and faster than playback, but it needs a demuxer: mp4box.js (a new dependency) or our own
sample-table reader plus codec-configuration plumbing. rVFC with the exact frame-list check
gives the same guarantee for correctness (any deviation fails loudly, it is never silent)
without either. **Revisit if** the parity harness sees any `DROPPED_FRAME` on the
development Mac, or if playback is what makes NFR3 fail.

### b) Frame index, timestamp and fps
- **fps and the frame list come from the MP4/MOV header**, read by a small dependency-free
  Dart box reader (`app/lib/pipeline/pose/mp4_timing.dart`). It reads the video track's
  `mdhd` timescale, `stts` (+ `ctts` when present) and `tkhd`. Browsers don't expose a file's
  frame rate, and the app reads it nowhere for uploads (`clip_source_web.dart`: only webcam
  recordings carry fps). fps = timescale / the most common sample duration (60/1 → 60.0,
  as Python's ffprobe value). Each sample's frame index is `pts · fps / timescale`, which
  must be an integer to within 1e-6; otherwise the clip is variable-frame-rate:
  `UNSUPPORTED_TIMING`. Non-MP4 containers: `UNSUPPORTED_CONTAINER` for now.
- **frame = container pts index**, exactly as `extraction.py`: the missing pts 1…k are never
  fed to the model, the same as in Python.
- **timestamp_ms = floor(frame · 1000 / fps + 0.5)**, the same as `extraction.timestamp_ms`.
- **Why it matters:** VIDEO mode tracks and smooths across calls using the timestamps. A
  different timestamp sequence gives different landmarks even on identical frames.

### c) Delegate: CPU (WASM) by default
Python pins the CPU (XNNPACK) delegate (D-007), so the browser default is the WASM CPU
delegate. The GPU delegate (WebGL2 on an `OffscreenCanvas` in the worker) is measured as an
option. If the spike shows GPU is close enough and needed for speed, that becomes an amendment
here, not a silent switch. This corrects the "GPU (WebGL) or WASM-CPU" wording in
`models/MODELS.md` and D-007 to "CPU by default".

### d) Resize and rotation
- **Resize.** In the worker: if the frame's short edge ≠ `TARGET_SHORT_EDGE_PX` (read from
  `shared/pipeline_config.json`), it is drawn to an `OffscreenCanvas` at that short edge
  (aspect kept, `imageSmoothingQuality = 'high'`). If they're equal, the bitmap goes to the
  model untouched. **Python has no resize:** Stage A *asserts* short edge = 720
  (`assert_short_edge`). For the OpenCap clips both sides therefore skip resampling. For other
  sizes the browser defines behaviour Python doesn't have yet: before any non-720 clip is
  used in training or evaluation, Python needs the same resize (and a parity check).
- **Rotation.** Browsers apply container rotation to `videoWidth`/`videoHeight` and to
  decoded frames. The app checks it: the display size expected from `tkhd` (width/height
  swapped for 90° / 270°) must equal `videoWidth × videoHeight` and the bitmap's size,
  otherwise `ROTATION_MISMATCH`. The parity harness also runs one fixture: an OpenCap clip
  stored rotated by 90° with a rotation tag that undoes it. Its landmarks must match the
  unrotated run as closely as two CPU runs of the same clip do.

### e) Vendoring: `@mediapipe/tasks-vision@1.1.0`
- **Version.** Python uses `mediapipe==1.1.0` (`ml/uv.lock`). They correspond because they
  have the same version string and come from one GitHub release, `v1.1.0` (commit `821db8a`,
  published 2026-10-07): the PyPI wheels were uploaded 2026-10-06 17:36 UTC and the npm
  package was published 17:55 UTC the same day. 1.1.1 (2026-10-14) is newer than the Python
  that produced the training landmarks, so it isn't used.
- **Fetch.** `app/tool/fetch_vendor.sh` downloads the tarball from registry.npmjs.org,
  checks the npm integrity hash (SHA-512), and copies `vision_bundle.mjs` and the ES-module
  wasm variant (`wasm/vision_wasm_module_internal.{js,wasm}`) into `app/web/vendor/` (gitignored).
  `app/web/vendor/VENDOR.md` (committed) records each file's SHA-256, size and source, like
  `models/MODELS.md`.
- **Build.** `tool/build_web.sh` copies `models/pose_landmarker_heavy.task` into the build
  and fails if its SHA-256 differs from `models/MODELS.md`, or if a vendored file's
  SHA-256 differs from `VENDOR.md`. Nothing loads from a CDN: the wasm base path and the
  model URL are same-origin, and the release CSP (unchanged) blocks anything else.

### Measurement harness: lossless transcode
The OpenCap clips are MPEG-4 Part 2 in `.avi`. No target browser decodes that (and
Playwright's Chromium has no H.264). The parity harness therefore transcodes each clip to
**lossless VP9 (yuv420p) in MP4**, time base 1/60, pts passed through. Before any browser
run, `ffmpeg -f framemd5` on the original and the transcode must agree on every frame's pts
and MD5. So the browser decodes the same YUV planes OpenCV did, including the missing pts
1…k. What remains is the YUV → RGB conversion (browser vs. swscale; the transcode is tagged
BT.601 limited range, swscale's assumption for untagged video), and the spike measures it.
The transcode is a measurement device, not part of the product: users upload their own MP4.

## Why
Model v1 was trained on landmarks from the Python path. D-007 guarantees parity only from
stored landmarks onward, so any difference in frames, indices, timestamps or backend changes
the classifier's inputs between training and deployment. Each choice above removes one source
of difference that can be removed (frames, indices, timestamps, model file, library version)
and isolates the one that can't (the inference backend and colour conversion), so the spike
can measure it.

## What it invalidates
- CP1's implicit assumption that the browser just "decodes the clip": the frame source,
  frame indexing and timestamps are now specified.
- `models/MODELS.md` and D-007 wording "GPU (WebGL) or WASM-CPU" / "the browser uses GPU":
  CPU is the default.
- Nothing in D-003 (already TF.js → tasks-vision).

## Thesis sections to update
- Ch3 §3.4.1 (pose runtime: library version, delegate, frame access, timestamps).
- Ch3 Stage A (resize and rotation in the browser; the Python resize gap).
- Ch4 / Ch5 (browser-vs-Python landmark parity and timing results from the spike).

## SV sign-off date
