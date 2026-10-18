# 2026-10-18 Local static serving, offline cache and cross-browser evaluation (D-030)

**This machine only:** Apple M4, macOS 26.6.2. Methods are fixed in D-030 8, before any number.

| Build | Hash | Use |
|---|---|---|
| Release | `e478f45d5ce16fe4` | the demo build: bundle, offline and update measurements |
| e2e twin | `ed652c3f569fffa2` | the same build plus `--dart-define=ACLSCREEN_E2E=true`, for the harness's test hook. Never served to examiners |

Both builds have 49 manifest files.

## Questions
1. Does the release build run from a local static host with no backend (the CP1 phase-5
   gate, Table 3.2), and work offline after the first load (§3.2.1, NFR2)?
2. Does it do so without storing anything a user provides or produces (NFR1)?
3. How does it load (L3), and how does it run in each browser on this Mac (NFR3–6)?

## Serving setup
- **`app/tool/serve.mjs`** (Node built-ins only).
  - Serves `build/web` and nothing else: GET and HEAD for build files, 404 for anything else,
    405 for other methods.
  - MIME types (`.wasm` as `application/wasm`, `.task` as `application/octet-stream`, JSON)
    and the build's CSP as a response header.
  - Compression: gzip only.
  - `no-cache` on every response.
  - Binds `127.0.0.1:8080`.
- **`node tool/serve_check.mjs` passes:**
  - MIME types, the CSP header, gzip on `.wasm` and not on `.task`;
  - 404 for missing files and for four path-traversal forms; 405 for POST;
  - shaping: 1 MB at 20 Mbps + 40 ms took 466 ms (want about 440), and two 0.5 MB files
    sharing the budget took 402 ms.
- **Every measurement below is served by it.**
  - `network_audit.mjs` and `e2e_parity.mjs` use its request handler.
  - `load_offline.mjs` runs it as a child process, and the "server process killed" test
    kills that process.
- **Throttling: `--throttle-mbps 20 --rtt-ms 40`.** This is **server-side bandwidth shaping,
  not full network emulation**. All responses share one 20 Mbps budget, and each response's
  first byte waits 40 ms. The same holds for every browser and for the service worker's
  precache. The Chrome cross-check uses CDP instead (20 / 5 Mbps, 40 ms, page requests only;
  server unthrottled).

### Browsers

| Name used here | What it is |
|---|---|
| Chrome | Google Chrome 155.0.8059.80, Playwright channel `chrome`, headed |
| Safari | Safari 26.6.2 via `safaridriver` (WebDriver) |
| Playwright WebKit | build 26.5, headed. **Not Safari** |
| Playwright Firefox | build 151.0 (revision 1532), headed. **Not a Firefox release** |
| Edge, Firefox release | **not installed when measured**: not measured. See "Still open" |

How the scripted browser (Safari) differs:
- **Uploads:** WebDriver can't drive a file chooser. The harness replaces
  `HTMLInputElement.prototype.click` for file inputs and hands over the clip through
  `DataTransfer`, fetched from a harness-only route (`/__clip/`) that is never part of
  `serve.mjs`.
- **Cold load:** it uses First Contentful Paint (FCP), because no listener can be injected
  before the page. The Playwright browsers record both FCP and Flutter's first-frame event.
  FCP reads about 0.06–0.10 s later than the first frame.

### Phones (LAN mode; set up but not measured here)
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

## Numbers

### Storage rule (NFR1 with NFR2)
- **Manifest:** 49 files.
  - Included: the app, the two CanvasKit variants a JS build can load, tasks-vision, the pose
    worker, the `.task` as one file, the config and model JSON, and `build.json`.
  - Excluded: `.symbols`, the skwasm, skwasm_heavy, wimp and webparagraph renderers, and
    Flutter's stub worker.
- **`check_hashes.sh build`:**
  - every manifest file has its hash;
  - every other built file matches the exclude pattern;
  - the `.task` matches MODELS.md;
  - `build.json` names the build;
  - the build registers the worker;
  - `sw.js` embeds the manifest.
- **Network audit** (every route plus a whole session, including a real two-view upload
  through the pipeline): **PASS**.
  - 0 external requests, and 0 same-origin GETs outside the manifest.
  - The pose worker ran on GPU with the CSP header in force.
  - Storage after the session: cache 49/49 manifest files; IndexedDB 0, localStorage 0,
    sessionStorage 0, OPFS 0, cookies 0.
- **The storage rule held after every recorded run in every browser** (parity, NFR, load and
  offline runs).
- **Positive control** (`storage_positive_control.json`): all 10 bad cases flagged, the clean
  one passes.
  - In Cache Storage: a non-manifest upload, a result file, a manifest path with another hash,
    a foreign cache, an old build's cache.
  - Elsewhere: a localStorage, sessionStorage, IndexedDB, OPFS and cookie entry.

### Update flow (`update_flow.json`): PASS, never a mixed build

| Step | Served | Caches |
|---|---|---|
| A cached | A | A |
| serve.mjs restarted with build B, same tab reloaded | **A** | A + B (B waiting) |
| every tab closed, new tab | **B** | B only |

