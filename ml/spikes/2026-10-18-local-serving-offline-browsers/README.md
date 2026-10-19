# 2026-10-18 Local static serving, offline cache and cross-browser evaluation (D-030)

**This machine only:** Apple M4, macOS 26.6.2. Methods are fixed in D-030 8 and its addendum,
before any number. Measured 2026-10-19, on the build with the first-visit fix (D-030 addendum).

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
4. Does memory return to baseline after each run (CP1 §3.2)?
5. Would CPU pose make browsers agree?

## Serving setup
- **`app/tool/serve.mjs`** (Node built-ins only).
  - Serves `build/web` and nothing else: GET and HEAD for build files, 404 for anything else,
    405 for other methods.
  - MIME types (`.wasm` as `application/wasm`, `.task` as `application/octet-stream`, JSON)
    and the build's CSP as a response header.
  - Compression: gzip only.
  - `no-cache` plus a strong ETag per representation, so an unchanged file revalidates as a
    304.
  - Binds `127.0.0.1:8080`.
- **`node tool/serve_check.mjs` passes:** MIME types, the CSP header, gzip, ETag and 304,
  404 for missing files and four path-traversal forms, 405 for POST, and the shaping.
- **Every measurement is served by it.** The harnesses use its handler, and
  `load_offline.mjs` runs it as a child process, which the "server process killed" test kills.
- **Throttling: `--throttle-mbps 20 --rtt-ms 40`.** This is **server-side bandwidth shaping,
  not full network emulation**. All responses share one 20 Mbps budget, and each first byte
  waits 40 ms. The same holds for every browser and for the worker's precache.
  - The Chrome cross-check uses CDP instead (page requests only; server unthrottled).
  - Its runs 2–5 received 3.30 MB against 5.23 MB on run 1, although each run uses a fresh
    context. Unexplained, so the shaped runs are the primary figures.

### Browsers
| Name used here | What it is | Driven by |
|---|---|---|
| Chrome | Google Chrome 155.0.8059.80 | Playwright channel `chrome`, headed |
| Edge | Microsoft Edge 155.0.4283.62 | Playwright channel `msedge`, headed |
| Safari | Safari 26.6.2 | `safaridriver` (WebDriver) |
| **Firefox** | **Firefox 158.0, the release** | WebDriver BiDi over Node's built-in WebSocket (no new dependency) |
| Playwright WebKit | build 26.5, **not Safari** | headed |
| *(appendix)* Playwright Firefox | build 151.0 (revision 1532), **not a Firefox release** | headed |

**How the scripted browsers (Safari, Firefox) differ:**
- **Uploads:** WebDriver can't drive a file chooser. The harness hands the clip to the app
  through `DataTransfer`, fetched from a harness-only route (`/__clip/`) that is never part of
  `serve.mjs`. The harness counts each hand-over and checks it was taken.
- **Cold load:** they use First Contentful Paint (FCP), which reads 0.06–0.10 s after Flutter's
  first-frame event in the Playwright browsers.
- **Retries:** a run whose upload or app start failed is retried, at most twice, and every
  retry is listed in the JSON's `retries`. **All the final runs reported below needed none.**
  - Safari's automation was intermittently unreliable during this session: the app didn't
    start, a clip wasn't taken, or a stale automation Safari or driver blocked new sessions.
  - Failed attempts were discarded only when the whole job was re-run from scratch after
    cleaning up Safari's automation processes. Three Safari jobs and two release-Firefox
    jobs were re-run this way.
- **Edge and Firefox first launch:** both were installed by Homebrew and quarantined. Neither
  started under automation until the owner opened each once.

## First visit: one download (D-030 addendum)
Diagnostic: a cold Chrome visit plus its first analysis, shaped to 20 Mbps / 40 ms. Every
response was logged at the server (`first_visit_requests.mjs`).

| | Before | After |
|---|---|---|
| On the wire | 84.13 MB, 85 responses | **43.63 MB**, 80 responses |
| `pose_landmarker_heavy.task` | **2 downloads**, 61.33 MB | **1 download**, 30.66 MB |
| tasks-vision `.wasm` | 2 downloads | 1 |
| `main.dart.js`, `canvaskit/chromium/canvaskit.wasm` | 2 downloads each | 1 download, then a **304** |
| First result | 43.8 s | **27.5 s** |
| `sw.js` requested / load event (ms after navigation) | 1,537 / 1,515 | 1,543 / 1,482 |

