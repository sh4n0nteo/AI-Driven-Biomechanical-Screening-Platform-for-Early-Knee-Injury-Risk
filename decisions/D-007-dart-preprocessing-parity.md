# D-007 Dart preprocessing parity

- **ID:** D-007
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
The Dart domain (`app/lib/domain/`) has no gap fill and no Butterworth filter: the
mock pipeline goes straight from the visibility gate to kinematics. For real-pipeline
deployment the app must implement the same preprocessing chain as the Python
pipeline, in the same order:

1. **Gate:** visibility < `VISIBILITY_GATE` over `REQUIRED_LANDMARKS`, weakest
   landmark decides (D-006).
2. **Fill:** gaps of ≤ `MAX_GAP_FRAMES` frames filled by cubic spline; longer gaps
   reject the trial.
3. **Filter:** zero-lag Butterworth (forward–backward, as `scipy.signal.filtfilt`),
   effective order `BUTTERWORTH_EFFECTIVE_ORDER`, effective cutoff
   `BUTTERWORTH_CUTOFF_HZ`, per-pass design cutoff from
   `PIPELINE.butterworth_design_cutoff_hz_at(fs)` (the formula is in
   `shared/pipeline_config.json`; Dart computes it from the clip's real fps).
   Edge handling follows the explicit spec in `BUTTERWORTH_PADTYPE`'s `$comment`:
   odd extension, padlen = 3 × (per-pass order + 1) = 9 samples per end, each pass
   started from steady-state initial conditions (`lfilter_zi` × first sample), and
   the padding removed afterwards. Python passes all of it explicitly
   (`ml/src/aclscreen/kinematics/filtering.py`), never relying on scipy defaults.

All constants come from `shared/pipeline_config.json`, never retyped in Dart.

Parity is verified in P5 against Python on **shared golden vectors**: committed
input landmark sequences (synthetic, with known gaps and noise) and the Python
outputs after each of the three steps, both suites asserting the same outputs within a
stated tolerance. Some golden sequences must be short (a few times padlen) so the
edge handling dominates: that is where a port that pads differently, or starts from
zero initial conditions, diverges, and initial contact can sit near the start of a
trimmed clip.

**Where the parity guarantee starts (added 2026-10-14, T13a pose spike).** Both sides
run the same `pose_landmarker_heavy.task` (D-003, hash in `models/MODELS.md`), but not
the same inference backend: Python uses the CPU (XNNPACK) delegate, the browser
`@mediapipe/tasks-vision` uses GPU (WebGL) or WASM-CPU. These are not bit-identical
(different kernels and float precision), so the raw landmarks from the same video can
differ slightly between training and deployment. NFR10's "identical input → identical
result" is therefore guaranteed **from landmarks onward** (gate → fill → filter →
features → classifier → SHAP), not for raw pose output. Consequences:
- The parity tests take **stored landmark sequences** as input, never live inference.
- The Python reference pins the CPU delegate explicitly, and the spike checks that two
  runs on the same video give identical output.
- The size of the backend difference on real clips is a measurement for P5 (same videos
  through the browser and Python, landmark and feature deltas reported), not something
  the parity tests can assert.

## Why
The classifier is trained on gated, filled and filtered landmarks. If the browser
serves raw ones, the features at inference come from a different distribution than
the features at training: train/serve skew. The model's reported agreement with LESS
would not hold in the deployed tool, and NFR10 fails. Golden vectors are the cheapest
way to prove two implementations of the same numerics agree; comparing only the final
risk flag would hide small, systematic differences in angles.

## What it invalidates
Nothing in the thesis. This is an implementation obligation for the real-pipeline
integration (P5), not a change to the method.

## Thesis sections to update
None now. Ch4/Ch5 (implementation and verification) report the parity test results
when P5 runs.

## SV sign-off date