### Offline: a full real analysis after the first load, with the network cut
NFR trial `subject7_DJAsym3`, two-view, through the UI, after the cache held 49/49 files:

| Browser | How the network was cut | Result | Network responses | Storage | Verdict |
|---|---|---|---|---|---|
| Chrome | Playwright offline mode | "Estimate 2.3" (D-027 2.295), 7.9 s | 0 | held | **PASS** |
| Chrome | **`serve.mjs` process killed** | "Estimate 2.3", 7.9 s | 0 | held | **PASS** |
| Safari | every app request's connection destroyed by the server (the clip route alone stayed up, as the file picker) | inconclusive 3.019 = Safari's own online value, 11.4 s | 0 external | held | **PASS** |

- **The Safari reference** is its own online estimate for the trial, because its landmarks
  differ from Chrome's (P6b).
- **Safari's resource timing** reports `workerStart = 0` and 0 bytes for every entry, so it
  can't show "served by the worker". The evidence is that the run completed while every app
  request was refused.
- **Harness lessons from the Safari offline test** (no app change):
  - Re-opening a URL that differs only after `#` does not reload the page in Safari. A real
    navigation (`?offline=1#/new`) was needed to get a page controlled by the worker.
  - Clips held in page memory as `Blob`s were not accepted reliably in Safari, whether the
    server was up or not.
  - A crashed run left `safaridriver` sessions behind, which blocked later sessions. Drivers
    are now killed when the harness exits.

### Load (L3), served by `serve.mjs`, shaped to 20 Mbps / 40 ms (5 runs, median [IQR])
| Browser | Cold load: first frame (< 5 s) | Cold load: FCP | **Cold time to first result** | Offline-ready | Warm load (< 2 s) |
|---|---|---|---|---|---|
| Chrome | **3.11 s** [3.04–3.11] | 3.20 s | **41.3 s** [41.2–41.3] | 41.4 s | **0.13 s** (FCP 0.17) |
| Safari | n/a | **5.28 s** [5.27–5.31] | **43.4 s** [43.3–43.5] | 43.4 s | FCP **0.22 s** |
| Playwright WebKit (not Safari) | **5.22 s** [5.22–5.25] | 5.28 s | **42.5 s** [42.5–42.7] | 42.6 s | **0.14 s** |
| Playwright Firefox (not a release) | **4.34 s** [4.31–4.36] | 4.44 s | **55.2 s** [55.1–55.5] | 55.3 s | **0.37 s** |
| Chrome, CDP cross-check (5 runs; server unthrottled) | 2.88 s | | | | 0.17 s |

- **Cold time to first result** runs from a first visit to the first analysis's result. The
  harness acts as soon as the UI allows; its fixed waits plus the upload take about 4–5 s.
  It includes the 30.7 MB model and the worker's precache, which share the 20 Mbps link.
  - It is roughly 4× the warm analysis time. That is consistent with the page and the precache
    each downloading the model and the runtime on a first visit, because the first page isn't
    controlled by the worker yet. This is an estimate from bytes and time, not measured per
    request.
  - It is **not** an NFR3 measure, and it applies to the first visit only.
- **Safari's first `--load` attempt** stopped on its first run (a clip not accepted over
  WebDriver). The rerun completed 5 / 5, and those are the numbers above.
- **Bundle (L3 < 8 MB gzipped), gzip -9, without models:**
  - what Chrome actually loads: **5.83 MB** (26 files; received over the wire: 5.85 MB);
  - the whole manifest: **12.93 MB**. It holds both CanvasKit variants and tasks-vision,
    which loads only when an analysis starts.
- **Models, separately:** `pose_landmarker_heavy.task` 30.66 MB raw, 28.54 MB gzip
  (practically incompressible); `model_v1c_d.json` 140 kB raw, 19 kB gzip.

### Per browser: the NFR trial (`subject7_DJAsym3`, two-view, 3 s at 60 fps, 10 runs, cache complete)
| Browser | Loads | Delegate | NFR3 wall (< 15 s) | NFR4 longest task (< 100 ms) | Heartbeat gap | NFR6 peak JS heap | Content-process RSS (upper bound) | External | Storage |
|---|---|---|---|---|---|---|---|---|---|
| Chrome | yes | GPU | **7.37 s** [7.34–7.37], max 7.39 | **51 ms max** (long tasks in 3 of 10 runs) | 68 ms [64–72] | **47 MiB** [46–48], max 62 | renderer 0.96 GB [0.91–1.03], max 1.04 | 0 | held |
| Safari | yes | GPU | **9.09 s** [9.07–9.12], max 9.98 | not exposed | **42 ms** [41–43], max 47 *(approximate)* | not exposed | run 1: 0.89 GB (later runs: 1.28 [1.27–1.30]) | 0 | held |
| Playwright WebKit (not Safari) | yes | GPU | **8.44 s** [8.25–8.83], max 9.31 | not exposed | **56 ms** [52–58], max 60 *(approximate)* | not exposed | run 1: 0.84 GB (later runs: up to 1.53) | 0 | held |
| Playwright Firefox (not a release) | yes | GPU | **19.32 s** [18.90–19.38], max 19.69 | not exposed | **116 ms** [112–122], max 123 *(approximate)* | not exposed | 1.12 GB [1.09–1.16], max 1.17 | 0 | held |

