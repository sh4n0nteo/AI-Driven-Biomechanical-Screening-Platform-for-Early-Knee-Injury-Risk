# 2026-10-15 Model v1b: the frozen v1 protocol on browser-CPU landmarks

## Question
The app runs PoseLandmarker in the browser (WASM CPU, D-019). Its landmarks differ
systematically from the Python extraction model v1 was trained on: 0.66 px median and 3.4 px
p95, and a checklist item changes in 14 of 54 two-view trials (P6). Pre-registered in D-020:
1. What would shipping v1 as is cost?
2. Retrained on the landmarks the app actually produces, with nothing else changed, does
   browser-native D still beat the training mean?
3. What range will the app show?

## Commit order (the evidence)
| Commit | Content |
|---|---|
| `c97cea8` | D-020 (owner decision), before any v1b matrix, run or result |
| `c9efe94` | Landmark-source parameter; the v1 matrices rebuild byte for byte |
| `aa5fad7` | Browser JSON → raw schema (`aclscreen.pose.browser`), v1 reproduction gate, analysis (a) code |
| this commit | v1b matrices, analyses (a) and (b), browser-engine runs, verdict |

## Method
```
cd ml
.venv/bin/pytest tests/test_v1b.py tests/test_browser.py                  # byte-identical v1 matrices, v1 gate
.venv/bin/python spikes/2026-10-15-model-v1b-browser/reproduce_v1.py       # gate: v1 outputs byte for byte
.venv/bin/python spikes/2026-10-15-model-v1b-browser/convert_browser.py    # browser JSON -> raw parquets
.venv/bin/python spikes/2026-10-15-model-v1/build_features.py --source browser_cpu
.venv/bin/python spikes/2026-10-15-model-v1b-browser/run_mismatch.py       # (a)
.venv/bin/python spikes/2026-10-15-model-v1/run_models.py --source browser_cpu   # (b)
.venv/bin/python spikes/2026-10-15-model-v1b-browser/engines.py            # GPU / engine runs
```
- **Landmarks:** `interim/browser_landmarks/cpu`, from P6: Chrome 155, Apple M4,
  tasks-vision 1.1.0, CPU delegate, lossless copies of the 108 OpenCap clips. Converted value
  for value into the raw parquet schema. Frame indices are checked identical to Python's in all
  108 clips.
- **Same code:** the matrix comes from the same `build_features.py` with `--source browser_cpu`.
  Checklist and inclusion are recomputed with the labels spike's own `baseline_scores()`
  (`baseline_scores_browser_cpu.csv`). The ladder, configs, partitions and metrics are the v1
  scripts' own (D-017), run with `--source`.
- **Gate before anything new ran:** both v1 matrices rebuild byte for byte, and `run_models.py`
  reproduces `results.csv`, `paired.csv`, `shap_main.csv`, `shap_pairs.csv`, `shap_items.csv`
  and `permutation.json` byte for byte, including all 200 permutations
  (`tests/test_v1b.py`, `reproduce_v1.py`).
- **(a) cost of the mismatch:** the D-017 ladder trained on Python features of the training
  subjects and evaluated on browser features of the test subjects, on the same 20 partitions.
  The primary rows are those included on browser landmarks; the secondary rows are those
  included under both sources. The cross-source fold loop equals `cv.evaluate` exactly when
  both sources are the same frame (test).
- **(b) browser-native v1b:** the full ladder, the 200-permutation test, SHAP, the variant split
  and single view, all on browser features.

## Numbers

### Inputs: v1 → v1b matrices
| | v1 (Python) | v1b (browser CPU) |
|---|---|---|
| two_view rows included | 50 | **51** |
| single_view rows included | 54 | 54 |
| constant columns, two_view | items 5, 10, 13, 14, n_measured | items **4**, 5, 13, 14, n_measured |
| feature-matrix exclusions | none | none |