- `sw.js` is requested after the load event in both, so registration did not need moving.
- **Hand-off guard:** one first-visit tab is claimed; two at once are both refused.

## Numbers

### Storage rule (NFR1 with NFR2)
- **`check_hashes.sh build`:** 49 manifest files, each with its SHA-256; every other file is
  excluded by pattern; the `.task` matches MODELS.md; `build.json` and the bootstrap name the
  build.
- **Network audit** (every route plus a real two-view session): **PASS**. 0 external requests,
  0 same-origin GETs outside the manifest, and storage = cache 49/49, nothing else.
- **The storage rule held after every recorded run in every browser.**
- **Positive control:** all 10 bad cases flagged, the clean one passes.

### Update flow: PASS, never a mixed build
| Step | Served | Caches |
|---|---|---|
| A cached | A | A |
| serve.mjs restarted with build B, same tab reloaded | **A** | A + B (B waiting) |
| every tab closed, new tab | **B** | B only |

### Offline: a full real analysis after the first load, with the network cut
| Browser | How the network was cut | Result | Network | Storage | Verdict |
|---|---|---|---|---|---|
| Chrome | Playwright offline mode | "Estimate 2.3" (D-027 2.295), 8.5 s | 0 responses | held | **PASS** |
| Chrome | **`serve.mjs` process killed** | "Estimate 2.3", 8.4 s | 0 responses | held | **PASS** |
| Safari | every app request's connection destroyed (the clip route alone stays up, as the file picker) | inconclusive 3.019 = Safari's own online value, 9.4 s | 0 external | held | **PASS** |

### Load (L3), shaped to 20 Mbps / 40 ms (5 runs, median [IQR])
| Browser | Cold load (< 5 s) | **Cold time to first result** (before the fix) | Warm load (< 2 s) |
|---|---|---|---|
| Chrome | first frame **2.97 s** [2.96–2.97] | **26.8 s** (41.3 s) | **0.13 s** |
| Edge | first frame **2.93 s** [2.92–2.93] | **25.7 s** | **0.13 s** |
| Safari | FCP **4.76 s** [4.76–4.78] | **30.5 s** (43.4 s) | FCP **0.24 s** |
| Firefox | FCP **3.75 s** [3.74–3.77], max 4.49 | **27.3 s** [27.0–27.4] | FCP **0.34 s** |
| Playwright WebKit (not Safari) | first frame **5.26 s** [5.26–5.27] | **30.2 s** (42.5 s) | **0.13 s** |
| *Playwright Firefox (not a release)* | *first frame 3.62 s* | *36.3 s (55.2 s)* | *0.38 s* |

- **Cold time to first result** runs from a first visit to the first result. It includes the
  model download (now once) and about 4–5 s of the harness's own waits and upload. It is not an
  NFR3 measure.
- **Bundle (L3 < 8 MB gzipped), gzip -9, without models:** **5.83 MB** as Chrome loads it, and
  **12.93 MB** for the whole manifest.
- **Models:** `.task` 30.66 MB raw, 28.54 MB gzip; `model_v1c_d.json` 140 kB raw, 19 kB gzip.

### Per browser: the NFR trial (`subject7_DJAsym3`, two-view, 3 s at 60 fps, 10 runs, cache complete)
| Browser | Pose delegate that ran | NFR3 wall (< 15 s) | NFR4 longest task (< 100 ms) | Heartbeat gap | NFR6 peak JS heap | Peak memory | External | Storage |
|---|---|---|---|---|---|---|---|---|
| Chrome | **GPU** (no fallback) | **7.68 s** [7.60–7.70] | **81 ms** [79–81], max 86 | 85 ms | **46 MiB**, max 59 | renderer 1.14 GB | 0 | held |
| Edge | **GPU** (no fallback) | **7.29 s** [7.25–7.33] | **72 ms** [71–76], max 79 | 77 ms | **49 MiB**, max 54 | renderer 0.97 GB | 0 | held |
| Safari | **GPU** (no fallback) | **9.63 s** [9.58–9.71] | not exposed | **41 ms**, max 42 *(approximate)* | not exposed | app process, one-tab series: ≤ 0.81 GB | 0 | held |
| **Firefox** | **GPU** (no fallback) | **9.33 s** [9.11–9.60], max 12.11 | not exposed | **40 ms** [39–48], **max 1,011 ms** *(approximate)* | not exposed | app process: **0.72–0.87 GB** per run (sum of every content process 1.87 GB) | 0 | held |
| Playwright WebKit (not Safari) | **GPU** (no fallback) | **8.56 s** [8.54–8.69] | not exposed | **94 ms**, max 100 *(approximate)* | not exposed | sum; run 1: 0.97 GB | 0 | held |
| *Playwright Firefox (not a release)* | *GPU* | *18.56 s* | *not exposed* | *124 ms* | *not exposed* | *1.19 GB* | *0* | *held* |

