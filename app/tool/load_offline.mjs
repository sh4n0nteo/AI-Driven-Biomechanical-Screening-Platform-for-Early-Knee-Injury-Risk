// Load, bundle, offline and update measurements (D-028 7; ml/spikes/2026-10-18-hosting-offline-browsers/).
//
//   PLAYWRIGHT_MODULE=... node tool/load_offline.mjs [--url https://<deployed>] [--runs 10]
//   PLAYWRIGHT_MODULE=... node tool/load_offline.mjs --update       # localhost: build/web, then build/web_e2e
//
// Installed Google Chrome, headed. Without --url it serves build/web locally (uncompressed).
// - Cold load: a fresh context, CDP throttling 20 Mbps down / 5 Mbps up / 40 ms RTT. First frame
//   = navigation start -> Flutter's 'flutter-first-frame' event (L3 < 5 s). Offline-ready = until
//   the worker is active and holds every manifest file. CDP throttles the page's own requests,
//   not the worker's precache, so offline-ready under 20 Mbps is also given as manifest bytes
//   transferred / 20 Mbps.
// - Warm load: a reload in the same context, same throttle, served by the worker (L3 < 2 s).
// - Bundle: gzip -9 of the manifest minus models (L3 < 8 MB), and of what Chrome actually loaded;
//   the model files separately; the bytes the page transferred on the cold load.
// - Offline (NFR2): first load, wait until offline-ready, setOffline(true), reload, then a real
//   two-view run of the NFR trial through the UI. Pass = the estimate shown equals D-027's for
//   that trial, no request reaches the network, and the storage rule holds.
// - Update (--update): with build A cached, the server switches to build B. The open tab must
//   keep getting A only; once every tab is closed, a new tab gets B only, and A's cache is gone.
import { createServer } from 'node:http';
import { readFile, stat, writeFile, mkdir } from 'node:fs/promises';
import { readFileSync } from 'node:fs';
import { extname, join, normalize } from 'node:path';
import { parseArgs } from 'node:util';
import { gzipSync } from 'node:zlib';
import { app, dataRoot, NFR_TRIAL, readJson, repo, trialSetup } from './opencap_trials.mjs';
import { collectStorage, judgeStorage, manifestPath, readManifest } from './storage_audit.mjs';

const { values: opt } = parseArgs({
  options: {
    url: { type: 'string' },
    runs: { type: 'string', default: '10' },
    update: { type: 'boolean', default: false },
    out: { type: 'string' },
  },
});
const spike = join(repo, 'ml/spikes/2026-10-18-hosting-offline-browsers');
await mkdir(spike, { recursive: true });
const MBPS = 1e6 / 8;
const THROTTLE = { offline: false, latency: 40, downloadThroughput: 20 * MBPS, uploadThroughput: 5 * MBPS };
const isModel = (path) => path.startsWith('models/') || path.endsWith('model_v1c_d.json');

// ---------------------------------------------------------------- server (unless --url)
let webRoot = join(app, 'build/web');
const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.ttf': 'font/ttf', '.otf': 'font/otf', '.png': 'image/png',
};
const server = createServer(async (req, res) => {
  try {
    const path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname)).replace(/^(\.\.[/\\])+/, '');
    let file = join(webRoot, path);
    if ((await stat(file).catch(() => null))?.isDirectory()) file = join(file, 'index.html');
    const body = await readFile(file);
    res.writeHead(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream', 'cache-control': 'no-cache' });
    res.end(body);
  } catch {
    res.writeHead(404).end();
  }
});
if (!opt.url) await new Promise((r) => server.listen(0, '127.0.0.1', r));
const origin = opt.url?.replace(/\/$/, '') ?? `http://127.0.0.1:${server.address().port}`;
const base = `${origin}/`;
const manifest = readManifest(join(app, 'build/web'));

