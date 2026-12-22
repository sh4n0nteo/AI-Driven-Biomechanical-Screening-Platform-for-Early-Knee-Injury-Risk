# Decisions

The spec of record is the CP1 proposal (Aug 2026) plus this folder. Any deviation
from CP1 gets a file here **before** the code changes. A decision is PROPOSED until
the supervisor signs it off, then ACCEPTED (or REJECTED). Rejected files stay, so
the history is complete.

File name: `D-NNN-short-slug.md`. IDs are never reused.

## Template

```markdown
# D-NNN Title

- **ID:** D-NNN
- **Date:** YYYY-MM-DD
- **Status:** PROPOSED | ACCEPTED | REJECTED

## What changed
## Why
## What it invalidates
## Thesis sections to update
## SV sign-off date
(blank until signed off)
```

## Index

| ID | Title | Status |
|---|---|---|
| [D-001](D-001-label-source.md) | Label source | PROPOSED |
| [D-002](D-002-small-n-validation.md) | Validation at small n | PROPOSED |
| [D-003](D-003-stack-updates.md) | Stack updates | PROPOSED |
| [D-004](D-004-event-detection-algorithm.md) | Initial-contact detection algorithm | PROPOSED (verdict recorded 2026-10-14: impact detector) |
| [D-005](D-005-opencap-camera-configuration.md) | OpenCap camera configuration | PROPOSED |
| [D-006](D-006-shared-pipeline-config.md) | Shared pipeline config (Python + Dart) | PROPOSED |
| [D-007](D-007-dart-preprocessing-parity.md) | Dart preprocessing parity | PROPOSED |
| [D-008](D-008-reference-fppa-3d.md) | Reference FPPA/KASR in 3D on the anatomical frontal plane | PROPOSED |
| [D-009](D-009-per-view-gate.md) | Per-view quality gate | ACCEPTED (owner decision 2026-10-14; no SV sign-off) |
| [D-010](D-010-cp1-ic-operationalisation.md) | Operationalising CP1's initial-contact method | ACCEPTED (owner decision 2026-10-14; SV sign-off pending) |
| [D-011](D-011-video-clock-offset.md) | Per-trial video ↔ mocap clock offset (OpenCap dataset artefact) | ACCEPTED (owner decision 2026-10-14; SV sign-off pending) |
| [D-012](D-012-single-view-knee-world-landmarks.md) | Single-view knee flexion from BlazePose world landmarks | PROPOSED |
| [D-013](D-013-single-view-sagittal-at-ic.md) | Single view: sagittal angles at IC are "not measurable from one camera" | PROPOSED |
| [D-014](D-014-less-labels-operationalisation.md) | LESS labels and rule-based baseline: operationalisation | PROPOSED (owner decision 2026-10-14) |
| [D-015](D-015-target-and-label-name.md) | Modelling target and label name: continuous "mocap-rule LESS" | ACCEPTED (owner decision 2026-10-14; SV sign-off 2026-10-15) |
| [D-016](D-016-model-inputs.md) | Model inputs: BlazePose kinematics plus the video checklist's output | ACCEPTED (owner decision 2026-10-15; SV sign-off pending) |
| [D-017](D-017-model-ladder-and-validation.md) | Model ladder, fixed configurations and validation (pre-registered) | ACCEPTED (owner decision 2026-10-15; SV sign-off pending) |
| [D-018](D-018-score-range-not-verdict.md) | App shows an estimated lab-referenced LESS score range, not a binary risk verdict | PROPOSED (SV sign-off pending, asked 2026-10-15) |
| [D-019](D-019-browser-pose-runtime.md) | Browser pose runtime: frame access, timestamps, delegate, vendoring | PROPOSED |
| [D-020](D-020-model-v1b-browser-landmarks.md) | Model v1b: the frozen v1 protocol on browser-CPU landmarks | ACCEPTED (owner decision 2026-10-15; SV sign-off pending) |
| [D-021](D-021-real-pipeline-ports-python.md) | The real pipeline ports the Python training path; app/lib/domain stays mock-only until the swap | PROPOSED |
| [D-022](D-022-shipped-model-artefact.md) | Shipped model artefact: final fit of v1b D, exported as XGBoost JSON, evaluated in Dart | PROPOSED |
| [D-023](D-023-two-view-capture-sync.md) | Two-view capture contract: side-camera side, frame-rate rule, and clip synchronisation | PROPOSED |
| [D-024](D-024-opencap-inter-camera-offset.md) | OpenCap's two cameras are not on one frame axis: what follows | PROPOSED (written after the D-023 results) |
| [D-025](D-025-per-camera-clock-offsets.md) | Per-camera video ↔ mocap clock offsets (D-024 option D, then A) | PROPOSED |
| [D-026](D-026-model-v1c-aligned-two-view.md) | Model v1c: v1b's frozen protocol on camera-aligned two-view rows | ACCEPTED (owner decision 2026-10-18; SV sign-off pending) |
| [D-027](D-027-real-pipeline-in-app.md) | Real pipeline in the app: composition, failure mapping, demo trials | PROPOSED (owner decision 2026-10-18; SV sign-off pending) |
| [D-028](D-028-static-hosting-offline-browsers.md) | Static hosting, offline cache and cross-browser evaluation | PROPOSED (owner decision 2026-10-18; SV sign-off pending); deployment parts (1–5, deployed-URL measurements) superseded by D-029 |
| [D-029](D-029-no-public-deployment-local-chrome-demo.md) | No public deployment; local Chrome demo only | PROPOSED (owner decision 2026-10-18; SV sign-off pending); NFR2 and storage-rule wording superseded by D-030 |
| [D-030](D-030-local-serving-offline-browsers.md) | Local static serving, offline cache and cross-browser evaluation | PROPOSED (owner decision 2026-10-18; SV sign-off pending) |
| [D-031](D-031-ui-motion-direction.md) | UI motion and visual polish: tokens, no animation library, no traffic light, no ring | ACCEPTED (owner decision 2026-10-19; SV sign-off pending) |
| [D-032](D-032-descent-physical-drop-no-gap.md) | A descent needs a physical drop and never bridges an unfilled gap | ACCEPTED (owner decision 2026-10-20; SV sign-off pending) |
| [D-033](D-033-ui-motion-v2.md) | UI motion v2: perceptible timing, the pipeline made visible, skippable reveals | PROPOSED (owner decision 2026-10-21; SV sign-off pending) |
| [D-034](D-034-hevc-and-high-frame-rate-uploads.md) | HEVC uploads through WebCodecs; high-frame-rate clips decimated to 60 fps; HDR refused | PROPOSED (owner request 2026-10-27; SV sign-off pending) |
| [D-035](D-035-vfr-per-frame-timestamps.md) | Variable-frame-rate clips through per-frame timestamps (write-up only) | PROPOSED (not built) |
| [D-036](D-036-validated-hdr-correction.md) | Validated HDR correction (write-up only; HDR refused until then) | PROPOSED (not built) |
| [D-037](D-037-checklist-review.md) | Evaluate item calibration and add an independent checklist review cue | PROPOSED |
| [D-038](D-038-single-estimate-hidden-range.md) | Show the estimate as one number; the range decides the state but is not drawn | REJECTED (owner decision 2026-12-03: range restored) |
| [D-039](D-039-one-pipeline-demo-replay.md) | One screening pipeline: demo trials replay synthetic landmarks through the real pipeline | PROPOSED (owner decision 2026-12-22; SV sign-off pending) |

