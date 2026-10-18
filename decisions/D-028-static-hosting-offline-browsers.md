# D-028 Static hosting, offline cache and cross-browser evaluation

- **ID:** D-028
- **Date:** 2026-10-18
- **Status:** PROPOSED (owner decision 2026-10-18; SV sign-off pending). Points 1–5 and the
  deployed-URL measurements of 7 are superseded by D-029 (no public deployment); the
  cross-browser evaluation (6, 7) stands as evidence.

Recorded before any code of the hosting session. No change to the pipeline, the model or any
number: this decision is about where the build is served from, what the browser may keep, and
how the app is measured in other browsers.

## What changed
1. **Host: Cloudflare Pages** (`*.pages.dev`).
   - The repository is private, and GitHub Pages needs a public repository on this plan.
   - Requirements: the host serves static files only, injects no script or analytics (Web
     Analytics stays off), and works with the build's CSP. A `_headers` file also sends the
     CSP as a response header.
   - Verified, not assumed: every manifest file fetched from the deployed URL must have its
     manifest SHA-256, and `tool/network_audit.mjs` runs against the deployed URL as well as
     localhost.
   - **Precondition:** the owner confirms that OpenCap's terms allow redistributing a model
     derived from the data. D-022 records this as unconfirmed, and a public URL distributes
     `model_v1c_d.json`. Until then there is no public deploy; everything else is built and
     measured on localhost.
2. **The pose model is served in two parts.**
   - Pages refuses files over 25 MiB, and `pose_landmarker_heavy.task` is 30,664,242 B.
   - `tool/build_web.sh` splits it into `models/pose_landmarker_heavy.task.0` and `.1`, each
     under 20 MiB, and writes `models/pose_landmarker_heavy.task.parts.json` with the parts and
     MODELS.md's SHA-256.
   - The pose worker fetches the parts, joins them, checks the SHA-256 and passes the bytes as
     `modelAssetBuffer`. MediaPipe gets the same bytes. A mismatch is `MODEL_LOAD` (the
     system-error callout, D-027 3).
   - The Chrome parity rows check the landmarks bit for bit against the stored GPU run, which
     re-tests this.
3. **Offline (NFR2): a hand-written service worker, `web/sw.js`.**
   - **Why not Flutter's:** Flutter 3.47's generated `flutter_service_worker.js` is a stub
     that unregisters itself and reloads its clients; the PWA strategy flag is gone. Flutter no
     longer provides offline caching. Its old worker cached what was fetched at runtime, which
     is what this rule must exclude. The stub is left unlisted and unregistered.
   - **Manifest.** The build writes `asset_manifest.json` (`{build, files: {path: sha256}}`)
     and inlines it into `sw.js`, so any change to the build changes the worker's bytes.
     - Included: every file the app can load. That is the app JS and index, fonts and assets,
       the CanvasKit variants a JS build can pick, the tasks-vision bundle and wasm, the pose
       worker, the .task parts, and the model and config JSON.
     - Excluded: `*.symbols`, the skwasm, skwasm_heavy, wimp and webparagraph renderers (not
       loadable without `--wasm`), Flutter's stub worker, `sw.js` itself.
     - Every audit asserts that each same-origin GET is a manifest file, so a file missing
       from the manifest is a failure, not a silent gap.
   - **install:** fetch each listed file (`cache: 'reload'`), check its SHA-256, put it into
     `aclscreen-<build>`. Any mismatch fails the install, and the old build stays.
   - **activate:** delete every other `aclscreen-*` cache.
   - **fetch:** only same-origin GETs whose path is in the manifest are answered (navigations
     map to `index.html`), from this build's cache, else from the network **without caching**.
     Nothing else is intercepted. The worker never writes to the cache outside install.
   - Registered from `flutter_bootstrap.js` after `load`, so the first load's bandwidth goes to
     the app. A debug run has no generated worker, so nothing is registered there.
   - `check_hashes.sh build` checks the manifest against the built files, the parts against
     MODELS.md, and that `sw.js` embeds the same manifest.
4. **Update flow: never a mixed build.**
   - No `skipWaiting`, no `clients.claim`. A new build installs into its own cache and waits
     until every tab of the app is closed.
   - A page is served only by the worker it started with, so it gets files from one build only.
   - Cost: a stale build is served until all tabs close.