const { chromium } = await import(process.env.PLAYWRIGHT_MODULE ?? 'playwright');
const browser = await chromium.launch({ channel: 'chrome', headless: false });
const firstFrame = () => {
  window.__ff = null;
  window.addEventListener('flutter-first-frame', () => { window.__ff = performance.now(); });
};
const storageOf = async (page) => judgeStorage(await page.evaluate(collectStorage), manifest);
async function untilOfflineReady(page, timeout = 10 * 60 * 1000) {
  const t0 = Date.now();
  await page.evaluate(() => navigator.serviceWorker.ready);
  for (;;) {
    const s = await storageOf(page);
    if (s.cached === s.total) return s;
    if (Date.now() - t0 > timeout) throw new Error(`not offline-ready: ${s.summary}`);
    await page.waitForTimeout(250);
  }
}
const median = (xs) => { const s = [...xs].sort((a, b) => a - b); return s.length % 2 ? s[(s.length - 1) / 2] : (s[s.length / 2 - 1] + s[s.length / 2]) / 2; };
const quantile = (xs, q) => { const s = [...xs].sort((a, b) => a - b); const i = (s.length - 1) * q; return s[Math.floor(i)] + (s[Math.ceil(i)] - s[Math.floor(i)]) * (i % 1); };
const stats = (xs) => ({ median: median(xs), q1: quantile(xs, 0.25), q3: quantile(xs, 0.75), max: Math.max(...xs), n: xs.length });

// ---------------------------------------------------------------- update flow
if (opt.update) {
  if (opt.url) throw new Error('--update runs on localhost only');
  const A = readManifest(join(app, 'build/web'));
  const B = readManifest(join(app, 'build/web_e2e'));
  const ctx = await browser.newContext();
  const servedBuild = (page) => page.evaluate(async () => (await (await fetch('main.dart.js')).text()).includes('__aclE2E') ? 'B' : 'A');
  const cacheNames = (page) => page.evaluate(() => caches.keys());
  const steps = [];
  let page = await ctx.newPage();
  await page.goto(`${base}#/`);
  await untilOfflineReady(page);
  steps.push(['A cached, A served', await servedBuild(page), await cacheNames(page)]);
  webRoot = join(app, 'build/web_e2e'); // the host now serves B
  await page.reload();
  // Polled from here: waitForFunction would take an async predicate's promise as truthy.
  for (let t0 = Date.now(); !(await page.evaluate(async () => !!(await navigator.serviceWorker.getRegistration())?.waiting)); ) {
    if (Date.now() - t0 > 5 * 60 * 1000) throw new Error('build B never finished installing');
    await page.waitForTimeout(500);
  }
  steps.push(['B deployed, same tab reloaded (B waiting)', await servedBuild(page), await cacheNames(page)]);
  await page.close();
  await new Promise((r) => setTimeout(r, 1500)); // the last client is gone: B activates
  page = await ctx.newPage();
  await page.goto(`${base}#/`);
  steps.push(['every tab closed, new tab', await servedBuild(page), await cacheNames(page)]);
  const want = [['A', [`aclscreen-${A.build}`]], ['A', null], ['B', [`aclscreen-${B.build}`]]];
  const ok = steps.every(([, served, names], i) => served === want[i][0] && (want[i][1] == null || JSON.stringify(names) === JSON.stringify(want[i][1])));
  for (const [name, served, names] of steps) console.log(`${name}: served ${served}, caches ${JSON.stringify(names)}`);
  console.log(ok ? 'PASS: never a mixed build' : 'FAIL: update flow');
  await writeFile(opt.out ?? join(spike, 'update_flow.json'), JSON.stringify({ builds: { A: A.build, B: B.build }, steps, ok }, null, 1));
  await browser.close();
  server.close();
  process.exit(ok ? 0 : 1);
}