**Inclusion changes (all of them):** one, two_view only. **Subject 2 DJ3**: Python
`LANDING_GAP_GT_3` (excluded), browser included. Single view: none. The two_view partitions
stay the v1 ones (subject-level, drawn once), so subject 2 now has 3 two-view trials.

### Baselines (v1b), mean ± SD over 20 repeats
| View | Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] | ≥ 5: TP / FP, κ |
|---|---|---|---|---|---|---|
| two_view | A0 training mean | 1.15 ± 0.01 | 1.34 ± 0.01 | −0.04 ± 0.02 | −0.00 [−2.65, +2.65] | 0 / 0, 0 |
| two_view | A checklist | 2.65 ± 0.00 | 3.16 ± 0.00 | 0.16 ± 0.00 | +2.57 [−1.07, +6.21] | 4 / 29, 0.05 |
| two_view | A′ checklist + bias | 1.62 ± 0.08 | 1.93 ± 0.09 | 0.33 ± 0.02 | +0.03 [−3.79, +3.86] | 3 / 5.9, 0.35 |
| single_view | A0 | 1.11 ± 0.01 | 1.31 ± 0.01 | −0.04 ± 0.01 | −0.00 [−2.59, +2.59] | 0 / 0, 0 |
| single_view | A | 1.26 ± 0.00 | 1.69 ± 0.00 | 0.13 ± 0.00 | −0.22 [−3.53, +3.09] | 2 / 5, 0.25 |
| single_view | A′ | 1.35 ± 0.05 | 1.75 ± 0.05 | 0.11 ± 0.02 | +0.00 [−3.47, +3.47] | 1.7 / 4.85, 0.21 |

5 trials are positive at ≥ 5 in both included sets, the same 5 as in v1 (subject 2 DJ3 is
not one of them), so the ≥ 5 columns are descriptive only (D-015).

### Ladder, two_view
v1b (browser-native), mean ± SD over 20 repeats:
| Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] |
|---|---|---|---|---|
| A0 training mean | 1.15 ± 0.01 | 1.34 ± 0.01 | −0.04 ± 0.02 | −0.00 [−2.65, +2.65] |
| A checklist | 2.65 ± 0.00 | 3.16 ± 0.00 | 0.16 ± 0.00 | +2.57 [−1.07, +6.21] |
| A′ checklist + bias | 1.62 ± 0.08 | 1.93 ± 0.09 | 0.33 ± 0.02 | +0.03 [−3.79, +3.86] |
| B ridge | 1.42 ± 0.12 | 1.82 ± 0.15 | 0.24 ± 0.13 | +0.02 [−3.51, +3.56] |
| C XGB depth 1 | 1.05 ± 0.06 | 1.28 ± 0.08 | 0.24 ± 0.11 | −0.11 [−2.63, +2.40] |
| D XGB depth 2 (primary) | 1.07 ± 0.06 | 1.30 ± 0.07 | 0.22 ± 0.10 | −0.14 [−2.70, +2.42] |
| E XGB depth 3 | 1.07 ± 0.06 | 1.30 ± 0.07 | 0.22 ± 0.09 | −0.13 [−2.68, +2.42] |

**v1 vs v1b side by side (two_view):**
| | v1: Python → Python | (a) v1 as shipped: Python → browser | **v1b: browser → browser** |
|---|---|---|---|
| D MAE | 1.01 ± 0.05 | 1.03 ± 0.05 | **1.07 ± 0.06** |
| D RMSE | 1.23 ± 0.08 | 1.23 ± 0.07 | 1.30 ± 0.07 |
| D ICC(2,1) | 0.30 ± 0.08 | 0.32 ± 0.07 | **0.22 ± 0.10** |
| D BA bias [95 % LoA] | −0.05 [−2.47, +2.38] | −0.03 [−2.47, +2.41] | **−0.14 [−2.70, +2.42]** |
| D vs A0 (MAE diff; D wins) | −0.13 ± 0.06; 20 / 20 | −0.13 ± 0.06; 20 / 20 | **−0.08 ± 0.06; 19 / 20** |
| D vs A′ (MAE diff; D wins) | −0.74 ± 0.08; 20 / 20 | −0.60 ± 0.08; 20 / 20 | −0.54 ± 0.06; 20 / 20 |
| permutation p (200, subject level) | 0.015 | – | **0.065** |
| D at ≥ 5 (TP / FP / FN) | 0 / 0 / 5 | 0 / 0 / 5 | 0 / 0 / 5 |

