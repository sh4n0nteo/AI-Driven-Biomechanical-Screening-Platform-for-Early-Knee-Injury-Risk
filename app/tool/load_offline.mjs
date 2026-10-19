// Bundle, CDP load cross-check, offline and update measurements on the release build
// (D-030 8; ml/spikes/2026-10-18-local-serving-offline-browsers/). Every page is served by
// tool/serve.mjs running as its own process (gzip on), so "server stopped" means the process
// is killed. Per-browser cold / warm load and cold time to first result: e2e_parity.mjs --load.
//
//   PLAYWRIGHT_MODULE=... node tool/load_offline.mjs [--runs 5]
//   PLAYWRIGHT_MODULE=... node tool/load_offline.mjs --update     # never a mixed old/new build
//
// Installed Google Chrome, headed.
// - Bundle: gzip -9 of the manifest minus models (L3 < 8 MB) and of what Chrome loaded; the
//   models (.task, model JSON) separately; the bytes Chrome received on a cold load.
// - CDP cross-check: serve.mjs unthrottled, CDP 20 Mbps down / 5 up / 40 ms RTT on the page's
//   requests (not the worker's): cold and warm first frame (Flutter's 'flutter-first-frame').
// - Offline (NFR2), twice: after the first load and a complete cache,
//   (a) Playwright offline mode, (b) the serve.mjs process killed;
//   then reload and run a real two-view analysis of the NFR trial through the UI. Pass = the
//   estimate shown equals D-027's, no response from the network, the storage rule holds.
// - Update (--update): with build A cached, serve.mjs restarts on the same port with build B.
//   The open tab must keep getting A only; once every tab is closed, a new tab gets B only.
import { spawn } from 'node:child_process';
import { mkdir, writeFile } from 'node:fs/promises';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { parseArgs } from 'node:util';
import { gzipSync } from 'node:zlib';
import { app, dataRoot, NFR_TRIAL, readJson, repo, trialSetup } from './opencap_trials.mjs';
import { collectStorage, judgeStorage, manifestPath, readManifest } from './storage_audit.mjs';

const { values: opt } = parseArgs({
  options: {
    runs: { type: 'string', default: '5' },
    update: { type: 'boolean', default: false },
    handoff: { type: 'boolean', default: false },
    out: { type: 'string' },
  },
});
const spike = join(repo, 'ml/spikes/2026-10-18-local-serving-offline-browsers');
await mkdir(spike, { recursive: true });
const MBPS = 1e6 / 8;
const CDP = { offline: false, latency: 40, downloadThroughput: 20 * MBPS, uploadThroughput: 5 * MBPS };
const isModel = (path) => path.startsWith('models/') || path.endsWith('model_v1c_d.json');
const web = join(app, 'build/web');
const manifest = readManifest(web);

/// serve.mjs as a child process. Resolves with {proc, url, port} once it is listening.
async function serve(root, port = 0) {
  const proc = spawn(process.execPath, [join(app, 'tool/serve.mjs'), '--root', root, '--port', String(port)], { stdio: ['ignore', 'pipe', 'inherit'] });
  const url = await new Promise((ok, fail) => {
    let out = '';
    proc.stdout.on('data', (d) => {
      out += d;
      const m = out.match(/ at (http:\/\/127\.0\.0\.1:\d+\/)/);
      if (m) ok(m[1]);
    });
    proc.once('exit', (c) => fail(new Error(`serve.mjs exited (${c})`)));
  });
  return { proc, url, port: Number(new URL(url).port) };
}
const stop = (s) => new Promise((ok) => { s.proc.once('exit', ok); s.proc.kill('SIGKILL'); });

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
const quantile = (xs, q) => { const s = [...xs].sort((a, b) => a - b); const i = (s.length - 1) * q; return s[Math.floor(i)] + (s[Math.ceil(i)] - s[Math.floor(i)]) * (i % 1); };
const stats = (xs) => ({ median: quantile(xs, 0.5), q1: quantile(xs, 0.25), q3: quantile(xs, 0.75), max: Math.max(...xs), n: xs.length });

