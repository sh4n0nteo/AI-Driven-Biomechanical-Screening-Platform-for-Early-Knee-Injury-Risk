# 2026-10-18 Local static serving, offline cache and cross-browser evaluation (D-030)

**This machine only:** Apple M4, macOS 26.6.2. Methods are fixed in D-030 8 and its addendum,
before any number. Measured 2026-10-19, after the first-visit fix (D-030 addendum).

| Build | Hash | Use |
|---|---|---|
| Release | `b3090ead8f82e07e` | the demo build: bundle, offline, update, first-visit measurements |
| e2e twin | `73751737c6d58429` | the same build plus `--dart-define=ACLSCREEN_E2E=true`, for the harness's test hook. Never served to examiners |

Both builds have 49 manifest files.

## Questions
1. Does the release build run from a local static host with no backend (the CP1 phase-5
   gate, Table 3.2), and work offline after the first load (§3.2.1, NFR2)?
2. Does it do so without storing anything a user provides or produces (NFR1)?
3. How does it load (L3), and how does it run in each browser on this Mac (NFR3–6, NFR10)?

## Serving setup
- **`app/tool/serve.mjs`** (Node built-ins only).
  - Serves `build/web` and nothing else: GET and HEAD for build files, 404 for anything else,
    405 for other methods.
  - MIME types (`.wasm` as `application/wasm`, `.task` as `application/octet-stream`, JSON)
    and the build's CSP as a response header.
  - Compression: gzip only.
  - `no-cache` on every response, plus a strong ETag (the SHA-256, with `-gz` for gzip), so an
    unchanged file revalidates as a 304.
  - Binds `127.0.0.1:8080`.
- **`node tool/serve_check.mjs` passes:**
  - MIME types, the CSP header, gzip on `.wasm` and not on `.task`;
  - ETags per representation, 304 on a match, 200 otherwise;
  - 404 for missing files and four path-traversal forms; 405 for POST;
  - shaping: 1 MB at 20 Mbps + 40 ms took about 465 ms (want about 440), and two 0.5 MB files
    sharing the budget took about 405 ms.
- **Every measurement is served by it.**
  - `network_audit.mjs`, `e2e_parity.mjs` and `first_visit_requests.mjs` use its handler.
  - `load_offline.mjs` runs it as a child process, and the "server process killed" test kills
    that process.
- **Throttling: `--throttle-mbps 20 --rtt-ms 40`.** This is **server-side bandwidth shaping,
  not full network emulation**. All responses share one 20 Mbps budget, and each response's
  first byte waits 40 ms. The same holds for every browser and for the worker's precache.
  - The Chrome cross-check uses CDP instead (20 / 5 Mbps, 40 ms, page requests only; server
    unthrottled).
  - Its runs 2–5 received 3.30 MB against 5.23 MB on run 1, although each run uses a fresh
    context. Unexplained, so the shaped runs are the primary figures.

### Browsers

| Name used here | What it is | Driven by |
|---|---|---|
| Chrome | Google Chrome 155.0.8059.80 | Playwright channel `chrome`, headed |
| Edge | Microsoft Edge 155.0.4283.62 | Playwright channel `msedge`, headed: full metric set |
| Safari | Safari 26.6.2 | `safaridriver` (WebDriver) |
| Firefox (release) | Firefox 158.0 | WebDriver BiDi over Node's built-in WebSocket (no new dependency): the **gate run** (one full analysis, plus one cold / warm load) |
| Playwright Firefox | build 151.0 (revision 1532), **not a Firefox release** | the 10-run metrics |
| Playwright WebKit | build 26.5, **not Safari** | headed |

**How the scripted browsers (Safari, Firefox release) differ:**
- **Uploads:** WebDriver can't drive a file chooser. The harness replaces
  `HTMLInputElement.prototype.click` for file inputs and hands over the clip through
  `DataTransfer`, fetched from a harness-only route (`/__clip/`) that is never part of
  `serve.mjs`.
- **Cold load:** they use First Contentful Paint (FCP), because no listener can be injected
  before the page. In the Playwright browsers FCP reads 0.06–0.10 s after Flutter's
  first-frame event.