**Binary read-out at ≥ 5 (v1b, descriptive only, 5 positive trials, 3 from subject 5):**
| Model | TP / FP / FN | Sensitivity | Specificity | κ |
|---|---|---|---|---|
| A | 4 / 29 / 1 | 0.80 | 0.37 | 0.05 |
| A′ | 3 / 5.9 / 2 | 0.60 | 0.87 | 0.35 |
| B | 1.55 / 4.1 / 3.45 | 0.31 ± 0.23 | 0.91 ± 0.04 | 0.19 ± 0.16 |
| C, D, E | 0 / 0 / 5 in every repeat | 0 | 1 | 0 |

### (a) Cost of shipping v1 as is (`mismatch_results.csv`, `mismatch_paired.csv`)
v1 trained on Python features, tested on browser features of the held-out subjects.
| two_view | browser_included (51 rows, primary) | both_included (50 rows) | v1 on Python (reference) |
|---|---|---|---|
| A0 MAE | 1.16 ± 0.02 | 1.14 ± 0.02 | 1.14 ± 0.02 |
| A′ MAE | 1.62 ± 0.08 | 1.65 ± 0.09 | 1.75 ± 0.08 |
| B MAE | 1.51 ± 0.14 | 1.52 ± 0.14 | 1.49 ± 0.15 |
| C MAE | 1.02 ± 0.04 | 1.02 ± 0.04 | 1.01 ± 0.04 |
| **D MAE** | **1.03 ± 0.05** | 1.02 ± 0.05 | 1.01 ± 0.05 |
| D ICC(2,1) | 0.32 ± 0.07 | 0.29 ± 0.07 | 0.30 ± 0.08 |
| D BA [95 % LoA] | −0.03 [−2.47, +2.41] | −0.05 [−2.50, +2.39] | −0.05 [−2.47, +2.38] |
| D vs A0 | −0.13 ± 0.06, 20 / 20 | −0.12 ± 0.06, 20 / 20 | −0.13 ± 0.06, 20 / 20 |

| single_view | browser rows (54; identical in both row sets) | v1 on Python |
|---|---|---|
| D MAE | 1.12 ± 0.07 | 1.11 ± 0.09 |
| D vs A0 | +0.01 ± 0.07, D wins 9 / 20 | +0.00 ± 0.09, 10 / 20 |

The checklist baselines (A, A′) change because their input is the browser checklist: A′ is
better on browser landmarks (1.62 vs 1.75), which is P6's 14 trials with changed items at work.

### Permutation test for D (v1b, `permutation.json`)
200 subject-level permutations, as v1. True mean MAE **1.074**; null 1.29 ± 0.14 (5th
percentile 1.057). **p = 0.065** (12 of 200 permutations at or below the true MAE). v1:
1.008, p = 0.015.

### Bilateral vs asymmetric (two_view, mean MAE / ICC over repeats)
| Model | v1 bilateral | v1b bilateral | v1 asymmetric | v1b asymmetric |
|---|---|---|---|---|
| A0 | 1.21 / −0.05 | 1.22 / −0.05 | 1.07 / −0.05 | 1.07 / −0.04 |
| A′ | 1.34 / 0.55 | 1.19 / 0.67 | 2.19 / −0.20 | 2.09 / −0.31 |
| D | **0.90 / 0.50** | **1.02 / 0.37** | 1.12 / −0.08 | 1.13 / −0.06 |

v1's gain in bilateral trials shrinks on browser landmarks (MAE 0.90 → 1.02, ICC 0.50 → 0.37).
Asymmetric trials stay at the training mean in both.