// ---------------------------------------------------------------- update flow
if (opt.update) {
  const A = manifest;
  const B = readManifest(join(app, 'build/web_e2e'));
  let host = await serve(web);
  const base = host.url;
  const ctx = await browser.newContext();
  const servedBuild = (page) => page.evaluate(async () => (await (await fetch('main.dart.js')).text()).includes('__aclE2E') ? 'B' : 'A');
  const cacheNames = (page) => page.evaluate(() => caches.keys());
  const steps = [];
  let page = await ctx.newPage();
  await page.goto(`${base}#/`);
  await untilOfflineReady(page);
  steps.push(['A cached, A served', await servedBuild(page), await cacheNames(page)]);
  await stop(host);
  host = await serve(join(app, 'build/web_e2e'), host.port); // the host now serves B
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
  await stop(host);
  process.exit(ok ? 0 : 1);
}

// ---------------------------------------------------------------- first-visit hand-off guard
// D-030 addendum: the worker claims a first-visit page only when it is the only window it
// doesn't control. Two first-visit tabs at once: both must be refused (stay uncontrolled);
// one tab alone: claimed.
if (opt.handoff) {
  const host = await serve(web);
  const controlledAfter = async (n) => {
    const ctx = await browser.newContext();
    const pages = await Promise.all([...Array(n)].map(() => ctx.newPage()));
    await Promise.all(pages.map((p) => p.goto(`${host.url}#/`, { waitUntil: 'load' })));
    await Promise.all(pages.map((p) => p.evaluate(() => window.__aclOffline)));
    const c = await Promise.all(pages.map((p) => p.evaluate(() => !!navigator.serviceWorker.controller)));
    await ctx.close();
    return c;
  };
  const one = await controlledAfter(1);
  const two = await controlledAfter(2);
  const ok = one[0] === true && two.every((c) => c === false);
  console.log(`hand-off: one first-visit tab controlled ${JSON.stringify(one)}; two at once ${JSON.stringify(two)} -> ${ok ? 'PASS' : 'FAIL'}`);
  await writeFile(opt.out ?? join(spike, 'handoff_guard.json'), JSON.stringify({ build: manifest.build, oneTab: one, twoTabs: two, ok }, null, 1));
  await browser.close();
  await stop(host);
  process.exit(ok ? 0 : 1);
}

// ---------------------------------------------------------------- CDP cross-check + bundle
const host = await serve(web);
const runs = [];
for (let i = 0; i < Number(opt.runs); i++) {
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await ctx.newPage();
  await page.addInitScript(firstFrame);
  const cdp = await ctx.newCDPSession(page);
  await cdp.send('Network.enable');
  await cdp.send('Network.emulateNetworkConditions', CDP);
  const urls = new Map();
  const bytes = new Map();
  cdp.on('Network.requestWillBeSent', (e) => urls.set(e.requestId, e.request.url));
  cdp.on('Network.loadingFinished', (e) => bytes.set(e.requestId, e.encodedDataLength));
  await page.goto(`${host.url}#/`, { waitUntil: 'commit' });
  await page.waitForFunction(() => window.__ff != null, null, { timeout: 120000, polling: 20 });
  const cold = await page.evaluate(() => window.__ff);
  await page.waitForTimeout(1000);
  const loaded = [...bytes].map(([id, n]) => [manifestPath(urls.get(id), host.url), n]).filter(([p]) => p);
  await untilOfflineReady(page);
  await page.reload({ waitUntil: 'commit' });
  await page.waitForFunction(() => window.__ff != null, null, { timeout: 120000, polling: 20 });
  const warm = await page.evaluate(() => window.__ff);
  const transferred = loaded.reduce((a, [p, n]) => a + (isModel(p) ? 0 : n), 0);
  runs.push({ coldFirstFrameMs: cold, warmFirstFrameMs: warm, coldTransferredBytesExModels: transferred, loaded });
  console.log(`CDP ${i + 1}/${opt.runs}: cold ${cold.toFixed(0)} ms, warm ${warm.toFixed(0)} ms, received ${(transferred / 1e6).toFixed(2)} MB ex models (gzip from serve.mjs)`);
  await ctx.close();
}
const gz = (path) => gzipSync(readFileSync(join(web, path)), { level: 9 }).length;
const raw = (p) => readFileSync(join(web, p)).length;
const sum = (paths, f) => paths.reduce((a, p) => a + f(p), 0);
const all = Object.keys(manifest.files);
const loadedPaths = [...new Set(runs[0].loaded.map(([p]) => p))].filter((p) => p in manifest.files);
const exModels = (ps) => ps.filter((p) => !isModel(p));
const bundle = {
  manifestExModels: { files: exModels(all).length, raw: sum(exModels(all), raw), gzip9: sum(exModels(all), gz) },
  chromeLoadedExModels: { files: exModels(loadedPaths).length, raw: sum(exModels(loadedPaths), raw), gzip9: sum(exModels(loadedPaths), gz), paths: exModels(loadedPaths) },
  models: Object.fromEntries(all.filter(isModel).map((p) => [p, { raw: raw(p), gzip9: gz(p) }])),
};
console.log(`bundle ex models: manifest ${(bundle.manifestExModels.gzip9 / 1e6).toFixed(2)} MB gzip-9, Chrome-loaded ${(bundle.chromeLoadedExModels.gzip9 / 1e6).toFixed(2)} MB gzip-9`);

