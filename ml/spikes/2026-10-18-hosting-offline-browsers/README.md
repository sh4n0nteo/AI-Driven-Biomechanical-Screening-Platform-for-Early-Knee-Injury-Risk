# 2026-10-18 Static hosting, offline cache and cross-browser evaluation (D-028)

**This machine only:** Apple M4, macOS 26.6.2. Methods are fixed in D-028 7, before any number.
Release build `474af1a73b215994` (audited, deployable) and its e2e twin `1fcc88e4e5362256`
(`--dart-define=ACLSCREEN_E2E=true`, the harness's build, never deployed).

## Questions
1. Can the app be served from a static host with no backend, without breaking NFR1?
2. Does it work offline after the first load (NFR2), without storing anything a user
   provides or produces?
3. How does it load (L3), and how does it run in each browser on this Mac (NFR3–6)?

## Deployed URL
**None yet.**
- Deploying publicly redistributes `model_v1c_d.json`, a model derived from OpenCap data.
  D-022 records the licence as unconfirmed, and the owner chose to confirm it first
  (D-028 1).
- Host chosen: Cloudflare Pages, because the repository is private.
- Everything below ran on localhost. The deployed-URL runs are still owed (see "Still
  open"): the network audit with `--url`, the deployed-file hashes, and cold/warm load
  over compressed transfer.

## Method
```
cd app
tool/build_web.sh                                                   # audited build + manifest + check_hashes build
OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true
PW=PLAYWRIGHT_MODULE=~/node_modules/playwright/index.mjs
$PW node tool/network_audit.mjs                                     # NFR1 + storage rule + every GET in the manifest
$PW node tool/load_offline.mjs                                      # load_offline_localhost.json
$PW node tool/load_offline.mjs --update                             # update_flow.json
$PW node tool/e2e_parity.mjs --subset                               # parity_chrome.json (bit-exact vs offline chain)
$PW [PW_EXECUTABLE=<firefox-1532>] node tool/e2e_parity.mjs --subset --browser firefox|webkit|safari
$PW node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 10 [--browser …]   # nfr_<browser>.json
```

**Browsers:**

| Name used here | What it is |
|---|---|
| Chrome | Google Chrome 155.0.8059.80, installed, headed |
| Safari | Safari 26.6.2, installed, driven by `safaridriver` (WebDriver) |
| Playwright Firefox | Playwright's Firefox build 151.0 (revision 1532, already installed; Playwright 1.62.1 wanted 1538), headed. **Not a Firefox release** |
| Playwright WebKit | Playwright's WebKit 26.5 (revision 2336, downloaded this session), headed. **Not Safari** |
| Edge | **Not installed:** not measured |

**Notes on method:**
- **Safari's upload path differs.** WebDriver can't drive a file chooser, so the harness
  replaces `HTMLInputElement.prototype.click` for file inputs and sets the clip through
  `DataTransfer`. The clip bytes come from the test server's `/__clip/` path.
- **Main-thread blocking (NFR4).**
  - Chromium alone has the Long Tasks API.
  - Every browser runs a 10 ms `setInterval` heartbeat, and the longest gap beyond 10 ms is
    reported.
  - Calibration on Chrome: the heartbeat reads about 25 ms above the longest long task
    (80 vs 55 ms median).
- **Memory (NFR6).**
  - Chrome: CDP JS heap, plus the RSS of the renderer processes.
  - Others: the summed RSS of their content processes, an upper bound. Processes from earlier,
    closed contexts or sessions are not always gone by the next run, so for Safari and
    WebKit **only run 1 is a clean figure**.
- **Every run in every browser:**
  - waits until the offline cache is complete, like a returning visitor;
  - ends with the storage rule (`tool/storage_audit.mjs`, D-028 5).

## Numbers

### Offline cache and storage rule (NFR1 × NFR2)

**Manifest:** 50 files and 67.9 MB raw. It holds the app, the two CanvasKit variants a JS
build can load, tasks-vision, the pose worker, the .task in two parts (20.0 and 9.2 MiB),
and the config and model JSON. Excluded: `.symbols` and the skwasm, skwasm_heavy, wimp and
webparagraph renderers.

**`check_hashes.sh build`:**
- every manifest file has its hash;
- every other built file matches the exclude pattern;
- the parts joined = MODELS.md's SHA-256;
- `sw.js` embeds the manifest.

**Network audit, localhost** (every route plus the whole user flow, including a real two-view
run): **PASS.**
- 0 external requests;
- 0 same-origin GETs outside the manifest;
- the pose worker ran on GPU from the two-part model.
- Storage after the session: cache 50/50 manifest files; IndexedDB 0, localStorage 0,
  sessionStorage 0, OPFS 0, cookies 0.

**Storage rule, positive control** (`judgeStorage` on constructed inputs):

| Input | Result |
|---|---|
| a clean cache | ok |
| a non-manifest entry in the cache (`blob-or-upload.mp4`) | flagged |
| a manifest path with another hash | flagged |
| a cache named `results` | flagged |
| another build's cache | flagged |
| a localStorage key | flagged |
| an IndexedDB database | flagged |

**The storage rule held after every recorded run** (130: all browsers, parity
and NFR).

**Update flow** (`update_flow.json`): **PASS**, never a mixed build.

| Step | Served | Caches |
|---|---|---|
| A cached | A | A |
| B deployed, same tab reloaded | **A** | A + B (B waiting) |
| every tab closed, new tab | **B** | B only |

**Offline real run** (Chrome, localhost; `load_offline_localhost.json`): **PASS.**
1. First load, until the cache held 50/50 files.
2. `setOffline(true)`, reload.
3. A full real two-view run of `subject7_DJAsym3` through the UI.

The result: "Estimate 2.3, range 0.0 to 5.2" (D-027: 2.295), in 8.4 s, with 0 network
responses, 0 failed requests and the storage rule held.

The first offline run's three "failed requests" were aborted `blob:` metadata reads of the
in-memory clips. The harness had misclassified them; they are memory, not network.

### Load (L3), localhost: not the L3 figure
| Measure | Target | Localhost (uncompressed) | Note |
|---|---|---|---|
| Cold load, first frame, 20 Mbps / 40 ms | < 5 s | 6.57 s [6.57–6.58] | 14.83 MB sent **uncompressed** by the test server; the deployed (brotli/gzip) run is the L3 measure |
| Warm load (worker), first frame | < 2 s | **0.14 s** [0.14–0.14] | 26 resources from the worker |
| Gzip -9, manifest minus models | < 8 MB | **12.93 MB** (46 files) | every file any browser could load |
| Gzip -9, what Chrome loaded minus models | < 8 MB | **5.83 MB** (26 files) | one CanvasKit variant; tasks-vision isn't loaded until a run |
| Models | (excluded) | .task 30.66 MB raw / 28.5 MB gzip (incompressible); model JSON 140 kB / 19 kB | |
| Offline-ready | (not a target) | 6.7 s (worker unthrottled: CDP throttles the page only) | upper estimate at 20 Mbps: 67.9 MB / 20 Mbps = **27 s** |

**Consequence:** on a cold first visit at 20 Mbps, the first analysis cannot start until the
.task (30.7 MB) has arrived, about 12 s on its own. That first analysis can therefore take
longer than NFR3's 15 s. Every later analysis, and every analysis offline, is unaffected.

### Per browser: the NFR trial (`subject7_DJAsym3`, two-view, 3 s at 60 fps, 10 runs; median [IQR], max)
| Browser | Loads | Delegate | NFR3 wall (< 15 s) | Pose stage | NFR4 long task (< 100 ms) | NFR4 heartbeat gap | NFR6 memory (< 1.5 GB) | External | Storage rule |
|---|---|---|---|---|---|---|---|---|---|
| Chrome | yes | GPU | **8.0 s** [7.9–8.1], max 8.3 | 7.8 s | **55 ms** [54–57], max 61 | 80 ms [72–82] | heap 47 MiB; renderer RSS 1.29 GB [1.27–1.33], max 1.36 | 0 | held |
| Safari | yes | GPU | **9.1 s** [8.9–9.8], max 10.2 | 8.9 s | n/a (no API) | **38 ms** [35–42], max 42 | run 1: 1.07 GB (later runs sum lingering processes: up to 1.84) | 0 | held |
| Playwright WebKit (not Safari) | yes | GPU | **10.9 s** [10.9–10.9], max 11.9 | 10.7 s | n/a | **63 ms** [63–65], max 67 | run 1: 1.16 GB (later: up to 2.09, as above) | 0 | held |
| Playwright Firefox (not a release) | yes | GPU | **20.8 s** [20.7–20.9], max 21.9 | 20.5 s | n/a | **116 ms** [108–122], max 132 | 1.23 GB [1.21–1.30], max 1.34 | 0 | held |

- **Safari, first session.** Safari's NFR trial was also run in an earlier session, which
  started before the harness's "wait until the app has booted" fix. It gave 11.8 s
  [11.7–11.9] wall and a 68 ms heartbeat gap.
  - That raw file was overwritten by the rerun above; the values are from its console log.
  - The difference between the two Safari sessions is reported, not explained.
- **Firefox is the outlier.** Pose takes 2.6× Chrome's time. Its heartbeat gap is above
  100 ms on every run.
- **Chrome's renderer RSS** is higher than D-027's 0.9 GB. That figure counts every
  renderer process, and this build adds a service worker. The service worker as the cause
  is a likely reading, not a verified one.

### Per browser: parity on the fixed 10-trial subset (D-028 7)
- **Chrome against the offline chain: 10 / 10 reproduced**, bit for bit
  (`parity_chrome.json`):
  - landmarks equal to the stored GPU run;
  - feature row and estimate within 1e-6;
  - leaves and items exact;
  - single view equal.

  So the two-part model and the service worker change nothing.
- **The others against that Chrome result** (estimate delta = browser − Chrome):

| Browser | Same state as Chrome | \|Δ estimate\| median, max (n) | Two-view items exact | Single-view items exact | Landmark max \|Δ\| vs stored GPU run, median* |
|---|---|---|---|---|---|
| Playwright Firefox (not a release) | 9 / 10 | 0.106, 0.434 (9) | 7 / 10 | 6 / 10 | 0.34 |
| Safari | 9 / 10 | 0.085, 0.724 (9) | 6 / 10 | 9 / 10 | 0.40 |
| Playwright WebKit (not Safari) | 8 / 10 | 0.097, 0.405 (9) | 5 / 10 | 8 / 10 | 0.52 |

\* This is the largest difference over every published landmark field (normalized x and y,
z, visibility), so it is dominated by the noisiest field. It is not pixels, and it is not
comparable with P6b's 0.7 px.

**State differences:**
- **subject5_DJ1:** Chrome gives inconclusive (4.721). Firefox, Safari and WebKit all give
  **unable to assess, `LANDING_GAP_GT_3`**. Their landmarks drop below the gate for more
  than 3 frames over the landing, so the app refuses rather than estimates.
- **subject11_DJ1 in WebKit:** below the cut-off (Δ −0.405), where Chrome gives
  inconclusive.

**Largest deltas:** Safari +0.724 on subject7_DJAsym3 (3.019 vs 2.295), and Firefox +0.434 on
subject11_DJ1.

**Checklist items that differ:** 1, 8, 9, 11 and 16, plus 2, 8 and 16 on the refused
subject5_DJ1.

No browser was tuned. Per-trial rows are in `parity_<browser>.json`.

## Verdict per NFR, on this machine
| NFR | Verdict | Evidence |
|---|---|---|
| NFR1 privacy | **Met on localhost**; deployed audit owed | 0 external requests in every browser and run, and in the audit; every same-origin GET is a build file; storage rule held after all 130 recorded runs; positive control flags user data |
| NFR2 offline after first load | **Met (Chrome, localhost)** | real two-view analysis with the network off: same estimate, 0 network; update flow never mixes builds. All four browsers built the complete cache (50/50); the offline run itself was Chromium-only (Playwright's offline mode) |
| NFR3 end-to-end < 15 s | **Met in Chrome, Safari, WebKit; not met in Playwright Firefox** (20.8 s) | NFR trial table. A cold first visit also waits for the model download |
| NFR4 main-thread task < 100 ms | **Met in Chrome** (long tasks 55 ms); **Safari and WebKit within the target by the heartbeat** (38, 63 ms); **not shown for Playwright Firefox** (heartbeat 116 ms, which overstates by about 25 ms on Chrome, so it is unresolved) | NFR trial table |
| NFR5 Chrome / Edge / Firefox / Safari | **Chrome and Safari: load, run on GPU, give results; Firefox only as Playwright's build; Edge not measured** | parity table: Safari within 0.09 median (max 0.72) of Chrome, same state on 9 / 10 |
| NFR6 peak < 1.5 GB | **Met as an upper bound on a clean run** in all four: Chrome heap 47 MiB, renderer RSS ≤ 1.36 GB; Firefox ≤ 1.34; Safari 1.07 and WebKit 1.16 on run 1 | later Safari/WebKit runs can't be isolated by this method |
| L3 cold < 5 s / warm < 2 s / bundle < 8 MB | warm **met** (0.14 s); bundle **met for what Chrome loads** (5.83 MB) and **not met for the whole manifest** (12.93 MB); cold **not yet measured on the host** (localhost uncompressed 6.57 s) | load table |

## Limits
- One Mac, one GPU. No Edge, and no Firefox release.
- Safari's upload path differs from the other browsers.
- Memory for non-Chrome browsers is an upper bound that can't isolate later runs.
- The offline run is Chromium-only.
- **No deployed-URL numbers yet**, until the licence is confirmed.

## Still open (after the owner confirms the OpenCap licence)
1. `npx wrangler pages deploy build/web --project-name landing-screen` (one-time
   `npx wrangler login`).
2. `node tool/network_audit.mjs --url https://landing-screen.pages.dev`: the audit on the
   host, plus every deployed file's SHA-256.
3. `node tool/load_offline.mjs --url https://landing-screen.pages.dev`: cold and warm load
   over compressed transfer, and the offline run on the deployed URL.

Fill the deployed rows above from those runs.
