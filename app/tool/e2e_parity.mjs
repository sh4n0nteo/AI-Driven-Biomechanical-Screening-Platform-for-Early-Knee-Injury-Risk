// End-to-end parity and NFR harness (D-027 8; ml/spikes/2026-10-18-app-end-to-end/), and the
// cross-browser runs of D-030 8 (ml/spikes/2026-10-18-local-serving-offline-browsers/).
//
// Drives the REAL UI flow of the release-mode e2e build for every OpenCap trial: New screening
// -> two-view -> the side camera's side -> the frontal and lateral clips uploaded as separate
// files -> Run screening. It reads the outcome from window.__aclE2E, the test hook compiled in
// only with --dart-define=ACLSCREEN_E2E=true (the network-audited and deployed build has none),
// and compares it with a reference. The reference is never adjusted.
//
// - Chrome (default; installed Google Chrome, headed: headless Chromium's GPU is SwiftShader):
//   against the offline chain (model v1c D on its features_v1c GPU row,
//   $ACLSCREEN_DATA_ROOT/processed/model_parity_v1c/browser_gpu.json.gz), bit for bit. Each
//   frontal clip is then run as single view.
// - --browser firefox | webkit (Playwright's builds, headed) | safari (real Safari over
//   WebDriver, safaridriver): against the Chrome result of the same trials (--against), as the
//   estimate delta and the checklist items exactly (D-030 8). Their landmarks differ from
//   Chrome's (P6b), so there is no pass/fail on the estimate.
//
//   OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true
//   PLAYWRIGHT_MODULE=~/node_modules/playwright/index.mjs node tool/e2e_parity.mjs [--only subject2] [--control] [--subset]
//   ... node tool/e2e_parity.mjs --nfr subject7_DJAsym3 --runs 10 [--browser firefox]
//   ... node tool/e2e_parity.mjs --subset --browser safari --against <chrome subset json>
//
// Every run waits until the offline cache is complete (a returning visitor, D-030 3) and ends
// with the storage rule (tool/storage_audit.mjs). Main-thread blocking: the Long Tasks API where
// the browser has it (Chromium only), and everywhere a 10 ms setInterval heartbeat's longest gap.
// Memory: Chrome, CDP JS heap and renderer RSS; others, the RSS of the content processes that
// appeared during the run (an upper bound).
//
// Safari: safaridriver can't drive a file chooser, so the harness replaces
// HTMLInputElement.prototype.click for file inputs and sets the files through DataTransfer
// (the clip bytes come from this test server under /__clip/, never from the app's origin
// files). One-time setup: `sudo safaridriver --enable`, and Develop -> Allow Remote Automation.
//
// Local only: exits 0 with "skipped" when ACLSCREEN_DATA_ROOT (env or ml/.env) is unset.
import { execFileSync, spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { basename, join } from 'node:path';
import { parseArgs } from 'node:util';
import { app, csv, dataRoot, NFR_TRIAL, readJson, repo, SUBSET, trialSetup } from './opencap_trials.mjs';
import { createHandler } from './serve.mjs';
import { collectStorage, judgeStorage, readManifest } from './storage_audit.mjs';

const { values: opt } = parseArgs({
  options: {
    only: { type: 'string', default: '' },
    control: { type: 'boolean', default: false }, // only the positive control
    subset: { type: 'boolean', default: false }, // the 10 trials of D-028 7 / D-030 8
    browser: { type: 'string', default: 'chrome' },
    against: { type: 'string' }, // Chrome subset result, for the other browsers
    nfr: { type: 'string' },
    'server-stop': { type: 'boolean', default: false }, // offline with the server stopped (D-030 8)
    load: { type: 'boolean', default: false },
    'memory-series': { type: 'boolean', default: false }, // one tab, consecutive runs (CP1 §3.2)
    delegate: { type: 'string' }, // 'cpu': measurement only (D-020's GPU default stands)
    dump: { type: 'string' }, // directory: the raw hook payload of each two-view run // cold / first result / warm, NFR trial (D-030 8)
    'throttle-mbps': { type: 'string', default: '0' }, // serve.mjs shaping (D-030 8)
    'rtt-ms': { type: 'string', default: '0' },
    runs: { type: 'string', default: '10' },
    out: { type: 'string' },
    // Dry run on generated clips (D-032): <dir>/<name>/frontal.mp4 + lateral.mp4 per pair. The same
    // UI flow, dump and --out rule as the trial run, no dataset and no reference comparison.
    synthetic: { type: 'string' },
  },
});
const BROWSERS = ['chrome', 'edge', 'firefox', 'firefox-release', 'webkit', 'safari'];
if (!BROWSERS.includes(opt.browser)) throw new Error(`--browser: one of ${BROWSERS.join(', ')}`);
const isChrome = opt.browser === 'chrome'; // the reference browser
const isChromium = isChrome || opt.browser === 'edge'; // CDP: heap, renderer RSS, long tasks

const spike = join(repo, 'ml/spikes/2026-10-18-app-end-to-end');
const crossSpike = join(repo, 'ml/spikes/2026-10-18-local-serving-offline-browsers');
const root = dataRoot();
if (!opt.synthetic && (!root || !existsSync(root))) {
  console.log('skipped: ACLSCREEN_DATA_ROOT not set');
  process.exit(0);
}

// ---------------------------------------------------------------- reference data
const model = readJson(join(repo, 'shared/model_v1c_d.json'));
const featureNames = model.learner.feature_names;
const modelSha = readFileSync(join(repo, 'shared/model_v1c_d.json.sha256'), 'utf8').split(' ')[0];
let refRows, exclusions, lags, setupOf, trials;
if (opt.synthetic) {
  trials = readdirSync(opt.synthetic, { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name).sort();
  if (trials.length === 0) throw new Error(`--synthetic: no clip pairs in ${opt.synthetic}`);
  setupOf = (name) => ({
    frontal: join(opt.synthetic, name, 'frontal.mp4'),
    lateral: join(opt.synthetic, name, 'lateral.mp4'),
    frontalId: `${name}_frontal`,
    lateralId: `${name}_lateral`,
    side: 'right',
  });
} else {
  const ref = readJson(join(root, 'processed/model_parity_v1c/browser_gpu.json.gz'));
  if (ref.model_sha256 !== modelSha) throw new Error('reference made with another model file');
  refRows = new Map(ref.rows.map((r) => [`${r.subject_id}_${r.trial_id}|${r.view}`, r]));
  exclusions = new Map(
    csv(join(repo, 'data/manifests/exclusions.csv'))
      .filter((e) => e.stage === 'features_v1c_gpu' && e.camera === 'two_view')
      .map((e) => [`${e.subject}_${e.trial}`, e.reason_code]),
  );
  lags = new Map(
    csv(join(repo, 'ml/spikes/2026-10-18-model-v1c-aligned/sync_lags.csv'))
      .filter((r) => r.source === 'browser_gpu')
      .map((r) => [r.trial, r]),
  );
  setupOf = trialSetup(root);
  trials = [...new Set(ref.rows.map((r) => `${r.subject_id}_${r.trial_id}`))].sort();
  if (trials.length !== 54) throw new Error(`expected 54 trials in the reference, got ${trials.length}`);
}

// ---------------------------------------------------------------- server + browser
const web = join(app, 'build/web_e2e');
if (!existsSync(join(web, 'main.dart.js')) || !readFileSync(join(web, 'main.dart.js'), 'utf8').includes('__aclE2E')) {
  throw new Error('build/web_e2e has no test hook: OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true');
}
const manifest = readManifest(web);
// The app's static host, tool/serve.mjs (D-030 8), plus one test-only route for the scripted
// browsers (see the header): /__clip/<n> serves the n-th clip registered here. That route is
// never part of serve.mjs.
const clips = [];
const serveApp = createHandler({ root: web, throttleMbps: Number(opt['throttle-mbps']), rttMs: Number(opt['rtt-ms']) });
// --server-stop (scripted browsers): once set, every app request's connection is destroyed, as
// if the server were gone; only the clip route, standing in for the file picker, stays up.
let appDown = false;
const server = createServer(async (req, res) => {
  const path = new URL(req.url, 'http://x').pathname;
  if (!path.startsWith('/__clip/')) return appDown ? req.socket.destroy() : serveApp(req, res);
  const file = clips[Number(path.slice(8))];
  if (!file) return res.writeHead(404).end();
  res.writeHead(200, { 'content-type': 'video/mp4' }).end(await readFile(file));
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const origin = `http://127.0.0.1:${server.address().port}`;

let browser;
let browserVersion;
if (opt.browser === 'safari' || opt.browser === 'firefox-release') {
  browser = opt.browser === 'safari' ? await startSafari() : await startFirefoxBidi();
  browserVersion = browser.version;
} else {
  const pw = await import(process.env.PLAYWRIGHT_MODULE ?? 'playwright');
  browser = isChromium
    ? await pw.chromium.launch({ channel: opt.browser === 'edge' ? 'msedge' : 'chrome', headless: false })
    // PW_EXECUTABLE: an already-installed Playwright build of another revision (no download).
    : await pw[opt.browser].launch({ headless: false, executablePath: process.env.PW_EXECUTABLE });
  browserVersion = browser.version();
}
const browserLabel = {
  chrome: `Google Chrome ${browserVersion}`,
  edge: `Microsoft Edge ${browserVersion}`,
  firefox: `Playwright Firefox build ${browserVersion} (not a Firefox release)`,
  'firefox-release': `Firefox ${browserVersion} (release, WebDriver BiDi)`,
  webkit: `Playwright WebKit ${browserVersion} (not Safari)`,
  safari: `Safari ${browserVersion}`,
}[opt.browser];

// Injected before the run: long tasks where the browser has the API (NFR4), and a 10 ms
// heartbeat whose longest gap beyond its period bounds the longest main-thread block.
const probes = () => {
  if (window.__probes) return;
  window.__probes = true;
  window.__longTasks = [];
  if (PerformanceObserver.supportedEntryTypes?.includes('longtask')) {
    new PerformanceObserver((list) => {
      for (const e of list.getEntries()) window.__longTasks.push([e.startTime, e.duration]);
    }).observe({ type: 'longtask', buffered: true });
  } else window.__longTasks = null;
  // Flutter's first frame, when this runs before the app (a Playwright init script); the
  // scripted browsers inject it after load and use First Contentful Paint instead (D-030 8).
  window.__ff ??= null;
  window.addEventListener('flutter-first-frame', () => { window.__ff = performance.now(); });
  window.__hb = { max: 0, last: performance.now() };
  setInterval(() => {
    const t = performance.now();
    window.__hb.max = Math.max(window.__hb.max, t - window.__hb.last - 10);
    window.__hb.last = t;
  }, 10);
};
const resetProbes = () => {
  delete window.__aclE2E;
  if (window.__longTasks) window.__longTasks.length = 0;
  window.__hb.max = 0;
  window.__hb.last = performance.now();
};
// The offline cache must be complete before a run (D-030 3): a returning visitor.
const offlineReady = () =>
  Promise.race([navigator.serviceWorker.ready.then(() => true), new Promise((r) => setTimeout(() => r(false), 120000))]);
// --load (D-030 8): page-clock times since navigation start. FCP is waited for (up to 60 s).
const fcp = () => new Promise((ok) => {
  const t0 = Date.now();
  const look = () => {
    const e = performance.getEntriesByName('first-contentful-paint')[0];
    if (e || Date.now() - t0 > 60000) ok(e?.startTime ?? null);
    else setTimeout(look, 50);
  };
  look();
});
const offlineReadyAt = () => navigator.serviceWorker.ready.then(() => performance.now());

// RSS of the browser's content processes (non-Chrome, NFR6), an upper bound. Firefox and
// WebKit: every content process of that Playwright build (one page is open; Firefox reuses its
// processes across contexts). Safari: only those that appeared after safaridriver started,
// because other apps share the system WebContent processes.
const contentProc = {
  firefox: /ms-playwright\/firefox.*plugin-container .*-isForBrowser/,
  webkit: /ms-playwright\/webkit.*(WebContent|WebProcess)/,
  safari: /^(?!.*ms-playwright).*com\.apple\.WebKit\.WebContent/,
  'firefox-release': /\/Applications\/Firefox\.app\/.*plugin-container .*-isForBrowser/,
}[opt.browser];
function processes() { // a declaration: startSafari() needs it before this line runs
  return execFileSync('ps', ['-axww', '-o', 'pid=,rss=,command=']).toString().trim().split('\n').map((l) => {
    const [, pid, rss, command] = l.trim().match(/^(\d+)\s+(\d+)\s+(.*)$/);
    return { pid, rss: Number(rss) * 1024, command };
  });
}
const newContentRss = (baseline) =>
  processes().filter((p) => contentProc.test(p.command) && !baseline.has(p.pid)).reduce((a, p) => a + p.rss, 0);

/// One run through the real UI. Returns the hook's payload plus what the page did.
async function runUi(args) {
  if (browser.newSession) return runUiScripted(args);
  try {
    return await runUiPlaywright(args);
  } catch (e) {
    await dumpPage(livePage, e);
    throw e;
  }
}

// The page of the Playwright run in progress, so a failed run can be dumped (D-033).
let livePage = null;

/// When a run fails (a step that timed out, a run that never finished), writes what the page
/// had, as text, to the temp folder: the route, whether Flutter drew its first frame and turned
/// semantics on, the hook's phase, the semantics labels and the ARIA tree. Never a screenshot:
/// a frame of a run can show participant video (non-negotiable 3). Measurement is untouched.
async function dumpPage(page, error) {
  if (!page || page.isClosed()) return;
  const state = await page
    .evaluate(() => ({
      url: location.href,
      firstFrameMs: window.__ff ?? null,
      semanticsPlaceholder: !!document.querySelector('flt-semantics-placeholder'),
      semanticsNodes: document.querySelectorAll('flt-semantics').length,
      hook: window.__aclE2E ? { phase: window.__aclE2E.phase, stage: window.__aclE2E.stage, error: window.__aclE2E.error } : null,
      labels: [...document.querySelectorAll('flt-semantics')]
        .map((e) => `${e.getAttribute('role') ?? '-'}: ${e.getAttribute('aria-label') ?? ''}`)
        .filter((l) => !l.endsWith(': '))
        .slice(0, 150),
    }))
    .catch((e) => ({ evaluateFailed: String(e.message) }));
  const aria = await page
    .locator('body')
    .ariaSnapshot({ timeout: 5000 })
    .catch((e) => `ariaSnapshot failed: ${e.message}`);
  const file = join(tmpdir(), `aclscreen-failure-${Date.now()}.txt`);
  // Playwright's messages carry terminal colour codes; the dump is plain text.
  const message = String(error.message).replace(/\x1b\[[0-9;]*m/g, '');
  await writeFile(file, [`error: ${message}`, JSON.stringify(state, null, 1), `ARIA tree:\n${aria}`].join('\n\n'));
  console.log(`  page dump (text, no screenshot): ${file}`);
}

async function runUiPlaywright({ frontal, lateral, side, delegate = opt.delegate, measure = false, cold = false, keep = null }) {
  const baseline = new Set(); // see contentProc
  // keep (--memory-series): one tab for every run; later runs return to New screening in-app.
  const again = !!keep?.page;
  const context = keep?.context ?? await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = keep?.page ?? await context.newPage();
  livePage = page;
  const external = keep?.external ?? [];
  const errors = keep?.errors ?? [];
  let swReady = true;
  if (!again) {
    await page.addInitScript(probes);
    page.on('request', (r) => {
      const u = r.url();
      if (!u.startsWith(origin) && !u.startsWith('blob:') && !u.startsWith('data:')) external.push(u);
    });
    page.on('pageerror', (e) => errors.push(e.message));
    const query = delegate ? `?delegate=${delegate}` : '';
    // A cold first visit (--load) goes straight on, without waiting for the network or the cache.
    await page.goto(`${origin}/${query}#/new`, { waitUntil: cold ? 'commit' : 'networkidle' });
    swReady = cold ? null : await page.evaluate(offlineReady);
    if (cold) await page.waitForFunction(() => document.querySelector('flt-semantics-placeholder'), null, { timeout: 120000, polling: 50 });
    await page.waitForTimeout(800);
    await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
    await page.waitForTimeout(500);
  } else {
    await page.evaluate(() => { location.hash = '#/new'; });
    await page.waitForTimeout(1500);
    // The capture page keeps the last clips; choose() then uses each slot's Replace button.
  }
  if (keep) Object.assign(keep, { context, page, external, errors });

  const button = (name) => page.getByRole('button', { name, exact: true }).first();
  // slot k (0 frontal, 1 lateral): Choose file on an empty slot, Replace on a kept one.
  const choose = async (path, k) => {
    const target = again ? page.getByRole('button', { name: 'Replace', exact: true }).nth(k) : button('Choose file');
    const [chooser] = await Promise.all([page.waitForEvent('filechooser'), target.click()]);
    await chooser.setFiles(path);
    await page.waitForTimeout(700); // header + <video> metadata
  };
  if (lateral) {
    await page.getByRole('button', { name: /^Two-view/ }).first().click();
    await button(side === 'left' ? 'Left' : 'Right').click();
  } else {
    await page.getByRole('button', { name: /^Single-view frontal/ }).first().click();
  }
  await page.waitForTimeout(300);
  await choose(frontal, 0);
  if (lateral) await choose(lateral, 1);

  let heap = 0, rss = 0, timer, readMem = null;
  if (measure && isChromium) {
    const cdp = await context.newCDPSession(page);
    await cdp.send('Performance.enable');
    const b = await browser.newBrowserCDPSession();
    const info = await b.send('SystemInfo.getProcessInfo');
    const renderers = info.processInfo.filter((p) => p.type === 'renderer').map((p) => p.id);
    readMem = async () => {
      const m = await cdp.send('Performance.getMetrics');
      const kb = execFileSync('ps', ['-o', 'rss=', '-p', renderers.join(',')]).toString().trim().split(/\s+/).map(Number);
      return { heap: m.metrics.find((x) => x.name === 'JSHeapUsedSize').value, rss: kb.reduce((a, c) => a + c, 0) * 1024 };
    };
  } else if (measure) {
    readMem = async () => ({ heap: null, rss: newContentRss(baseline) });
  }
  // CP1 §3.2: memory before the run (app loaded, idle), its peak, and 3 s after the result.
  const before = readMem ? await readMem() : null;
  if (readMem) {
    timer = setInterval(async () => {
      try {
        const m = await readMem();
        heap = Math.max(heap, m.heap ?? 0);
        rss = Math.max(rss, m.rss);
      } catch {}
    }, 100);
  }
  await page.evaluate(resetProbes);
  const t0 = Date.now();
  await button('Run screening').click();
  await page.waitForFunction(() => ['completed', 'failed'].includes(window.__aclE2E?.phase), null, {
    timeout: 5 * 60 * 1000,
    polling: 100,
  });
  const wallMs = Date.now() - t0;
  if (timer) clearInterval(timer);
  let after = null;
  if (readMem) {
    await page.waitForTimeout(3000);
    after = await readMem();
  }
  const out = await page.evaluate(() => ({ hook: window.__aclE2E, longTasks: window.__longTasks, heartbeatMs: window.__hb.max, resultAt: performance.now() }));
  let load;
  if (cold) {
    // Cold load and cold time to first result from the same first visit, then warm load.
    load = { firstFrameMs: await page.evaluate(() => window.__ff), fcpMs: await page.evaluate(fcp), firstResultMs: out.resultAt };
    load.offlineReadyMs = await page.evaluate(offlineReadyAt);
    await page.reload({ waitUntil: 'commit' });
    await page.waitForFunction(() => window.__ff != null, null, { timeout: 120000, polling: 20 });
    Object.assign(load, { warmFirstFrameMs: await page.evaluate(() => window.__ff), warmFcpMs: await page.evaluate(fcp) });
  }
  // The storage rule after a session (non-negotiables 1, 3; D-030 5).
  const storage = judgeStorage(await page.evaluate(collectStorage), manifest);
  await page.waitForTimeout(500);
  if (keep) keep.readMem = readMem;
  else await context.close();
  return { ...out, wallMs, external, errors, storage, swReady, heap: heap || null, rss, load, memBefore: before, memAfter: after };
}

// ---------------------------------------------------------------- Safari over WebDriver
async function startSafari() {
  // Processes before the driver starts: Safari reuses its automation WebContent process across
  // sessions, so "new since the run started" would miss it from the second run on.
  const baseline = new Set(processes().map((p) => p.pid));
  const port = 4444 + Math.floor(Math.random() * 1000);
  const proc = spawn('safaridriver', ['-p', String(port)], { stdio: 'ignore' });
  process.on('exit', () => proc.kill()); // also when a run throws: no stale driver keeps Safari paired
  const wd = async (method, path, body) => {
    const r = await fetch(`http://127.0.0.1:${port}${path}`, {
      method,
      headers: { 'content-type': 'application/json' },
      body: body && JSON.stringify(body),
    });
    const j = await r.json();
    if (j.value?.error) throw new Error(`safaridriver ${j.value.error}: ${j.value.message}`);
    return j.value;
  };
  for (let i = 0; ; i++) {
    try { if ((await wd('GET', '/status')).ready) break; } catch {}
    if (i > 50) throw new Error('safaridriver did not start (one-time: sudo safaridriver --enable)');
    await new Promise((r) => setTimeout(r, 200));
  }
  const probe = await wd('POST', '/session', { capabilities: { alwaysMatch: { browserName: 'safari' } } });
  const version = probe.capabilities.browserVersion;
  await wd('DELETE', `/session/${probe.sessionId}`);
  // One WebDriver session per run (fresh state).
  const newSession = async () => {
    const { sessionId } = await wd('POST', '/session', { capabilities: { alwaysMatch: { browserName: 'safari' } } });
    const s = (path) => `/session/${sessionId}${path}`;
    await wd('POST', s('/timeouts'), { script: 10 * 60 * 1000 });
    await wd('POST', s('/window/rect'), { width: 1440, height: 1000 });
    return {
      open: (url) => wd('POST', s('/url'), { url }),
      // `fn`'s source is called with args in the page; its promise is awaited.
      run: async (fn, ...args) => {
        const v = await wd('POST', s('/execute/async'), {
          script: `const done = arguments[arguments.length - 1];
            Promise.resolve((${fn}).apply(null, Array.from(arguments).slice(0, -1)))
              .then((v) => done({ v }), (e) => done({ e: String(e && e.stack || e) }));`,
          args,
        });
        if (v.e) throw new Error(v.e);
        return v.v;
      },
      close: () => wd('DELETE', s('')).catch(() => {}),
      screenshot: async () => Buffer.from(await wd('GET', s('/screenshot')), 'base64'),
    };
  };
  return { version, baseline, newSession, close: async () => proc.kill() };
}

// ---------------------------------------------------------------- Firefox (release) over WebDriver BiDi
// No new dependency: Firefox's built-in BiDi server and Node's built-in WebSocket. Each run gets
// a fresh user context (BiDi's counterpart of a Playwright context).
async function startFirefoxBidi() {
  const baseline = new Set(processes().map((p) => p.pid));
  const exe = process.env.FIREFOX_EXECUTABLE ?? '/Applications/Firefox.app/Contents/MacOS/firefox';
  const profile = await mkdtemp(join(tmpdir(), 'aclscreen-ff-'));
  const proc = spawn(exe, ['--remote-debugging-port=0', '--no-remote', '--profile', profile, 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  process.on('exit', () => proc.kill());
  const wsUrl = await new Promise((ok, fail) => {
    let err = '';
    proc.stderr.on('data', (d) => {
      err += d;
      const m = err.match(/WebDriver BiDi listening on (ws:\/\/[^\s]+)/);
      if (m) ok(m[1]);
    });
    proc.once('exit', () => fail(new Error(`firefox exited: ${err.slice(-400)}`)));
    setTimeout(() => fail(new Error('firefox BiDi did not start in 30 s')), 30000);
  });
  const ws = new WebSocket(`${wsUrl}/session`);
  await new Promise((ok, fail) => { ws.onopen = ok; ws.onerror = fail; });
  let id = 0;
  const pending = new Map();
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.id == null || !pending.has(m.id)) return;
    const { ok, fail } = pending.get(m.id);
    pending.delete(m.id);
    m.type === 'error' ? fail(new Error(`BiDi ${m.error}: ${m.message}`)) : ok(m.result);
  };
  const send = (method, params = {}) => new Promise((ok, fail) => {
    pending.set(++id, { ok, fail });
    ws.send(JSON.stringify({ id, method, params }));
  });
  const { capabilities } = await send('session.new', { capabilities: {} });
  const newSession = async () => {
    const { userContext } = await send('browser.createUserContext');
    const { context } = await send('browsingContext.create', { type: 'tab', userContext });
    await send('browsingContext.setViewport', { context, viewport: { width: 1440, height: 1000 } });
    return {
      open: (url) => send('browsingContext.navigate', { context, url, wait: 'complete' }),
      // Arguments and the result cross as JSON strings, so any payload survives.
      run: async (fn, ...args) => {
        const r = await send('script.callFunction', {
          functionDeclaration: `(json) => Promise.resolve((${fn}).apply(null, JSON.parse(json))).then((v) => JSON.stringify(v ?? null))`,
          arguments: [{ type: 'string', value: JSON.stringify(args) }],
          target: { context },
          awaitPromise: true,
        });
        if (r.type === 'exception') throw new Error(r.exceptionDetails.text);
        return JSON.parse(r.result.value);
      },
      close: async () => {
        await send('browsingContext.close', { context }).catch(() => {});
        await send('browser.removeUserContext', { userContext }).catch(() => {});
      },
    };
  };
  return {
    version: capabilities.browserVersion,
    baseline,
    newSession,
    close: async () => {
      await send('session.end').catch(() => {});
      proc.kill();
      await rm(profile, { recursive: true, force: true });
    },
  };
}

// The scripted browsers (Safari, Firefox release): the same UI flow as runUiPlaywright, with
// clicks on the semantics tree and the file chooser replaced (see the header).
async function runUiScripted({ frontal, lateral, side, delegate = opt.delegate, measure = false, cold = false, stopServer = false, keep = null }) {
  const { baseline } = browser;
  const again = !!keep?.session && !keep.session.fresh;
  if (keep?.session) keep.session.fresh = false;
  const session = keep?.session ?? await browser.newSession();
  if (keep) keep.session = session;
  const run = session.run;
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  try {
    const url = `${origin}/${delegate ? `?delegate=${delegate}` : ''}#/new`;
    // keep: back to New screening through the app's own navigation (a bare hash change doesn't
    // route in Safari), no reload.
    if (again) await run((n) => { const el = [...document.querySelectorAll('[role="button"]')].find((e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim().startsWith(n)); if (el) el.click(); else location.hash = n === 'Home' ? '#/' : '#/new'; return !!el; }, 'New screening');
    else await session.open(url);
    // A cold first visit (--load) goes straight on, without waiting for the cache.
    if (!cold) await sleep(1500);
    const swReady = cold ? null : await run(offlineReady);
    // The first load ended with the worker active; a real navigation (not '#' only) is controlled.
    if (stopServer) await session.open(url.replace('/#', '/?offline=1#'));
    await run(probes);
    // A cold Safari can take well over a second to boot the app: wait (up to 60 s) until its
    // semantics tree has buttons, turning it on as soon as the placeholder appears.
    for (let t0 = Date.now(); !(await run(() => {
      document.querySelector('flt-semantics-placeholder')?.click();
      return document.querySelectorAll('[role="button"]').length > 0;
    })); await sleep(500)) {
      if (Date.now() - t0 > 120000) throw new Error(`the app did not start within 120 s: ${JSON.stringify(await run(() => ({ webgl2: !!document.createElement('canvas').getContext('webgl2'), webgl: !!document.createElement('canvas').getContext('webgl'), placeholder: !!document.querySelector('flt-semantics-placeholder'), flutterView: !!document.querySelector('flutter-view, flt-glass-pane'), controlled: !!navigator.serviceWorker?.controller, ua: navigator.userAgent.slice(-40) })))}`);
    }
    // Click a Flutter semantics button by its accessible name (exact, or a prefix), retrying for
    // up to 10 s while the page builds (Playwright's locators wait the same way).
    const click = async (name, prefix = false) => {
      for (let t0 = Date.now(); ; await sleep(250)) {
        try { return await clickNow(name, prefix); } catch (e) { if (Date.now() - t0 > 10000) throw e; }
      }
    };
    const clickNow = (name, prefix) =>
      run((n, p) => {
        const label = (e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim();
        const el = [...document.querySelectorAll('[role="button"]')].find((e) => (p ? label(e).startsWith(n) : label(e) === n));
        if (!el) {
          const seen = [...document.querySelectorAll('[role="button"]')].map(label).slice(0, 30);
          throw new Error(`no button ${n}; buttons: ${JSON.stringify(seen)}; placeholder ${!!document.querySelector('flt-semantics-placeholder')}`);
        }
        el.click();
      }, name, prefix);
    // File inputs: the next click gets the next queued clip (see the header).
    await run(() => {
      window.__files = [];
      const orig = HTMLInputElement.prototype.click;
      HTMLInputElement.prototype.click = function () {
        if (this.type !== 'file') return orig.call(this);
        const [src, name] = window.__files.shift();
        fetch(src).then((r) => r.blob()).then((b) => {
          const dt = new DataTransfer();
          dt.items.add(new File([b], name, { type: 'video/mp4' }));
          this.files = dt.files;
          this.dispatchEvent(new Event('change'));
          window.__taken = (window.__taken ?? 0) + 1; // the harness's own count of clips handed over
        });
      };
    });
    // --server-stop: the page is now controlled by the worker; the clips are read into memory
    // (a user's local files), then the server is stopped before anything else happens.
    if (stopServer) {
      appDown = true;
      server.closeAllConnections(); // no kept-alive connection survives
    }
    // slot k (0 frontal, 1 lateral): Choose file on an empty slot, Replace on a kept one.
    const choose = async (path, k) => {
      clips.push(path);
      await run((u, n) => window.__files.push([u, n]), `/__clip/${clips.length - 1}`, basename(path));
      const filled = () => run(() => window.__taken ?? 0); // clips actually handed to the app
      const want = (await filled()) + 1;
      for (let attempt = 0; attempt < 2; attempt++) {
        if (attempt) {
          clips.push(path);
          await run((u, n) => window.__files.push([u, n]), `/__clip/${clips.length - 1}`, basename(path));
        }
        if (!again) await click('Choose file');
        else await run((i) => [...document.querySelectorAll('[role="button"]')].filter((e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim() === 'Replace')[i].click(), k);
        // fetch + header + <video> metadata; then the slot must show the clip (WebDriver uploads are not always taken).
        let ok = false;
        for (let t0 = Date.now(); Date.now() - t0 < 10000; await sleep(250)) if ((await filled()) >= want) { ok = true; break; }
        await sleep(500);
        if (ok) break;
        if (attempt) throw new Error(`the clip was not taken for slot ${k}`);
        await run(() => { window.__files = []; });
      }
    };
    // A kept session's capture page still has its mode and side (and may be scrolled past them).
    if (again) {
      // nothing to select
    } else if (lateral) {
      await click('Two-view', true);
      await click(side === 'left' ? 'Left' : 'Right');
    } else {
      await click('Single-view frontal', true);
    }
    await sleep(300);
    await choose(frontal, 0);
    if (lateral) await choose(lateral, 1);

    let rss = 0;
    const before = measure ? { heap: null, rss: newContentRss(baseline) } : null; // CP1 §3.2, as above
    // Per content process too: the app's own process is the one that grows most during the run
    // (an attribution by behaviour; the process list doesn't name the site).
    const mine = () => processes().filter((q) => contentProc.test(q.command) && !baseline.has(q.pid));
    const pidBefore = measure ? new Map(mine().map((q) => [q.pid, q.rss])) : null;
    const pidPeak = new Map();
    const timer = measure ? setInterval(() => {
      try {
        const ps = mine();
        rss = Math.max(rss, ps.reduce((a, q) => a + q.rss, 0));
        for (const q of ps) pidPeak.set(q.pid, Math.max(pidPeak.get(q.pid) ?? 0, q.rss));
      } catch {}
    }, 100) : null;
    await run(resetProbes);
    const t0 = Date.now();
    await click('Run screening');
    let resultAt;
    for (;;) {
      const [phase, now] = await run(() => [window.__aclE2E?.phase, performance.now()]);
      resultAt = now;
      if (['completed', 'failed'].includes(phase)) break;
      if (Date.now() - t0 > 5 * 60 * 1000) {
        const last = await run(() => ({
          hook: { phase: window.__aclE2E?.phase, error: window.__aclE2E?.error, stage: window.__aclE2E?.stage },
          controlled: !!navigator.serviceWorker.controller,
          screen: [...document.querySelectorAll('flt-semantics')].map((e) => e.getAttribute('aria-label') ?? (e.children.length ? '' : e.textContent)).filter(Boolean).slice(0, 40),
          resources: performance.getEntriesByType('resource').slice(-15).map((e) => [e.name.replace(location.origin, ''), Math.round(e.duration), e.transferSize]),
        }));
        if (session.screenshot) await writeFile(join(tmpdir(), 'aclscreen-timeout.png'), await session.screenshot());
        throw new Error(`the run timed out (screenshot: ${join(tmpdir(), 'aclscreen-timeout.png')}): ${JSON.stringify(last)}`);
      }
      await sleep(100);
    }
    const wallMs = Date.now() - t0;
    if (timer) clearInterval(timer);
    const out = await run(() => ({
      hook: window.__aclE2E,
      longTasks: window.__longTasks,
      heartbeatMs: window.__hb.max,
      // No request events over WebDriver: the page's own resource timing instead.
      notFromWorker: performance.getEntriesByType('resource').filter((e) => !e.workerStart && !e.name.startsWith('blob:')).map((e) => [e.name.replace(location.origin, ''), e.initiatorType, e.transferSize]),
      external: performance.getEntriesByType('resource').map((e) => e.name)
        .filter((u) => !u.startsWith(location.origin) && !u.startsWith('blob:') && !u.startsWith('data:')),
    }));
    let load;
    if (cold) {
      // Cold load (FCP: no listener can be injected before the page here) and cold time to first
      // result from the same first visit, then warm load.
      load = { firstFrameMs: null, fcpMs: await run(fcp), firstResultMs: resultAt };
      load.offlineReadyMs = await run(offlineReadyAt);
      await session.open(url.replace('/#', '/?warm=1#')); // a real navigation: same URL with only '#' would not reload
      Object.assign(load, { warmFirstFrameMs: null, warmFcpMs: await run(fcp) });
    }
    const storage = judgeStorage(await run(collectStorage), manifest);
    let after = null;
    if (measure) {
      await sleep(3000);
      after = { heap: null, rss: newContentRss(baseline) };
    }
    let appProcess = null;
    if (measure) {
      const growth = [...pidPeak].map(([pid, peak]) => [pid, peak - (pidBefore.get(pid) ?? 0), peak]);
      growth.sort((x, y) => y[1] - x[1]);
      const top = growth[0];
      if (top) appProcess = { pid: top[0], before: pidBefore.get(top[0]) ?? null, peak: top[2], growth: top[1], after: mine().find((q) => q.pid === top[0])?.rss ?? null, processes: growth.length };
    }
    return { ...out, wallMs, errors: [], storage, swReady, heap: null, rss, load, memBefore: before, memAfter: after, appProcess };
  } finally {
    if (!keep) await session.close();
  }
}

// The scripted browsers (WebDriver) sometimes don't take an upload or start the app: one retry
// of that run, counted in the output. Playwright browsers never retry.
const retries = [];
async function attempt(label, fn, keep = null) {
  try {
    return await fn();
  } catch (e) {
    if (!browser.newSession) throw e;
    retries.push({ label, error: String(e.message).slice(0, 200) });
    console.log(`  retry (${label}): ${String(e.message).slice(0, 120)}`);
    for (let k = 2; ; k++) {
      // a kept session restarts from a fresh page; its capture page is then empty again
      if (keep?.session) {
        await keep.session.open(`${origin}/?retry=${k}#/new`);
        keep.session.fresh = true;
      }
      try {
        return await fn();
      } catch (e2) {
        if (k >= 3) throw e2;
        retries.push({ label: `${label} (attempt ${k})`, error: String(e2.message).slice(0, 200) });
        console.log(`  retry (${label}, attempt ${k + 1}): ${String(e2.message).slice(0, 120)}`);
      }
    }
  }
}

// ---------------------------------------------------------------- comparison
const close = (a, b, tol) => (a == null || b == null ? a == b : Math.abs(a - b) <= tol);

// Against the stored landmarks of the delegate this run uses: gpu (D-026) or cpu (D-020).
function poseDiff(published, clipId, shift = 0) {
  const stored = readJson(join(root, 'interim/browser_landmarks', opt.delegate === 'cpu' ? 'cpu' : 'gpu', `${clipId}.json`)).result;
  let max = 0;
  for (let j = 0; j < stored.frames.length; j++) {
    if (!stored.detected[j]) continue;
    const row = stored.frames[j] + shift;
    // A lateral frame the sync lag moves off the frontal axis is not published (D-023 c 6).
    if (row < 0 || row * 33 * 4 >= published.length) continue;
    for (let i = 0; i < 33; i++) {
      for (let f = 0; f < 4; f++) {
        const want = stored.landmarks[(j * 33 + i) * 5 + f];
        const got = published[(row * 33 + i) * 4 + f];
        if (want == null || got == null) {
          if (want != got) max = Infinity;
        } else max = Math.max(max, Math.abs(want - got));
      }
    }
  }
  return max;
}

function compareTwoView(trial, setup, run) {
  const h = run.hook;
  const r = h.result;
  const excluded = exclusions.get(trial);
  const lag = lags.get(trial);
  const row = refRows.get(`${trial}|two_view`);
  const mismatches = [];
  const stage = (name, ok, detail) => { if (!ok) mismatches.push(`${name}: ${detail}`); };
  if (!r) return { ok: false, first: 'run', mismatches: [`no result: ${h.phase} ${h.error}`] };
  // Pose first (the first stage that can differ), then sync, then everything after.
  const dF = poseDiff(r.poseFrontal, setup.frontalId);
  stage('pose (frontal)', dF === 0, `max |delta| ${dF}`);
  if (r.poseSagittal && r.syncLag != null) {
    const dL = poseDiff(r.poseSagittal, setup.lateralId, r.syncLag);
    stage('pose (lateral)', dL === 0, `max |delta| ${dL}`);
  }
  if (lag.resolved !== 'True') {
    stage('sync', r.state === 'unableToAssess' && r.code === lag.reason, `want unable to assess ${lag.reason}, got ${r.state} ${r.code}`);
  } else {
    stage('sync', r.syncLag === Number(lag.lag), `lag ${r.syncLag} vs ${lag.lag}`);
    if (excluded) {
      stage('inclusion', r.state === 'unableToAssess' && r.code === excluded, `want ${excluded}, got ${r.state} ${r.code}`);
    } else {
      const want = Object.fromEntries(featureNames.map((n, i) => [n, row.row[i]]));
      const bad = featureNames.filter((n) => !close(r.featureRow?.[n], want[n], 1e-6));
      stage('feature row', bad.length === 0, `${bad.length} columns differ: ${bad.slice(0, 4).join(', ')}`);
      const items = Object.fromEntries([...Array(17)].map((_, i) => [`${i + 1}`, want[`item${i + 1}`]]));
      const badItems = Object.keys(items).filter((k) => items[k] != r.portItems?.[k]); // null == undefined
      stage('checklist items', badItems.length === 0, `items ${badItems.map((k) => `${k} ${items[k]} vs ${r.portItems?.[k]}`).join(', ')}`);
      const leaves = Array.from(Object.values(r.leaves ?? {}));
      stage('leaves', JSON.stringify(leaves) === JSON.stringify(row.leaves), `leaves ${JSON.stringify(leaves).slice(0, 60)} vs ${JSON.stringify(row.leaves).slice(0, 60)}`);
      stage('estimate', close(r.rawEstimate, row.raw, 1e-6) && close(r.estimate, row.estimate, 1e-6),
        `raw ${r.rawEstimate} vs ${row.raw}, estimate ${r.estimate} vs ${row.estimate}`);
      stage('model file', r.modelSha256 === modelSha, r.modelSha256);
    }
  }
  return { ok: mismatches.length === 0, first: mismatches[0]?.split(':')[0] ?? null, mismatches };
}

function compareSingle(trial, run) {
  const r = run.hook.result;
  const row = refRows.get(`${trial}|single_view`);
  if (!r) return { ok: false, first: 'run', mismatches: [`no result: ${run.hook.phase} ${run.hook.error}`] };
  const mismatches = [];
  if (!row.included) {
    if (r.state !== 'unableToAssess') mismatches.push(`inclusion: excluded offline, app shows ${r.state}`);
  } else {
    if (r.state !== 'checklistOnly' || r.estimate != null) mismatches.push(`view: want checklist only, got ${r.state} ${r.estimate}`);
    const want = Object.fromEntries(featureNames.map((n, i) => [n, row.row[i]]));
    const bad = [...Array(17)].map((_, i) => `${i + 1}`).filter((k) => want[`item${k}`] != r.portItems?.[k]); // null == undefined: a value not measured
    if (bad.length) mismatches.push(`checklist items: ${bad.map((k) => `${k} ${want[`item${k}`]} vs ${r.portItems?.[k]}`).join(', ')}`);
  }
  return { ok: mismatches.length === 0, first: mismatches[0]?.split(':')[0] ?? null, mismatches };
}

// Another browser against Chrome's result for the same trial (D-030 8): estimate delta,
// checklist items exactly, the landmarks' distance from the stored GPU run as context.
function compareToChrome(trial, setup, two, one, chrome) {
  const r = two.hook.result ?? {};
  const c = chrome.twoView;
  const itemDiff = (a, b) => [...Array(17)].map((_, i) => `${i + 1}`).filter((k) => a?.[k] != b?.[k]);
  const twoItems = itemDiff(r.portItems, c.items);
  const oneItems = itemDiff(one.hook.result?.portItems, chrome.singleView.items);
  const poseMax = r.poseFrontal ? poseDiff(r.poseFrontal, setup.frontalId) : null;
  // NFR10 (D-030 addendum): each stage against Chrome, in pipeline order; the first that differs.
  const same = (a, b) => JSON.stringify(a ?? null) === JSON.stringify(b ?? null);
  const featureCols = r.featureRow && c.featureRow
    ? Object.keys(c.featureRow).filter((k) => !close(r.featureRow[k], c.featureRow[k], 1e-6)) : null;
  const stages = [
    ['landmarks', poseMax ? `max |delta| ${poseMax.toFixed(4)} (normalized x, y, z, visibility)` : null],
    ['sync', same([r.syncLag, r.syncTrackLags], [c.lag, c.trackLags]) ? null : `lag ${r.syncLag} vs ${c.lag}; track lags ${JSON.stringify(r.syncTrackLags)} vs ${JSON.stringify(c.trackLags)}`],
    ['events', same(r.events, c.events) ? null : `IC / KFmax ${JSON.stringify(r.events)} vs ${JSON.stringify(c.events)}`],
    ['features', featureCols == null ? (r.featureRow || c.featureRow ? 'feature row on one side only' : null) : featureCols.length ? `${featureCols.length} of ${Object.keys(c.featureRow).length} columns` : null],
    ['checklist', twoItems.length ? `items ${twoItems.join(', ')}` : null],
    ['model', r.state !== c.state || (r.code ?? null) !== (c.code ?? null) || !close(r.estimate, c.estimate, 1e-6) ? `${r.state} ${r.code ?? ''} ${r.estimate ?? ''} vs ${c.state} ${c.code ?? ''} ${c.estimate ?? ''}`.replace(/\s+/g, ' ').trim() : null],
  ];
  return {
    sameState: r.state === c.state && (r.code ?? null) === (c.code ?? null),
    estimateDelta: r.estimate != null && c.estimate != null ? r.estimate - c.estimate : null,
    twoViewItemsDiffer: twoItems,
    singleViewItemsDiffer: oneItems,
    poseMaxAbsDelta: poseMax,
    firstStageDiffering: stages.find(([, d]) => d)?.[0] ?? null,
    stages: Object.fromEntries(stages),
  };
}

// ---------------------------------------------------------------- main
await mkdir(spike, { recursive: true });
await mkdir(crossSpike, { recursive: true });
const longest = (run) => (run.longTasks ? run.longTasks.reduce((m, [, d]) => Math.max(m, d), 0) : null);

if (opt.load) {
  const setup = setupOf(NFR_TRIAL);
  const n = Number(opt.runs);
  const runs = [];
  for (let i = 0; i < n; i++) {
    const run = await attempt(`load ${i + 1}`, () => runUi({ ...setup, cold: true }));
    const r = run.hook.result;
    runs.push({ ...run.load, delegate: r?.delegate, state: r?.state, estimate: r?.estimate, external: run.external.length, storage: run.storage.summary, storageOk: run.storage.ok });
    const f = (v) => (v == null ? 'n/a' : `${(v / 1000).toFixed(2)} s`);
    console.log(`${i + 1}/${n} cold first frame ${f(run.load.firstFrameMs)}, FCP ${f(run.load.fcpMs)}, first result ${f(run.load.firstResultMs)}, ` +
      `offline-ready ${f(run.load.offlineReadyMs)}, warm first frame ${f(run.load.warmFirstFrameMs)}, warm FCP ${f(run.load.warmFcpMs)}; ${r?.delegate} ${r?.state ?? run.hook.phase}, ${run.storage.summary}`);
  }
  const shaping = Number(opt['throttle-mbps']) ? `serve.mjs shaping ${opt['throttle-mbps']} Mbps shared, ${opt['rtt-ms']} ms first byte (not full network emulation)` : 'unthrottled';
  await writeFile(opt.out ?? join(crossSpike, `load_${opt.browser}.json`), JSON.stringify({ trial: NFR_TRIAL, browser: browserLabel, build: manifest.build, shaping, runs, retries }, null, 1));
} else if (opt['memory-series']) {
  // CP1 §3.2, clean protocol: a fresh browser, one tab, N consecutive real runs of the NFR trial.
  // After each: back to the start screen (in-app), wait 10 s, record memory and what is alive.
  const setup = setupOf(NFR_TRIAL);
  const keep = {};
  const series = [];
  const atRest = () => ({
    videos: [...document.querySelectorAll('video')].map((v) => ({ src: (v.currentSrc || v.src || '').slice(0, 5), readyState: v.readyState, w: v.videoWidth })),
    canvasKitHeapBytes: window.flutterCanvasKit?.HEAPU8?.buffer?.byteLength ?? null,
    jsHeapBytes: performance.memory?.usedJSHeapSize ?? null,
  });
  const perProcess = () => processes().filter((p) => contentProc?.test(p.command) && !browser.baseline?.has(p.pid));
  for (let i = 0; i < Number(opt.runs); i++) {
    const run = await attempt(`series ${i + 1}`, () => runUi({ ...setup, measure: true, keep }), keep);
    const r = run.hook.result;
    const at = keep.page ? keep.page.evaluate.bind(keep.page) : keep.session.run;
    // On the results screen (the runner already waited 3 s after the result when measuring).
    const onResult = { ...(await at(atRest)), rss: run.memAfter?.rss ?? null, heap: run.memAfter?.heap ?? null };
    if (isChromium) onResult.workers = (await (await browser.newBrowserCDPSession()).send('Target.getTargets')).targetInfos.filter((t) => t.type === 'worker').length;
    await at((n) => { const el = [...document.querySelectorAll('[role="button"]')].find((e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim().startsWith(n)); if (el) el.click(); else location.hash = n === 'Home' ? '#/' : '#/new'; return !!el; }, 'Home'); // the start screen, through the app's navigation
    await new Promise((ok) => setTimeout(ok, 10000));
    const rest = await at(atRest);
    let workers = null;
    if (isChromium) workers = (await (await browser.newBrowserCDPSession()).send('Target.getTargets')).targetInfos.filter((t) => t.type === 'worker').length;
    const mem = keep.readMem ? await keep.readMem() : { rss: newContentRss(browser.baseline ?? new Set()), heap: null };
    const procs = isChromium ? null : perProcess().map((p) => [p.pid, p.rss]);
    series.push({ run: i + 1, state: r?.state, estimate: r?.estimate, delegate: r?.delegate, wallMs: run.wallMs, beforeRss: run.memBefore?.rss ?? null, peakRss: run.rss,
      onResult, restRss: mem.rss, restHeap: mem.heap, ...rest, workers, procs, appProcess: run.appProcess ?? null,
      appProcessRestRss: run.appProcess ? (procs?.find(([pid]) => pid === run.appProcess.pid)?.[1] ?? null) : null, storageOk: run.storage.ok });
    console.log(`${i + 1}/${opt.runs} ${r?.state} ${r?.delegate} wall ${run.wallMs} ms; at rest +10 s: RSS ${(mem.rss / 2 ** 20).toFixed(0)} MiB` +
      `${mem.heap ? `, JS heap ${(mem.heap / 2 ** 20).toFixed(0)} MiB` : ''}, CanvasKit heap ${rest.canvasKitHeapBytes ? (rest.canvasKitHeapBytes / 2 ** 20).toFixed(0) + ' MiB' : 'n/a'}, videos ${rest.videos.length}, workers ${workers ?? 'n/a'}`);
  }
  await writeFile(opt.out ?? join(crossSpike, `memory_series_${opt.browser}.json`), JSON.stringify({ browser: browserLabel, trial: NFR_TRIAL, series, retries }, null, 1));
} else if (opt['server-stop']) {
  if (!browser.newSession) throw new Error('--server-stop is for safari / firefox-release; Chromium: tool/load_offline.mjs kills the serve.mjs process');
  const setup = setupOf(NFR_TRIAL);
  const run = await runUi({ ...setup, stopServer: true });
  const r = run.hook.result;
  // The reference is this browser's own online result for the trial (its NFR runs, server up):
  // landmarks differ by browser (P6b), so D-027's Chrome value is the reference only in Chrome.
  const online = readJson(join(crossSpike, `nfr_${opt.browser}.json`)).runs[0].estimate;
  const ok = r?.estimate === online && run.external.length === 0 && run.storage.ok;
  const out = { browser: browserLabel, build: manifest.build, trial: NFR_TRIAL, appRequestsRefused: true, state: r?.state ?? run.hook.phase, error: r ? undefined : run.hook.error,
    estimate: r?.estimate, onlineEstimate: online, delegate: r?.delegate, wallMs: run.wallMs, external: run.external.length, notFromWorker: run.notFromWorker,
    storage: run.storage.summary, storageOk: run.storage.ok, ok };
  console.log(`server stopped: ${out.state} ${out.estimate} (online ${online}), ${out.delegate}, ${run.wallMs} ms, external ${out.external}, ${out.storage} -> ${ok ? 'PASS' : 'FAIL'}`);
  console.log(`  not served by the worker: ${JSON.stringify(run.notFromWorker)}`);
  await writeFile(opt.out ?? join(crossSpike, `offline_server_stopped_${opt.browser}.json`), JSON.stringify(out, null, 1));
} else if (opt.nfr) {
  const setup = setupOf(opt.nfr);
  const n = Number(opt.runs);
  const runs = [];
  for (let i = 0; i < n; i++) {
    const run = await attempt(`nfr ${i + 1}`, () => runUi({ ...setup, measure: true }));
    const r = run.hook.result;
    runs.push({
      wallMs: run.wallMs,
      pipelineMs: r ? Object.values(r.stageMs).reduce((a, b) => a + b, 0) : null,
      stageMs: r?.stageMs,
      longestTaskMs: longest(run),
      longTasks: run.longTasks?.length ?? null,
      heartbeatMaxGapMs: run.heartbeatMs,
      peakJsHeapBytes: run.heap,
      peakRendererRssBytes: run.rss,
      rssBeforeBytes: run.memBefore?.rss ?? null,
      rssAfterBytes: run.memAfter?.rss ?? null,
      heapBeforeBytes: run.memBefore?.heap ?? null,
      heapAfterBytes: run.memAfter?.heap ?? null,
      fallback: r?.fallback,
      appProcess: run.appProcess ?? null,
      external: run.external.length,
      storage: run.storage.summary,
      storageOk: run.storage.ok,
      offlineCacheReady: run.swReady,
      delegate: r?.delegate,
      state: r?.state,
      code: r?.code,
      estimate: r?.estimate,
      frames: r?.frames,
      error: r ? undefined : `${run.hook.phase} ${run.hook.error}`,
    });
    const lt = longest(run);
    console.log(`${i + 1}/${n} wall ${run.wallMs} ms, longest task ${lt == null ? 'n/a' : lt.toFixed(0)} ms, heartbeat gap ${run.heartbeatMs.toFixed(0)} ms, ` +
      `heap ${run.heap ? (run.heap / 2 ** 20).toFixed(0) + ' MiB' : 'n/a'}, rss ${(run.rss / 2 ** 20).toFixed(0)} MiB, ${r?.delegate} ${r?.state ?? run.hook.phase}, ${run.storage.summary}`);
  }
  // D-027's nfr_runs.json stays as committed; NFR runs now go to the D-030 spike.
  await writeFile(opt.out ?? join(crossSpike, `nfr_${opt.browser}.json`), JSON.stringify({ trial: opt.nfr, browser: browserLabel, runs, retries }, null, 1));
} else {
  const selected = opt.control ? ['subject10_DJ1'] : opt.subset ? SUBSET : trials.filter((t) => t.includes(opt.only));
  const sfx = opt.delegate ? `_${opt.delegate}` : '';
  const chrome = isChrome ? null : new Map(readJson(opt.against ?? join(crossSpike, `parity_chrome${sfx}.json`)).results.map((r) => [r.trial, r]));
  const results = [];
  for (const [k, trial] of selected.entries()) {
    const setup = setupOf(trial);
    if (opt.control) {
      // Positive control: CPU pose against the GPU reference must be caught at the pose stage.
      const run = await runUi({ ...setup, delegate: 'cpu' });
      const c = compareTwoView(trial, setup, run);
      console.log(`control (CPU vs GPU reference): ${c.ok ? 'NOT DETECTED' : `detected, first stage ${c.first}`}`);
      results.push({ trial, control: true, delegate: run.hook.result?.delegate, ...c });
      continue;
    }
    const two = await attempt(`${trial} two-view`, () => runUi(setup));
    const one = await attempt(`${trial} single view`, () => runUi({ frontal: setup.frontal, side: setup.side }));
    if (opt.dump) {
      const h = two.hook.result ?? {};
      await mkdir(opt.dump, { recursive: true });
      // result: the whole two-view and single-view payloads but their timings, for
      // tool/compare_dumps.mjs (D-032: parallel pose against one clip at a time).
      const { stageMs: _t2, ...twoResult } = h;
      const { stageMs: _t1, ...oneResult } = one.hook.result ?? {};
      await writeFile(join(opt.dump, `${opt.browser}${opt.delegate ? `_${opt.delegate}` : ''}_${trial}.json`), JSON.stringify({
        browser: browserLabel, trial, setup, sequentialPose: two.hook.sequentialPose, delegate: h.delegate, state: h.state, estimate: h.estimate, events: h.events,
        syncLag: h.syncLag, frames: h.frames, poseFrontal: h.poseFrontal, poseSagittal: h.poseSagittal,
        result: { twoView: twoResult, singleView: oneResult },
      }));
    }
    const r = two.hook.result ?? {};
    const row = {
      trial,
      side: setup.side,
      twoView: {
        state: r.state ?? two.hook.phase, code: r.code ?? (r.state ? undefined : two.hook.error), detail: r.detail, estimate: r.estimate,
        lag: r.syncLag, trackLags: r.syncTrackLags, events: r.events, featureRow: r.featureRow, delegate: r.delegate, fallback: r.fallback, items: r.portItems,
      },
      singleView: { state: one.hook.result?.state ?? one.hook.phase, delegate: one.hook.result?.delegate, items: one.hook.result?.portItems },
      external: two.external.length + one.external.length,
      pageErrors: [...two.errors, ...one.errors],
      storage: [two.storage.summary, one.storage.summary],
      storageOk: two.storage.ok && one.storage.ok,
      offlineCacheReady: [two.swReady, one.swReady],
      wallMs: [two.wallMs, one.wallMs],
    };
    if (opt.synthetic) {
      // No reference for generated clips: the dump and compare_dumps.mjs are the check.
      console.log(`${String(k + 1).padStart(2)}/${selected.length} ${trial}: dumped [${r.state ?? two.hook.phase}${r.code ? ' ' + r.code : ''}], sequentialPose ${two.hook.sequentialPose}, single view ${one.hook.result?.state ?? one.hook.phase}, external ${row.external}, storage ${row.storageOk ? 'ok' : 'BROKEN'}`);
    } else if (isChrome) {
      const c2 = compareTwoView(trial, setup, two);
      const c1 = compareSingle(trial, one);
      Object.assign(row.twoView, c2);
      Object.assign(row.singleView, c1);
      console.log(`${String(k + 1).padStart(2)}/${selected.length} ${trial}: two-view ${c2.ok ? 'ok' : `MISMATCH (${c2.first})`} [${r.state}${r.code ? ' ' + r.code : ''}${r.estimate != null ? ' ' + r.estimate.toFixed(3) : ''}], single view ${c1.ok ? 'ok' : `MISMATCH (${c1.first})`}, external ${row.external}, storage ${two.storage.ok && one.storage.ok ? 'ok' : 'BROKEN'}`);
    } else {
      row.vsChrome = compareToChrome(trial, setup, two, one, chrome.get(trial));
      const v = row.vsChrome;
      console.log(`${String(k + 1).padStart(2)}/${selected.length} ${trial}: ${r.delegate} ${r.state ?? two.hook.phase}${r.code ? ' ' + r.code : ''}` +
        `${v.estimateDelta != null ? ` estimate delta ${v.estimateDelta >= 0 ? '+' : ''}${v.estimateDelta.toFixed(3)}` : ''}, ` +
        `items differ two-view [${v.twoViewItemsDiffer}] single [${v.singleViewItemsDiffer}], external ${row.external}, storage ${row.storageOk ? 'ok' : 'BROKEN'}`);
    }
    results.push(row);
  }
  const ok = results.filter((r) => !r.control && r.twoView.ok && r.singleView.ok).length;
  const out = { browser: browserLabel, model_sha256: modelSha, build: manifest.build, trials: results.length, results, retries };
  if (isChrome) out.reproduced = ok;
  // Only a full default run may write D-027's files; anything else needs --out or --subset.
  if (!opt.out && !opt.subset && (opt.only || opt.delegate || opt.synthetic || !isChrome)) throw new Error('give --out for a partial or non-default run');
  const file = opt.out ?? (opt.subset ? join(crossSpike, `parity_${opt.browser}${opt.delegate ? `_${opt.delegate}` : ''}.json`) : join(spike, opt.control ? 'e2e_control.json' : 'e2e_results.json'));
  await writeFile(file, JSON.stringify(out, null, 1));
  if (isChrome && !opt.control && !opt.synthetic) console.log(`\nthe deployed app reproduces the offline chain on ${ok} / ${results.length} trials`);
}

await browser.close();
server.close();
