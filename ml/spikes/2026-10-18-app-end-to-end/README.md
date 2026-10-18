# 2026-10-18 The deployed app, end to end (D-027): parity with the offline chain, and NFRs

L3 evidence, **on this machine only**: Apple M4, macOS 26.6.2, Google Chrome 155.0.8059.80
(headed), GPU delegate. Other devices, GPUs and browsers are untested.

## Questions
1. Does the deployed app, driven through its real UI on the release build, reproduce the
   offline chain on every OpenCap trial? The offline chain is browser-GPU landmarks → the
   app's sync → the port → model v1c D, `processed/model_parity_v1c/browser_gpu.json.gz`.
2. Does a real two-view run meet NFR3, NFR4 and NFR6, and do NFR1 and the no-storage rule
   hold during real runs?

## Method
```
cd app
OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true
PLAYWRIGHT_MODULE=~/node_modules/playwright/index.mjs node tool/e2e_parity.mjs --control   # e2e_control.json
PLAYWRIGHT_MODULE=... node tool/e2e_parity.mjs                                             # e2e_results.json
PLAYWRIGHT_MODULE=... node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 10            # nfr_runs.json
tool/build_web.sh && PLAYWRIGHT_MODULE=... node tool/network_audit.mjs                     # the audited build
```

### The UI flow
For every trial, a fresh browser context runs the real UI flow:
1. New screening, then Two-view, then the side camera's side from
   `data/manifests/opencap_cameras.csv`.
2. The frontal camera (`best_frontal_cam`) and the lateral camera (`most_sagittal_cam`)
   are uploaded as **separate files** through the file chooser. These are the lossless VP9
   transcodes from `interim/browser_clips/` (D-019).
3. Run screening.

The same frontal clip is then run as **single view** in another fresh context.

### Reading the result
- The result is read from `window.__aclE2E`.
  - The hook is compiled in only with `--dart-define=ACLSCREEN_E2E=true`, a
    `const bool.fromEnvironment`; dart2js removes it otherwise.
  - `tool/build_web.sh` fails if `__aclE2E` appears in a build made without the define:
    0 hits in `build/web/main.dart.js`, 1 in `build/web_e2e`.
- **The harness therefore runs on a release-mode build that differs from the audited one
  by that one constant.** The network audit runs on the audited build.

### Compared with the reference (never adjusted)
- **Included trials:**
  - the estimate (raw and clipped) within 1e-6;
  - the checklist items exactly (MISSING = MISSING);
  - the 46-column feature row within 1e-6;
  - the leaf reached in every tree;
  - the model SHA-256.
- **Excluded trials:** "unable to assess" with the exclusion's reason code
  (`exclusions.csv`, stage `features_v1c_gpu`).
- **Sync-unresolved trials:** "unable to assess" with the reason in the v1c spike's
  `sync_lags.csv` (browser_gpu).
- **Single view:** "checklist only", no estimate, items equal to the single_view row.
- **First differing stage:** a mismatch is located at the first stage that differs, in the
  order pose landmarks (bit-exact against `interim/browser_landmarks/gpu/`), sync lag,
  feature row, items, leaves, estimate.

### Not independent: the sync stage
The reference lags come from the app's own Dart `estimateLag` (D-026 a). At the sync stage
this checks "UI = offline Dart chain", not "sync = truth". There is no blind test of the
sync yet (D-024 B).

### Positive control
`subject10_DJ1` was run on the **CPU** delegate (`?delegate=cpu`) against the GPU reference.
The harness must flag it.

### NFR runs
- **Trial:** `subject7_DJAsym3`, the included two-view trial closest to a 3 s clip at 60 fps
  (exactly 180 frames).
- **Runs:** 10, each in a fresh context.
- **End-to-end time:** wall clock from the Run click to the hook's final state, plus the
  pipeline's own stage timings.
- **Longest main-thread task:** from a `PerformanceObserver({type: 'longtask'})` injected
  before the app loads. The worker's tasks are not main-thread tasks.
- **Memory, sampled every 100 ms:**
  - peak JS heap of the page, from CDP `Performance.getMetrics` `JSHeapUsedSize`;
  - peak RSS of all renderer processes (`ps`), an upper bound that includes the pose
    worker, its wasm memory and everything else in the renderer. GPU-process memory is not
    counted.

## Numbers

### Positive control (`e2e_control.json`)
The CPU run against the GPU reference **was detected**, with the first stage
`pose (frontal)`:
- max |Δ| 0.225 on the frontal landmarks;
- 0.426 on the lateral landmarks;
- 26 feature columns differ.

The harness is not blind.

### Parity (`e2e_results.json`)
**The deployed app reproduces the offline chain on 54 / 54 trials** (two-view and single
view both equal for every trial).