// ---------------------------------------------------------------- cold + warm load
const runs = [];
for (let i = 0; i < Number(opt.runs); i++) {
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await ctx.newPage();
  await page.addInitScript(firstFrame);
  const cdp = await ctx.newCDPSession(page);
  await cdp.send('Network.enable');
  await cdp.send('Network.emulateNetworkConditions', THROTTLE);
  const urls = new Map();
  const bytes = new Map();
  cdp.on('Network.requestWillBeSent', (e) => urls.set(e.requestId, e.request.url));
  cdp.on('Network.loadingFinished', (e) => bytes.set(e.requestId, e.encodedDataLength));
  await page.goto(`${base}#/`, { waitUntil: 'commit' });
  await page.waitForFunction(() => window.__ff != null, null, { timeout: 120000, polling: 50 });
  const cold = await page.evaluate(() => window.__ff);
  const loaded = [...bytes].map(([id, n]) => [manifestPath(urls.get(id), base), n]).filter(([p]) => p);
  await untilOfflineReady(page);
  const ready = await page.evaluate(() => performance.now());
  await page.reload({ waitUntil: 'commit' });
  await page.waitForFunction(() => window.__ff != null, null, { timeout: 120000, polling: 50 });
  const warm = await page.evaluate(() => window.__ff);
  const fromWorker = await page.evaluate(() => performance.getEntriesByType('resource').filter((e) => e.workerStart > 0).length);
  const transferred = loaded.reduce((a, [p, n]) => a + (isModel(p) ? 0 : n), 0);
  runs.push({ coldFirstFrameMs: cold, offlineReadyMs: ready, warmFirstFrameMs: warm, coldTransferredBytesExModels: transferred, warmResourcesFromWorker: fromWorker, loaded });
  console.log(`${i + 1}/${opt.runs} cold ${cold.toFixed(0)} ms, offline-ready ${ready.toFixed(0)} ms (worker unthrottled), warm ${warm.toFixed(0)} ms, ` +
    `transferred ${(transferred / 1e6).toFixed(2)} MB ex models, ${fromWorker} warm resources via the worker`);
  await ctx.close();
}

// ---------------------------------------------------------------- bundle
const web = join(app, 'build/web');
const gz = (path) => gzipSync(readFileSync(join(web, path)), { level: 9 }).length;
const all = Object.keys(manifest.files);
const loadedPaths = [...new Set(runs[0].loaded.map(([p]) => p))].filter((p) => p in manifest.files);
const sum = (paths, f) => paths.reduce((a, p) => a + f(p), 0);
const raw = (p) => readFileSync(join(web, p)).length;
const bundle = {
  manifestExModels: { files: all.filter((p) => !isModel(p)).length, raw: sum(all.filter((p) => !isModel(p)), raw), gzip9: sum(all.filter((p) => !isModel(p)), gz) },
  chromeLoadedExModels: { files: loadedPaths.filter((p) => !isModel(p)).length, raw: sum(loadedPaths.filter((p) => !isModel(p)), raw), gzip9: sum(loadedPaths.filter((p) => !isModel(p)), gz) },
  models: Object.fromEntries(all.filter(isModel).map((p) => [p, { raw: raw(p), gzip9: gz(p) }])),
  manifestTotalRaw: sum(all, raw),
};
const offlineReadyAt20Mbps = (bundle.manifestTotalRaw / (20 * MBPS)) * 1000; // upper bound: uncompressed bytes
console.log(`bundle ex models: manifest ${(bundle.manifestExModels.gzip9 / 1e6).toFixed(2)} MB gzip-9, Chrome-loaded ${(bundle.chromeLoadedExModels.gzip9 / 1e6).toFixed(2)} MB gzip-9`);

