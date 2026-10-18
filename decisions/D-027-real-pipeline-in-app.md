# D-027 Real pipeline in the app: composition, failure mapping, demo trials

- **ID:** D-027
- **Date:** 2026-10-18
- **Status:** PROPOSED (owner decision 2026-10-18; SV sign-off pending)

Recorded before any of the app session's code changes (the provider swap that D-021, D-022
and D-026 defer to "the app session"). Model v1c is installed in the same session (D-026 d).

## What changed
1. **Composition.** Uploads run the real pipeline:
   - pose (D-019, D-020), then sync (D-023), features and checklist (D-021);
   - then model v1c and TreeSHAP (D-022, D-026), then the D-018 range.

   The built-in demo trials A–E stay on the mock pipeline. They are synthetic, labelled
   demo data, kept as the viva fallback. The mock **refuses any non-demo input** (it
   throws), so a recording can never reach it silently.

   `isDemo` is per run (`Provenance.isDemo`), not a property of the app. The "Demo data"
   pill shows only while a demo run or a demo result is on screen. Session rows and reports
   from demo runs say so.
2. **Views (D-018).**
   - Two-view gives the estimate, its range and the checklist.
   - Single view gives the checklist only, with no estimate.
   - A two-view run whose two_view row fails is **unable to assess**. It never falls back
     to its single_view row.
   - **Webcam recording is turned off in the real app** (owner choice, 2026-10-18), with
     the reason shown and "record with the camera app at 60 fps, then upload".
     - Chrome's MediaRecorder writes WebM, or a fragmented MP4 (`moof`, empty sample
       tables), at a variable frame rate.
     - The decoder accepts only MP4/MOV with whole-frame timing (D-019 b):
       `UNSUPPORTED_CONTAINER` / `UNSUPPORTED_TIMING`.
     - A working webcam needs a new demuxer and a variable-frame-rate rule: a decision and
       session of its own.
3. **Failures.** Every reason code maps to an existing failure surface, with the reason and
   plain-language tips (table below).
   - **An unassessable recording** gives `PipelineFailed(result)`, which shows the failure
     card with the reason code.
   - **A fault in the app** (model file, pose worker) gives `PipelineFailed(error)`, which
     shows the Processing system-error callout.
   - **There is no fallback to the mock, ever.**
   - **A trial excluded by the D-014 §7 inclusion rule is unable to assess**, because v1c's
     evaluation rows exclude it. Scoring it would show an estimate on rows the model was
     never evaluated on.
