# D-034 HEVC uploads through WebCodecs, and high-frame-rate clips decimated to 60 fps

- **ID:** D-034
- **Date:** 2026-10-27
- **Status:** PROPOSED (owner request 2026-10-27; SV sign-off pending)

Recorded before any code. It amends D-019 (codec list, frame axis) and D-023 b (which frame
rate two-view clips must share). Variable-frame-rate clips are not covered here; they stay
`UNSUPPORTED_TIMING` (D-035 is the write-up for them, not built).

**Rejected first: normalising every upload with ffmpeg.wasm** (transcode to H.264 SDR,
constant frame rate, long edge 720 px). That re-encodes every clip (a lossy generation the
model never saw, D-019 "Why"), scales the long edge instead of `TARGET_SHORT_EDGE_PX`, makes
a VFR clip look CFR by duplicating and dropping frames (each duplicate a zero-velocity frame,
each drop a doubled one, at the frames IC detection reads, D-004), and adds a ~30 MB GPL
(libx264) wasm to the offline cache. Nothing it fixes needs it: Chrome decodes HEVC already.

## What changed

### 1. HEVC (`hvc1`, `hev1`) is decoded, not refused
- The demuxer (`app/lib/pipeline/pose/mp4_demux.dart`) builds the WebCodecs codec string
  from the `hvcC` box (ISO/IEC 14496-15 Annex E: `hvc1.<space><profile>.<compat, bit-reversed
  hex>.<L|H><level>[.<constraint bytes>]`) and passes `hvcC` as the decoder `description`,
  exactly as `avcC` is for H.264. Same sample table, same frame checks, no re-encode.
- Upload validation no longer blocks `hvc1` / `hev1` ("High Efficiency"). Dolby Vision
  sample entries (`dvh1`, `dvhe`) stay blocked, with their own message: a DV-only track is
  not guaranteed to have an HEVC base layer the decoder can read.
- Browser support is decided at run time by `VideoDecoder.isConfigSupported`, as today.
  Measured 2026-10-27: Google Chrome (macOS) supports `hvc1.1.6.L93.B0` (Main) and
  `hvc1.2.4.L153.B0` (Main 10); Playwright's bundled Chromium supports neither. The demo
  browser is Chrome (D-029). A browser without HEVC fails with `UNSUPPORTED_CODEC`, whose
  card now says to use Chrome or record in "Most Compatible".

### 2. HDR (HLG / PQ, 10-bit) frames: refused (owner decision 2026-10-27, after the measurement)
**HDR clips are refused**, as Dolby Vision already is. Upload validation reads the transfer
function from the sample entry's `colr` box (`nclx` / QuickTime `nclc`; 18 = HLG, 16 = PQ)
and blocks with `hdrVideo`: "Settings → Camera → Record Video → HDR Video: off". Files that
carry the HDR flag only in the HEVC bitstream (no `colr` box) are caught in the pose run
from the decoded frame's `VideoFrame.colorSpace.transfer` (`HDR_VIDEO`, shown as the
"video can't be read" card with the same tip). **Reason:** the measurement below. Chrome
renders HLG reference white at 168 / 255 instead of 235, a mean patch error of 50.9 / 255
against 29.4 for no conversion at all, so HDR frames are a darker input than any training
clip. A validated correction is D-036 (PROPOSED, not built).

Measurement method, recorded before the result was known. No tone-mapping code. Each decoded `VideoFrame` already becomes an `ImageBitmap` through
`createImageBitmap` with the default `colorSpaceConversion`, which converts to the canvas
colour space (sRGB). **To verify, not assume:** a generated HLG test-pattern clip (ffmpeg,
BT.2020 / ARIB STD-B67, HEVC Main 10) against the same pattern as BT.709 SDR; the mean
per-channel difference of the bitmaps is recorded in the addendum below. If it is large,
HDR clips get a blocking validation error (what happened, above).

### 3. Clips above 60 fps: integer decimation to 60 fps
- **Target:** `POSE_TARGET_FPS` = 60, the rate every training and evaluation clip has
  (OpenCap), new in `shared/capture_sync.json` (app-only constants; Python never sees a
  clip above 60 fps). "Same rate" uses the existing `SYNC_FPS_REL_TOLERANCE` (0.002).
- **Factor:** a clip at or below 60 fps (within tolerance) is untouched (factor 1; the
  30 fps floor and 60 fps recommendation are unchanged). Above that, n = round(fps / 60)
  and fps / n must equal 60 within tolerance (120 → 2, 240 → 4, 119.88 → 2, 239.76 → 4).
  Any other rate (90, 100, 150 fps) is refused: `frameRateNotMultiple` at upload validation
  ("record at 60, 120 or 240 fps"), `UNSUPPORTED_TIMING` if it reaches the pose run.
- **Frames:** every sample is still decoded (HEVC/H.264 frames depend on each other) and
  every decoded frame is still checked against the container's frame list at the source
  rate (`FrameTracker`, so `DROPPED_FRAME` / `UNEXPECTED_FRAME` are unchanged). Only frames
  whose container pts index k is a multiple of n go to the worker, as frame j = k / n.
- **Timestamps are the real ones:** detectForVideo gets `timestamp_ms(j, fps / n)` =
  round(j · 1000 · n / fps) = round(k · 1000 / fps), the kept frame's own presentation time
  (CFR). Nothing is interpolated, duplicated or invented; the analysed clip is what a 60 fps
  camera starting on frame 0 would have recorded.
