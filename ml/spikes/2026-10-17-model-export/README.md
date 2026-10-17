# 2026-10-17 Model export: v1b D and its TreeSHAP in Dart (T20 part 3, D-022)

## Question
Can the app compute model v1b D's estimate and its TreeSHAP explanation in pure Dart, from the
feature row the Dart pipeline produces (`featureRow`, D-021), and reproduce xgboost exactly,
without ONNX?

## Commit order (the evidence)
| Commit | Content |
|---|---|
| `dc445cb` | D-022 (PROPOSED), before any export or model code |
| `20f98a9` | `aclscreen.model.export` + tests (leakage with a positive control) |
| `37bba19` | the shipped artefact `shared/model_v1b_d.json`, its `.sha256`, MODELS.md |
| `9c910d6` | synthetic goldens + stale-hash test |
| `c592655` | Dart evaluator + TreeSHAP + labels + analytic / refusal / SHA / timing tests |
| this commit | real-data reference, Dart real-data parity test, near-threshold counts, this README |

## Method
```
cd ml
.venv/bin/python spikes/2026-10-17-model-export/export.py          # final fit -> shared/model_v1b_d.json
.venv/bin/python tests/data/make_model_golden.py                   # synthetic goldens (committed)
.venv/bin/python spikes/2026-10-17-model-export/make_reference.py  # real-data reference (local only)
.venv/bin/pytest tests/test_export.py tests/test_model_golden.py
cd ../app
flutter test test/pipeline/model/                                  # goldens, analytic, labels, SHA
ACLSCREEN_DATA_ROOT=... flutter test test/pipeline/model/model_parity_test.dart
dart compile js -O2 -o /tmp/t.js tool/model_timing.dart && node /tmp/t.js   # JS-engine timing
```
- **Final fit (D-022 a):** `ladder.fit_xgb(depth 2)`, D-017's fixed configuration, `GLOBAL_SEED`, on
  all **51** browser-CPU two_view included rows of `features_v1b_two_view.parquet` (54 rows: 3
  excluded). No metric of the fit is computed. Its performance is the CV estimate already reported
  (`2026-10-15-model-v1b-browser/gpu/README.md` for the GPU delegate the app ships).
  Re-running the export gives the same bytes.
- **Inputs:** the 46 columns of `feature_dictionary.csv`, set as the booster's `feature_names`.
  The stored matrices have 55 columns: 5 keys, 46 inputs, and 4 targets (`y`, `y_ge4/5/6`).
  - The leakage tests show that the key, flag and excluded-row values leave the JSON
    byte-identical.
  - The positive control shows that `y` on one included row does change it.
- **Dart (`app/lib/pipeline/model/`):**
  - `Booster.fromJson` refuses another objective, booster, split type, target count or input
    order.
  - `evaluate(row)` casts every input to float32 and walks each tree (`<` left, NaN →
    `default_left`). It sums `base_score` and then the leaves **in float32, in tree order**.
  - TreeSHAP is a port of xgboost's `CalculateContributions` (path-dependent, main effects),
    computed in double.
  - Additivity is checked on every call (1e-5). The estimate is clipped to [0, 19] after that
    check, and the result says when the clip changed it.
- **Goldens (committed):**
  - **shipped** (101 rows): all-NaN and extremes.
    - Trap rows on 10 thresholds: the 8 first root splits of distinct features plus the 2
      integer thresholds (`checklist_total` 8, `item3` 1). Each is tested at 7 offsets (on the
      threshold, ±1 ulp, and the doubles ±0.25 / ±0.49 ulp that round onto it): 70 rows.
    - 20 seeded random rows within the threshold ranges.
    - 3 rows xgboost rejects.
  - **synthetic** (88 rows): a depth-4 model fitted on NaN-rich synthetic data.
    - It has 278 `default_left` splits; the shipped model has none.
    - It includes one row with raw < 0.
    - The high clip (> 19) is tested analytically in `booster_test.dart`. For an xgboost model
      with raw ≈ 19, xgboost's own float32 additivity error already reaches 1e-5.
- **Real data (local only):** every stored row of `features_{v1b_gpu,v1b,v1}_{two_view,
  single_view}.parquet`, 108 per source, included or not. They are compared with xgboost's raw
  score, `pred_contribs` and `pred_leaf`.

## Numbers

### Parity, max |xgboost − Dart|
| Stage | shipped goldens (98 rows) | synthetic goldens (85 rows) | browser_gpu (108) | browser_cpu (108) | python (108) |
|---|---|---|---|---|---|
| leaf reached, all trees | **identical** | identical | **0 mismatches** | 0 | 0 |
| raw score | **0.0** | 0.0 | **0.0** | 0.0 | 0.0 |
| estimate (clipped) | ≤ 1e-6 (0.0) | ≤ 1e-6 | ≤ 1e-6 | ≤ 1e-6 | ≤ 1e-6 |
| attribution (each, incl. base) | 1.3e-7 | 9.6e-7 | **1.4e-7** | 1.6e-7 | 1.1e-7 |
| Dart additivity (base + Σ − raw) | 1.4e-6 | 1.7e-6 | 1.9e-6 | 2.6e-6 | 2.6e-6 |
| rejected rows (inf in float32) | 3 / 3 refused | 3 / 3 refused | – | – | – |

- **The raw score is bit-equal**, not just within tolerance: float32 accumulation, `base_score`
  first, in tree order, is xgboost 3.2.0's CPU method.
