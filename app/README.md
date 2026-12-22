# Landing Screen: UI proof of concept

A browser-based screening tool for drop vertical jump (DVJ) landings. A clip is
checked, body landmarks are tracked, landing events are found, joint angles
are measured, a model estimates the mocap-rule LESS total, and the estimate is
explained next to the Landing Error Scoring System (LESS) checklist scored on
the video. Everything runs on the device; nothing is uploaded or saved.

**What the output means (D-018):** an **estimated mocap-rule LESS score** (the
total the LESS rules give on lab motion capture of the landing, D-015) with a
range, and whether that range is below, across or above the cut-off (≥ 5,
Padua et al., 2015). It is not a rater-scored LESS and it is not a statement
about injury. It is a screening aid, not a clinical assessment, and every
result screen and report page says so.

**Status:** uploads run the **real, fully client-side pipeline** (D-027): browser
pose (MediaPipe PoseLandmarker in a Web Worker, WASM-CPU by default; GPU when the page
address asks for it, D-032) → per-view
gate, gap fill and filter → two-view clip sync (D-023) → the Dart port of the Python
training path (events, angles, checklist, inclusion, feature row; D-021) → **model v1c**
(XGBoost depth 2, evaluated with TreeSHAP in Dart; D-022, D-026) → the D-018 range. The
built-in demo trials A–E run through the same pipeline from synthetic landmarks
(D-039): only pose is replayed instead of run. A "Demo data" pill marks every demo run and
result. The evaluation numbers shown are model v1c's (`shared/model_v1_eval.json`). See
[The real pipeline](#the-real-pipeline).

With two simultaneous views, use the point estimate and its range to read the landing score.
When the complete CPU checklist reaches the review cut-off after its measured bias correction,
select **Inspect flagged frames**. The player highlights the relevant joints and selects the
camera plane for each finding. **Previous item** and **Next item** step through the scored
pose frames. The PDF records why the checklist prompted a review. A single front view
produces the measurable checklist items. The model comparison and review limits are in
[the evaluation](../ml/spikes/2026-11-27-checklist-review/README.md).

---

## Contents

1. [Run it](#run-it)
2. [Verify it](#verify-it)
3. [Tour](#tour)
4. [The real pipeline](#the-real-pipeline)
5. [The LESS rule file](#the-less-rule-file)
6. [How the hard rules are enforced](#how-the-hard-rules-are-enforced)
7. [Project layout](#project-layout)
8. [Design decisions](#design-decisions)
9. [What is still simulated](#what-is-still-simulated)
10. [Still open](#still-open)

---

## Run it

If your ZIP includes `app/build/web`, extract it, open a terminal in the
`app` folder and run `node tool/serve.mjs`. Open <http://127.0.0.1:8080/>
in Chrome. The packaged release runs with Node.js and Chrome.

### Develop from source

Requirements: Flutter **3.47** stable (Dart 3.13) and Chrome. Built and tested
with Flutter 3.47.7.

```bash
cd app
flutter pub get
flutter run -d chrome          # debug, hot reload
```

Open `/#/design-system` for the component gallery (every component in every
state, light and dark).

> The downloadable ZIP carries byte-identical, ordinary files in both shared folders so it extracts on Windows.
> **Windows Git checkouts:** `app/assets/shared` is a symlink to `../../shared` (the LESS
> rule file shared with the Python pipeline, the shipped model v1c and its
> evaluation numbers). Clone with
> `git clone -c core.symlinks=true …` or the asset will be missing and the app
> will refuse to start.

### Release build

```bash
# once per checkout: the pose runtime and pose model (downloaded, not committed)
./tool/fetch_vendor.sh
curl -fL https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_heavy/float16/1/pose_landmarker_heavy.task \
     -o ../models/pose_landmarker_heavy.task

./tool/build_web.sh            # flutter build web --release --no-web-resources-cdn, plus a strict CSP and the offline manifest
node tool/serve.mjs            # the static host: http://127.0.0.1:8080/
```

Always build through the script. Plain `flutter build web` loads CanvasKit
from Google's CDN, which breaks the zero-network rule. The script stops with a SHA-256 mismatch if either download is
missing or differs from `web/vendor/VENDOR.md` and `models/MODELS.md`. It needs a Unix shell
(macOS, Linux, or WSL on Windows).

### Local serving and offline (D-030)

The app is a folder of static files, served by `tool/serve.mjs`. It uses Node built-ins only
and has no backend:
- it serves build files only, and anything else is a 404;
- it sends correct MIME types and the build's CSP as a header;
- it compresses with gzip;
- it binds 127.0.0.1.

There is no public deployment (D-029).

- **Offline after the first load.**
  - `web/sw.js` is a hand-written service worker. It pre-caches exactly the build's manifest
    (`asset_manifest.json`, every file checked against its SHA-256) into one cache per build,
    and serves from it cache-first.
  - It never caches anything fetched at runtime, so nothing a user provides or produces is
    ever cached.
  - A new build takes over only once every tab of the app is closed, so a page never mixes
    two builds.
  - `build_web.sh` registers it in release builds only, so `flutter run` never uses a cache.
  - Flutter's own `flutter_service_worker.js` is a stub that unregisters itself, and is not
    used.
- **Which build is running.** The home footer and Runtime details (Ctrl + .) show "Build
  `<hash>`" (from `build.json`, served by the worker). Check it before a demo. A
  `flutter run` build shows "development build".
- **Phones:** see `ml/spikes/2026-10-18-local-serving-offline-browsers/README.md`.
  - Android: USB port forwarding (localhost, no certificate).
  - iPhone: `serve.mjs --https` with a mkcert certificate.

### Demo trials

Built-in synthetic trials on the New screening page:

| Trial | Shows | Capture | Outcome |
|---|---|---|---|
| A · Range crosses the cut-off | Stiff landing: knees nearly straight at contact, little flexion after | Two-view | Estimate 4.6, range 2.5 to 7.3: **inconclusive**; video checklist 7 errors; review cue (D-037) |
| B · Single view | Soft, deep landing, front camera only | Single-view | **Checklist only** (no estimate); video checklist 5 errors, 9 of 17 measurable |
| C · Low landmark quality | Front camera's ankle and toe landmarks fall below the gate for six frames after contact | Two-view | **Unable to assess**: `LANDING_GAP_GT_3` (failure screen) |
| D · Below the cut-off | Soft, deep landing | Two-view | Estimate 2.0, range 0.0 to 4.8: **below the cut-off**; video checklist 5 errors |
| E · No landing | A 10 cm step instead of a drop from the box | Two-view | **Unable to assess**: `NO_EVENTS` (failure screen) |

CPU delegate; the numbers are pinned by `test/pipeline/demo_trials_test.dart`. The landmarks
come from `ml/tests/data/make_demo_trials.py` (the pipeline goldens' drop jump and cameras);
`ml/tests/test_pipeline_golden.py` checks the committed files are its output.

No demo trial is above the cut-off: with model v1c's CPU limits that needs an
estimate of at least 7.11, and the stiffest synthetic landing tried reached 4.7.

Uploads (MP4 or MOV; H.264, VP9, or HEVC in browsers that decode it, D-034) run the real pipeline. Two-view gives the estimate,
its range and the checklist; single view gives the checklist only. Webcam recording is
off (D-027 2): browsers record WebM or a fragmented, variable-frame-rate MP4, which the
frame-exact decoder refuses, so the tab says so and offers upload instead.

### Keyboard

| Keys | Where | Does |
|---|---|---|
| ← → | Player (focused) | Step one frame |
| I / K | Player | Jump to initial contact / peak knee flexion |
| Space | Player | Play / pause |
| Ctrl + . (⌘ + . on macOS) | Anywhere | Runtime details drawer |

---

## Verify it

```bash
flutter analyze                # clean
flutter test                   # 726 tests (7 more need ACLSCREEN_DATA_ROOT)
node tool/serve_check.mjs      # serve.mjs: MIME, CSP header, gzip, static only, shaping
./tool/build_web.sh            # ends with check_hashes.sh build (the offline manifest)
PLAYWRIGHT_MODULE=/path/to/playwright/index.mjs node tool/network_audit.mjs
PLAYWRIGHT_MODULE=... node tool/load_offline.mjs            # bundle, CDP load, offline twice (needs ACLSCREEN_DATA_ROOT)
PLAYWRIGHT_MODULE=... node tool/load_offline.mjs --update   # never a mixed old/new build
PLAYWRIGHT_MODULE=... node tool/e2e_parity.mjs --subset|--nfr …|--load [--browser chrome|edge|firefox|webkit|safari|firefox-release]
```

`tool/network_audit.mjs` serves the release build, loads every route in
headless Chromium, then clicks through a whole session in one tab (demo A,
results, report, PDF download, print, Runtime details, demo C) and fails if
**any** request leaves the origin. `blob:`/`data:` reads (the PDF) are listed
separately; they are memory, not network. Last run: 0 external requests.

To check by hand: DevTools → Network, filter `-scheme:blob`, run a screening
and open the report. Or open **Runtime details** (Ctrl + .): it shows the
number of requests to other origins since the tab loaded, read from the
browser's own Performance API.

---

## Tour

| Screen | What it does |
|---|---|
| **Home** | Start, privacy statement, this session's latest trials |
| **New screening** | Capture setup (two-view or single-view, with placement diagrams, the side camera's side), upload slots with validation, pre-flight checklist, demo trials (webcam recording is off, D-027) |
| **Processing** | Live stage stepper driven by the pipeline's event stream, cancel, skeleton preview |
| **Results** | Estimated mocap-rule LESS score on a 0–19 scale with its range, the cut-off and the state; synced skeleton player and event timeline; "What moved the estimate" (signed attributions in score points); the 17-item video checklist with its measured bias (tap to jump to the scored frame); knee and FPPA curves; quality and provenance |
| **Failure screens** | Replace the score card when a trial cannot be assessed: which joints failed and when (also hatched on the timeline), or what was checked for a landing; three re-record tips; Try again / Use a demo trial |
| **Report** | A4 preview, Print, Download PDF; built in the browser |
| **Session** | Every trial in this tab with its state and estimate (range), counts per state, Clear session |
| **Methodology** | What the screen does and does not do, the pipeline, "How well this works (model v1c)" (error of A0 / A / A′ / D, the range, what the numbers cannot show), every LESS rule with its status and source, limitations, data and versions |
| **Runtime details** | Pipeline and versions, per-stage latency of the last run, requests to other origins, heap, CPU threads |

---

## The real pipeline

`lib/app/providers.dart` builds one `RealScreeningPipeline` (`lib/pipeline/real_pipeline.dart`)
with two pose runners: the browser runner for recordings, and the demo replay
(`lib/pipeline/pose/demo_replay.dart`) for trials A–E, which refuses anything else (D-039). Every screen reads the
pipeline through `pipelineProvider` and nothing else.

| Stage | What runs |
|---|---|
| validate | `validateInput`: format, length, resolution, frame rate, codec, the side camera's side, matching frame rate and orientation (D-023 b) |
| pose | `BrowserPoseEstimator` on each clip in turn (WebCodecs + the app's MP4 demuxer, a fresh worker per clip; D-019, D-020). Frames are closed as they are decoded |
| events | each view gated, gap-filled and filtered on its own clip, then the two-view sync and `alignLateral` (D-023 c) |
| kinematics | the port's `buildViews`: angles, IC / KFmax, the 17 checklist items, the D-014 §7 inclusion and the model's 46-column row |
| score | `Booster.evaluate` (model v1c, float32 tree walk) and `scoreEstimateFor` with the limits of the delegate that ran (two-view only) |
| explain | the TreeSHAP attributions computed with the estimate, labelled by column |

Every failure keeps its exact reason code. A recording problem (unreadable or
variable-frame-rate video, a dropped frame, no person, clips that can't be lined up,
low landmark confidence over the landing, no landing, degenerate geometry) shows the
failure card with plain-language tips; a fault in the app (pose worker, model file)
shows the system-error callout. A trial the training path would have excluded is
"unable to assess", never estimated. The full table is in D-027.

**End-to-end check.** `tool/e2e_parity.mjs` drives this UI on a release-mode build with
a test hook (`window.__aclE2E`, compiled in only with `--dart-define=ACLSCREEN_E2E=true`;
`tool/build_web.sh` fails if it is in the normal build) for all 54 OpenCap trials and
compares each outcome with the offline chain. Results:
`ml/spikes/2026-10-18-app-end-to-end/README.md`.

## The LESS rule file

`shared/less_rules.json` (repository root) holds every LESS threshold, band,
tag and rule parameter, the cut-off (≥ 5) and the sensitivity cut-offs
(4, 6). The Flutter app bundles it as an asset (`assets/shared`, a symlink)
and installs it before the first frame; the Python pipeline reads the same
file, so the rule-based baseline and the reference labels (decision D-001)
cannot drift apart.

- Each item has a **tag** (published / provisional / operationalised) and a
  **basis** (which part is published, which is an operational choice), shown
  on the Methodology page and as chips on the Results checklist.
- `lib/domain/less_rules.dart` parses it strictly: unknown or missing keys,
  items out of published order, a published value without a citation, a tag
  that does not match its values, or different tolerances for items 5 and 15
  all stop the app from starting.
- `test/policy/less_rules_source_test.dart` fails if any threshold is
  hard-coded in Dart: it perturbs every value in the file and checks that the
  rule shown in the app and the scoring decision move with it, and scans the
  rule code for literal comparisons.

---

## How the hard rules are enforced

| Rule | Mechanism | Checked by |
|---|---|---|
| 1. Zero runtime network requests | `--no-web-resources-cdn`; bundled Inter, JetBrains Mono and Lucide; same-origin font fallback (`web/flutter_bootstrap.js`); CSP `default-src 'self'` | `tool/network_audit.mjs` (routes + full session); `source_policy_test` (no remote URLs, no `google_fonts`); live count in Runtime details |
| 2. No over-claiming vocabulary | One copy file; wording reviewed | `source_policy_test` scans `lib/` and `web/`; `report_test` scans every report |
| 3. Disclaimer on every result | `Disclaimer` in the score card, the failure card and on every report page | Widget tests for each demo trial's state, both failure states and the report pages |
| 4. State never by colour alone | `RiskStyle` = colour + icon + label + fill/outline; single risk colour; PDF glyphs drawn as vectors | `gallery_test` (one glyph per state; inconclusive drawn unlike the rest); `contrast_test` (WCAG AA for every token pair) |
| 8. Evaluation numbers are data | `shared/model_v1_eval.json`, bundled like the rule file | `model_eval_parity_test` parses the README each JSON block names (v1c CPU and GPU evaluations) and D-015, checks every number and row count, and checks that the app text states what the numbers say; `source_policy_test` (no probability or confidence band in `lib/`) |
| 5. Nothing persisted | Session is an in-memory Riverpod notifier; a result keeps no handle to the video file; PDFs are in-memory blobs; banners on Home and Session say so. The offline cache holds only hash-checked build files (D-030 5) | `source_policy_test` (no `localStorage`, `IndexedDB`, cookies, `shared_preferences`, Cache Storage or service worker in `lib/`; only `web/sw.js` is exempt); `tool/storage_audit.mjs` after real runs in every audit and harness: only this build's cache holding manifest files with their SHA-256s, nothing else (with a positive control) |
| 6. "Demo data" pill on demo runs | Reads the run's or result's `provenance.isDemo` (D-027 1) | `real_run_test`: present on a demo result, absent on a real one |
| 7. All copy in one file | `lib/l10n/strings.dart` | `source_policy_test` (no inline prose in `Text(...)`) |

---

## Project layout

```
app/
  lib/
    main.dart                  installs the LESS rules, then ProviderScope + app
    app/                       router (hash URLs), shell (nav, top bar, Runtime drawer), providers (swap point), session
    design_system/             tokens, theme, icons, components (button, chip, verdict badge, cards, stepper, ...)
    domain/                    pure Dart result types: capture, pose, quality, landing events, LESS items,
                               score range and state, model v1c evaluation, explanation, pipeline interface
    pipeline/                  the one pipeline: Dart port of ml/src (D-021), pose runners, demo replay (D-039)
    features/                  capture, processing, results, report, session, methodology, runtime, home, gallery
    l10n/strings.dart          every user-visible string
  test/                        domain, data, design system, policy, feature and flow tests
  tool/build_web.sh            release build + CSP
  tool/network_audit.mjs       automated privacy audit
  web/                         index.html (CSP placeholder), flutter_bootstrap.js (font fallback)
shared/less_rules.json         LESS rules shared with the Python pipeline
shared/model_v1_eval.json      model v1c evaluation numbers the app displays (D-018, D-026, D-027)
shared/model_v1c_d.json        the shipped model (+ .sha256), evaluated in Dart (D-022, D-026)
```

---

## Design decisions

Each row is **choice → why → rejected alternative**.

### Platform and packages

| Choice | Why | Rejected |
|---|---|---|
| Flutter Web, built with `--no-web-resources-cdn` | One codebase, canvas rendering gives exact control of charts, skeleton and report; the flag keeps CanvasKit on our origin | Default build (loads CanvasKit from a Google CDN, breaking rule 1) |
| Riverpod 3 | State testable without widgets; the mock-to-real swap is one provider override | `setState` everywhere (no single swap point); Bloc (more ceremony for this size) |
| go_router with hash URLs | Declarative routes and deep links; hash URLs work on any static host with no rewrite rules | Path URLs (need server rewrites) |
| `pdf` package, printed through a hidden `blob:` iframe | Pure Dart, builds the PDF in the browser | `printing` (its preview and rasterising load pdf.js from unpkg.com) |
| `package:web` for files, drag and drop, `<video>` metadata, webcam, print | About 50 lines each, no extra dependency to audit, Wasm-compatible | `file_picker`, `desktop_drop`, `camera` (dependencies for small jobs); deprecated `dart:html` |
| `lucide_icons_flutter`, 300 weight | One outline set; the 300 weight renders at about 1.5 px | `lucide_icons` (abandoned, does not resolve on Dart 3) |
| Charts as `CustomPainter` | Two-way playhead sync, IC/KFmax markers and token styling in about 300 lines | `fl_chart` (fighting its defaults for the same result) |
| Copy in one Dart class | Compile-checked, greppable in one file for the wording review | ARB + `intl` (one language, extra build step) |
| No code generation | About 15 small immutable classes; no generated files to review | `freezed`, `riverpod_generator` |
| Bundled fonts | Rule 1 | `google_fonts` (fetches at runtime) |

### Visual design

| Choice | Why | Rejected |
|---|---|---|
| Graphite neutrals, one volt accent for actions and focus | Reads as instrument software, not a template | Purple / blue SaaS palettes (rejected in review as generic) |
| One risk colour (vermilion), "not flagged" stays neutral | Risk is the only thing that earns colour; green would read as "safe", which a screen cannot claim | Traffic-light red / amber / green |
| No translucent tints; solid fills and 2 px rules | Tinted boxes looked generic and fail contrast in dark mode | Tinted callouts |
| Sharp corners (4 px cards, 2 px controls) | Precise, technical tone | Rounded 12–16 px cards |
| "Instrument" details: mono indexed headings, corner marks, dot grid | Gives the product a recognisable identity; the grid is cached behind the scroll view so it costs nothing per frame | Plain layout (lacked character); a grid inside the scroll view (it lagged) |
| Inconclusive drawn with no fill, a heavy 2 px solid outline and a two-way arrow | It must be told apart from below the cut-off (neutral fill, check), above (vermilion fill, alert), checklist only (hairline outline, list) and unable to assess (dashed outline, dashed circle) in greyscale, without spending a second colour | An amber "maybe" colour (reads as a risk level; traffic-light palette rejected above) |
| Skeleton on a neutral backdrop | Uploads draw the real landmarks; demo trials draw synthetic ones, and drawing those over a real video would look like tracking. The video under the skeleton is still open | Overlaying landmarks on the uploaded clip (not yet built) |
| Report always on the light palette | Paper is paper | Following the screen theme |

### Screening logic

| Choice | Why | Rejected |
|---|---|---|
| **The app shows an estimated score with a range, not a binary verdict (D-018)** | Model v1 can't support a verdict. Its MAE is 1.01 ± 0.05 points against 1.14 ± 0.02 for guessing the training mean, a gain of only 0.13. Its 95 % limits of agreement are [−2.47, +2.38] on labels that span 1–6, and its ICC is 0.30. It never estimated 5 or more (0 of the 5 trials at ≥ 5), and with one camera it equals the training mean (`ml/spikes/2026-10-15-model-v1/README.md`, `d3875c8`). A binary call at 5 would be "not flagged" for every trial, and a confidence band would describe a probability the model doesn't produce. | **Keeping the verdict and adding a disclaimer.** A disclaimer can't undo a label: "Not flagged" reads as "fine" even when the range runs past the cut-off. |
| **Range = the shipped model's Bland–Altman limits, inverted, for the delegate that ran (D-018, D-020)** | The limits are signed values of (estimate − reference), so the lab value lies in [estimate − upper, estimate − lower]: model v1c on CPU landmarks (the default) [estimate − 2.11, estimate + 2.76], on GPU landmarks (`?delegate=gpu`, d032) [estimate − 2.32, estimate + 3.00]. A run always gets the range of the delegate that ran. Adding the limits instead would put the asymmetry on the wrong side. Both ends are clipped to 0–19 (clipping can't move a value across 5). The limits are read from `shared/model_v1_eval.json`, never typed into Dart. | A per-trial prediction interval (needs a model of its own error that 9 subjects can't support); a symmetric ±MAE band (understates the spread) |
| **State from the whole range** | Below = upper < 5; above = lower ≥ 5; inconclusive otherwise. So two-view estimates from 2.53 to 7.38 are inconclusive, which is the honest outcome at this agreement. | The point estimate against 5 (claims a precision the model doesn't have) |
| **Single view = checklist only** | Single-view D carries no information about the landing: model v1 equalled the training mean, models v1b and v1c are worse than it (1.20 vs 1.11 on GPU landmarks; single view isn't synced, so v1c's single-view numbers are v1b's). The app states whichever comparison the JSON gives | Showing the mean with a range (looks like a measurement) |
| **Pose on WASM-CPU by default; GPU only when asked for (D-026 c, D-032)** | The pre-registered rule (D-020 addendum, re-run for v1c in D-026 c) keeps GPU only if D's MAE on GPU landmarks is ≤ 1.10 and D beats the training mean in ≥ 15 / 20 repeats. Under the d032 event detector GPU gets 1.1049 (d010: 1.0958), so the rule makes CPU the default; CPU meets both conditions (1.03, 20 / 20). The cost: CPU pose is 4.6× slower (73 vs 15.9 ms/frame on an M4), fails CP1's 40 ms/frame target and sits at NFR3's 15 s for a 3 s clip. `?delegate=gpu` runs GPU, falling back to WASM-CPU where WebGL2 is missing or the GPU model fails to start. Each run records the delegate that ran; the range and the checklist bias come from that delegate's evaluation | GPU default (breaks the pre-registered rule); CPU only (no fast path for checks) |
| **HDR, Dolby Vision and AV1 are refused at upload with a specific fix (D-034)** | The codec and transfer function are read from the MP4/MOV header on upload. H.264, VP9 and HEVC are decoded (HEVC only where the browser supports it, such as Chrome on a Mac). HDR and Dolby Vision get "HDR Video: off", AV1 an H.264 export | A generic "unsupported" error after a failed run |
| **Qualifier in the card title, never in the state labels** | D-015 names the labels "mocap-rule LESS". The card says "Estimated mocap-rule LESS score (lab-referenced)"; the states say "Below the cut-off (5)" and never use plain "LESS". | "LESS score" (implies rater-scored LESS) |
| **Video checklist shown with its measured bias, never as the result** | On test data the checklist over-counted by 2.56 errors (two-view) and under-counted by 0.33 (single view); A0 beat even the bias-corrected checklist. Its items stay useful as evidence of what was seen. | Checklist total as the headline (it agrees worse with mocap-rule LESS than the average does) |
| **Attributions in score space, captioned as this model's** | Base value + attributions = the unclipped estimate. The caption says they describe this model on 9 people, not risk factors. | Log-odds attributions (there is no classifier any more) |
| LESS ≥ 5, compared with `>=`, one value | Published cut-off (Padua et al., 2015); one source of truth (`less_rules.json`; a test checks the evaluation used the same cut-off) | Hard-coded in several places |
| Every LESS value in `shared/less_rules.json`, tagged | The app and the Python labels must use identical rules; every operational choice is visible | Constants in Dart and a copy in Python |
| Items 5 and 15 measured against the hip–midfoot line, in hip widths | A vertical through the midfoot flags most wide-stance landings (an aligned leg slants inward); hip width does not foreshorten as the knee bends | A vertical through the midfoot; thigh-length normalising |
| Item 16 on summed trunk + hip + knee displacement | The published definition covers all three | Knee displacement alone |
| Item 17 built from its published definition | Faithful to LESS; the overlap with other items is part of LESS itself | A count of flagged items; an FPPA threshold |
| Single-view: knee flexion estimated (±7°), side-only items skipped, no score estimated | One camera is the realistic field setup; the screen says what it could not measure | Refusing single-view; scoring side-view items from the front view |
| Quality gate on consecutive low-confidence frames | Brief dropouts are normal; sustained ones during the landing make the result unreliable | A per-frame gate (too strict); none (unsafe) |

### Data and runtime

| Choice | Why | Rejected |
|---|---|---|
| Demo trials replay Python-generated synthetic landmarks through the real pipeline (D-039) | The demo runs the code an upload runs; every number on screen comes from model v1c | A second, hand-tuned pipeline for demos (the old mock: 23 differences from Python, D-021) |
| Session in memory only | Rule 5; health data never touches storage | `localStorage` / IndexedDB history |
| Runtime details reads the browser's request log | The privacy claim can be checked live, in the viva | Telling users to trust it |
| The panel is called "Runtime details" | The name in the original spec contains a banned word | Whitelisting that word in the vocabulary test |
| CSP `object-src blob:` | The browser's PDF viewer counts as an embedded object; only in-memory PDFs the app creates are allowed | `object-src 'none'` (blocks printing); opening the PDF in a new tab |

---

## What is still simulated

| Part | Now |
|---|---|
| Demo trials A–E | Synthetic landmarks replace pose; every later stage and model v1c run for real. Labelled "Demo data" |
| Demo pose timing | Paced over a fixed time per trial (trial A: 5.1 s); every later stage is measured |
| Player | The skeleton is drawn on a neutral backdrop, not over the video |
| Webcam | Off (D-027 2) |
| LESS values | Provisional values tagged as such |

## Still open

1. **Player.** Draw the video under the skeleton, synced to the decoded frames.
2. **Webcam.** Needs a WebM / fragmented-MP4 demuxer and a rule for variable frame
   rates: a decision of its own (D-027 2).
3. **Other devices.** Pose, sync and the NFRs are measured on one Apple M4, in Chrome, Edge,
   Safari, Firefox 158 and Playwright's WebKit (Playwright's Firefox build in an appendix)
   (`ml/spikes/2026-10-18-local-serving-offline-browsers/`). Outside Chromium, estimates differ
   and some trials change state (NFR10 not met there; the demo browser is Chrome). Other
   machines, GPUs and phones are untested.
4. **Real two-phone recordings.** The sync has no blind test yet (D-024 B).
5. **Memory.** Results keep landmarks for the player; a long session grows. Cap the
   session if that becomes a problem.
