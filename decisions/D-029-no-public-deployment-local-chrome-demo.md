# D-029 No public deployment; local Chrome demo only

- **ID:** D-029
- **Date:** 2026-10-18
- **Status:** PROPOSED (owner decision 2026-10-18; SV sign-off pending). Its NFR2 and
  storage-rule wording ("no service worker", nothing in Cache Storage) is superseded by D-030,
  which restores CP1's service-worker caching; "no public deployment" stands.

## What changed
1. **No public deployment.** The app is demoed to the examiners locally, in Google Chrome,
   from the release build served on the demo machine (`tool/build_web.sh`, then a local
   static server). Nothing is hosted.
2. **It supersedes the deployment parts of D-028:**
   - 1, the host (Cloudflare Pages);
   - 2, the pose model in two parts;
   - 3, the service worker and its manifest;
   - 4, the update flow;
   - 5, the storage rule's Cache Storage exception;
   - 7's deployed-URL measurements: cold and warm load on the host, and the offline run on
     the deployed URL.

   None of that code is on the main line. It stays, unmerged, on the pushed branch
   `hosting-offline` (776b23b). The storage rule is again D-027 6: nothing in IndexedDB,
   Cache Storage, localStorage, sessionStorage, OPFS or cookies.
3. **The OpenCap redistribution question (D-022, D-028 1) no longer applies.** No public
   URL distributes `model_v1c_d.json`, and the repository is private.
4. **The cross-browser measurements of D-028 6–7 stand as recorded evidence**
   (`ml/spikes/2026-10-18-hosting-offline-browsers/`). They were made on the
   `hosting-offline` build. Chrome reproduced the offline chain bit for bit there, so the
   measured pipeline is the main line's.
5. **The cross-browser score differences are recorded as a known limitation**, not fixed or
   tuned (rule 8). On the fixed 10-trial subset, against Chrome:

   | Browser | Same state as Chrome | \|Δ estimate\| median, max |
   |---|---|---|
   | Safari | 9 / 10 | 0.085, 0.724 |
   | Playwright WebKit (not Safari) | 8 / 10 | 0.097, 0.405 |
   | Playwright Firefox (not a release) | 9 / 10 | 0.106, 0.434 |

   - subject5_DJ1 is "unable to assess" (`LANDING_GAP_GT_3`) in all three, where Chrome
     gives an estimate.
   - Checklist items differ on some trials.
   - Playwright Firefox takes 20.8 s end to end, against NFR3's 15 s.

   The app is supported, and demoed, in Chrome only.

## Why
- **The owner's plan changed:** the app is shown to examiners on one machine, so a host adds
  nothing and costs a service worker, a model split and a licence question.
- **Keeping the main line to what is demoed** means it carries no unused offline code.
- **The cross-browser evidence still answers NFR5 honestly:** the app runs in each browser on
  this Mac, and its estimates differ by browser.

## What it invalidates
- D-028 1–5 and the deployed-URL rows of D-028 7, as listed above.
- Any thesis text promising a public URL or a service-worker offline mode.
- **NFR2 (offline after first load)** is met by construction in the local demo: every file is
  served from the demo machine and no request leaves it (`tool/network_audit.mjs`). It is not
  met by a cache.
- **The L3 cold-load figure at 20 Mbps** does not apply to a local demo. The localhost load
  numbers in the spike stay as measured.

## Thesis sections to update
- Ch3 deployment: local release build in Chrome, no host; NFR2 by local serving.
- Ch4: cross-browser evaluation as evidence (D-028 spike).
- Ch5 limitations:
  - Chrome only;
  - cross-browser estimate differences (table above), including the subject5_DJ1 refusal;
  - Firefox too slow for NFR3;
  - one machine.

## SV sign-off date