| Two-view outcome in the app | Trials |
|---|---|
| inconclusive (estimate shown) | 38 |
| below the cut-off (5) (estimate shown) | 8 |
| unable to assess: `SYNC_LAGS_DISAGREE` | 4 |
| unable to assess: `SYNC_TOO_FEW_TRACKS` | 2 |
| unable to assess: `LANDING_GAP_GT_3` | 2 |

- **Included trials:** 46. Each one reproduces its leaves, its feature row (1e-6), its
  items exactly and its estimate (1e-6). These are the 46 rows of v1c's GPU evaluation.
- **The 8 refused trials** match the offline outcome:
  - the 6 sync-unresolved trials of the v1c GPU run;
  - subject2_DJ3 and subject2_DJAsym4, `LANDING_GAP_GT_3` after alignment.
- **Single view:** 54 / 54 show "checklist only", with no estimate, and items equal to the
  single_view row.
- **Pose landmarks:** bit-identical to the stored GPU run, for both cameras of every trial.
  The UI flow (two clips decoded in turn in one tab, each in a fresh worker) gives exactly
  the landmarks of the parity harness's one-clip-per-page runs.
- **Every run:**
  - the GPU delegate (no fallback);
  - 0 external requests;
  - 0 page errors;
  - empty storage (no IndexedDB database, Cache Storage entry, localStorage /
    sessionStorage key or cookie).

What the first full run found:
- **Harness bug (fixed):** it compared lateral frames that the sync lag moves off the
  frontal axis. Those frames are, by design, not published.
- **App change:** a refused result carried no trace, so the harness couldn't check the
  sync lag of the two `LANDING_GAP_GT_3` trials. Refused results now carry the sync lag
  and the items.
- The table above is the rerun of all 54 trials on that final build.

### NFRs (`nfr_runs.json`; 10 runs, median [IQR], max)
| NFR | Target | Measured | Met |
|---|---|---|---|
| NFR3 end-to-end, two-view, 3 s at 60 fps | < 15 s | wall **8.3 s** [8.2–8.7], max 9.1; pipeline stages 8.0 s [8.0–8.5] | yes |
| NFR4 longest main-thread task | < 100 ms | **71 ms** [67.5–76.8], max 84 (2 long tasks per run) | yes |
| NFR6 peak JS heap | < 1.5 GB | page **44 MiB** [43.5–44.4]; renderer RSS upper bound 905 MiB [892–942], max 1019 | yes |
| NFR1 external requests | 0 | 0 in all 10 runs, all 108 parity runs, and the audit | yes |

- **Where the time goes** (median ms): pose 7,961 (two clips × 180 frames, in turn), events
  (preprocess + sync) 56, kinematics 21, score 1, explain 0, validate 0. Pose is 99 % of
  the time.
- **No stage blocks the main thread for 100 ms.**
  - The pipeline yields between stages.
  - Pose runs in the worker.
  - Each run's two long tasks peak at 84 ms. They are not attributed to a stage here.

### Network and storage audit (release build, `network_audit.mjs`)
- **PASS:** 0 external requests, with the GPU delegate.
- **The session covered:**
  - every route;
  - demo A, the report, the PDF download and print, Runtime details;
  - a real clip through the pose worker;
  - **a real two-view upload through the capture page and the real pipeline** (two test
    patterns, so the NO_POSE failure card);
  - demo C.
- **Storage after the session:** IndexedDB 0, Cache Storage 0, localStorage 0,
  sessionStorage 0, OPFS 0, cookies 0.

