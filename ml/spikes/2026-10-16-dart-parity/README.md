# Spike 2026-10-16: Dart parity of the model-v1/v1b training path (T20 part 2, D-021)

## Question
The app's real pipeline is a pure-Dart port of the Python training path
(`app/lib/pipeline/`). From stored BlazePose landmarks it runs:
- the gate, gap fill and filter;
- the two_view / single_view angles;
- impact IC and KFmax;
- `from_blazepose`, then the frozen LESS checklist, then `feature_row`.

**Can the browser feed model v1/v1b exactly the inputs it was trained on?** That is: does the
Dart port reproduce Python's output at every stage and give the stored feature-matrix rows?

## Boundary (D-007)
Parity here starts at **stored landmarks**. The difference between browser and Python
landmarks is not measured here. It is the browser-pose-parity spike's number
(`2026-10-15-browser-pose-parity/`), and v1b's answer to it (`2026-10-15-model-v1b-browser/`,
D-020). This spike shows that, given the same landmarks, the Dart pipeline computes the same
features as the Python that produced the training matrices.

## Method
- **Oracle:** `ml/src` is frozen and was not modified. The port has one Dart file per Python
  module, with the same function names in lowerCamelCase (map in D-021). scipy's `butter`,
  `lfilter`, `lfilter_zi`, `filtfilt` and `CubicSpline` are ported in scipy 1.17.1's operation
  order in `app/lib/pipeline/scipy.dart`:
  - LAPACK gesv for the 2×2 / 3×3 solves;
  - gtsv for the spline's tridiagonal system;
  - numpy's complex division.
- **Synthetic goldens (committed):** `ml/tests/data/make_pipeline_golden.py` writes Python's
  output after every stage to `ml/tests/data/pipeline_golden/*.json.gz`:
  - the filter design and filtfilt on signals 10–100 samples long at 30/60/100 fps;
  - the spline with n = 2, 3, 4, 7 and 51 knots;
  - every geometry function, clean, with a NaN frame and with one degenerate frame;
  - 11 drop-jump trials (frontal + lateral camera, float32 like `PoseRun`, seeded from
    `GLOBAL_SEED`): clean, asymmetric, noisy, gaps of 1 / 3 / 4 frames, missing pts 1–5,
    a 30-frame clip with IC at frame 9 (= padlen), coincident knee and hip (degenerate),
    far leg invisible, lateral camera on the left.

  `test_pipeline_golden.py` fails if any of the 16 files the goldens depend on changes
  (SHA-256).
- **Real data (local only):** `make_parity.py` turns each of the 54 OpenCap trials' stored
  landmarks into the browser's pose JSON (the `PoseRun` input). It runs the same stage dump and
  attaches the trial's rows from `features_{v1b_gpu,v1b,v1}_{two_view,single_view}.parquet`.
  Two gates run first; either one failing stops the run:
  1. the JSON → raw round trip must equal the stored parquet;
  2. Python recomputed now must equal the stored rows bit for bit.

  Both passed for all 54 trials × 3 sources.
- **Tolerances:** masks, gap lists, event frames, item scores, inclusion and the NaN/null
  pattern must match exactly. Filtered coordinates 1e-9, angles 1e-6°, features 1e-6.

### Commands
```
cd ml && .venv/bin/python tests/data/make_pipeline_golden.py            # synthetic goldens
cd ml && .venv/bin/pytest tests/test_pipeline_golden.py                  # stale-hash check
cd app && flutter test test/pipeline/                                    # Dart vs goldens
cd ml && for s in browser_gpu browser_cpu python; do
  .venv/bin/python spikes/2026-10-16-dart-parity/make_parity.py --source $s; done
cd app && ACLSCREEN_DATA_ROOT="<data root>" flutter test test/pipeline/parity_test.dart
```

## Results: max |Python − Dart| per stage

