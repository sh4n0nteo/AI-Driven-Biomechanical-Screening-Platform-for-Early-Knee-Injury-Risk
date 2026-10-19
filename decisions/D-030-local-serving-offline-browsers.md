# D-030 Local static serving, offline cache and cross-browser evaluation

- **ID:** D-030
- **Date:** 2026-10-18
- **Status:** PROPOSED (owner decision 2026-10-18; SV sign-off pending)

Recorded before any code of this session. No change to the pipeline, the model or any number.
It supersedes D-029's NFR2 and storage-rule wording; D-029's "no public deployment" stands.

## CP1, quoted
- **Table 3.2, phase-5 gate:** "End-to-end run completes in Chrome, Edge and Firefox from a
  static host with no backend service."
- **§3.2.1:** assets are fetched from a static host and cached by a service worker, and the app
  is fully functional offline after that.
- **Table 3.13:** "Asset delivery: static host with service-worker caching".
- **Table 3.17:** the bundle size is specified "gzipped".

**D-029 departed from CP1** when it met NFR2 "by local serving, no service worker". This
decision restores the CP1 design: a static host, with service-worker caching. The host is the
demo machine itself.

## What changed
1. **Serving: `app/tool/serve.mjs`.** It is the static host of the phase-5 gate.
   - Node built-ins only, no new dependency.
   - Serves `build/web` and nothing else: GET and HEAD for existing build files, 404 for
     anything else, and paths are never allowed to leave the build directory. No other
     routes and no backend.
   - Correct MIME types: `.wasm` as `application/wasm`, `.mjs` / `.js` as `text/javascript`,
     `.json` as `application/json`, the `.task` model as `application/octet-stream`.
   - Sends the build's CSP as a response header too. The `<meta>` CSP does not reach
     workers; the header does.
   - `Cache-Control: no-cache` on `index.html`, `sw.js` and `build.json`, so a new build is
     picked up.
   - **Compression:** gzip only (no Brotli), because Table 3.17 specifies "gzipped". It
     applies when the request accepts gzip and the file is compressible (not `.task` or
     `.png`).
   - **Binding:** `127.0.0.1` by default (a secure context, so no certificate is needed).
   - **Public deployment stays out of scope (D-029).** A local static server meets the
     phase-5 gate as worded: a static host with no backend service. Public hosting would
     add only reach, which a local demo for examiners doesn't need. It would also bring back
     redistribution of the OpenCap-derived model.
2. **LAN mode for phones.**
   - **Why it's needed:** a phone reaches the app at a non-localhost address. Browsers treat
     plain HTTP there as insecure, which disables service workers, WebCodecs (the frame
     decoder) and `crypto.subtle`. Without a secure context the app can't run pose on a phone
     at all. The camera is not the reason: webcam recording is off (D-027 2).
   - **Android (primary route):** USB port forwarding via `chrome://inspect` (localhost on
     the phone is a secure context; no certificate).
   - **iPhone:** `serve.mjs --https --cert … --key …` binds the LAN address, only with that
     explicit flag. It uses a locally generated certificate (mkcert, installed and trusted by
     the owner).
   - The steps are in the spike README.
3. **Offline (NFR2): a hand-written service worker, `web/sw.js`.**
   - **Why not Flutter's:** Flutter 3.47.7 still writes `flutter_service_worker.js`, but it is
     a stub that skips waiting, unregisters itself and reloads its clients. The PWA strategy
     flag is gone, so Flutter no longer provides offline caching. The stub is left unlisted
     and unregistered.
   - **Manifest.** `tool/build_web.sh` writes `asset_manifest.json`:
     `{build, files: {path: sha256}}`, plus the exclusion pattern. `build` is a hash of the
     file list. The manifest is inlined into `sw.js`, so any rebuild makes the browser see a
     changed worker.
     - **Included:** every file the app can load. That is the app, fonts and assets, the
       CanvasKit variants a JS build can pick, the tasks-vision bundle and wasm, the pose
       worker, the `.task` model (one file: a local server has no file-size limit), the
       model and config JSON, and `build.json`.
     - **Excluded:** `*.symbols`, the skwasm, skwasm_heavy, wimp and webparagraph renderers
       (not loadable without `--wasm`), Flutter's stub worker, `sw.js` itself.
     - Every audit asserts that each same-origin GET is a manifest file.
   - **install:** fetch every listed file (`cache: 'reload'`), check its SHA-256, put it into
     `aclscreen-<build>`. Any mismatch fails the install and deletes that cache; the old
     build stays.
   - **fetch:** cache-first, and only for same-origin GETs of manifest paths (navigations map
     to `index.html`). On a miss it fetches from the network **without caching**. It never
     writes to the cache outside install.
   - **activate:** delete every other `aclscreen-*` cache.
   - **Registered in release builds only.** `build_web.sh` adds the registration line to the
     build's `flutter_bootstrap.js`; `web/` has none. So `flutter run` never registers a
     worker.
     - `serve.mjs` uses its own fixed port (8080 by default), and a worker is scoped to its
       origin, so a release cache never serves a dev run.
