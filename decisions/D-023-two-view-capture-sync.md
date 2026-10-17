# D-023 Two-view capture contract: side-camera side, frame-rate rule, and clip synchronisation

- **ID:** D-023
- **Date:** 2026-10-17
- **Status:** PROPOSED

Recorded before any capture, sync or measurement code exists. Every value below is fixed
before the OpenCap shift test runs (`ml/spikes/2026-10-17-two-view-sync/`).

## The problem
OpenCap's cameras were synchronised before release. Both clips of a trial share one frame axis,
and Python's `two_view` (and its Dart port, `sources.twoView`) requires it. A user's two phones
won't share one: they start at different moments and may record at different rates. So the app
needs a step Python never had, and there is no oracle to port for it. This decision designs that
step and fixes how it is measured.

## What changed

### a) Side-camera side: asked, never inferred
- Two-view capture setup asks: **"The side camera is on the participant's: Left / Right"**.
  The placement diagram is drawn with the side camera on the chosen side.
- The answer is **required** for two-view: until it is given, the blocking error
  `missingSideCameraSide` applies. It becomes `nearSide` (D-009: the lateral gate set, the near
  leg's sagittal angles, the trunk's forward axis).
- **Consistency check (may warn, never overrides).** In the lateral clip the near leg should
  be more visible than the far leg (T13a: in the lateral camera, 94 % of failing frames fail on
  the far knee). If the stated side's lower-limb mean visibility is below the other side's, the
  app may warn "check which side the side camera was on". The stated side is still used. The
  check needs landmarks, so it is built at the provider swap, where its warning can be shown.
- **The diagram was wrong.** In the top-down diagram the participant faces the front camera at
  the bottom, so their right is on the screen's left. The old drawing put the side camera on
  the screen's right while its comment said "athlete's right". It now follows the choice.

### b) Frame rate and orientation: must match; no resampling
- Both clips must have the same frame rate, within a relative tolerance:
  |fps_frontal − fps_lateral| / max(fps) ≤ `SYNC_FPS_REL_TOLERANCE`. Otherwise validation
  raises the blocking error `frameRateMismatch` ("Record both clips at the same frame rate").
- **No resampling.** Resampling landmarks is new numerics with no oracle, and the model was
  trained on native-rate data.
- An uploaded file's frame rate is read from its MP4/MOV header, with the reader that already
  feeds the pose run (D-019 b). Browsers don't expose it. When it is still unknown at
  validation (WebM, unreadable header), the sync step checks it again when it runs
  (`SYNC_FPS_MISMATCH`).