4. **No arithmetic in the UI.** Every number shown comes from the pipeline result: estimate,
   range, state, items, attributions, angles, event frames, timings. An adapter maps the
   port's outputs into `ScreeningResult`.
   - Where a domain type can't represent them, the type is widened; nothing is approximated.
   - Two such cases: the 46 model columns vs `FeatureId`, and a leg without IC (D-021 #8).
5. **Delegate (D-020 addendum, D-026 c).** Pose runs on GPU, with the CPU fallback. The
   delegate that ran selects the limits and the checklist bias. If the two clips of one
   trial ran on different delegates, the CPU limits apply.
6. **Privacy (non-negotiables 1 and 3).**
   - Frames are closed one by one as they are decoded (D-019).
   - The run drops its reference to the File once pose is done.
   - Nothing is written to IndexedDB, Cache Storage, localStorage, sessionStorage, OPFS or
     cookies. An audit checks this after a real run.
7. **Eval JSON.** `shared/model_v1_eval.json` is the spike's `model_v1c_eval.json` plus row
   counts:
   - `rows` per block;
   - `maeD` / `maeA0` / `rows` in `significance`: the CPU-feature numbers that the p-value
     was measured with.

   This lets the app state "46 trials on GPU (the delegate this app uses); 1.03 vs 1.16 on
   the 48 CPU trials, p = 0.035" without a literal. `model_eval_parity_test` checks each new
   field against its README (owner choice, 2026-10-18).
8. **Test hook.**
   - The end-to-end parity harness reads results through `window.__aclE2E`, compiled in only
     with `--dart-define=ACLSCREEN_E2E=true` (a `const bool.fromEnvironment`). dart2js
     removes it otherwise.
   - `tool/build_web.sh` fails if the string appears in a build made without the define.
   - The network audit runs on that build.
   - The harness runs on a release-mode build that differs from it by that one constant.

### Failure reasons and where they show
| Code | Stage | Surface |
|---|---|---|
| validation codes (format, length, resolution, frame rate, missing side view or side, frame-rate / orientation mismatch, HEVC / AV1) | validate | existing blocking errors (capture page, Processing callout) |
| `UNSUPPORTED_CODEC`, `UNSUPPORTED_CONTAINER`, `UNSUPPORTED_TIMING`, `ROTATION_MISMATCH` | pose | failure card "This video can't be read" |
| `DROPPED_FRAME`, `UNEXPECTED_FRAME`, `DECODE_ERROR` | pose | failure card "The video couldn't be read frame by frame" |
| `NO_POSE` | pose | failure card "No person was found" |
| `MODEL_LOAD`, `WORKER_ERROR`, `ModelError` | pose / score | Processing system-error callout (no result) |
| `SYNC_TOO_FEW_TRACKS`, `SYNC_LAGS_DISAGREE`, `SYNC_FPS_MISMATCH` | events | failure card "The two clips couldn't be lined up" (D-023 d tips) |
| `LANDING_SYNC_NO_OVERLAP` | kinematics | the same card: the side clip doesn't cover the landing |
| `NO_EVENTS`, `DEGENERATE_LANDING_WINDOW` | events | existing "no landing found" card |
| `LANDING_GAP_GT_3`, `LANDING_GAP_AT_EDGE`, `LANDING_RUN_LE_PADLEN` | kinematics | existing low-confidence card (the port's gaps as spans) |
| `DEGENERATE_GEOMETRY` | kinematics | failure card "The body landmarks couldn't be measured" |

Per-foot `NO_DESCENT` / `NO_IC` / `NO_KFMAX_IN_WINDOW` are not failures. The trial continues
with the other foot (D-021 #8), and fails only as `NO_EVENTS` when no foot has events.

## Why
- **Train/serve parity (D-007, D-026).** The model's agreement figures hold only for rows
  produced as in training. The parity-tested port is the only numeric path from landmarks
  to the estimate. `app/lib/domain`'s gate, events and features differ from it in 23 ways
  (D-021).
- **Report the result, don't dress it up (rule 8).** This means refusing what training
  excluded, and never showing synthetic numbers for a real recording.
- **Demo trials stay** so the viva can show every state without a recording. They stay
  labelled.

## What it invalidates
- app/README: "Uploads … then a synthetic movement is analysed", and the global "Demo data"
  pill.
- D-021's "app/lib/domain stays mock-only until the swap", for the widened types
  (attributions, landing events, quality report, provenance).
- The webcam capture path as a source of real results (until a later decision).

## Thesis sections to update
- Ch3 §3.2.1 and the UI design: failure states and webcam.
- Ch4: implementation (composition, adapter) and end-to-end verification (the parity
  harness on all 54 trials; NFR3, NFR4, NFR6 and NFR1 on one machine).
- Ch5 limitations: one machine and GPU; the sync is not independently tested by the
  end-to-end check (its reference lags are the app's own); webcam off.

## SV sign-off date

## Outcome (2026-10-18, after the run; `ml/spikes/2026-10-18-app-end-to-end/`)
- **The deployed app reproduces the offline chain on 54 / 54 trials** (real UI, release-mode
  e2e build, Chrome 155 on Apple M4, GPU):
  - 46 estimates within 1e-6, with identical leaves and checklist items;
  - 8 refusals with the offline reason codes (6 sync-unresolved, 2 `LANDING_GAP_GT_3`);
  - single view: checklist only on all 54.
  - The CPU positive control was caught at the pose stage.
- **NFRs on this machine (10 runs, median):**
  - end to end 8.3 s (NFR3 < 15 s);
  - longest main-thread task 71 ms, max 84 (NFR4 < 100 ms);
  - page JS heap 44 MiB, renderer RSS 0.9 GB upper bound (NFR6 < 1.5 GB);
  - 0 external requests and empty storage.
- The sync stage was checked against the app's own offline lags, not an independent truth.
  Status stays PROPOSED.
