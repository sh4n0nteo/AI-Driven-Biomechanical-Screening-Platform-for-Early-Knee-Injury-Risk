# Landing Screen: UI proof of concept

A browser-based screening tool for drop vertical jump (DVJ) landings. A clip is
checked, body landmarks are tracked, landing events are found, joint angles
are measured, a classifier flags or does not flag the landing, and the result
is explained against the Landing Error Scoring System (LESS). Everything runs
on the device; nothing is uploaded or saved.

**What the output means:** whether the landing shows an elevated-risk landing
pattern, i.e. agreement with LESS (score ≥ 5, Padua et al., 2015). It is a
screening aid, not a clinical assessment, and every result screen and report
page says so.

**Status:** the interface is complete and runs on a **mock pipeline** behind the
real interfaces. Landmarks are synthetic and the model is a hand-weighted
linear stand-in, so every number is demo data; a persistent "Demo data" pill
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
> rule file shared with the Python pipeline). Clone with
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
| A · Elevated pattern | Knees in and straight at contact, upright trunk, narrow stance | Two-view | Flagged, LESS 8, confidence High |
| B · Single view | Soft, aligned landing; side-view items skipped or estimated | Single-view | Not flagged, LESS 0 (10 of 17 measurable) |
| C · Low confidence | Foot landmarks drop below the confidence gate during the landing | Two-view | Unable to assess (failure screen) |
| D · Model and checklist disagree | Knees cave in; otherwise soft and well flexed | Two-view | Model flags, LESS 4: disagreement banner, confidence capped |
| E · No landing | Squat on the floor, no drop from the box | Two-view | Unable to assess (failure screen) |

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
flutter test                   # 183 tests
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
| **Results** | Verdict with confidence and the LESS line, synced skeleton player and event timeline, "What drove this result" (signed attributions), the 17-item LESS checklist (tap to jump to the scored frame), knee and FPPA curves, quality and provenance |
| **Failure screens** | Replace the verdict when a trial cannot be assessed: which joints failed and when (also hatched on the timeline), or what was checked for a landing; three re-record tips; Try again / Use a demo trial |
| **Report** | A4 preview, Print, Download PDF; built in the browser |
| **Session** | Every trial in this tab, verdict and disagreement chips, counts, Clear session |
| **Methodology** | What the screen does and does not do, the pipeline, how the decision is made, every LESS rule with its status and source, limitations, data and versions |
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
confidence and the model–checklist agreement. The real pipeline replaces the
synthetic landmarks and the mock model, and should reuse the rest.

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
| 3. Disclaimer on every result | `Disclaimer` in the verdict card, the failure card and on every report page | Widget tests for the three verdict states, both failure states and the report pages |
| 4. Risk never by colour alone | `RiskStyle` = colour + icon + label; single risk colour; PDF glyphs drawn as vectors | `gallery_test`; `contrast_test` (WCAG AA for every token pair) |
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
                               features, LESS rules and scoring, risk, explanation, pipeline interface
    data/mock/                 seeded synthetic DVJ generator, demo fixtures A-E, linear model with exact SHAP,
                               MockScreeningPipeline
    features/                  capture, processing, results, report, session, methodology, runtime, home, gallery
    l10n/strings.dart          every user-visible string
  test/                        domain, data, design system, policy, feature and flow tests
  tool/build_web.sh            release build + CSP
  tool/network_audit.mjs       automated privacy audit
  web/                         index.html (CSP placeholder), flutter_bootstrap.js (font fallback)
shared/less_rules.json         LESS rules shared with the Python pipeline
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
| Confidence always written "Confidence: High" | "High" next to a risk verdict reads as high risk | A bare band label |
| Synthetic skeleton on a neutral backdrop, even for uploads | Drawing a synthetic skeleton over the user's real video would look like real tracking | Overlaying mock landmarks on the uploaded clip |
| Report always on the light palette | Paper is paper | Following the screen theme |

### Screening logic

| Choice | Why | Rejected |
|---|---|---|
| The classifier decides the verdict; the LESS checklist is shown as rule-based evidence | The model is the project's contribution; the checklist is the baseline it is compared against | Verdict = checklist score (the model would only do pose); 17 per-item classifiers (overfit on a capstone dataset) |
| Disagreement caps confidence at Moderate and shows a banner | Honest about uncertainty without inventing maths to blend a score with a count | Averaging the two |
| Classifier cut-off selected on validation data (recall at a minimum precision) | Screening values sensitivity; the precision floor limits false flags | A fixed 0.5 (kept only as the mock's placeholder) |
| LESS ≥ 5, compared with `>=`, one value | Published cut-off (Padua et al., 2015); one source of truth | Hard-coded in several places |
| Every LESS value in `shared/less_rules.json`, tagged | The app and the Python labels must use identical rules; every operational choice is visible | Constants in Dart and a copy in Python |
| Items 5 and 15 measured against the hip–midfoot line, in hip widths | A vertical through the midfoot flags most wide-stance landings (an aligned leg slants inward); hip width does not foreshorten as the knee bends | A vertical through the midfoot; thigh-length normalising |
| Item 16 on summed trunk + hip + knee displacement | The published definition covers all three | Knee displacement alone |
| Item 17 built from its published definition | Faithful to LESS; the overlap with other items is part of LESS itself | A count of flagged items; an FPPA threshold |
| Single-view: knee flexion estimated (±7°), side-only items skipped, confidence lowered | One camera is the realistic field setup; the screen says what it could not measure | Refusing single-view; scoring side-view items from the front view |
| Quality gate on consecutive low-confidence frames | Brief dropouts are normal; sustained ones during the landing make the result unreliable | A per-frame gate (too strict); none (unsafe) |

### Data and runtime

| Choice | Why | Rejected |
|---|---|---|
| Seeded 3D synthetic DVJ projected to two cameras | Deterministic tests, and every displayed number is computed by the real domain code from landmarks | Hand-typed numbers per screen |
| Trailing leg holds its angle while the pelvis tilts | A late foot in the air should not fold its knee | Folding the knee to reach the floor (gave a 39° artefact) |
| Mock model is linear with exact SHAP (φᵢ = wᵢ(xᵢ − μᵢ)) | Attributions sum exactly to the model output, so the UI's additivity is testable | Made-up attribution numbers |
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
| Model | Hand-weighted linear model, exact SHAP, placeholder cut-off 0.5 | Trained model and its validation-selected cut-off |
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
6. **Classifier and explanations.** Export the trained model (coefficients
   JSON for a linear model; ONNX or similar otherwise), its calibration and
   cut-off. A non-linear model needs SHAP computed in the browser
   (TreeSHAP for trees) or a different explanation method. Confidence bands
   are a heuristic today and should be validated.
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