| Stage | Synthetic goldens | browser_gpu (ships) | browser_cpu (fallback, v1b training) | python (v1) |
|---|---|---|---|---|
| Butterworth b, a / zi | 2.8e-17 / 1.1e-16 | – | – | – |
| filtfilt (signals) | 1.3e-15 | – | – | – |
| CubicSpline | 2.7e-15 | – | – | – |
| geometry functions | 0 | – | – | – |
| gate, filled mask, gaps | exact | exact | exact | exact |
| filtered coordinates | 4.4e-16 | 4.4e-16 | 4.4e-16 | 4.4e-16 |
| DegenerateGeometryError (which view, message) | exact | exact (none raised) | exact (none raised) | exact (none raised) |
| angle series | 8.0e-13 | 3.3e-10 | 2.2e-9 | 3.8e-10 |
| descent window, IC, KFmax | exact | exact | exact | exact |
| LandingKinematics fields | 1.6e-13 | 4.2e-13 | 4.8e-13 | 4.1e-13 |
| checklist items, total, n measured | exact | exact | exact | exact |
| landing window, inclusion | exact | exact | exact | exact |
| feature_row vs Python now | 4.8e-13 | 4.4e-12 | 1.7e-11 | 5.9e-11 |
| **feature_row vs stored matrix** | – | **4.4e-12** | **1.7e-11** | **5.9e-11** |
| `included` vs stored matrix | – | 54/54 × 2 views | 54/54 × 2 views | 54/54 × 2 views |

What the real data exercised (per source, 54 trials, frontal + lateral):

| Source | Spline-filled frames | Gaps (`GAP_GT_3` / `RUN_LE_PADLEN` / `GAP_AT_EDGE`) | NaN feature cells (108 rows) | Included two_view / single_view |
|---|---|---|---|---|
| browser_gpu | 57 | 121 / 68 / 0 | 1126 | 52 / 54 |
| browser_cpu | 53 | 105 / 66 / 0 | 1130 | 51 / 54 |
| python | 64 | 98 / 63 / 1 | 1133 | 50 / 54 |

**Diverging trials: none**, on any source, at any stage.

Notes:
- **The largest delta** is in the angle series (up to 2.2e-9°, under the 1e-6 tolerance).
  The filtered coordinates agree to one ulp, so it comes from the trigonometry, not the
  preprocessing; which frames and functions produce it was not traced further. Every quantity
  checked exactly matches exactly.
- **Mutation check.** Starting filtfilt from zero initial conditions instead of steady-state zi
  (the classic port error) makes every synthetic trial fail at the "filtered coordinates"
  stage. So the comparison is not vacuous.
- **Rounding rules that could have differed but did not:**
  - Python's banker's `round(t · fps)` vs Dart's half-away `round()`: the argument is always
    within an ulp of an integer.
  - Python's `round(x, 3)` vs Dart's `toStringAsFixed(3)`: these differ only on an exact
    binary tie, and none occurs.
- **Not ported (nothing downstream reads them):** `knee_flexion_foreshortening_*` (D-012
  retires it), `cp1_velocity`, `app_port`, `resample`, `prorated_total`, and all mocap code.

## Python bugs found
None. Reading and porting every function on the path found no behaviour that contradicts its
docstring or decision. Nothing in `ml/src` was changed.

## Verdict
**Yes, from stored landmarks onward.**
- For every OpenCap trial, on all three landmark sources, the Dart pipeline produces the
  feature row model v1/v1b was trained or evaluated on: within 6e-11 against a 1e-6 tolerance,
  with the same items, the same inclusion and the same NaN pattern.
- That covers browser GPU (shipped), browser CPU (the fallback, and v1b's training data) and
  Python (v1).
- What remains between the browser and the training data is the landmark difference itself
  (D-007 boundary). D-020 handled it by training v1b on browser landmarks and checking the GPU
  delegate.
- **Still to do:** the swap. `app/lib/app/providers.dart` still serves the mock. Wiring
  `buildTrial` to `BrowserPoseEstimator` output and the model is a later app session (D-021).