5. **Storage rule (NFR1 with NFR2).**
   - Cache Storage may hold only one cache, `aclscreen-<current build>`, whose entries are
     exactly manifest paths with matching SHA-256s. The service-worker registration is build
     code.
   - No IndexedDB, localStorage, sessionStorage, OPFS or cookies.
   - **A user file, landmark, feature or result in any storage is a failure.**
   - One shared check (`tool/storage_audit.mjs`) enforces it after real runs, in the network
     audit, the parity harness and the offline test.
   - `source_policy_test` keeps the storage ban in `lib/`. The only exceptions are `web/sw.js`
     and the one registration line in `web/flutter_bootstrap.js`.
6. **Browsers on this Mac.**
   - Google Chrome.
   - Edge: not installed, reported as such.
   - Firefox: Mozilla's release is not installed. Playwright's Firefox build runs instead,
     labelled "Playwright Firefox build, not a Firefox release".
   - Real Safari via `safaridriver`.
   - Playwright WebKit, reported separately and labelled "not Safari".
   - A browser that differs or is too slow is a reported result, never tuned.
7. **Measurement methods, fixed before any number.**
   - **Cold load** (Chrome only, because only CDP throttles): 20 Mbps down, 5 Mbps up, 40 ms
     RTT, a fresh context, the deployed URL, 10 runs.
     - "First frame" = navigation start → Flutter's `flutter-first-frame` event (L3 < 5 s).
     - "Offline-ready" = navigation start → the service worker is activated, reported
       alongside it.
   - **Warm load:** a second navigation in the same context, same throttle, worker active
     (L3 < 2 s).
   - **Bundle:** gzip -9 of the manifest files minus models (L3 < 8 MB). Bytes actually
     transferred on a cold load are reported too. The .task and the model JSON are reported
     separately.
   - **Offline:** Chromium, deployed URL.
     1. First load; wait until the worker is active.
     2. `context.setOffline(true)`, then reload.
     3. A full real two-view run of `subject7_DJAsym3` through the UI.

     Pass = the estimate shown equals D-027's value for that trial, no request reaches the
     network, and the storage rule holds.
   - **Per browser** (on the localhost e2e build, because the test hook is never deployed):
     - whether the app loads, and the pose delegate that ran (from the hook);
     - `subject7_DJAsym3` two-view, 10 runs, median and IQR of the wall time (NFR3);
     - **longest main-thread task (NFR4):** the Long Tasks API exists only in Chromium.
       Everywhere, a 10 ms `setInterval` heartbeat records the longest gap. Chrome reports
       both, as a calibration;
     - **memory (NFR6):** Chrome uses the CDP JS heap plus renderer RSS. The others use the
       RSS of their content processes, an upper bound.
   - **Parity subset, fixed now:** the first included trial of each subject plus the NFR
     trial. That is subject2_DJ1, subject3_DJ1, subject4_DJ1, subject5_DJ1, subject7_DJ2,
     subject8_DJ1, subject9_DJ2, subject10_DJ1, subject11_DJ1 and subject7_DJAsym3.
     - Reported: the estimate delta against the Chrome result, with the delegate. Firefox and
       WebKit landmarks are known to differ from Chrome's by about 0.7 px (P6b), so there is
       no pass/fail on the estimate.
     - Checklist items: exact match or a reported mismatch.
   - **Safari's upload path:** safaridriver can't drive a file chooser. The harness intercepts
     `HTMLInputElement.click` and sets the files through `DataTransfer`. This differs from the
     Playwright browsers' file chooser and is stated with the numbers.

## Why
- **NFR2 needs a cache, and NFR1 forbids keeping user data.** A worker that caches only
  hash-checked build files, and nothing at runtime, satisfies both. The storage rule makes the
  difference checkable rather than a promise.
- **Flutter no longer ships an offline worker**, so a hand-written one is the only option, and
  it can be small enough to read in full.
- **One cache per build with no skipWaiting** is the simplest update flow that can't serve a
  mixed old/new build.
- **Splitting the model** is the smallest change that fits the host's file limit without a
  second origin. A second origin would break the CSP's `'self'`.

## What it invalidates
- app/README: rule 5's "no service worker" and the storage audits' "Cache Storage 0".
- D-027 6: "nothing written to … Cache Storage" becomes "only manifest files, as above".
- `source_policy_test`'s blanket ban on `serviceWorker` / `caches.open` in `web/`.

## Thesis sections to update
- Ch3 deployment and NFR2: static host, service worker, storage rule.
- Ch4 deployment, load measurements and cross-browser evaluation.
- Ch5 limitations: one Mac; no Edge and no Firefox release; Safari's upload path; a stale
  build is served until all tabs close; the first analysis of a cold visit waits for the model.

## SV sign-off date