4. **Update flow: never a mixed build.**
   - No `skipWaiting`, no `clients.claim`.
   - A new build installs into its own cache and takes over only once every tab of the app is
     closed.
   - A page is served only by the worker it started with.
5. **Storage rule (NFR1 with NFR2).**
   - Cache Storage may hold only one cache, `aclscreen-<current build>`, whose entries are
     exactly manifest paths with their manifest SHA-256s.
   - No IndexedDB, localStorage, sessionStorage, OPFS or cookies.
   - **A user file, landmark, feature or result in any storage is a failure.**
   - `tool/storage_audit.mjs` checks this after real runs, in every audit and harness, with a
     positive control (constructed bad storage must be flagged).
   - `source_policy_test` keeps the storage ban in `lib/`. The only exception is `web/sw.js`.
6. **Build hash in the app.**
   - The home footer and Runtime details show "Build `<hash>`", read from `build.json`.
     Because `build.json` is served cache-first by the worker, the hash shown is the build
     actually running.
   - Use it to check which cached build is live before a demo. A build not made by
     `build_web.sh` shows "development build".
7. **Browsers.**

   | Browser | How it runs | Measured |
   |---|---|---|
   | Google Chrome | installed, Playwright channel `chrome`, headed | full metric set |
   | Microsoft Edge | installed, Playwright channel `msedge`, headed | full metric set |
   | Safari | real Safari via `safaridriver` | full metric set |
   | Playwright Firefox | Playwright's build, labelled **"not a Firefox release"** | the 10-run metrics |
   | Firefox | the release, over WebDriver BiDi: Node's built-in WebSocket, no new dependency | **one gate run**: load plus one full real analysis |
   | Playwright WebKit | reported separately, labelled **"not Safari"** | full metric set |

   A browser that differs or is slow is a reported result, never tuned.
8. **Measurement methods, fixed before any number.**
   - **Serving for every measurement:** `serve.mjs` (gzip on). The harnesses use its request
     handler. The server-stopped offline test kills the `serve.mjs` process.
   - **Throttling:** `serve.mjs --throttle-mbps 20 --rtt-ms 40`.
     - It is **server-side bandwidth shaping, not full network emulation.** All responses share
       one 20 Mbps budget, and each response's first byte is delayed by 40 ms.
     - It applies the same way to every browser, and to the worker's precache.
     - In Chrome, CDP `Network.emulateNetworkConditions` (20 Mbps / 40 ms, page requests only)
       is reported alongside as a cross-check, with the server unthrottled.
   - **Cold load:** a fresh profile or context, navigation start → Flutter's
     `flutter-first-frame` (L3 < 5 s).
   - **Cold time to first result:** a first visit → the first analysis's result rendered, with
     the harness acting as soon as the UI allows. It includes the model download and any
     precache still running. It is reported **in the same table as cold load**, so neither
     number is read without the other. It is not an NFR3 measure.
   - **Warm load:** a reload with the worker active, same throttle (L3 < 2 s).
   - **Bundle:** gzip -9 of the manifest minus models, and of what each browser actually
     loaded (L3 < 8 MB). The models (`.task`, model JSON) are reported separately.
   - **Offline:** after the first load and a complete cache, a full real two-view analysis of
     `subject7_DJAsym3` through the UI, done twice:
     1. Chrome with Playwright's offline mode;
     2. with the `serve.mjs` process stopped, in Chrome and in Safari.

     Both must complete. Pass = the estimate shown equals D-027's, no request reaches the
     network, and the storage rule holds.
   - **Per browser:**
     - whether it loads, and the delegate that ran;
     - the NFR trial `subject7_DJAsym3`, two-view, 10 runs, median + IQR (NFR3);
     - the longest main-thread task (NFR4): the Long Tasks API in Chromium. Everywhere a
       10 ms heartbeat's longest gap is also recorded, calibrated on Chrome. Non-Chromium
       values are **labelled approximate**;
     - peak JS heap (NFR6) where the browser exposes it: Chromium only, via CDP. Elsewhere
       it isn't exposed, and the RSS of the content processes is given as an upper bound,
       labelled as such;
     - parity on the fixed subset (D-028 7): subject2_DJ1, subject3_DJ1, subject4_DJ1,
       subject5_DJ1, subject7_DJ2, subject8_DJ1, subject9_DJ2, subject10_DJ1, subject11_DJ1
       and subject7_DJAsym3.
       - Chrome must reproduce the offline chain bit for bit.
       - The others report the estimate delta against Chrome (landmarks differ by about
         0.7 px, P6b) and the checklist items exactly.