- **Heartbeat calibration on Chromium:** the heartbeat reads 4–5 ms above the longest long
  task. Non-Chromium values are approximate.
- **Firefox's main thread, cold-start caveat on NFR4.** Single gaps of about 1 s appeared:
  - on Firefox's first-ever run (1,092 ms);
  - on run 2 of an earlier, aborted 10-run attempt (1,058 ms);
  - on run 10 of the reported set (1,011 ms).

  The other runs have a median of 40 ms. So the gap is intermittent, not only a first-run
  effect. Its cause is not identified.
- **Safari's main thread:** a separate Safari probe late in the session showed a 3,919 ms
  gap (15.1 s wall). Not in the reported set; reported here because it happened.
- **Firefox memory, per process.** about:processes and about:memory need privileged access
  that WebDriver BiDi doesn't give, and the content-process command lines don't name the site.
  - The app's process is identified **by behaviour**: the one content process that grows most
    during the run.
  - In the one-tab series that was the same process in all 10 runs.
  - The sum over all of Firefox's content processes (1.87 GB) includes about 8 pre-started
    "tab" processes.

### Memory return to baseline (CP1 §3.2): clean protocol
One fresh browser, **one tab, 10 consecutive real runs** of the NFR trial. After each run:
- the results screen is kept 3 s, then snapshotted;
- the app goes back to its start screen (Home);
- it waits 10 s, then records memory and what is still alive.

Files: `memory_series_<browser>.json`.

| Browser | Memory measured | Peak in any run | Pre-run, each run | **At rest (+10 s), runs 1→10** | Trend at rest | `<video>` elements | Live workers | CanvasKit heap |
|---|---|---|---|---|---|---|---|---|
| Chrome | renderer RSS | 1,004 MiB | 460–616 MiB | 787, 588, 563, 458, 542, 584, 587, 488, 530, 576 MiB | **−14 MiB / run** | 0 | 0 | 32 MiB, constant |
| Edge | renderer RSS | 758 MiB | 386–618 MiB | 619, 486, 393, 457, 469, 433, 447, 418, 443, 487 MiB | **−9 MiB / run** | 0 | 0 | 32 MiB, constant |
| Safari | WebContent processes started by the session | 850 MiB | – | 789, 641, 789, 775, 790, 807, 808, 782, 657, 503 MiB | **−15 MiB / run** | 0 | not exposed | 32 MiB, constant |
| Firefox | the app's content process (attributed) | 822 MiB | 331–417 MiB | 449, 317, 347, 392, 403, 428, 432, 471, 406, 422 MiB | see below | 0 | not exposed | 32 MiB, constant |

**Verdict: memory returns to baseline after each run, and there is no leak in Chrome, Edge or
Safari.**
- At rest, memory is back in the pre-run range every time, and it does not grow over 10
  consecutive runs.
- **Firefox:** at rest it stays within its pre-run range.
  - There is an upward drift over runs 2–8 (317 → 471 MiB) that does not continue (406, 422).
  - 10 runs are too few to call that a leak or rule it out.

**What holds memory just after a result:**
- **It is not the decoded video.** There are no `<video>` elements on the results screen or at
  rest. The player draws the skeleton on a plain backdrop and keeps no decoded frames.
- **It is not a pose worker.** None is alive after the result: each clip's worker is closed.
- **On the results screen,** the JS heap is about 25–30 MiB higher than at rest (Chromium:
  62–69 vs 32–40 MiB). Renderer RSS is 50–100 MiB above the pre-run level.
- **Both fall back once the screen is left.** The earlier "+170–450 MiB 3 s after the result"
  (fresh-context runs) was that, plus memory the browser had not yet handed back.