### SHAP for D, v1 vs v1b (`shap_main.csv`, `shap_pairs.csv`)
Additivity asserted on every fold of every repeat (1e-5).
| Rank | v1 main effect (mean \|SHAP\|) | v1b main effect |
|---|---|---|
| 1 | hip_flex_kfmax 0.41 | hip_flex_kfmax **0.31** |
| 2 | knee_flex_kfmax 0.15 | knee_flex_kfmax 0.19 |
| 3 | hip_flex_ic 0.11 | trunk_lateral_ic 0.14 |
| 4 | trunk_lateral_ic 0.10 | trunk_flex_ic 0.10 |
| 5 | knee_medial_offset_ic_asym 0.08 | hip_flex_ic 0.10 |
| 6 | trunk_flex_ic 0.07 | knee_medial_offset_ic_worse 0.08 |

The same features lead, with credit spread a little more evenly. Interaction pairs, v1b,
stable (top 5 in ≥ 50 % of repeats): `knee_flex_ic × hip_flex_kfmax` 0.022 (80 %) and
`hip_flex_kfmax × knee_medial_offset_ic_asym` 0.017 (70 %; v1's trial-variant artefact). v1 had
four stable pairs; the foot-rotation pair (v1's noise artefact) is no longer stable. As in v1,
every pair is small next to the main effect, and D − C = +0.02 ± 0.03 (D wins 5 / 20):
combinations add nothing.

### Single view
| Model | MAE | ICC(2,1) | Penalty vs two_view (MAE) |
|---|---|---|---|
| A0 | 1.11 ± 0.01 | −0.04 | (different rows) |
| A | 1.26 ± 0.00 | 0.13 | −1.39 |
| A′ | 1.35 ± 0.05 | 0.11 ± 0.02 | −0.27 |
| C | 1.17 ± 0.07 | −0.01 ± 0.13 | +0.12 |
| D | 1.18 ± 0.09 | −0.02 ± 0.14 | **+0.11** |

Single-view D is worse than the training mean: D vs A0 +0.07 ± 0.09, D wins 3 / 20 (v1: equal,
+0.00 ± 0.09). In 2 of the 20 repeats it estimates one trial at ≥ 5 that is below 5 (FP
0.1 ± 0.31). The app shows no single-view estimate (D-018), and this does not change that.

### GPU determinism and other browser engines (information only, D-020; `engines.json`)
Same release build as P6 and the same lossless clips, on the same Apple M4. Every run finished
every clip, with frame indices identical to Chrome CPU's.
| Comparison | Clips | Bit-identical clips | \|Δ\| px at 720 × 1280 (REQUIRED_LANDMARKS): median / p95 / max | ms/frame (median of clips) |
|---|---|---|---|---|
| Chrome GPU run 1 vs run 2 | 108 | **108** | 0 / 0 / 0 | 15.8 |
| Chrome GPU P6 vs run 1 | 108 | **108** | 0 / 0 / 0 | 16.2 |
| Chrome CPU vs Chrome GPU | 108 | 0 | 1.24 / 3.85 / 426 | – |
| **Chrome CPU vs WebKit CPU** | 108 | **0** | **0.74 / 3.60 / 461** | 74 |
| **Chrome CPU vs Firefox CPU** | 18 | **0** | **0.69 / 3.37 / 259** | 1865 |
| WebKit CPU vs Firefox CPU | 18 | 0 | 0.76 / 3.64 / 162 | – |

- **GPU is deterministic run to run** on this machine: three runs, all bit-identical. This
  doesn't speak to other GPUs or drivers, which this machine can't test.
- **WASM-CPU output depends on the browser engine.** Playwright's WebKit and Firefox, on the
  same machine with the same wasm, model and frames, differ from Chrome CPU by about as much as
  Chrome CPU differs from Python (0.66 / 3.4 px, P6). So "WASM-CPU" is not one fixed output:
  the engine's wasm compiler and SIMD/FMA lowering show up in the landmarks. A Safari or
  Firefox user's inputs are shifted from v1b's training inputs by a P6-sized amount. Analysis
  (a) measured what a shift of that size cost v1 (+0.02 MAE), but the engine shift itself was
  not run through the models.
- Firefox (Playwright build 151) runs the CPU delegate at about 1.9 s/frame, roughly 25× Chrome:
  about 5 minutes for a 3 s clip. That's why only 18 clips were run. The cause was not
  investigated.
- Limitations: Playwright WebKit is not Safari (different build and media stack); only an
  Apple M4 was available, so **x86 is untested**; the `browser` string in these JSON files reads
  "chrome …" for every engine, because `pose_parity.mjs` prefixes it (WebKit 26.5,
  Firefox 151.0).

## Verdict
**(1) What would shipping v1 as is cost? Almost nothing measurable.** Trained on Python
landmarks and fed browser-CPU landmarks, v1's D has MAE 1.03 ± 0.05 vs 1.01 ± 0.05 on Python
inputs. ICC is 0.32 vs 0.30, the limits of agreement are [−2.47, +2.41] vs [−2.47, +2.38], and
it beats the training mean by the same 0.13 ± 0.06 in 20 / 20 repeats. The checklist item
changes (14 / 54 trials) don't matter to D, because D gives the checklist almost no weight
(v1 SHAP). One trial (subject 2 DJ3) enters the two-view set.

**(2) Does browser-native D still beat the training mean? On MAE yes, by less, and no longer
significantly.** v1b D: MAE 1.07 ± 0.06 vs A0 1.15 ± 0.01, better by 0.08 ± 0.06 in 19 / 20
repeats. But the subject-level permutation test gives **p = 0.065**: 12 of 200 label
shuffles do as well, so at the conventional 0.05 level v1b's advantage over the training mean
can't be told apart from chance at the subject level. v1 had p = 0.015. ICC falls to
0.22 ± 0.10, and the bilateral-trial gain shrinks (MAE 0.90 → 1.02, ICC 0.50 → 0.37). It still
never estimates a two-view trial at ≥ 5, and combinations still add nothing (D ≈ C). In single
view it is worse than the training mean (+0.07, wins 3 / 20).
- **The model trained on browser landmarks does worse than v1 fed browser landmarks** (1.07 vs
  1.03). With 9 subjects that gap is about one SD of either estimate. This data can't tell
  whether browser landmarks carry less signal or whether it is resampling noise on the same
  9 people. It is reported, not explained.
- **As pre-committed in D-020, the app ships browser-native D (v1b) anyway:** it is the only
  model trained on what the app sees. The app's text must stop presenting the model as having
  beaten the training mean with statistical support. "Slightly lower average error than the
  training mean, not significant in the subject-level permutation test (p = 0.065)" is what
  this evaluation supports.

**(3) What range will the app show?** v1b D's 95 % limits are [−2.70, +2.42]
(estimate − reference). So the mocap-rule LESS value lies in **[estimate − 2.42,
estimate + 2.70]**, clipped to [0, 19]. With the cut-off at 5, D-018's states become:
- **below:** estimate < 2.30;
- **inconclusive:** 2.30 ≤ estimate < 7.42;
- **above:** estimate ≥ 7.42.

v1's inconclusive band was 2.62–7.38. v1b's out-of-fold two-view estimates (51 rows × 20
repeats = 1,020) range from 1.35 to 4.71:
- 229 (22 %) are below 2.30 and would show "below the cut-off";
- the other 791 would show "inconclusive";
- none would show "above the cut-off". Single view still shows the checklist only, with no estimate.

**What the 9 subjects allow (unchanged from v1, and weaker):** the claims and non-claims of
the v1 README stand, with "slightly better than the training mean (p = 0.015)" replaced by
"slightly lower MAE than the training mean, not significant (p = 0.065)" for the shipped
model.

**App:** whether `shared/model_v1_eval.json` now carries these numbers is recorded in
`eval_swap.md` here and in D-020. It is kept out of this file because the JSON pins this
README's SHA-256.