## Why
- **CP1 specifies a static host with service-worker caching** (Table 3.13, §3.2.1). The phase-5
  gate needs only a static host with no backend. A local `serve.mjs` is both, without public
  hosting.
- **A worker that caches only hash-checked build files, never at runtime, gives NFR2 without
  weakening NFR1.** The storage rule makes that checkable.
- **One cache per build with no skipWaiting** is the simplest update flow that can't mix builds.
  Release-only registration on its own port keeps dev runs off any cache.
- **Server-side shaping** is the only throttle that applies identically to every browser,
  including the worker's fetches. CDP stays as the Chrome cross-check.

## What it invalidates
- D-029: "NFR2 is met by construction … not met by a cache", and its storage rule (D-027 6's
  "nothing in Cache Storage"). Now: the worker cache, under rule 5 above.
- app/README: rule 5's "no service worker".
- The D-028 spike's numbers stay as that build's evidence. This session re-measures on its
  own build.

## Thesis sections to update
- Ch3 §3.2.1, Table 3.13: local static host (`serve.mjs`), the service worker, the storage
  rule; LAN/HTTPS for phones.
- Ch4: serving setup, load (with cold time to first result), offline tests, cross-browser
  evaluation.
- Ch5 limitations:
  - one Mac;
  - shaping, not full emulation;
  - real Firefox gate only;
  - approximate non-Chromium long tasks;
  - cross-browser estimate differences;
  - a stale build served until all tabs close.

## Addendum (2026-10-19, owner decision): one download on the first visit

Recorded before the code. Diagnostic: one cold Chrome visit plus its first analysis, with
`serve.mjs` shaped to 20 Mbps / 40 ms. Every response was logged at the server (path, bytes
on the wire, `sec-fetch-dest`, `cache-control`) and attributed to page, worker or service
worker by Playwright.

### Before
**84.13 MB on the wire in 85 responses. The first result came at 43.8 s.**

| File | Requests | On the wire | Who |
|---|---|---|---|
| `pose_landmarker_heavy.task` | **2** | **61.33 MB** | the precache (7.8–34.4 s) and the page's pose worker (12.1–35.8 s), overlapping |
| tasks-vision `.wasm` | 2 | 7.71 MB | page, then precache |
| `canvaskit/chromium/canvaskit.wasm` | 2 | 4.16 MB | page, then precache |
| `main.dart.js` | 2 | 2.35 MB | page, then precache |

**Cause:**
- On a first visit the page isn't controlled by the worker (no `clients.claim`, D-030 4).
  So everything the page fetches goes to the network, and the install downloads the same
  files again with `cache: 'reload'`.
- **Registration is already after the load event:** `/sw.js` was requested 1,537 ms after
  navigation start, and `loadEventEnd` was at 1,515 ms. Nothing to move.

### Fix
1. **Revalidate instead of re-download.**
   - `serve.mjs` sends a strong `ETag` per representation: the file's SHA-256, with a `-gz`
     suffix for gzip. It answers a matching `If-None-Match` with 304.
   - The install fetches with `cache: 'no-cache'` instead of `'reload'`. Files the page
     already loaded come back as 304s from the HTTP cache.
   - **The SHA-256 check still applies to every body.** On a mismatch the install retries
     once with `'reload'`, then fails as before.
2. **A first-visit hand-off, so the model is fetched once, into the cache.**
   - **The build id is in the page.** `build_web.sh` writes the build id into the build's
     `flutter_bootstrap.js`. The id is computed with a placeholder there, then substituted, so
     the id still covers the bootstrap.
   - **The page asks.** Only when the page has no controller (a first visit), once this
     registration's worker is active, the page sends it `{claim: <page build>}`.
   - **The worker claims only if both hold:**
     - the build equals its own;
     - the requesting page is the only window in scope it doesn't control.

     Otherwise it refuses, and the page simply stays on the network, as now. **So no page is
     ever served by another build's worker. D-030 4 (never a mixed build) holds.**
   - **The pose stage waits for the hand-off, on a first visit only.** It waits for the claim,
     a refusal, or the install failing. The pose worker is then created by a controlled page,
     so it reads the model and tasks-vision from Cache Storage. Later visits are already
     controlled and don't wait.
   - **Nothing user-derived is cached.** The cache is still written only during install, with
     manifest files and their hashes (D-030 5). The hand-off changes who serves a request,
     not what is stored.