- **The only steady growth is the JS heap at rest, about 1 MiB per run** (Chromium: 32 → 40 MiB
  over runs 2–8). That is consistent with the in-memory session keeping each run's result,
  growth by design (app/README "Still open" 5), not a leak.

**No fix is proposed.** If a long session ever matters, the existing option is to cap the
session.

### Parity on the fixed 10-trial subset, GPU (D-028 7 / D-030 8)
- **Chrome against the offline chain: 10 / 10 bit for bit.**
- **The others against that Chrome result:**

| Browser | Delegate | Same state as Chrome | \|Δ estimate\| median, max (n) | Two-view items exact | Single-view items exact |
|---|---|---|---|---|---|
| Edge | GPU | **10 / 10** | **0.000, 0.000** (10) | 10 / 10 | 10 / 10 |
| Safari | GPU | 9 / 10 | 0.085, **0.724** (9) | 6 / 10 | 9 / 10 |
| **Firefox** | GPU | 9 / 10 | 0.106, 0.434 (9) | 7 / 10 | 6 / 10 |
| Playwright WebKit (not Safari) | GPU | 8 / 10 | 0.097, 0.405 (9) | 5 / 10 | 8 / 10 |
| *Playwright Firefox (not a release)* | *GPU* | *9 / 10* | *0.106, 0.434* | *7 / 10* | *6 / 10* |

- **Firefox 158 gives exactly the same estimates as Playwright's Firefox 151** on all 10
  trials.
- **The largest estimate delta, 0.724** (Safari, subject7_DJAsym3), is **70 % of model v1c's
  MAE of 1.03** (two-view D, D-026).

### NFR10: every GPU state flip, and where it starts
| Trial | Browser | Chrome | This browser | Decisive stage | Direction |
|---|---|---|---|---|---|
| subject5_DJ1 | Safari | inconclusive, 4.721 | **unable to assess** `LANDING_GAP_GT_3` | landmarks → sync (lag 2 vs 3) → refused at the landmark-gap gate | **fail-safe**: no result is given |
| subject5_DJ1 | Firefox | inconclusive, 4.721 | **unable to assess** `LANDING_GAP_GT_3` | landmarks → refused at the landmark-gap gate | **fail-safe** |
| subject5_DJ1 | Playwright WebKit | inconclusive, 4.721 | **unable to assess** `LANDING_GAP_GT_3` | landmarks → refused at the landmark-gap gate | **fail-safe** |
| subject11_DJ1 | Playwright WebKit | inconclusive, 2.164 | **below the cut-off**, 1.759 | **events**: initial contact 11 frames later (below) | **reassuring** |

**subject11_DJ1 is the one flip in the reassuring direction.** It moves from "inconclusive" to
"below the cut-off", which is the direction of false reassurance in general. **On this trial
it is not false:** the lab's mocap-rule LESS is **1**
(`features_v1c_gpu_two_view.parquet` `y`), well below 5. So WebKit's call agrees with the lab,
and Chrome's "inconclusive" is not wrong either (its range spans 5). The subject5_DJ1 flips
all fail safe: refused at the landmark-gap gate, with no estimate shown.

**Verdict for NFR10 (cross-browser consistency): not met** if it means the same outcome in
every supported browser.
- Edge is identical to Chrome.
- Safari changes 1 of 10 states, Firefox 1, Playwright WebKit 2.
- No flip moves an estimate across the cut-off. Each is either a refusal or a move between
  "inconclusive" and "below the cut-off".
- Reported, not tuned. The demo browser is Chrome (D-029).

### subject11_DJ1 in WebKit, diagnosed (nothing changed)
`ic_subject11.py` takes each browser's raw frontal landmarks (dumped from the e2e hook) through
the Python training path that the Dart port reproduces: per-view gate, gap fill, filter, ankle
height, velocity, acceleration, the D-010 descent window, then impact = peak upward
acceleration in that window (D-004 iii). Trial initial contact (IC) = the earlier foot.
Outputs: `ic_subject11_DJ1.png`, `ic_subject11_DJ1.json`.

![ankle velocity and acceleration around IC](ic_subject11_DJ1.png)

| | Chrome | Playwright WebKit |
|---|---|---|
| Left foot: window, impact | 80–88, **83** | 80–85, **83** |
| Right foot: window (from the peak downward velocity) | **69**–88 | **80**–88 |
| Right foot: acceleration peaks in the window | **71 (12.43)**, **82 (11.13)**, 87 (3.46) | 82 (10.50), 87 (2.67) |
| Trial IC (the earlier foot) | **71** (right) | **82** (right) |
| Force-plate IC on the frontal axis (`t × 60 + L_f`, L_f 10.92 frames, `OFFSET_IMPRECISE`) | right 82.6, left 83.0 | (the same) |