- **Same orientation.** `twoView` turns both views' normalised coordinates into pixels with
  one width × height (OpenCap's cameras share a resolution). A different resolution at the same
  aspect ratio is harmless, because every lateral output is an angle and angles don't change
  with uniform scale. A different aspect ratio (portrait vs landscape) distorts every sagittal
  angle. So both clips' display aspect ratios must agree within `SYNC_ASPECT_REL_TOLERANCE`
  (1 %). Otherwise validation raises
  the blocking error `orientationMismatch` ("Record both clips in the same orientation"). The
  port's signature is unchanged.

### c) Sync method
1. **Each view is preprocessed on its own full clip** (gate, fill, filter; D-006, D-007,
   D-009), exactly as Python does per camera.
2. **Tracks.** Each track is the image y of one landmark, the same landmark in both views,
   paired by anatomy. Vertical motion is shared across views; horizontal motion isn't. Only
   landmarks gated in **both** views are used:

   | Track | Frontal (gate: 11, 12, 23–28, 31, 32) | Lateral (gate: 11, 12 + near leg) |
   |---|---|---|
   | near ankle | 27 / 28 | 27 / 28 |
   | near foot index | 31 / 32 | 31 / 32 |
   | near knee | 25 / 26 | 25 / 26 |
   | near hip | 23 / 24 | 23 / 24 |
   | mid-shoulder | mean of 11, 12 | mean of 11, 12 |

   Left out:
   - heels (not gated in the frontal view);
   - the far leg (not gated in the lateral view);
   - mid-hip (the lateral camera doesn't gate the far hip);
   - all x tracks.
3. **Lag per track.**
   - Search: integer L in [−M, +M], with M = round(`SYNC_MAX_LAG_S` · fps).
   - Score: Pearson r between frontal[i] and lateral[i − L], over every i where both are
     finite. A lag needs at least round(`SYNC_MIN_OVERLAP_S` · fps) such pairs. Pearson r
     ignores offset and scale, so the two cameras' different heights and distances don't matter.
   - The track's lag is the first maximum.
   - A track **does not vote** when:
     - it has zero variance over the overlap (r undefined: a flat track);
     - its peak r < `SYNC_MIN_TRACK_R`;
     - its peak is on the search edge, |L| = M (the true lag may lie beyond the range).
   - Integer frames only, with no sub-frame refinement.
4. **Combine.** D-011's structure, as new constants:
   - votes < `SYNC_MIN_TRACKS` → unresolved, `SYNC_TOO_FEW_TRACKS`;
   - IQR of the votes (linear-interpolated quartiles, as D-011) > `SYNC_RESOLVED_IQR_FRAMES`
     → unresolved, `SYNC_LAGS_DISAGREE`;
   - otherwise resolved, with lag = the low median of the votes (sorted[(n − 1) / 2]; always an
     integer, never a guess between two frames).
   - D-011 has an "imprecise" band; this has none. A lag is resolved or it isn't.
5. **Convention.** Lateral frame j shows the instant of frontal frame j + lag: lag > 0 means
   the lateral camera started later.
6. **Apply.**
   - The lateral is moved onto the **frontal's** frame axis: output row i = lateral row
     i − lag, or NaN where the lateral has no such row.
   - The lateral's gaps move by +lag and are clipped to the axis.
   - Uncovered frames at the head and tail are recorded as gaps with code `SYNC_NO_OVERLAP`. If
     the landing phase [IC, KFmax] touches one, the existing inclusion rule (D-014 §7) excludes
     the trial as `LANDING_SYNC_NO_OVERLAP`.
   - **The frontal is never cropped or changed.** The descent window and IC come from it
     (D-010), and cropping it would move the descent's start.
   - `two_view` then indexes the two views on one axis, as in Python.

**Constants** (`shared/capture_sync.json`, all source "operational", fixed now). They go in
a new file, not `pipeline_config.json`, for two reasons:
- Python's `config.py` rejects unknown constants, and `ml/src` is frozen;
- the golden generators pin `pipeline_config.json`'s SHA-256.

Python never synchronises, just as D-011's offset never enters `aclscreen.pose`.

| Name | Value | Why |
|---|---|---|
| `SYNC_MAX_LAG_S` | 10.0 s | Users start the two recordings by hand, so the offsets are seconds, not the ±30 frames of OpenCap's clock problem (D-011). One person starting two phones and walking to the box takes a few seconds. Clips are at most 12 s (`maxClipSeconds`), and the minimum overlap of 1 s leaves at most 11 s. |
| `SYNC_MIN_OVERLAP_S` | 1.0 s | D-011's 60 frames at 60 fps. Long enough to span the drop and the landing. |
| `SYNC_MIN_TRACK_R` | 0.7 | A track whose best alignment explains less than 49 % of the other view's variance isn't carrying the shared motion. Low-pass-filtered noise over 1 s (~24 effective degrees of freedom) peaks near 0.6 across a ±600-lag search. This is the guard against flat and junk tracks. |
| `SYNC_MIN_TRACKS` | 3 (of 5) | A majority of the tracks. |
| `SYNC_RESOLVED_IQR_FRAMES` | 1.0 frame | D-011's resolved rule. |
| `SYNC_ASPECT_REL_TOLERANCE` | 0.01 | Same orientation (b). Portrait vs landscape differs by more than 2×. 1 % absorbs odd pixel sizes (1080 × 1916 vs 1080 × 1920 is 0.2 %). |
| `SYNC_FPS_REL_TOLERANCE` | 0.002 | Admits 29.97 vs 30 and 59.94 vs 60 (0.1 %). The drift across a 2 s jump at 0.2 % and 60 fps is 0.24 frames. Rejects 25/30, 24/25 and 30/60. |

### d) Failure: "unable to assess", never a best guess
`SYNC_TOO_FEW_TRACKS`, `SYNC_LAGS_DISAGREE`, `SYNC_FPS_MISMATCH` and `LANDING_SYNC_NO_OVERLAP`
each fail the trial as **unable to assess**, with their own reason code. Re-record tips:
1. Start both cameras, then jump. Stop them after the rebound.
2. Keep both feet, knees and hips in view in both cameras for the whole jump.
3. Record both clips at the same frame rate and in the same orientation.

The failure strings and the failure-card wiring arrive with the provider swap. Until then the
mock pipeline produces no sync result.

### e) Pre-registered success criterion (OpenCap shift test)
- **Data:** the stored browser-GPU landmarks (the shipped delegate) of all 54 two-view trials.
- **Shifts:** k ∈ {−60, −30, −7, −1, 0, +1, +7, +30, +60} frames, so 486 cases.
  - k > 0: the first k frames of the lateral clip are cropped (the lateral started later; the
    true lag is +k).
  - k < 0: the first |k| frames of the frontal clip are cropped (the frontal started later;
    the true lag is k).
- **The max lag (600 frames at 60 fps) is not built from OpenCap.** The clips are 129–222
  frames long, so the at-max and beyond-max cases are tested on synthetic tracks only.
- **PASS iff both hold:**
  1. ≥ 90 % of cases are resolved **and** exact (recovered lag = true lag);
  2. ≤ 1 % of cases are resolved but wrong by more than 1 frame (≤ 4 of 486). This is the
     dangerous case: a confident wrong sync.
- **Diagnostic, reported but not in the verdict:** shift-consistency, recovered(k) −
  recovered(0) = k.
  - **Why:** OpenCap's own cross-camera alignment isn't exact. On the 17 trials D-011 could
    resolve, the lateral − frontal y-track lag spreads from −1.7 to +1.5 frames (the spread
    includes the estimator's own noise). "Exact" against the OpenCap axis can therefore miss by
    one frame for reasons that have nothing to do with the sync.
  - The diagnostic separates the two causes. It does not change the verdict.
- **Feature check (a measurement, not a criterion):**
  - The P7 pipeline runs on each resolved, aligned input. Its two_view row is compared with the
    stored v1b-GPU row: max |Δ|, inclusion and the NaN pattern.
  - A case is **edge-affected** when the crop's first retained original frame is ≥ stored
    IC − 3 · padlen (27 frames): the filter's edge transient, or a moved descent start, can
    reach the landing.
  - Edge-affected cases are reported separately.
- **No SYNC_* constant is tuned after the results.** If the criterion fails, the failure is
  reported, and any change is proposed as a new decision.
- **Known hazard, stated in advance.** A drop jump has two landings, the drop and the rebound,
  and they look alike in the vertical tracks. A lag equal to the drop-to-rebound interval is the
  most likely confident-wrong mode. Criterion 2 is what catches it.

## Why
- **Asking for the side** is the only source that can't be wrong for a reason the app can
  hide. Inferring it from visibility would silently decide which leg is scored. D-005 already
  shows the rig can be mirrored (subject 8), so the side never comes from a convention.
- **Matching frame rates instead of resampling** keeps every number the model sees on the
  native-rate path that was validated (D-007, D-021, the parity spike).
- **Vertical tracks of gated landmarks:**
  - vertical motion is the one thing both views see in the same direction;
  - gated landmarks are the ones guaranteed visible when a frame passes.

  D-011 found frontal x/y tracks scattered more than lateral ones (the landing moves toward the
  frontal camera), so x is left out.
- **Never cropping the frontal** keeps IC and the descent window exactly as the training path
  computes them. The sync can only remove lateral data; it can never move an event.
- **Unresolved means unable to assess.** A confident wrong sync puts the sagittal angles at
  IC in the wrong frame. Nothing downstream could detect that, and the estimate would look
  normal.

## What it invalidates
- CP1's two-view capture assumption that the two clips are already aligned. The capture
  instructions change: start both cameras, then jump; same frame rate; same orientation; state
  the side.
- The placement diagram's side-camera position (it showed the participant's left as "right").
- Nothing in Python or in the trained models: OpenCap's clips stay on their shared axis, and
  the sync runs only in the app.

## Thesis sections to update
- Ch3 capture protocol (two phones, the side question, frame-rate and orientation rules).
- Ch3 §3.4 pipeline (the sync step, its tracks, rules and constants; failure modes).
- Ch4 (the shift test: resolution, exactness, confident-wrong rate, feature deltas).
- Ch5 limitations (OpenCap can't test lags beyond ~1 s; real two-phone recordings are
  untested).

## SV sign-off date