**Expected:** about 44 MB on the wire, and the first result in about 25–28 s. The after-numbers
are measured with the same diagnostic (`tool/first_visit_requests.mjs`) and recorded below,
with cold time to first result re-measured in every browser.

### After (2026-10-19; `ml/spikes/2026-10-18-local-serving-offline-browsers/`)
- **Same diagnostic, release build `b3090ead8f82e07e`: 43.63 MB on the wire in 80 responses;
  the first result at 27.5 s.**
  - The `.task` is fetched **once** (by the precache; the page then reads it from the cache).
  - tasks-vision is fetched once.
  - `main.dart.js` and `canvaskit/chromium/canvaskit.wasm` are each fetched once, then
    revalidated with a 304.
- **`sw.js` is still requested after the load event** (1,543 ms; load at 1,482 ms).
- **Hand-off guard:** one first-visit tab is claimed; two at once are both refused.
- **Update flow still never mixes builds.** Offline still passes in Chrome (offline mode, and
  the server process killed) and Safari.
- **Cold time to first result, re-measured** at 20 Mbps shaping:

  | Browser | Before | After |
  |---|---|---|
  | Chrome | 41.3 s | **26.8 s** |
  | Edge | not measured | **25.7 s** |
  | Safari | 43.4 s | **30.5 s** |
  | Firefox release (1 run) | not measured | **27.5 s** |
  | Playwright WebKit | 42.5 s | **30.2 s** |
  | Playwright Firefox | 55.2 s | **36.3 s** |

## Addendum 2 (2026-10-19, before merging): Firefox release, memory protocol, NFR10, CPU
Measurement and documentation only; no app behaviour changed. Results:
`ml/spikes/2026-10-18-local-serving-offline-browsers/README.md`.

1. **Firefox is the release (158.0) on the full suite.** Playwright's Firefox build moves to an
   appendix labelled "not a Firefox release".
   - On GPU, Firefox 158 gives exactly the same estimates as Playwright's build on all 10
     trials.
   - NFR3: 9.3 s median.
   - NFR4: heartbeat median 40 ms, but intermittent gaps of about 1 s (1 of 10 reported runs,
     the first-ever run, and one aborted run), so NFR4 is not met in the worst case.
   - Memory: the app's content process is attributed by its growth during the run, because
     about:processes and about:memory need privileged access that WebDriver BiDi doesn't give.
     Its peak is 0.72–0.87 GB per run.
2. **Memory returns to baseline (CP1 §3.2),** measured with one tab and 10 consecutive runs,
   returning to the start screen and waiting 10 s after each.
   - It returns in Chrome, Edge and Safari, with no growth.
   - Firefox stays within its pre-run range, with a drift over runs 2–8 that 10 runs can't
     resolve.
   - No `<video>` element and no worker is alive after a result, so the decoded-video
     hypothesis is ruled out.
   - The results screen holds about 25–30 MiB of JS heap, released when leaving it.
   - The JS heap at rest grows by about 1 MiB per run: the in-memory session, by design. Not a
     leak; no fix proposed.
3. **NFR10: not met** as the same outcome everywhere.
   - The three subject5_DJ1 refusals fail safe, at the landmark-gap gate.
   - subject11_DJ1 in WebKit is the one reassuring flip. Its initial contact moves from frame
     71 to 82, because the descent window starts later (two near-equal velocity dips). Chrome's
     trace has a second acceleration peak at 82 (89.5 % of the winner), on the force-plate
     contact (82.6). The lab label is 1, so the reassuring call is correct on this trial.
4. **CPU pose, measured only (D-020's GPU default stands):**
   - Chrome and Edge are bit-identical to each other and to the stored D-020 CPU landmarks.
   - Safari and Firefox are not: same state on 8 / 10, largest deltas 0.449 and 0.894, and
     every flip goes towards "inconclusive".
   - CPU costs 2.9–4.3× the GPU time, so NFR3 is missed on CPU everywhere.

## SV sign-off date
