# D-035 Variable-frame-rate clips through per-frame timestamps (write-up only, not built)

- **ID:** D-035
- **Date:** 2026-10-27
- **Status:** PROPOSED (write-up only; owner asked for no code; SV sign-off pending)

## Problem
Phone cameras (most Android, some iPhone modes in low light) record at a variable frame
rate: the gap between frames wanders around 1/fps. The app refuses these clips
(`UNSUPPORTED_TIMING`, D-019 b) because every stage after pose turns a frame index into
time as `frame / fps`: detectForVideo timestamps, the Butterworth filter (designed for one
sample rate), velocities and accelerations used by IC detection (D-004, D-010), the gate's
"6 consecutive frames = 100 ms", two-view lag search, and the player.

## Why not force a constant frame rate (ffmpeg `-vsync cfr` / `fps=`)
CFR conversion keeps a fixed grid by duplicating a frame when a gap is long and dropping
one when gaps are short. A duplicate has zero displacement (velocity 0); the frame after a
drop has twice the displacement. Near landing these are exactly the signals the IC
detectors read (velocity zero-crossing, peak deceleration), so CFR conversion can move IC
by a frame or more while making the clip look valid. The error is hidden, not removed.

## Proposal
Keep each frame's real presentation time and carry it through the pipeline, instead of
deriving time from the index.

1. **Demux:** accept a pts list whose gaps are not whole multiples of one frame. Record
   `t_k` (seconds, from pts and timescale) per frame; nominal fps = median gap⁻¹.
2. **Pose:** detectForVideo gets `round(t_k · 1000)` (must be strictly increasing).
3. **Resample once, explicitly, onto a 60 fps grid** by interpolating landmark coordinates
   (not pixels) at t = j / 60, linear between the two neighbouring real frames, and only
   when both neighbours pass the gate and the gap is below a maximum (e.g. 2 nominal
   frames); otherwise the grid point is NaN (a gap, handled as today by D-006 / D-032).
   Every later stage then runs unchanged at 60 fps.
4. **Report:** gap statistics per clip (median, max, % of gaps beyond 1.5 × nominal) in
   the result's metadata; a clip whose max gap exceeds the limit inside the landing phase
   is refused (`VFR_GAP_IN_LANDING`), not interpolated across.

## Why this order
Interpolating landmarks (step 3) is still an estimate, but it is visible (an explicit step
with a gap limit) and it never fabricates a frame image the model reads; it is the same
kind of operation the filter already does. The alternative, making every stage
timestamp-aware (non-uniform filtering, time-based gates), touches the Python training path
too and breaks Dart ↔ Python parity (D-007).

## Open questions before building
- The gap limit and whether it is "operational" or needs evidence (no VFR training data
  exists: OpenCap is CFR). Any value must be set before looking at evaluation results.
- Validation needs VFR clips with known truth: generated test patterns with a known
  timestamp jitter (ffmpeg `setpts` with a deterministic jitter expression), compared with
  the same pattern at CFR.
- How the decimation of D-034 combines with this (a 240 fps VFR clip).

## What it would invalidate
D-019 b (VFR refused), D-034 (decimation would become a special case of step 3).

## Thesis sections to update
Ch3 §3.4.1 / Stage A; Ch5 limitations (VFR clips refused until this is built).

## SV sign-off date