### Per trial
| Trial | Side | Two-view (app) | Lag | Estimate | Two-view = offline | Single view = offline |
|---|---|---|---|---|---|---|
| subject10_DJ1 | right | inconclusive | 0 | 2.199 | yes | yes |
| subject10_DJ2 | right | inconclusive | -4 | 3.041 | yes | yes |
| subject10_DJ3 | right | belowCutoff | -4 | 1.989 | yes | yes |
| subject10_DJAsym1 | right | inconclusive | 2 | 3.753 | yes | yes |
| subject10_DJAsym2 | right | inconclusive | 6 | 3.028 | yes | yes |
| subject10_DJAsym3 | right | inconclusive | -4 | 3.948 | yes | yes |
| subject11_DJ1 | right | inconclusive | 10 | 2.164 | yes | yes |
| subject11_DJ4 | right | belowCutoff | -1 | 1.528 | yes | yes |
| subject11_DJ5 | right | unableToAssess `SYNC_LAGS_DISAGREE` |  |  | yes | yes |
| subject11_DJAsym3 | right | inconclusive | 9 | 2.801 | yes | yes |
| subject11_DJAsym4 | right | inconclusive | 10 | 2.464 | yes | yes |
| subject11_DJAsym5 | right | inconclusive | -3 | 2.695 | yes | yes |
| subject2_DJ1 | right | inconclusive | 2 | 2.097 | yes | yes |
| subject2_DJ2 | right | unableToAssess `SYNC_TOO_FEW_TRACKS` |  |  | yes | yes |
| subject2_DJ3 | right | unableToAssess `LANDING_GAP_GT_3` | 3 |  | yes | yes |
| subject2_DJAsym1 | right | inconclusive | 3 | 3.722 | yes | yes |
| subject2_DJAsym4 | right | unableToAssess `LANDING_GAP_GT_3` | 2 |  | yes | yes |
| subject2_DJAsym5 | right | unableToAssess `SYNC_LAGS_DISAGREE` |  |  | yes | yes |
| subject3_DJ1 | right | inconclusive | 0 | 3.480 | yes | yes |
| subject3_DJ2 | right | inconclusive | 0 | 3.750 | yes | yes |
| subject3_DJ4 | right | inconclusive | -1 | 3.521 | yes | yes |
| subject3_DJAsym1 | right | inconclusive | 6 | 3.834 | yes | yes |
| subject3_DJAsym2 | right | inconclusive | 7 | 2.782 | yes | yes |
| subject3_DJAsym4 | right | inconclusive | 0 | 3.221 | yes | yes |
| subject4_DJ1 | right | inconclusive | 0 | 2.388 | yes | yes |
| subject4_DJ2 | right | inconclusive | 9 | 2.894 | yes | yes |
| subject4_DJ3 | right | inconclusive | 1 | 2.758 | yes | yes |
| subject4_DJAsym1 | right | inconclusive | -1 | 2.610 | yes | yes |
| subject4_DJAsym2 | right | inconclusive | 4 | 3.394 | yes | yes |
| subject4_DJAsym3 | right | inconclusive | -10 | 2.554 | yes | yes |
| subject5_DJ1 | right | inconclusive | 3 | 4.721 | yes | yes |
| subject5_DJ2 | right | inconclusive | 9 | 5.584 | yes | yes |
| subject5_DJ3 | right | inconclusive | 6 | 5.256 | yes | yes |
| subject5_DJAsym1 | right | inconclusive | -8 | 3.835 | yes | yes |
| subject5_DJAsym2 | right | inconclusive | 7 | 5.241 | yes | yes |
| subject5_DJAsym3 | right | inconclusive | -5 | 4.052 | yes | yes |
| subject7_DJ2 | left | inconclusive | 2 | 2.660 | yes | yes |
| subject7_DJ3 | left | inconclusive | 3 | 2.290 | yes | yes |
| subject7_DJ4 | left | inconclusive | 4 | 2.263 | yes | yes |
| subject7_DJAsym1 | left | belowCutoff | 2 | 1.818 | yes | yes |
| subject7_DJAsym2 | left | belowCutoff | 3 | 1.841 | yes | yes |
| subject7_DJAsym3 | left | inconclusive | 4 | 2.295 | yes | yes |
| subject8_DJ1 | right | belowCutoff | 0 | 1.918 | yes | yes |
| subject8_DJ2 | right | belowCutoff | 0 | 2.035 | yes | yes |
| subject8_DJ3 | right | belowCutoff | 5 | 2.023 | yes | yes |
| subject8_DJAsym1 | right | belowCutoff | 6 | 1.946 | yes | yes |
| subject8_DJAsym2 | right | unableToAssess `SYNC_LAGS_DISAGREE` |  |  | yes | yes |
| subject8_DJAsym3 | right | unableToAssess `SYNC_LAGS_DISAGREE` |  |  | yes | yes |
| subject9_DJ1 | right | unableToAssess `SYNC_TOO_FEW_TRACKS` |  |  | yes | yes |
| subject9_DJ2 | right | inconclusive | -9 | 3.748 | yes | yes |
| subject9_DJ3 | right | inconclusive | -1 | 2.303 | yes | yes |
| subject9_DJAsym1 | right | inconclusive | -10 | 3.517 | yes | yes |
| subject9_DJAsym2 | right | inconclusive | 3 | 4.021 | yes | yes |
| subject9_DJAsym3 | right | inconclusive | -7 | 3.555 | yes | yes |

## Verdict
1. **Yes.** Driven through its real UI on a release-mode build, the deployed app reproduces
   the offline chain on all 54 OpenCap trials. That covers:
   - every estimate within 1e-6, and every checklist item and refusal reason exactly;
   - single view, on every trial.

   The sync stage is checked against the app's own offline lags, not an independent truth.
2. **On this machine, every NFR measured here is met.** The margins:
   - NFR3: 8.3 s against 15 s;
   - NFR4: 84 ms worst against 100 ms. This is the tightest margin; a slower machine could
     exceed it;
   - NFR6: about 0.9–1.0 GB of renderer RSS against 1.5 GB, an upper bound. The page heap
     alone is about 44 MiB.
   - NFR1: 0 external requests. Nothing is stored.

**Limits:**
- One Apple M4, Chrome only, GPU delegate only.
- The clips are lossless transcodes of OpenCap, not phone recordings.
- No blind sync test.
- Other devices are a later L3 run.