- Attributions differ only by float32 vs double arithmetic (xgboost keeps TreeSHAP in float32).
- The 2026-10-16 spike showed that Dart's `featureRow` equals these stored rows. So from stored
  landmarks to estimate and explanation, the browser computes what Python computes.

### Near-threshold rows (`near_threshold.json`; rows of 54 per source × view)
| Source / view | value exactly ON a threshold (float32) | within 1e-6 | 1-ulp neighbour | double vs float32 comparison disagree | **leaf changes without the cast** |
|---|---|---|---|---|---|
| browser_gpu two_view (headline) | 46 (integer cols 18, continuous 42) | 38 | 0 | 11 | **11** |
| browser_gpu single_view | 33 | 33 | 0 | 10 | 10 |
| browser_cpu two_view (training rows) | 52 | 52 | 0 | 48 | **44** |
| browser_cpu single_view | 51 | 51 | 0 | 38 | 33 |
| python two_view | 46 | 40 | 0 | 7 | 7 |
| python single_view | 30 | 30 | 0 | 6 | 6 |

- **Without the float32 cast, 11 of 54 GPU two-view rows would reach a different leaf in at least
  one tree.** On browser-CPU it would be 44: these are the training rows, and `hist` cut points
  are training values.
- On GPU and Python landmarks, the disagreements come from frame-quantized features:
  - `contact_offset_ms`, multiples of 1000/60 ms: 20 of the 21 disagreeing GPU values, both
    views;
  - `time_to_kfmax_ms`: the other 1.

  These take identical values in every source, so any 60 fps video with a 1- or 2-frame contact
  offset lands exactly on a training cut point. This is the trap the cast exists for, and real
  app input will hit it.
- **No value is a 1-ulp neighbour** of a threshold. The risk is entirely values that round
  **onto** one.
- "Within 1e-6" (absolute) is smaller than "exact" for ms features: at 216–367 ms a float32 ulp
  is 1.5–3e-5, so a value that rounds onto a threshold can be more than 1e-6 from it.

### Model file and timing
- `shared/model_v1b_d.json`: **143,091 B** (20,272 B gzipped), 200 trees (155 with 7 nodes, 45
  with 5). `base_score` `"[3.0196078E0]"`. 555 splits on 29 of the 46 inputs, all with
  `default_left` 0. SHA-256 `bcda58e4…6009d`.
- Time per row (Apple M4; CP1 L3 targets: classifier < 10 ms, SHAP < 50 ms):

| | raw score | TreeSHAP | evaluate (all + checks) |
|---|---|---|---|
| shipped file, Dart VM (`booster_test.dart`) | 0.0011 ms | 0.056 ms | 0.055 ms |
| shipped-shape booster, Dart VM | 0.0015 ms | 0.049 ms | 0.054 ms |
| shipped-shape booster, dart2js -O2 on V8 (node 26.5) | 0.0024 ms | 0.088 ms | 0.095 ms |

- `flutter test --platform chrome` can't run this suite: `flutter_test_config.dart` reads assets
  with `dart:io`. Its DDC build is a debug compiler anyway. The JS number above is the
  production compiler on Chrome's engine (V8), not a measurement inside Chrome itself.

### Findings on the way (all handled, none changes a reported result)
1. **xgboost refuses, rather than evaluates, an input that is ±inf in float32** ("Input data
   contains `inf` or a value too large"). Dart refuses it too (`ModelError`). `featureRow` gives
   finite or NaN values, so the app never meets this; the goldens pin it.
2. **Thresholds must be rounded to float32 as well as inputs.** The JSON prints float32's
   shortest decimal (`0.5408456`). Parsed as a double, that is not the float32 value, so a
   double-parsed threshold flips branches as a double input does. Dart stores conditions in a
   `Float32List`. A first version of `make_reference.py`'s check walk forgot this; its own
   assertion caught it.
3. `base_score` is a bracketed one-element vector in xgboost 3.x. Dart parses it and refuses
   more than one value.
4. Every leaf's `base_weights` equals its `split_conditions` in this file. Neither evaluation nor
   TreeSHAP reads `base_weights`.

## Verdict
**Yes.**
- The Dart evaluator reproduces xgboost 3.2.0 exactly on every golden and every real stored row
  of all three landmark sources:
  - the same leaf in every tree;
  - a bit-equal raw score;
  - attributions within 1.6e-7 (tolerance 1e-5);
  - additivity within 2.6e-6.
- It takes about 0.1 ms per row in a JavaScript engine, roughly 100× inside the CP1 L3 budgets.
  No ONNX runtime and no new dependency.
- The float32 cast is not a formality: without it, 11 of 54 two-view trials on the app's own GPU
  landmarks would take a different branch somewhere, mostly through the frame-quantized contact
  offset.

**Not shown here / still open:**
- The app doesn't use any of this yet. The provider swap is a later session, and
  `pubspec.yaml` doesn't bundle the model yet.
- The browser timing is V8 via node, not Chrome itself.
- Whether the OpenCap terms permit redistributing a model whose thresholds are derived from
  participants' kinematics is an **open owner item** (D-022 c).
- The model's performance is unchanged from the v1b CV estimate (MAE 1.07 ± 0.05 on GPU,
  p = 0.065 vs the training mean on CPU). This spike measures parity, not accuracy.