- **The detector is a peak, not a threshold crossing.** The equivalent question is whether
  Chrome's trace has a second near-qualifying acceleration peak in its window. **It does:**
  frame 82, at 89.5 % of the winner (frame 71). It lands on the force-plate contact.
- **Why the windows differ:** the right ankle's descent has two velocity dips, at about frames
  68–69 and 80.
  - In Chrome the first is deeper (−0.72 vs −0.60 image heights / s), so the window starts at
    69 and takes in the early acceleration peak at 71.
  - In WebKit the two dips are nearly equal (−0.58 vs −0.59) and the second wins, so the window
    starts at 80.
  - Chrome's frame-71 peak is about 11 frames (183 ms) before the force-plate contact: motion
    or tracking jitter before contact, not the landing. That reading is not verified.
- **WebKit's IC (82) agrees with the force plate (82.6) better than Chrome's (71).** But
  Chrome's 71 is the frame model v1c's GPU evaluation rows were built from, so v1c's
  agreement figures assume it.
- The offline Python run on browser-CPU landmarks found the same two candidates: left 82,
  right 71 (kinematics-events spike).

### CPU pose (measurement only; D-020's GPU default stands)
`?delegate=cpu`: a URL switch the app already has. No code or build change.

| Browser | Delegate | Landmarks vs the stored D-020 CPU run | Same state as Chrome on CPU | Identical estimates | \|Δ\| max | Two-view items exact | Two-view time, CPU vs GPU (median) |
|---|---|---|---|---|---|---|---|
| Chrome | CPU | **bit-identical** (10 / 10) | – | – | – | – | 23.9 s vs 6.9 s (**3.5×**) |
| Edge | CPU | **bit-identical** (10 / 10) | **10 / 10** | **10 / 10** | **0.000** | 10 / 10 | 24.3 s vs 6.8 s (**3.7×**) |
| Safari | CPU | differ (max \|Δ\| 1.09) | 8 / 10 | 2 / 10 | 0.449 | 9 / 10 | 24.4 s vs 8.4 s (**2.9×**) |
| Firefox | CPU | differ (max \|Δ\| 1.22) | 8 / 10 | 0 / 10 | 0.894 | 5 / 10 | 34.9 s vs 8.1 s (**4.3×**) |

- **CPU makes the Chromium browsers agree exactly, and their landmarks are bit-identical to
  the stored D-020 CPU run. It does not make Safari or Firefox agree with them.** Their WASM
  CPU path gives different landmarks.
- **Their four CPU flips** (Safari and Firefox, each on subject10_DJ1 and subject7_DJAsym3) all
  go from "below the cut-off" to "inconclusive", the cautious direction.
- **On CPU every browser misses NFR3** (24–35 s against 15 s).
- **On CPU, Chrome itself gives different states from its GPU run** (5 of the 10 trials are
  "below the cut-off" on CPU, 1 on GPU). That is the known CPU / GPU landmark difference
  (D-020, D-026), with each delegate's own limits.

