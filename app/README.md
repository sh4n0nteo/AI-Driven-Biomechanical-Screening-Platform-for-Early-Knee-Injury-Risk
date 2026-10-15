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

**Status:** the interface is complete and runs on a **mock pipeline** behind the
real interfaces. Landmarks are synthetic and the model is a hand-weighted
linear stand-in (in score space), so every estimate is demo data; the ranges
and evaluation numbers are model v1b's real ones (`shared/model_v1_eval.json`, D-020); a persistent "Demo data" pill
says so in the top bar. Swapping in the real pipeline is one line (see
[Swapping the mock for the real pipeline](#swapping-the-mock-for-the-real-pipeline)).

---

## Contents

1. [Run it](#run-it)
2. [Verify it](#verify-it)
3. [Tour](#tour)
4. [Swapping the mock for the real pipeline](#swapping-the-mock-for-the-real-pipeline)
5. [The LESS rule file](#the-less-rule-file)
6. [How the hard rules are enforced](#how-the-hard-rules-are-enforced)
7. [Project layout](#project-layout)
8. [Design decisions](#design-decisions)
9. [What is stubbed](#what-is-stubbed)
10. [What the real integration will change](#what-the-real-integration-will-change)

---

## Run it

Requirements: Flutter **3.47** stable (Dart 3.13) and Chrome. Built and tested
with Flutter 3.47.7.

```bash
cd app
flutter pub get
flutter run -d chrome          # debug, hot reload
```

Open `/#/design-system` for the component gallery (every component in every
state, light and dark).

> **Windows:** `app/assets/shared` is a symlink to `../../shared` (the LESS
> rule file shared with the Python pipeline, and the model v1b evaluation
> numbers). Clone with
> `git clone -c core.symlinks=true …` or the asset will be missing and the app
> will refuse to start.

### Release build

```bash
./tool/build_web.sh            # flutter build web --release --no-web-resources-cdn, plus a strict CSP
python3 -m http.server -d build/web 8080
```

Always build through the script. Plain `flutter build web` loads CanvasKit
from Google's CDN, which breaks the zero-network rule.

### Demo trials

Built-in synthetic trials on the New screening page:

| Trial | Shows | Capture | Outcome |
|---|---|---|---|
| A · Range crosses the cut-off | Knees in and straight at contact, upright hips, slightly narrow stance | Two-view | Estimate 3.2, range 0.8 to 5.7: **inconclusive**; video checklist 6 errors |
| B · Single view | Soft, aligned landing; side-view items skipped or estimated | Single-view | **Checklist only** (no estimate); video checklist 0 errors, 10 of 17 measurable |
| C · Low landmark quality | Foot landmarks drop below the confidence gate during the landing | Two-view | **Unable to assess** (failure screen) |
| D · Below the cut-off | Soft, well-flexed landing with slight knee valgus | Two-view | Estimate 1.8, range 0.0 to 4.3: **below the cut-off**; video checklist 3 errors |
| E · No landing | Squat on the floor, no drop from the box | Two-view | **Unable to assess** (failure screen) |

No demo trial is above the cut-off: with model v1b's GPU limits that needs an
estimate of at least 7.4, and model v1b never estimated 5 or more.

Uploads and webcam recordings are validated for real (type, length,
resolution, frame rate), then a synthetic movement is analysed in their place
(two-view replays A's movement, single-view B's).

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
flutter test                   # 206 tests
./tool/build_web.sh
PLAYWRIGHT_MODULE=/path/to/playwright/index.mjs node tool/network_audit.mjs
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
| **New screening** | Capture setup (two-view or single-view, with placement diagrams), upload slots with validation, webcam recording, pre-flight checklist, demo trials |
| **Processing** | Live stage stepper driven by the pipeline's event stream, cancel, skeleton preview |
| **Results** | Estimated mocap-rule LESS score on a 0–19 scale with its range, the cut-off and the state; synced skeleton player and event timeline; "What moved the estimate" (signed attributions in score points); the 17-item video checklist with its measured bias (tap to jump to the scored frame); knee and FPPA curves; quality and provenance |
| **Failure screens** | Replace the score card when a trial cannot be assessed: which joints failed and when (also hatched on the timeline), or what was checked for a landing; three re-record tips; Try again / Use a demo trial |
| **Report** | A4 preview, Print, Download PDF; built in the browser |
| **Session** | Every trial in this tab with its state and estimate (range), counts per state, Clear session |
| **Methodology** | What the screen does and does not do, the pipeline, "How well this works (model v1b)" (error of A0 / A / A′ / D, the range, what the numbers cannot show), every LESS rule with its status and source, limitations, data and versions |
| **Runtime details** | Pipeline and versions, per-stage latency of the last run, requests to other origins, heap, CPU threads |

---

## Swapping the mock for the real pipeline

**The swap point is `lib/app/providers.dart`, line 12:**

```dart
final pipelineProvider = Provider<ScreeningPipeline>((ref) => MockScreeningPipeline());
```

Return the real implementation instead, or override the provider in
`main.dart`'s `ProviderScope`. Every screen reads the pipeline through this
provider and nothing else; the "Demo data" pill disappears because it reads
`isDemo`. `test/app/providers_test.dart` and the widget tests check that a
single override is enough.

The real pipeline implements `ScreeningPipeline` (`lib/domain/pipeline.dart`):

```dart
abstract interface class ScreeningPipeline {
  Stream<PipelineEvent> run(VideoInput input, CaptureConfig config);
  String get backendName;   // shown in provenance and Runtime details
  bool get isDemo;          // false for the real pipeline
  String get modelVersion;  // shown in the footer, report and provenance
}
```

`run` emits, in order, for each of the six stages (validate, pose, events,
kinematics, score, explain): `StageStarted`, any number of `StageProgress`
(0..1), `StageCompleted(ms)`. It ends with `PipelineCompleted(result)` or
`PipelineFailed(stage, result?, error?)`. A failed run with an unassessable
result shows the failure screen; an `error` (e.g. `InputValidationFailure`)
shows the system-error callout on Processing. Cancelling cancels the stream
subscription.

Everything between pose and score is **real domain code already**
(`lib/domain/`, pure Dart, no Flutter imports, enforced by a test): the
quality gate, landing-event detection, kinematics, features, the LESS rules,
and the score range and state (`scoreEstimateFor`). The real pipeline replaces
the synthetic landmarks and the mock model, and should reuse the rest.

---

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
| 8. Evaluation numbers are data | `shared/model_v1_eval.json`, bundled like the rule file | `model_eval_parity_test` parses the README each JSON block names (v1b CPU and GPU evaluations) and D-015, and checks that the app text states what the numbers say; `source_policy_test` (no probability or confidence band in `lib/`) |
| 5. Nothing persisted | Session is an in-memory Riverpod notifier; webcam recordings and PDFs are in-memory blobs; banners on Home and Session say so | `source_policy_test` (no `localStorage`, `IndexedDB`, cookies, `shared_preferences`, service worker) |
| 6. "Demo data" pill while mocked | Reads `pipeline.isDemo` | Widget test with a non-demo pipeline override |
| 7. All copy in one file | `lib/l10n/strings.dart` | `source_policy_test` (no inline prose in `Text(...)`) |

---

## Project layout

```
app/
  lib/
    main.dart                  installs the LESS rules, then ProviderScope + app
    app/                       router (hash URLs), shell (nav, top bar, Runtime drawer), providers (swap point), session
    design_system/             tokens, theme, icons, components (button, chip, verdict badge, cards, stepper, ...)
    domain/                    pure Dart: capture, pose, kinematics, quality gate, landing events,
                               features, LESS rules and scoring, score range and state, model v1b evaluation,
                               explanation, pipeline interface
    data/mock/                 seeded synthetic DVJ generator, demo fixtures A-E, linear score model with exact SHAP,
                               MockScreeningPipeline
    features/                  capture, processing, results, report, session, methodology, runtime, home, gallery
    l10n/strings.dart          every user-visible string
  test/                        domain, data, design system, policy, feature and flow tests
  tool/build_web.sh            release build + CSP
  tool/network_audit.mjs       automated privacy audit
  web/                         index.html (CSP placeholder), flutter_bootstrap.js (font fallback)
shared/less_rules.json         LESS rules shared with the Python pipeline
shared/model_v1_eval.json      model v1b evaluation numbers the app displays (D-018, D-020)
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
| Synthetic skeleton on a neutral backdrop, even for uploads | Drawing a synthetic skeleton over the user's real video would look like real tracking | Overlaying mock landmarks on the uploaded clip |
| Report always on the light palette | Paper is paper | Following the screen theme |

### Screening logic

| Choice | Why | Rejected |
|---|---|---|
| **The app shows an estimated score with a range, not a binary verdict (D-018)** | Model v1 can't support a verdict. Its MAE is 1.01 ± 0.05 points against 1.14 ± 0.02 for guessing the training mean, a gain of only 0.13. Its 95 % limits of agreement are [−2.47, +2.38] on labels that span 1–6, and its ICC is 0.30. It never estimated 5 or more (0 of the 5 trials at ≥ 5), and with one camera it equals the training mean (`ml/spikes/2026-10-15-model-v1/README.md`, `d3875c8`). A binary call at 5 would be "not flagged" for every trial, and a confidence band would describe a probability the model doesn't produce. | **Keeping the verdict and adding a disclaimer.** A disclaimer can't undo a label: "Not flagged" reads as "fine" even when the range runs past the cut-off. |
| **Range = the shipped model's Bland–Altman limits, inverted, for the delegate that ran (D-018, D-020)** | The limits are signed values of (estimate − reference), so the lab value lies in [estimate − upper, estimate − lower]: model v1b on GPU landmarks [estimate − 2.37, estimate + 2.69], on the CPU fallback [estimate − 2.42, estimate + 2.70]. A CPU-fallback run always gets the CPU range. Adding the limits instead would put the asymmetry on the wrong side. Both ends are clipped to 0–19 (clipping can't move a value across 5). The limits are read from `shared/model_v1_eval.json`, never typed into Dart. | A per-trial prediction interval (needs a model of its own error that 9 subjects can't support); a symmetric ±MAE band (understates the spread) |
| **State from the whole range** | Below = upper < 5; above = lower ≥ 5; inconclusive otherwise. So two-view estimates from 2.53 to 7.38 are inconclusive, which is the honest outcome at this agreement. | The point estimate against 5 (claims a precision the model doesn't have) |
| **Single view = checklist only** | Single-view D carries no information about the landing: model v1 equalled the training mean, model v1b is worse than it (1.20 vs 1.11 on GPU landmarks). The app states whichever comparison the JSON gives | Showing the mean with a range (looks like a measurement) |
| **Pose on the GPU delegate, CPU as the fallback (D-020 addendum)** | Model v1b's error is the same on GPU landmarks as on the CPU ones it was trained on (MAE 1.066 vs 1.074, pre-registered rule), and GPU is 4.6× faster. Falls back to WASM-CPU where WebGL2 is missing or the GPU model fails to start. Each run records the delegate that ran; the range and the checklist bias come from that delegate's evaluation | CPU only (fails CP1's 40 ms/frame); GPU without a fallback (no pose at all where WebGL2 is missing) |
| **HEVC and AV1 are refused at upload with a specific fix** | The pose decoder supports H.264 and VP9 only. The codec is read from the MP4/MOV header on upload: HEVC (the iPhone default) gets "Settings → Camera → Formats → Most Compatible", AV1 an H.264 export. An H.264 .mov (what that setting produces) passes validation and demuxes (`mov_h264_test`) | A generic "unsupported" error after a failed run |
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
| Seeded 3D synthetic DVJ projected to two cameras | Deterministic tests, and every displayed number is computed by the real domain code from landmarks | Hand-typed numbers per screen |
| Trailing leg holds its angle while the pelvis tilts | A late foot in the air should not fold its knee | Folding the knee to reach the floor (gave a 39° artefact) |
| Mock model is linear in score points with exact SHAP (φᵢ = wᵢ(xᵢ − μᵢ)) | Attributions sum exactly to the estimate, so the UI's additivity is testable | Made-up attribution numbers |
| Session in memory only | Rule 5; health data never touches storage | `localStorage` / IndexedDB history |
| Runtime details reads the browser's request log | The privacy claim can be checked live, in the viva | Telling users to trust it |
| The panel is called "Runtime details" | The name in the original spec contains a banned word | Whitelisting that word in the vocabulary test |
| CSP `object-src blob:` | The browser's PDF viewer counts as an embedded object; only in-memory PDFs the app creates are allowed | `object-src 'none'` (blocks printing); opening the PDF in a new tab |

---

## What is stubbed

| Part | Now | Real |
|---|---|---|
| Pose | Synthetic BlazePose-format landmarks from a seeded generator | On-device pose model |
| Video | Uploads and recordings are validated, then not read; `PickedClip.source` holds the File/Blob | Frames decoded from the clip |
| Model | Hand-weighted linear score model, exact SHAP; real model v1b ranges and evaluation numbers | Trained model v1b (XGBoost depth 2) exported for the browser |
| Pose delegate | Recorded per run (GPU, or the CPU fallback with its reason; `?delegate=cpu` in the page address forces CPU) and labelled "demo data: no pose model ran" | The delegate that actually ran the pose model |
| Stage timings | Simulated per fixture (trial A: 8.4 s) | Measured |
| Player | Synthetic skeleton on a neutral backdrop | Skeleton over the video |
| LESS values | Provisional values tagged as such | Recalibrated on expert item-level scores if they become available |

---

## What the real integration will change

1. **Pose model assets.** The weights (several MB) must be bundled as
   same-origin assets. Libraries such as MediaPipe fetch their WASM and model
   files from a CDN by default; the file locator must point at our origin or
   the network audit fails. The CSP already allows `wasm-unsafe-eval` and
   `blob:` workers.
2. **Run off the UI thread.** Two views × 150 frames of pose inference takes
   seconds; it has to run in a Web Worker. The stage and progress events are
   already designed for it.
3. **Frame timing.** Browsers do not report a file's frame rate, and
   recordings can have variable frame rates. Frame timestamps
   (`requestVideoFrameCallback` or WebCodecs) must drive event timing, or
   contact asymmetry (item 11, one frame = 16.7 ms at 60 fps) is unreliable.
4. **Two-view alignment.** Two separate files must be synchronised
   (e.g. on initial contact). The mock assumes aligned clips; the real
   pipeline needs an alignment step, and possibly a UI message when it fails.
5. **Player.** Draw the video under the skeleton, synced to decoded frames.
6. **Model and explanations.** Export the trained regressor (format decided
   in the export session, D-015 addendum). It needs no calibration and no
   cut-off of its own: the range comes from `model_v1_eval.json` and the
   cut-off from `less_rules.json`. TreeSHAP has to run in the browser, and its
   attributions must sum to the estimate (the additivity test already checks
   this). If the model is retrained, update the README, then the JSON; the
   parity test enforces the order.
7. **Feature parity with Python.** The Dart features must match the Python
   ones exactly. Add shared test vectors (landmarks → features → LESS items)
   run by both test suites, alongside the shared rule file.
8. **Calibrate on real data.** The confidence gate, event detection
   (smoothing, IC on noisy landmarks) and the frontal knee-flexion estimator
   (±7° on synthetic geometry) were tuned on synthetic data.
9. **Memory.** Real landmark arrays and video blobs for every trial in the
   session will grow; cap the session or release blobs once scored.
10. **Browser coverage.** Re-test webcam recording (Safari records MP4) and
    printing (each browser's PDF viewer) in Chrome, Safari and Firefox.