## T14 thesis-revision list

Thesis edits owed to decisions, worked through in T14. D-001 to D-008 list their sections
in their own "Thesis sections to update" and are not copied here yet.

| Decision | Thesis sections | Note | Done |
|---|---|---|---|
| [D-009](D-009-per-view-gate.md) | Ch3 preprocessing step 6; Ch3 inclusion criteria | Report survival/attrition under both the original and the per-view gate | |
| [D-010](D-010-cp1-ic-operationalisation.md) | Ch3 §3.4.2 | State k = 2, ±2-frame refinement, descent definition | |
| [D-011](D-011-video-clock-offset.md) | Ch3 dataset (synchronisation), Ch3 evaluation, Ch4 | Per-trial offset; OFFSET_UNRESOLVED count; uncorrected numbers kept | |
| [D-004](D-004-event-detection-algorithm.md) | Ch3 §3.4.2 | IC spec = impact detector (verdict 2026-10-14); open ~38 ms marker-vs-video item | |
| [D-014](D-014-less-labels-operationalisation.md) | Ch3 label derivation, Ch3 evaluation, Ch4, Ch5 limitations | Item 4 via foot angle (CoP check), one-leg aggregation, single-view primary/secondary, items 9/10 window, items 5/15 sensitivity | |
| [D-015](D-015-target-and-label-name.md) | Ch1 §1.4.3; Ch3 labels, modelling, evaluation; Ch4; Ch5 limitation 2 | Regression on the continuous mocap-rule LESS total; ≥ 5 flag and ≥ 4 descriptive; labels renamed; addendum 2026-10-15: no calibration / τ (Ch1 RQ3, Ch3 §3.3.2, §3.4.3, §3.6) | |
| [D-016](D-016-model-inputs.md) | Ch3 Table 3.8, feature encoding, modelling | Checklist items + total as inputs; NaN; worse-leg / \|L − R\| encoding | |
| [D-017](D-017-model-ladder-and-validation.md) | Ch3 §3.3.3, §3.4.3, §3.6; Ch4 | Ladder A0/A/A′/B–E, fixed configs, stratified 3-fold × 20, permutation, SHAP stability | |
| [D-018](D-018-score-range-not-verdict.md) | Ch3 requirements table (FR6, FR13), Ch3 UI design, Ch4 | Score + range + 5 states; confidence band and probability removed; range = inverted BA limits of model D | |
| [D-019](D-019-browser-pose-runtime.md) | Ch3 §3.4.1, Ch3 Stage A, Ch4/Ch5 | rVFC + container frame list; CPU default; tasks-vision 1.1.0; Python resize gap | |
| [D-020](D-020-model-v1b-browser-landmarks.md) | Ch3 data, Ch3 §3.2.1, Ch3 model, Ch4 | Browser-CPU landmarks for training; CPU-only pose deviates from CP1 §3.2.1; v1 vs v1b and cost of mismatch | |
| [D-022](D-022-shipped-model-artefact.md) | Ch3 §3.2.1 (inference layer), M5/M6, Ch3 verification | No ONNX: booster JSON evaluated + TreeSHAP in Dart; final fit on all v1b rows, CV numbers stand; OpenCap redistribution terms open | |
| [D-023](D-023-two-view-capture-sync.md) | Ch3 capture protocol, Ch3 §3.4, Ch4, Ch5 limitations | Side asked, fps and orientation must match (no resampling), vertical-track cross-correlation sync, unresolved = unable to assess; OpenCap shift test | |
| [D-024](D-024-opencap-inter-camera-offset.md) | Ch3 dataset (synchronisation), Ch4, Ch5 limitations | Cameras offset per trial by up to ±10 frames; two_view training rows misaligned in 36 / 48 resolvable trials; D-011 per camera | |
| [D-025](D-025-per-camera-clock-offsets.md) | Ch3 dataset (synchronisation), Ch3 evaluation, Ch4, Ch5 limitations | D-011 per camera; inter-camera d = L_f − L_l; P9 re-score not blind (truth without the sync); G0 rows 2–4 per camera, row 2 with/without the partly-derived frontal check | |
| [D-026](D-026-model-v1c-aligned-two-view.md) | Ch3 data, Ch3 model, Ch4, Ch5 limitations | Two-view rows aligned by the app's own sync (per-delegate lag), unresolved = excluded; v1c ships whatever its numbers; GPU-default rule re-run on CPU ∩ GPU-resolved rows; amended 2026-10-20: under d032 GPU fails condition 1 (1.1049 > 1.10), so CPU is the default | |
| [D-027](D-027-real-pipeline-in-app.md) | Ch3 §3.2.1 and UI design, Ch4 implementation and end-to-end verification, Ch5 limitations | Uploads run the real pipeline, demo trials stay on the mock (per-run pill); every failure code mapped; inclusion failures unable to assess; webcam off; end-to-end parity on 54 trials and NFRs on one machine | |
| [D-028](D-028-static-hosting-offline-browsers.md) | Ch3 deployment and NFR2, Ch4 deployment and cross-browser evaluation, Ch5 limitations | Cloudflare Pages (private repo), deploy gated on the OpenCap licence; .task in two parts; hand-written service worker caching only hash-checked manifest files, one cache per build, no skipWaiting; storage rule; Chrome / Safari / Playwright Firefox / Playwright WebKit (not Safari); fixed 10-trial parity subset. Deployment parts superseded by D-029: only the cross-browser evaluation stays | |
| [D-029](D-029-no-public-deployment-local-chrome-demo.md) | Ch3 deployment, Ch4 cross-browser evaluation, Ch5 limitations | No host, local release build in Chrome; NFR2 by local serving, no service worker; OpenCap redistribution question no longer applies; cross-browser estimate differences (Safari max 0.72, subject5_DJ1 refused outside Chrome) and Firefox's 20.8 s are known limitations | |
| [D-030](D-030-local-serving-offline-browsers.md) | Ch3 §3.2.1 and Table 3.13, Ch4 serving, load, offline and cross-browser evaluation, Ch5 limitations | Restores CP1's static host + service-worker caching on the demo machine (serve.mjs, gzip, LAN/HTTPS for phones); D-029's "no service worker" departed from CP1; storage rule; build hash in the app; server-side 20 Mbps shaping (CDP cross-check); cold time to first result next to cold load; Chrome, Edge, Safari, Playwright Firefox/WebKit, one real-Firefox gate run | |
| [D-031](D-031-ui-motion-direction.md) | Ch3 UI design, Ch4 implementation | Motion tokens (150/250/500 ms, stagger 40 ms, three curves), reduced motion zeroes all; no animation library; traffic-light palette and score ring considered and rejected; badge appears after the count lands | |
| [D-032](D-032-descent-physical-drop-no-gap.md) | Ch3 §3.4.2, Ch3 exclusion codes, Ch4 | A descent needs a minimum ankle drop in leg lengths (half the smallest mocap-measured protocol drop; value set before any result) and never bridges an unfilled gap (`DESCENT_GAP`); pinned `d010` keeps the frozen reproductions; audit reports d010 and d032 for baseline and model. Outcome: only subject5_DJ1 on GPU changes; CPU and v1 numbers identical; GPU fails the D-026 c rule, CPU becomes default | |
| [D-033](D-033-ui-motion-v2.md) | Ch3 UI design, Ch4 implementation (UI layer) | Amends D-031: long 800 ms, stagger 70 ms, lift 20 px; results choreography ≤ 2.2 s and skippable; progress-bound scan sweep is the one ongoing motion; real uploads show the first frame (no landmarks are streamed; hook named); events and trace animate at completion; NFR harness before/after as a narrow dataset-clip exception, NFR4 > 100 ms cuts the motion | |
| [D-037](D-037-checklist-review.md) | Item calibration and guided checklist review | PROPOSED |
| [D-038](D-038-single-estimate-hidden-range.md) | Show the estimate as one number; the range decides the state but is not drawn | REJECTED (2026-12-03: reverted, range restored) |
| [D-039](D-039-one-pipeline-demo-replay.md) | One screening pipeline: demo trials replay synthetic landmarks through the real pipeline | PROPOSED (owner decision 2026-12-22; SV sign-off pending) |