- **Heartbeat calibration on Chrome:** the heartbeat reads about 17 ms above the longest long
  task (68 vs 51 ms). Non-Chromium values are approximate.
- **Memory outside Chrome:** "later runs" sum content processes that earlier, closed sessions
  left behind. Only run 1 is a clean per-run figure.

### Per browser: parity on the fixed 10-trial subset (D-028 7 / D-030 8)
- **Chrome against the offline chain: 10 / 10 reproduced bit for bit** (`parity_chrome.json`).
  Landmarks, feature row, leaves, items and estimate all match, and single view matches too.
- **The others against that Chrome result** (estimate delta = browser − Chrome; landmarks
  differ by about 0.7 px, so there is no pass/fail):

| Browser | Same state as Chrome | \|Δ estimate\| median, max (n) | Two-view items exact | Single-view items exact |
|---|---|---|---|---|
| Safari | 9 / 10 | 0.085, 0.724 (9) | 6 / 10 | 9 / 10 |
| Playwright WebKit (not Safari) | 8 / 10 | 0.097, 0.405 (9) | 5 / 10 | 8 / 10 |
| Playwright Firefox (not a release) | 9 / 10 | 0.106, 0.434 (9) | 7 / 10 | 6 / 10 |

**State differences:**
- **subject5_DJ1:** "unable to assess" (`LANDING_GAP_GT_3`) in all three, where Chrome gives
  "inconclusive", 4.721.
- **subject11_DJ1 in WebKit:** "below the cut-off", where Chrome gives "inconclusive".

These are the same values as the D-028 spike's builds: the serving change doesn't move them.

## Verdict per NFR, on this machine
| NFR | Verdict | Evidence |
|---|---|---|
| NFR1 privacy | **Met** | 0 external requests in every browser, run and audit; every same-origin GET is a build file; storage rule held after every run, with a positive control that flags user data |
| NFR2 offline after first load | **Met in Chrome** (Playwright offline mode and the server process killed) **and Safari** (app requests refused at the server) | same estimate as online, 0 network, storage held; update flow never mixes builds. WebKit and Firefox built the complete cache (49 / 49) but weren't run offline |
| NFR3 end-to-end < 15 s | **Met in Chrome (7.4 s), Safari (9.1 s), Playwright WebKit (8.4 s); not met in Playwright Firefox (19.3 s)** | NFR table. A cold first visit's first analysis also waits for the model (cold time to first result, load table) |
| NFR4 main-thread task < 100 ms | **Met in Chrome** (51 ms max, Long Tasks API); **Safari and WebKit below 100 ms by the approximate heartbeat** (42, 56 ms); **not shown for Playwright Firefox** (heartbeat 116 ms) | NFR table |
| NFR5 Chrome / Edge / Firefox / Safari | **Chrome and Safari: met** (load, GPU, full analysis, offline). **Firefox: Playwright build only. Edge: not measured** (not installed) | CP1's phase-5 gate (Chrome, Edge and Firefox from a static host) is therefore **not yet shown for Edge and Firefox release** |
| NFR6 peak < 1.5 GB | **Met in Chrome** (JS heap 47 MiB; renderer RSS ≤ 1.04 GB). **Within it as an upper bound on a clean run** in Safari (0.89 GB), WebKit (0.84) and Firefox (≤ 1.17); heap not exposed there | NFR table |
| L3 cold < 5 s / warm < 2 s / bundle < 8 MB | **Cold: met in Chrome (3.1 s) and Playwright Firefox (4.3 s); missed in Safari (FCP 5.3 s) and WebKit (5.2 s).** Warm: met everywhere (≤ 0.37 s). Bundle: **met for what Chrome loads (5.83 MB)**; the whole manifest is 12.93 MB | load table |

## Limits
- One Mac and one GPU. Phones are set up (above) but not measured.
- The shaping is server-side, not full network emulation. Only Chrome has the CDP
  cross-check.
- Long tasks outside Chromium are approximate (heartbeat). The JS heap is exposed only by
  Chromium.
- Safari's uploads and its offline test use the harness paths described above.
- Edge and release Firefox are not measured yet.

## Still open
Install Microsoft Edge and Firefox in `/Applications`, then run:
```
cd app && export PLAYWRIGHT_MODULE=~/node_modules/playwright/index.mjs
node tool/e2e_parity.mjs --subset --browser edge
node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 10 --browser edge
node tool/e2e_parity.mjs --load --runs 5 --throttle-mbps 20 --rtt-ms 40 --browser edge
node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 1 --browser firefox-release   # the gate run (WebDriver BiDi)
```
Then fill the Edge and Firefox rows above, and the NFR5 / phase-5 verdict.