// ---------------------------------------------------------------- offline (NFR2), twice
const setup = trialSetup(dataRoot())(NFR_TRIAL);
const d027 = readJson(join(repo, 'ml/spikes/2026-10-18-app-end-to-end/e2e_results.json')).results.find((r) => r.trial === NFR_TRIAL).twoView.estimate;
async function offlineRun(how) {
  const s = await serve(web);
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await ctx.newPage();
  await page.goto(`${s.url}#/new`, { waitUntil: 'networkidle' });
  const before = (await untilOfflineReady(page)).summary;
  if (how === 'playwright-offline') await ctx.setOffline(true);
  else await stop(s);
  const network = [];
  const failed = [];
  page.on('response', (r) => { const u = r.url(); if (!/^(blob|data):/.test(u) && !r.fromServiceWorker()) network.push(u); });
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
  const wallMs = Date.now() - t0;
  const text = (await label.getAttribute('aria-label')) ?? (await label.textContent());
  const shown = text.match(/^Estimate ([\d.]+)/)[1];
  const storage = await storageOf(page);
  const r = {
    how, readyBefore: before, shown: text, d027Estimate: d027, estimateMatches: shown === d027.toFixed(shown.split('.')[1]?.length ?? 0),
    wallMs, networkResponses: network, failedRequests: failed, storage,
  };
  r.ok = r.estimateMatches && network.length === 0 && failed.length === 0 && storage.ok;
  console.log(`offline (${how}): ${text} (D-027 ${d027}), ${wallMs} ms, network responses ${network.length}, failed ${failed.length}, ${storage.summary} -> ${r.ok ? 'PASS' : 'FAIL'}`);
  for (const f of failed.slice(0, 5)) console.log(`  failed: ${f}`);
  await ctx.close();
  if (how === 'playwright-offline') await stop(s);
  return r;
}
const offline = [await offlineRun('playwright-offline'), await offlineRun('server-process-killed')];

const pick = (k) => stats(runs.map((r) => r[k]));
const out = {
  browser: `Google Chrome ${browser.version()}`,
  build: manifest.build,
  cdpCrossCheck: { throttle: 'CDP 20 Mbps down, 5 Mbps up, 40 ms RTT (page requests only); serve.mjs unthrottled, gzip on',
    coldFirstFrameMs: pick('coldFirstFrameMs'), warmFirstFrameMs: pick('warmFirstFrameMs'), coldTransferredBytesExModels: pick('coldTransferredBytesExModels') },
  bundle,
  offline,
  runs: runs.map(({ loaded, ...r }) => r),
};
await writeFile(opt.out ?? join(spike, 'load_offline_chrome.json'), JSON.stringify(out, null, 1));
await browser.close();
await stop(host);
process.exit(offline.every((o) => o.ok) ? 0 : 1);