## Verdict per NFR, on this machine
| NFR | Verdict | Evidence |
|---|---|---|
| NFR1 privacy | **Met** | 0 external requests in every browser, run and audit; every same-origin GET is a build file; storage rule held after every run, with a positive control |
| NFR2 offline after first load | **Met in Chrome** (offline mode and the server process killed) **and Safari** (app requests refused) | same estimate as online, 0 network; update flow never mixes builds; first-visit hand-off guarded |
| NFR3 end-to-end < 15 s | **Met in Chrome (7.7 s), Edge (7.3 s), Safari (9.6 s), Firefox (9.3 s), Playwright WebKit (8.6 s)** on GPU; not on CPU anywhere (24–35 s); not in the Playwright Firefox build (18.6 s) | NFR table; CPU table |
| NFR4 main-thread task < 100 ms | **Met in Chrome (86 ms max) and Edge (79 ms max)** (Long Tasks API). **Safari: within it by the approximate heartbeat** (42 ms max in the set; one 3.9 s gap in a separate late probe). **Firefox: median 40 ms, but intermittent ~1 s gaps** (1 of 10 reported runs, and twice outside the set), so **not met in the worst case**. Playwright WebKit at the limit (100 ms max) | NFR table |
| NFR5 Chrome / Edge / Firefox / Safari | **Met: all four load, run pose on GPU (no fallback) and complete real analyses**, with the Firefox release on the full suite | browser tables |
| NFR6 peak < 1.5 GB | **Met in all four.** Chrome and Edge: JS heap ≤ 59 MiB, renderer ≤ 1.14 GB. Safari: ≤ 0.85 GB (session's own processes). Firefox: the app's process ≤ 0.87 GB (attributed by growth); the sum of all its content processes is higher (1.87–2.02 GB) | NFR and memory tables |
| CP1 §3.2 memory returns to baseline | **Met in Chrome, Edge and Safari; Firefox within its pre-run range**, with a drift over runs 2–8 that 10 runs can't resolve | memory table |
| NFR10 cross-browser consistency | **Not met** as the same outcome everywhere. Edge is identical; Safari, Firefox and WebKit flip 1, 1 and 2 of 10. The largest delta is 0.724 = 70 % of the MAE (1.03). The subject5_DJ1 flips fail safe; the subject11_DJ1 flip is reassuring but agrees with the lab label (1) | NFR10 tables |
| L3 cold < 5 s / warm < 2 s / bundle < 8 MB | **Cold met** in Chrome (2.97 s), Edge (2.93 s), Safari (FCP 4.76 s) and Firefox (FCP 3.75 s); **missed in Playwright WebKit (5.26 s)**. **Warm met everywhere** (≤ 0.34 s). **Bundle met for what Chrome loads (5.83 MB)**; the whole manifest is 12.93 MB | load table |

### CP1 phase-5 gate (Table 3.2): "End-to-end run completes in Chrome, Edge and Firefox from a static host with no backend service."
**Met on this machine.** Chrome, Edge and the Firefox 158 release each ran the 10-trial set and
10 NFR runs from `serve.mjs`, a local static host with no backend.

## Limits
- One Mac and one GPU. Phones are set up (below) but not measured.
- The shaping is server-side, not full network emulation.
- Long tasks outside Chromium are approximate (heartbeat). The JS heap is exposed only by
  Chromium.
- Firefox's app process is attributed by its growth, not named by the browser.
- Safari's and Firefox's uploads use the harness path above. Safari's automation was
  intermittently unreliable; jobs were re-run whole, never patched.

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
   Allow incoming connections for `node` if macOS asks.
5. Trust the CA on the iPhone:
   1. Send `"$(mkcert -CAROOT)/rootCA.pem"` (not `rootCA-key.pem`) to the iPhone, for
      example with AirDrop.
   2. Settings → General → **VPN & Device Management** → install the profile.
   3. Settings → General → About → **Certificate Trust Settings** → turn on full trust.
6. On the iPhone, in Safari, open `https://192.168.1.20:8080/` on the same Wi-Fi.
7. After the demo: remove the profile on the iPhone. Never share `rootCA-key.pem`.

## Reproduce
```
cd app && export PLAYWRIGHT_MODULE=~/node_modules/playwright/index.mjs
node tool/serve_check.mjs && tool/build_web.sh && OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true
node tool/network_audit.mjs
node tool/first_visit_requests.mjs --label after
node tool/load_offline.mjs --update; node tool/load_offline.mjs --handoff; node tool/load_offline.mjs
for b in chrome edge safari firefox-release webkit; do
  node tool/e2e_parity.mjs --subset --browser $b
  node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 10 --browser $b
  node tool/e2e_parity.mjs --load --runs 5 --throttle-mbps 20 --rtt-ms 40 --browser $b
done
for b in chrome edge safari firefox-release; do
  node tool/e2e_parity.mjs --subset --delegate cpu --browser $b
  node tool/e2e_parity.mjs --memory-series --runs 10 --browser $b
done
node tool/e2e_parity.mjs --server-stop --browser safari
node tool/e2e_parity.mjs --only subject11_DJ1 --browser chrome --dump DIR --out DIR/chrome.json   # and webkit
ml/.venv/bin/python ml/spikes/2026-10-18-local-serving-offline-browsers/ic_subject11.py DIR
# appendix: PW_EXECUTABLE=<Playwright Firefox 1532> ... --browser firefox
```