// ---------------------------------------------------------------- offline (NFR2)
const offline = { ok: false };
{
  const root = dataRoot();
  const setup = trialSetup(root)(NFR_TRIAL);
  const d027 = readJson(join(repo, 'ml/spikes/2026-10-18-app-end-to-end/e2e_results.json')).results.find((r) => r.trial === NFR_TRIAL).twoView.estimate;
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await ctx.newPage();
  await page.goto(`${base}#/new`, { waitUntil: 'networkidle' });
  offline.readyBefore = (await untilOfflineReady(page)).summary;
  await ctx.setOffline(true);
  const network = [];
  const failed = [];
  page.on('response', (r) => { const u = r.url(); if (!u.startsWith('blob:') && !u.startsWith('data:') && !r.fromServiceWorker()) network.push(u); });
  // blob: reads are memory, not network (the <video> metadata read of an upload aborts by design).
  page.on('requestfailed', (r) => { if (!/^(blob|data):/.test(r.url())) failed.push(`${r.url()} ${r.failure()?.errorText}`); });
  await page.reload({ waitUntil: 'load' });
  await page.waitForTimeout(1500);
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  await page.waitForTimeout(800);
  const button = (name) => page.getByRole('button', { name, exact: true }).first();
  await page.getByRole('button', { name: /^Two-view/ }).first().click();
  await button(setup.side === 'left' ? 'Left' : 'Right').click();
  for (const clip of [setup.frontal, setup.lateral]) {
    const [chooser] = await Promise.all([page.waitForEvent('filechooser'), button('Choose file').click()]);
    await chooser.setFiles(clip);
    await page.waitForTimeout(800);
  }
  const t0 = Date.now();
  await button('Run screening').click();
  const label = page.getByText(/^Estimate [\d.]+, range/).or(page.getByLabel(/^Estimate [\d.]+, range/)).first();
  await label.waitFor({ state: 'attached', timeout: 5 * 60 * 1000 });
  offline.wallMs = Date.now() - t0;
  const text = (await label.getAttribute('aria-label')) ?? (await label.textContent());
  const shown = text.match(/^Estimate ([\d.]+)/)[1];
  const digits = shown.split('.')[1]?.length ?? 0;
  offline.shown = text;
  offline.d027Estimate = d027;
  offline.estimateMatches = shown === d027.toFixed(digits);
  offline.networkResponses = network;
  offline.failedRequests = failed;
  offline.storage = await storageOf(page);
  offline.ok = offline.estimateMatches && network.length === 0 && failed.length === 0 && offline.storage.ok;
  console.log(`offline: ${text} (D-027 ${d027}), ${offline.wallMs} ms, network responses ${network.length}, failed requests ${failed.length}, ${offline.storage.summary} -> ${offline.ok ? 'PASS' : 'FAIL'}`);
  for (const f of failed.slice(0, 5)) console.log(`  failed: ${f}`);
  await ctx.close();
}

const pick = (k) => stats(runs.map((r) => r[k]));
const out = {
  url: origin,
  browser: `Google Chrome ${browser.version()}`,
  build: manifest.build,
  throttle: '20 Mbps down, 5 Mbps up, 40 ms RTT (CDP, page requests only)',
  coldFirstFrameMs: pick('coldFirstFrameMs'),
  warmFirstFrameMs: pick('warmFirstFrameMs'),
  offlineReadyMs: pick('offlineReadyMs'),
  offlineReadyAt20MbpsEstimateMs: offlineReadyAt20Mbps,
  coldTransferredBytesExModels: pick('coldTransferredBytesExModels'),
  bundle,
  offline,
  runs: runs.map(({ loaded, ...r }) => r),
};
await writeFile(opt.out ?? join(spike, opt.url ? 'load_offline_deployed.json' : 'load_offline_localhost.json'), JSON.stringify(out, null, 1));
console.log(`cold first frame ${out.coldFirstFrameMs.median.toFixed(0)} ms median (L3 < 5000), warm ${out.warmFirstFrameMs.median.toFixed(0)} ms (L3 < 2000)`);
await browser.close();
if (!opt.url) server.close();
process.exit(offline.ok ? 0 : 1);