**Edge and release Firefox first launch:** both were installed by Homebrew and still carried
macOS's quarantine flag. Neither started under automation until the owner opened each once
(Edge timed out at launch; Firefox's BiDi server never started).

## First visit: one download (D-030 addendum)
Diagnostic: one cold Chrome visit plus its first analysis, shaped to 20 Mbps / 40 ms. Every
response was logged at the server (path, status, bytes on the wire) and attributed by
Playwright (`first_visit_requests.mjs`).

| | Before (`first_visit_requests_before_raw.json`) | After (`first_visit_requests_after.json`) |
|---|---|---|
| On the wire | 84.13 MB, 85 responses | **43.63 MB**, 80 responses |
| `pose_landmarker_heavy.task` | **2 downloads**, 61.33 MB (precache and page, overlapping) | **1 download**, 30.66 MB (precache; the page then reads it from the cache) |
| tasks-vision `.wasm` | 2 downloads | 1 |
| `main.dart.js`, `canvaskit/chromium/canvaskit.wasm` | 2 downloads each | 1 download, then a **304** on the worker's revalidation |
| First result | 43.8 s | **27.5 s** |
| `sw.js` requested (after navigation start) | 1,537 ms, load event at 1,515 ms | 1,543 ms, load event at 1,482 ms |

`sw.js` is requested **after the load event in both**, so registration did not need moving.

**Hand-off guard** (`handoff_guard.json`): one first-visit tab is claimed; two first-visit tabs
at once are both refused and stay on the network. So the rule against mixed builds holds.

## Numbers

### Storage rule (NFR1 with NFR2)
- **`check_hashes.sh build`:**
  - 49 manifest files, each with its SHA-256;
  - every other built file matches the exclude pattern;
  - the `.task` matches MODELS.md;
  - `build.json` names the build, and the bootstrap carries the same id.
- **Network audit** (every route plus a whole session with a real two-view upload): **PASS**.
  - 0 external requests, and 0 same-origin GETs outside the manifest.
  - Storage: cache 49/49 manifest files; IndexedDB 0, localStorage 0, sessionStorage 0, OPFS 0,
    cookies 0.
- **The storage rule held after every recorded run in every browser.**
- **Positive control** (`storage_positive_control.json`): all 10 bad cases flagged, the clean
  one passes.
  - In Cache Storage: an upload, a result, a wrong hash, a foreign cache, an old build's cache.
  - Elsewhere: localStorage, sessionStorage, IndexedDB, OPFS, cookies.

### Update flow (`update_flow.json`): PASS, never a mixed build
| Step | Served | Caches |
|---|---|---|
| A cached | A | A |
| serve.mjs restarted with build B, same tab reloaded | **A** | A + B (B waiting) |
| every tab closed, new tab | **B** | B only |

### Offline: a full real analysis after the first load, with the network cut
NFR trial `subject7_DJAsym3`, two-view, through the UI, after the cache held 49/49 files:

| Browser | How the network was cut | Result | Network | Storage | Verdict |
|---|---|---|---|---|---|
| Chrome | Playwright offline mode | "Estimate 2.3" (D-027 2.295), 8.5 s | 0 responses | held | **PASS** |
| Chrome | **`serve.mjs` process killed** | "Estimate 2.3", 8.4 s | 0 responses | held | **PASS** |
| Safari | every app request's connection destroyed by the server (the clip route alone stays up, as the file picker) | inconclusive 3.019 = Safari's own online value, 9.4 s | 0 external | held | **PASS** |

- **The Safari reference** is its own online estimate, because its landmarks differ from
  Chrome's (P6b).
- **Safari's resource timing** reports `workerStart = 0` for every entry. The evidence is that
  the run completed while every app request was refused.
- **Harness lessons from Safari** (no app change):
  - a URL that differs only after `#` does not reload the page; a real navigation is needed;
  - clips held in page memory were not accepted reliably;
  - crashed runs left `safaridriver` sessions that blocked later ones, so drivers are now
    killed when the harness exits.

### Load (L3), served by `serve.mjs`, shaped to 20 Mbps / 40 ms (5 runs; release Firefox 1 run)
| Browser | Cold load: first frame (< 5 s) | Cold load: FCP | **Cold time to first result** (before the fix) | Warm load (< 2 s) |
|---|---|---|---|---|
| Chrome | **2.97 s** [2.96–2.97] | 3.04 s | **26.8 s** [26.7–26.8] (41.3 s) | **0.13 s** |
| Edge | **2.93 s** [2.92–2.93] | 3.03 s | **25.7 s** [25.7–25.7] (not measured) | **0.13 s** |
| Safari | n/a | **4.76 s** [4.76–4.78], max 5.43 | **30.5 s** [30.5–30.8] (43.4 s) | FCP **0.24 s** |
| Firefox (release, 1 run) | n/a | **4.54 s** | **27.5 s** (not measured) | FCP **0.32 s** |
| Playwright WebKit (not Safari) | **5.26 s** [5.26–5.27], max 5.89 | 5.32 s | **30.2 s** [30.1–30.2] (42.5 s) | **0.13 s** |
| Playwright Firefox (not a release) | **3.62 s** [3.61–3.63], max 4.37 | 3.72 s | **36.3 s** [34.4–36.8] (55.2 s) | **0.38 s** |
| Chrome, CDP cross-check (server unthrottled) | 1.64 s (run 1: 2.75 s) | | | 0.13 s |

- **Cold time to first result** runs from a first visit to the first analysis's result. The
  harness acts as soon as the UI allows; its fixed waits plus the upload take about 4–5 s. It
  includes the model download, which now happens once. It is not an NFR3 measure.
- **Playwright Firefox:**
  - Its first `--load` attempt in this pass timed out at a click. The rerun completed 5 / 5,
    and those are the numbers above.
  - In run 3 the warm FCP reads 41.5 s, while that run's warm first frame was 0.64 s.
    Reported as is.
- **Bundle (L3 < 8 MB gzipped), gzip -9, without models:**
  - what Chrome actually loads: **5.83 MB** (26 files);
  - the whole manifest: **12.93 MB**. It holds both CanvasKit variants and tasks-vision,
    which loads only when an analysis starts.
- **Models, separately:** `pose_landmarker_heavy.task` 30.66 MB raw, 28.54 MB gzip;
  `model_v1c_d.json` 140 kB raw, 19 kB gzip.

### Per browser: the NFR trial (`subject7_DJAsym3`, two-view, 3 s at 60 fps, 10 runs, cache complete)
| Browser | Loads | **Pose delegate that ran** | NFR3 wall (< 15 s) | NFR4 longest task (< 100 ms) | Heartbeat gap | NFR6 peak JS heap | Peak content-process RSS, all runs | External | Storage |
|---|---|---|---|---|---|---|---|---|---|
| Chrome | yes | **GPU** (no fallback) | **7.68 s** [7.60–7.70], max 7.76 | **81 ms** [79–81], max 86 | 85 ms [84–85] | **46 MiB** [46–47], max 59 | 1.14 GB (renderer) | 0 | held |
| Edge | yes | **GPU** (no fallback) | **7.29 s** [7.25–7.33], max 7.52 | **72 ms** [71–76], max 79 | 77 ms [74–81] | **49 MiB** [48–51], max 54 | 0.97 GB (renderer) | 0 | held |
| Safari | yes | **GPU** (no fallback) | **9.63 s** [9.58–9.71], max 9.96 | not exposed | **41 ms** [38–42], max 42 *(approximate)* | not exposed | 1.53 GB (sum; see memory) | 0 | held |
| Firefox (release, 1 run) | yes | **GPU** (no fallback) | **8.91 s** | not exposed | **41 ms** *(approximate)*; 1,092 ms on its first-ever probe run | not exposed | 1.99 GB (sum of every content process it started) | 0 | held |
| Playwright WebKit (not Safari) | yes | **GPU** (no fallback) | **8.56 s** [8.54–8.69], max 9.62 | not exposed | **94 ms** [87–98], max 100 *(approximate)* | not exposed | 1.81 GB (sum; see memory) | 0 | held |
| Playwright Firefox (not a release) | yes | **GPU** (no fallback) | **18.56 s** [18.46–19.55], max 19.91 | not exposed | **124 ms** [119–129], max 134 *(approximate)* | not exposed | 1.19 GB | 0 | held |

- **Heartbeat calibration on Chromium:** it reads 4–5 ms above the longest long task (Chrome
  85 vs 81 ms, Edge 77 vs 72). Non-Chromium values are approximate.
- **Run-to-run variation:** Chrome's longest task is about 80 ms in this pass. The previous
  pass gave ≤ 51 ms, and D-027 gave 71 ms median, max 84. WebKit's heartbeat is 94 ms here
  against 56 ms before. Reported, not explained.

### Memory per run, Safari and WebKit (CP1 §3.2)
Content-process RSS: idle before the run (app loaded), its peak, and 3 s after the result
(`nfr_<browser>.json`: `rssBeforeBytes`, `peakRendererRssBytes`, `rssAfterBytes`).

| Browser | Peak across all 10 runs | Run 1 (clean): before → peak → 3 s after | Later runs |
|---|---|---|---|
| Safari | **1.53 GB** (run 3) | 0.47 → 0.83 → 0.84 GB (**+380 MiB** retained) | "before" climbs from 0.99 to 1.32 GB as earlier sessions' WebContent processes linger in the sum; after − before ranges −158 to +236 MiB |
| Playwright WebKit | **1.81 GB** (run 2) | 0.54 → 0.97 → 0.98 GB (**+452 MiB** retained) | "before" is about 1.5 GB, including the previous context's processes, which exit during the run (after ≈ 1.0 GB) |
| Chrome (for comparison) | 1.14 GB | before 0.73–0.78 GB every run → about +170 MiB 3 s after; JS heap 28–39 → 38–58 MiB | no accumulation: every run starts at 0.73–0.78 GB |
| Playwright Firefox | 1.19 GB | before 0.62–0.66 GB every run → about +150–250 MiB after | no accumulation |

- **Return to baseline: not shown in any browser.** Memory 3 s after the result stays above
  the idle level before the run. That is consistent with the results screen keeping the run's
  landmarks and result in the session (app/README "Still open" 5), but the cause is not
  verified.
- **Across fresh contexts, nothing accumulates** in Chrome or Playwright Firefox. For Safari
  and WebKit this method sums processes it can't attribute, so only run 1 is clean. Both peaks
  over all 10 runs (1.53 and 1.81 GB) are such sums.

### Per browser: parity on the fixed 10-trial subset (D-028 7 / D-030 8)
- **Chrome against the offline chain: 10 / 10 bit for bit** (landmarks, features, leaves,
  items, estimate, single view).
- **The others against that Chrome result:**

| Browser | Delegate | Same state as Chrome | \|Δ estimate\| median, max (n) | Two-view items exact | Single-view items exact |
|---|---|---|---|---|---|
| Edge | GPU | **10 / 10** | **0.000, 0.000** (10) | 10 / 10 | 10 / 10 |
| Safari | GPU | 9 / 10 | 0.085, **0.724** (9) | 6 / 10 | 9 / 10 |
| Playwright WebKit (not Safari) | GPU | 8 / 10 | 0.097, 0.405 (9) | 5 / 10 | 8 / 10 |
| Playwright Firefox (not a release) | GPU | 9 / 10 | 0.106, 0.434 (9) | 7 / 10 | 6 / 10 |

- **Release Firefox** was run on the NFR trial only, by agreement. It gave 2.644, the same
  estimate as Playwright's Firefox (Chrome 2.295, delta +0.349).
- **The largest estimate delta, 0.724** (Safari, subject7_DJAsym3), is **70 % of model v1c's
  MAE of 1.03** (two-view D, D-026).

### NFR10: every cross-browser state flip, and where it starts
The stages are compared with Chrome in pipeline order (`parity_<browser>.json` →
`vsChrome.stages`). Landmarks always differ off Chromium (P6b). The decisive stage is the
first one after landmarks that differs.

| Trial | Browser | Chrome | This browser | Landmarks (max \|Δ\|, normalized x, y, z, visibility) | Sync | Events | Features | Checklist | Decisive stage |
|---|---|---|---|---|---|---|---|---|---|
| subject5_DJ1 | Safari | inconclusive, 4.721 | **unable to assess** `LANDING_GAP_GT_3` | 0.50 | lag **2 vs 3** (knee track 2 vs 3) | none (refused) | (refused) | items 2, 8, 16 | **landmarks → sync**, then refused at the landmark-gap gate (> 3 low-confidence frames over the landing) |
| subject5_DJ1 | Playwright WebKit | inconclusive, 4.721 | **unable to assess** `LANDING_GAP_GT_3` | 0.74 | equal (3) | none (refused) | (refused) | items 2, 8, 16 | **landmarks**: refused at the landmark-gap gate |
| subject5_DJ1 | Playwright Firefox | inconclusive, 4.721 | **unable to assess** `LANDING_GAP_GT_3` | 0.44 | equal (3) | none (refused) | (refused) | items 2, 8, 16 | **landmarks**: refused at the landmark-gap gate |
| subject11_DJ1 | Playwright WebKit | inconclusive, 2.164 | **below the cut-off**, 1.759 | 0.59 | equal (10) | **IC 82 vs 71**, KFmax 96 vs 95 | 31 / 46 columns | items 1, 8, 11 | **events**: initial contact 11 frames (183 ms) later, so the features change, the estimate drops by 0.405 and the range moves under 5 |

**Verdict for NFR10 (cross-browser consistency): not met** if it means the same outcome in
every supported browser.
- Edge matches Chrome exactly.
- Safari changes the state of 1 of 10 trials, Playwright WebKit 2, Playwright Firefox 1.
- Three of the four flips are refusals at the landmark-gap gate on the same trial: the
  non-Chromium landmarks lose confidence over that landing.
- One is an initial-contact shift in WebKit.
- **No flip goes from one estimate across the cut-off to another.** Each is either a refusal
  or a move between "inconclusive" and "below the cut-off", within a delta smaller than the
  model's MAE.

Reported, not tuned. The demo browser is Chrome (D-029).

## Verdict per NFR, on this machine
| NFR | Verdict | Evidence |
|---|---|---|
| NFR1 privacy | **Met** | 0 external requests in every browser, run and audit; every same-origin GET is a build file; storage rule held after every run, with a positive control |
| NFR2 offline after first load | **Met in Chrome** (Playwright offline mode and the server process killed) **and Safari** (app requests refused) | same estimate as online, 0 network, storage held; update flow never mixes builds; first-visit hand-off guarded |
| NFR3 end-to-end < 15 s | **Met in Chrome (7.7 s), Edge (7.3 s), Safari (9.6 s), Firefox release (8.9 s, 1 run), Playwright WebKit (8.6 s); not met in Playwright Firefox (18.6 s)** | NFR table. A first visit's first analysis also waits for the model: 25.7–36.3 s at 20 Mbps |
| NFR4 main-thread task < 100 ms | **Met in Chrome (86 ms max) and Edge (79 ms max)** (Long Tasks API). **Within 100 ms by the approximate heartbeat** in Safari (42 ms max), Firefox release (41 ms, 1 run) and Playwright WebKit (100 ms max, at the limit). **Not met by the heartbeat in Playwright Firefox** (124 ms) | NFR table. Release Firefox's first-ever run showed a 1,092 ms gap |
| NFR5 Chrome / Edge / Firefox / Safari | **Met: all four load, run pose on GPU (no fallback) and complete a real analysis.** Firefox is the release (gate run); the 10-run metrics are on Playwright's build | browser tables |
| NFR6 peak < 1.5 GB | **Met in Chrome and Edge** (JS heap ≤ 59 MiB; renderer RSS ≤ 1.14 GB). **Safari and WebKit: within it on their clean run 1** (0.83, 0.97 GB); over it only as sums including leftover processes (1.53, 1.81 GB). **Release Firefox: not shown** (1.99 GB, a sum of every content process it started; heap not exposed) | memory table |
| NFR10 cross-browser consistency | **Not met** (as the same outcome everywhere): Edge identical; Safari 1, WebKit 2, Playwright Firefox 1 of 10 trials change state; largest delta 0.724 = 70 % of the MAE (1.03) | NFR10 table |
| L3 cold < 5 s / warm < 2 s / bundle < 8 MB | **Cold: met in Chrome (2.97 s), Edge (2.93 s), Safari (FCP 4.76 s), Firefox release (FCP 4.54 s), Playwright Firefox (3.62 s); missed in Playwright WebKit (5.26 s).** Warm: met everywhere (≤ 0.38 s). Bundle: **met for what Chrome loads (5.83 MB)**; the whole manifest is 12.93 MB | load table |

### CP1 phase-5 gate (Table 3.2): "End-to-end run completes in Chrome, Edge and Firefox from a static host with no backend service."
**Met on this machine.**
- Chrome: 10 / 10 trials, 10 NFR runs, offline both ways.
- Edge: 10 / 10 trials, identical to Chrome, 10 NFR runs.
- Firefox 158 release: one full real analysis (8.9 s, GPU) and one cold first visit with
  analysis (27.5 s).
- All served by `serve.mjs`, a local static host with no backend.

## Limits
- One Mac and one GPU. Phones are set up (below) but not measured.
- The shaping is server-side, not full network emulation.
- Long tasks outside Chromium are approximate. The JS heap is exposed only by Chromium. Memory
  outside Chromium is a process sum that can't isolate the page after run 1.
- Safari's and release Firefox's uploads use the harness path described above. Release Firefox
  is a single gate run.

## Phones (LAN mode; set up but not measured here)
Off localhost, a page is a secure context only over HTTPS. Without it there is no service
worker, no WebCodecs and no `crypto.subtle`, so the app can't run pose at all.

**Android (primary route): USB port forwarding, no certificate.** On the phone, `localhost`
is a secure context.
1. On the phone: Settings → About phone → tap **Build number** seven times. Then Settings →
   System → Developer options → turn on **USB debugging**.
2. Connect the phone by USB and accept the "Allow USB debugging" prompt.
3. On the Mac: `cd app && node tool/serve.mjs`.
4. In desktop Chrome, open `chrome://inspect/#devices` → **Port forwarding…**. Add
   `8080` → `localhost:8080`, tick **Enable port forwarding**, then Done.
5. On the phone, in Chrome, open `http://localhost:8080/`. Keep the cable and
   `chrome://inspect` open while using it.

**iPhone: HTTPS with a locally generated certificate (mkcert).**
1. Once, on the Mac (you run this; it asks for your password):
   `brew install mkcert && mkcert -install`.
2. Find the Mac's LAN address: `ipconfig getifaddr en0`, for example `192.168.1.20`.
3. Make a certificate for it:
   `mkcert -cert-file ~/aclscreen-lan.pem -key-file ~/aclscreen-lan-key.pem 192.168.1.20 localhost`.
4. Serve on the LAN:
   `cd app && node tool/serve.mjs --https --cert ~/aclscreen-lan.pem --key ~/aclscreen-lan-key.pem`.
   Allow incoming connections for `node` if macOS asks. It prints the LAN URL.
5. Trust the CA on the iPhone:
   1. Send `"$(mkcert -CAROOT)/rootCA.pem"` (not `rootCA-key.pem`) to the iPhone, for
      example with AirDrop.
   2. Settings → General → **VPN & Device Management** → install the profile.
   3. Settings → General → About → **Certificate Trust Settings** → turn on full trust for
      the mkcert root.
6. On the iPhone, in Safari, open `https://192.168.1.20:8080/` on the same Wi-Fi.
7. After the demo: remove the profile on the iPhone. Never share `rootCA-key.pem`.

## Reproduce
```
cd app && export PLAYWRIGHT_MODULE=~/node_modules/playwright/index.mjs
node tool/serve_check.mjs && tool/build_web.sh && OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true
node tool/network_audit.mjs
node tool/first_visit_requests.mjs --label after
node tool/load_offline.mjs --update; node tool/load_offline.mjs --handoff; node tool/load_offline.mjs
for b in chrome edge safari webkit firefox; do          # firefox: PW_EXECUTABLE=<Playwright Firefox 1532>
  node tool/e2e_parity.mjs --subset --browser $b
  node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 10 --browser $b
  node tool/e2e_parity.mjs --load --runs 5 --throttle-mbps 20 --rtt-ms 40 --browser $b
done
node tool/e2e_parity.mjs --server-stop --browser safari
node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 1 --browser firefox-release
node tool/e2e_parity.mjs --load --runs 1 --throttle-mbps 20 --rtt-ms 40 --browser firefox-release
```