- **Metadata:** the clip keeps its source frame rate and codec (`VideoClip.fps`, `.codec`,
  read from the header at upload, already part of the result's input) and gains
  `decimation` and `analysisFps`. `PoseRun` records `sourceFps` and `decimation`; its `fps`
  is the analysed rate, which every later stage (filter, gate, events, sync, player) uses.
- **Two-view (D-023 b amended):** the clips must share the *analysed* rate, so 240 fps
  frontal + 60 fps side is admitted (both analysed at 60).

## Why
Every frame-count constant downstream assumes 60 fps: the gate's 6 consecutive frames
(100 ms), IC refinement ±2 frames (D-010), D-004's ±1/±2-frame scoring, and the model's
training distribution. Decimation hands those stages a 60 fps sequence sampled at real
instants. Running at 240 fps instead would need every frame constant rescaled and would put
the classifier on inputs it was never validated on. The cost: the extra temporal resolution
of a 120/240 fps recording is not used; IC is quantised to 16.7 ms as for a native 60 fps
clip. Phase (keeping k ≡ 0 mod n) is fixed so the result is deterministic.

Python parity is unaffected: all training clips are 60 fps, so the Python path never
decimates.

## Not verified here (owner to check with own recordings)
- iPhone slow-motion originals: Photos may store the slow-motion section as a multi-entry
  edit list, which the demuxer refuses (`UNSUPPORTED_TIMING`, "edit list with more than one
  entry"). Generated 240 fps clips have a single edit, so they don't test this.
- iPhone HDR files: expected to be `hvc1` Main 10 HLG with Dolby Vision side boxes; whether
  the sample entry is `hvc1` (decoded) or `dvh1` (refused) is checked on real files only.
- Per CLAUDE.md, automated checks use generated test-pattern clips only. Recordings of
  people are run by the owner, by hand, on `/#/dev/pose` or the capture page.

## What it invalidates
- D-019 "Codecs" (HEVC fails with `UNSUPPORTED_CODEC`) and D-020 "Uploads" (HEVC message).
- D-023 b: frame-rate match is on the analysed rate.
- Nothing trained or evaluated: no model, rule or threshold changes.

## Thesis sections to update
- Ch3 §3.4.1 / Stage A: accepted codecs, HDR conversion, decimation of high-frame-rate clips.
- Ch3 M1 (input validation): frame-rate rule above 60 fps; HEVC accepted in Chrome; HDR
  refused (with the measurement as the reason).
- Ch5 limitations: 120/240 fps resolution unused; browser-dependent HEVC support; HDR
  recordings refused (iPhone's default on recent models).

## Addendum (verification, 2026-10-27)
Generated test-pattern clips only (ffmpeg `testsrc2` 720×1280, 2 s, plus a numpy patch
pattern for HDR), in a temp folder outside the repo. Release build (`tool/build_web.sh`),
`/#/dev/pose?delegate=cpu`, Google Chrome via Playwright. A test pattern has no person, so
a fully decoded clip ends in `NO_POSE`, whose detail gives the analysed frame count.

| Clip | Result |
|---|---|
| H.264 60 fps (baseline) | all 120 frames decoded, `NO_POSE` |
| HEVC `hvc1` 60 fps | all 120 frames decoded, `NO_POSE` |
| HEVC `hev1` 60 fps | all 120 frames decoded, `NO_POSE` |
| HEVC Main 10, HLG-tagged `.mov`, 60 fps | all 120 frames decoded, `NO_POSE` |
| HEVC 120 fps (240 frames) | 120 analysed frames (n = 2), `NO_POSE` |
| H.264 240 fps (480 frames) | 120 analysed frames (n = 4), `NO_POSE` |
| H.264 90 fps | refused: `UNSUPPORTED_TIMING` "90 fps is above 60 fps and not a whole multiple of it" |

**HDR (section 2): the conversion is real but much darker, so HDR is refused.** One intra
frame of 64 known patches, decoded the app's way (`VideoDecoder` → `createImageBitmap`,
default options) and read back from an sRGB canvas; |difference| from the expected R'G'B',
0–255:

| Stream | Colour space Chrome reports | mean | max | grey ramp 16…235 came out as |
|---|---|---|---|---|
| BT.709 SDR | bt709 / bt709 / bt709 | 0.4 | 1 | 16 … 235 |
| HLG (SDR white at HLG 75 %, BT.2408) | bt2020 / hlg / bt2020-ncl | 50.9 | 99 | 1, 13, 35, 58, 84, 112, 139, 168 |
| the same HLG code values tagged BT.709 (no conversion) | bt709 / bt709 / bt2020-ncl | 29.4 | 78 | 8 … 181 |

Chrome converts HLG (it reads the HLG transfer function, and the result differs from the
untagged decode) but maps HLG's peak to SDR white, so reference white comes out at
168 / 255 (about 70 %). The test pattern places reference white at BT.2408's 75 %, so iPhone
HDR clips, which use the same reference, are expected to look about 30 % darker than an SDR
recording of the same scene. That is a domain shift from the SDR training clips. **Owner
decision (2026-10-27): refuse HDR at upload (section 2); a validated correction is D-036.**

Refusal checked on generated clips (release build, Chrome): an HLG `.mov` with a `colr`
box (`nclc` 9 / 18 / 9) fails with `HDR_VIDEO` "hlg transfer, colr box" before the model
loads; HLG and PQ clips whose flag is only in the bitstream fail with `HDR_VIDEO` "… decoded
frame"; SDR HEVC 60 fps and H.264 240 fps are unaffected. Unit tests: `colr` parsing
(nclx / nclc / ICC profile / none) and the `hdrVideo` validation and tip.

Also verified: `flutter analyze` clean; `flutter test` 755 passed (new: hvcC codec strings,
decimation table, frame-rate validation and two-view pairing); `tool/network_audit.mjs` PASS
(0 external requests); release build hash checks pass.

## SV sign-off date
