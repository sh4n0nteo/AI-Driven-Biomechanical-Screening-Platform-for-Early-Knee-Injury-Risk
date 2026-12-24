# Commit map

The commit history was rewritten on 24 Dec 2026, so commit numbers changed. Files written before
that date cite the old numbers. This table maps each cited one to its current number.

| Old | Current | Commit |
|---|---|---|
| `b3fe762` | `88f9366` | T13a: pose extraction + Stage B preprocessing; pre-registered QC plan |
| `bc222b9` | `a6cf915` | T13a results: spec gate survival 7/54 on both cameras; cause is landmark set vs view |
| `b30300c` | `3095e94` | D-014: LESS labels and baseline operationalisation (owner answers, before any code) |
| `5aac48c` | `d5e59a8` | FREEZE: LESS rules port, LandingKinematics adapters, Dart golden vectors, tests (D-014) |
| `f0f7321` | `cfafe88` | FREEZE: mocap LESS labels for all 60 trials (generated from d5e59a8, before any agreement) |
| `8390317` | `e101f0a` | D-015: continuous mocap-rule LESS target; rename labels to mocap-rule LESS (no rule change) |
| `5a7256c` | `daa29cb` | D-015 SV sign-off + addendum; D-016 model inputs; D-017 model ladder and validation (pre-registered, before any model code) |
| `791c66b` | `0cd7601` | Feature matrix v1 (D-016): BlazePose kinematics + video checklist items/total; leakage guard, NaN-not-0, laterality tests |
| `54bcfab` | `9935e22` | FREEZE: outer validation harness + baselines A0/A/A' with results (D-017), before any learned-model code |
| `908811b` | `2a02399` | Models B-E (D-017 fixed configs) + TreeSHAP from XGBoost; synthetic ladder tests; D-017 amendments |
| `d3875c8` | `635b0c7` | Model v1 results: ladder, paired comparisons, subject-level permutation, SHAP, single view, verdict |
| `c97cea8` | `8df6426` | D-020 (ACCEPTED, owner decision): model v1b, the frozen v1 protocol on browser-CPU landmarks |
| `c9efe94` | `24ef36e` | Landmark source parameter (D-020): root= on the labels spike's per_view/baseline_scores, --source on build_features; v1 matrices rebuild byte for byte |
| `aa5fad7` | `f64d489` | Model v1b code (D-020): browser JSON -> raw schema (aclscreen.pose.browser, add-only), v1 reproduction gate (passes byte for byte), run_models --source/--out, cost-of-mismatch analysis |
| `0aea695` | `5493826` | D-020 addendum (pre-registered): GPU delegate for model v1b, method and rule fixed before any GPU-feature run |
| `dc445cb` | `461eb27` | D-022 (proposed): shipped model artefact = final fit of v1b D as XGBoost JSON, evaluated + TreeSHAP in Dart (no ONNX); OpenCap redistribution terms an open owner item |
| `20f98a9` | `d16d3af` | Model export (D-022): final fit of D on all included rows, booster JSON with dictionary-order feature_names, xgboost reference outputs; leakage tests with a positive control |
| `37bba19` | `8910ac3` | Shipped model artefact (D-022): shared/model_v1b_d.json, model D fitted once on all 51 browser_cpu two_view rows (xgboost 3.2.0, 143,091 B), SHA in .sha256 and MODELS.md; no in-sample metric computed |
| `9c910d6` | `ceba5cc` | Model goldens (D-022): xgboost outputs (raw, pred_contribs, pred_leaf) for the shipped model and a synthetic depth-4 model; float32 trap rows (+-0.25/0.49 ulp onto root thresholds), extremes, rejected float32-inf inputs; stale-hash test |
| `c592655` | `be82ca7` | Dart evaluator + TreeSHAP for model v1b D (D-022): pure-Dart booster JSON parser, float32 tree walk (raw score bit-equal to xgboost on all goldens), path-dependent TreeSHAP (contribs within 1e-6), additivity per call, clip flag; observation-only feature labels; analytic, refusal, SHA and timing tests |
| `a9a2aea` | `c02043f` | D-023 (PROPOSED): two-view capture contract and clip sync, pre-registered before any code |
| `29eab50` | `3116622` | OpenCap shift test harness (D-023 e), committed before it is run |
| `33e8d0e` | `c22bd79` | Two-view sync spike (D-023 e): criterion FAILS (14.2 % exact, 66.3 % wrong > 1) because OpenCap's cameras are offset; D-024 proposed |
| `227f67b` | `02e0520` | D-025 (PROPOSED): per-camera clock offsets, pre-registered before any run (D-024 D then A) |
| `aeaa470` | `f01c0fc` | Per-camera offsets spike (D-025): scripts and run.py --per-camera mode, committed before they are run |
| `dd6f5fa` | `ea77945` | D-026 (ACCEPTED, owner decision): model v1c on camera-aligned two-view rows, pre-registered before any lag table, matrix or result |
| `1cc6f5a` | `4c8e4da` | v1c (D-026): alignment option, gates and the app sync's lag tables, before any v1c matrix |
| `ddd8244` | `87eca6d` | D-026 addendum: GPU delegate-rule thresholds (MAE <= 1.10, wins >= 15/20), before any v1c GPU matrix or number |
| `89ff7cf` | `6f58d66` | Model v1c (D-026): results. D MAE 1.03 ± 0.05 vs A0 1.16 (20/20, p = 0.035); GPU stays default (1.0958 <= 1.10, 19/20); app range on GPU [estimate - 2.29, estimate + 2.95] |
| `776b23b` | `25c8e3e` | Hosting/offline/browsers spike (D-028): localhost results; deploy waits for the OpenCap licence |
| `7b6986c` | `3a9c569` | D-030 (PROPOSED): UI motion and polish direction, before any code. Motion tokens, no animation library; traffic-light palette and score ring considered and rejected |
| `d20228b` | `0b1ddc8` | Demo script: moment 4 is a live two-phone upload of the presenter, test pattern as fallback; checklist verifies the pose runtime and the release build |
| `a97cec8` | `a049a82` | App: CPU is the default pose delegate (D-026 c under d032); CPU range shown |
| `96f9410` | `300c60c` | Two-view pose runs both clips at once (D-032), byte-identical to one at a time |
| `bfe3523` | `4a0c166` | Merge pull request #7 from sh4n0nteo/descent-d032 |
| `6f78ddf` | `9932fe4` | Processing screen shows the pipeline working: connectors draw on, stage times count up, a scan sweep runs only while pose is detected, the landing strip draws the run's own events and knee trace, and the screen hands over to the result mid-exit (skippable) |
| `a283880` | `82c056b` | Cut the processing-screen motion: worst NFR4 244 ms > 100 ms (pre-declared rule, D-033) |
| `ff47f0b` | `7b2a20e` | Results tell the story in order: score, player, then driver bars growing from zero in rank order with counting values, the checklist cascading with a one-time sweep on flagged rows and a ticking error count, curves drawing on with markers popping as the line reaches them; click or key skips to rest |
| `11e846a` | `255334a` | The interface moves where state changes: the nav indicator and segmented pill slide to the new choice, routes slide 12 px along the run's flow (fade-through elsewhere), buttons sink to 0.98, and changing counts move to their new value |
| `f980f4a` | `8a7738b` | Processing stepper: the connector draws down to the next step as a stage completes and the stage time counts up (the painter-free part of the processing motion, D-033 bisect rule) |
| `ec341b4` | `b1874a9` | Processing screen moves with the run again, without new painters: a scan sweep crosses the preview only while pose is detected, a recording shows its own first frame, a demo trial's skeleton moves with pose progress (no wall-clock loop), and the screen leaves under the arriving result (click or key skips the hold) |
| `7a96268` | `c283d55` | Nav rail: screen readers announce each item once ("Session", not "Session Session") |
| `d0ca0de` | `55f9fd3` | Harness: a failed run leaves a text dump of the page (route, first frame, semantics, hook phase, ARIA tree), never a screenshot |
| `e9e6bd3` | `0e03c4c` | Merge pull request #18 from sh4n0nteo/project-thread-tyogye |
