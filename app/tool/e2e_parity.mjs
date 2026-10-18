// End-to-end parity and NFR harness (D-027 8; ml/spikes/2026-10-18-app-end-to-end/).
//
// Drives the REAL UI flow of the release-mode e2e build in installed Google Chrome (headed:
// headless Chromium's GPU is SwiftShader) for every OpenCap trial: New screening -> two-view
// -> the side camera's side -> the frontal and lateral clips uploaded as separate files through
// the file chooser -> Run screening. It reads the outcome from window.__aclE2E, the test hook
// compiled in only with --dart-define=ACLSCREEN_E2E=true (the network-audited build has none),
// and compares it with the offline chain's reference for that trial (model v1c D on its
// features_v1c GPU row, $ACLSCREEN_DATA_ROOT/processed/model_parity_v1c/browser_gpu.json.gz).
// Each frontal clip is then run as single view. The reference is never adjusted.
//
//   OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true
//   PLAYWRIGHT_MODULE=~/node_modules/playwright/index.mjs node tool/e2e_parity.mjs [--only subject2] [--control]
//   ... node tool/e2e_parity.mjs --nfr subject10_DJ1 --runs 10
//
// Local only: exits 0 with "skipped" when ACLSCREEN_DATA_ROOT (env or ml/.env) is unset.
import { execFileSync } from 'node:child_process';
import { createServer } from 'node:http';
import { existsSync, readFileSync } from 'node:fs';
import { mkdir, readFile, stat, writeFile } from 'node:fs/promises';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { gunzipSync } from 'node:zlib';

const { values: opt } = parseArgs({
  options: {
    only: { type: 'string', default: '' },
    control: { type: 'boolean', default: false }, // only the positive control
    nfr: { type: 'string' },
    runs: { type: 'string', default: '10' },
    out: { type: 'string' },
  },
});

const app = fileURLToPath(new URL('../', import.meta.url));
const repo = join(app, '..');
const spike = join(repo, 'ml/spikes/2026-10-18-app-end-to-end');
const envRoot = () => {
  const env = join(repo, 'ml/.env');
  if (!existsSync(env)) return undefined;
  const m = readFileSync(env, 'utf8').match(/^ACLSCREEN_DATA_ROOT=(.*)$/m);
  return m?.[1].replace(/^"|"$/g, '');
};
const root = process.env.ACLSCREEN_DATA_ROOT ?? envRoot();
if (!root || !existsSync(root)) {
  console.log('skipped: ACLSCREEN_DATA_ROOT not set');
  process.exit(0);
}

// ---------------------------------------------------------------- reference data
// Python writes NaN, which JSON.parse refuses: NaN -> null (= not measured).
const readJson = (path) =>
  JSON.parse((path.endsWith('.gz') ? gunzipSync(readFileSync(path)) : readFileSync(path)).toString().replace(/"NaN"|\bNaN\b/g, 'null'));
const csv = (path) => {
  const [head, ...lines] = readFileSync(path, 'utf8').trim().split('\n');
  const cols = head.split(',');
  return lines.map((l) => Object.fromEntries(l.split(',').map((v, i) => [cols[i], v])));
};

const model = readJson(join(repo, 'shared/model_v1c_d.json'));
const featureNames = model.learner.feature_names;
const ref = readJson(join(root, 'processed/model_parity_v1c/browser_gpu.json.gz'));
const modelSha = readFileSync(join(repo, 'shared/model_v1c_d.json.sha256'), 'utf8').split(' ')[0];
if (ref.model_sha256 !== modelSha) throw new Error('reference made with another model file');
const refRows = new Map(ref.rows.map((r) => [`${r.subject_id}_${r.trial_id}|${r.view}`, r]));
const exclusions = new Map(
  csv(join(repo, 'data/manifests/exclusions.csv'))
    .filter((e) => e.stage === 'features_v1c_gpu' && e.camera === 'two_view')
    .map((e) => [`${e.subject}_${e.trial}`, e.reason_code]),
);
const lags = new Map(
  csv(join(repo, 'ml/spikes/2026-10-18-model-v1c-aligned/sync_lags.csv'))
    .filter((r) => r.source === 'browser_gpu')
    .map((r) => [r.trial, r]),
);
const cameras = csv(join(repo, 'data/manifests/opencap_cameras.csv'));
const { jobs } = readJson(join(root, 'interim/browser_clips/jobs.json'));
const clipOf = new Map(jobs.map((j) => [j.id, j.clip]));
const trials = [...new Set(ref.rows.map((r) => `${r.subject_id}_${r.trial_id}`))].sort();
if (trials.length !== 54) throw new Error(`expected 54 trials in the reference, got ${trials.length}`);

function setupOf(trial) {
  const subject = trial.split('_')[0];
  const cams = cameras.filter((c) => c.subject === subject);
  const front = cams[0].best_frontal_cam;
  const side = cams[0].most_sagittal_cam;
  return {
    frontal: clipOf.get(`${trial}_${front}`),
    lateral: clipOf.get(`${trial}_${side}`),
    frontalId: `${trial}_${front}`,
    lateralId: `${trial}_${side}`,
    // The participant's side the side camera films (D-005, D-023 a).
    side: cams.find((c) => c.camera === side).side,
  };
}

// ---------------------------------------------------------------- server + browser
const web = join(app, 'build/web_e2e');
if (!existsSync(join(web, 'main.dart.js')) || !readFileSync(join(web, 'main.dart.js'), 'utf8').includes('__aclE2E')) {
  throw new Error('build/web_e2e has no test hook: OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true');
}
const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.ttf': 'font/ttf', '.otf': 'font/otf', '.png': 'image/png',
};
const server = createServer(async (req, res) => {
  try {
    const path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname)).replace(/^(\.\.[/\\])+/, '');
    let file = join(web, path);
    if ((await stat(file).catch(() => null))?.isDirectory()) file = join(file, 'index.html');
    const body = await readFile(file);
    res.writeHead(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream' });
    res.end(body);
  } catch {
    res.writeHead(404).end();
  }
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const origin = `http://127.0.0.1:${server.address().port}`;
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE ?? 'playwright');
const browser = await chromium.launch({ channel: 'chrome', headless: false });
const browserVersion = browser.version();

// Long main-thread tasks (NFR4), from the browser's own observer, injected before the app loads.
const longTaskProbe = () => {
  window.__longTasks = [];
  new PerformanceObserver((list) => {
    for (const e of list.getEntries()) window.__longTasks.push([e.startTime, e.duration]);
  }).observe({ type: 'longtask', buffered: true });
};

/// One run through the real UI. Returns the hook's payload plus what the page did.
async function runUi({ frontal, lateral, side, delegate, measure = false }) {
  const context = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
  const page = await context.newPage();
  await page.addInitScript(longTaskProbe);
  const external = [];
  page.on('request', (r) => {
    const u = r.url();
    if (!u.startsWith(origin) && !u.startsWith('blob:') && !u.startsWith('data:')) external.push(u);
  });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  const query = delegate ? `?delegate=${delegate}` : '';
  await page.goto(`${origin}/${query}#/new`, { waitUntil: 'networkidle' });
  await page.waitForTimeout(800);
  await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
  await page.waitForTimeout(500);

  const button = (name) => page.getByRole('button', { name, exact: true }).first();
  const choose = async (path) => {
    const [chooser] = await Promise.all([page.waitForEvent('filechooser'), button('Choose file').click()]);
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
  await choose(frontal);
  if (lateral) await choose(lateral);

  let cdp, renderers, heap = 0, rss = 0, timer;
  if (measure) {
    cdp = await context.newCDPSession(page);
    await cdp.send('Performance.enable');
    const b = await browser.newBrowserCDPSession();
    const info = await b.send('SystemInfo.getProcessInfo');
    renderers = info.processInfo.filter((p) => p.type === 'renderer').map((p) => p.id);
    timer = setInterval(async () => {
      try {
        const m = await cdp.send('Performance.getMetrics');
        heap = Math.max(heap, m.metrics.find((x) => x.name === 'JSHeapUsedSize').value);
        const kb = execFileSync('ps', ['-o', 'rss=', '-p', renderers.join(',')]).toString().trim().split(/\s+/).map(Number);
        rss = Math.max(rss, kb.reduce((a, c) => a + c, 0) * 1024);
      } catch {}
    }, 100);
  }
  await page.evaluate(() => { delete window.__aclE2E; window.__longTasks.length = 0; });
  const t0 = Date.now();
  await button('Run screening').click();
  await page.waitForFunction(() => ['completed', 'failed'].includes(window.__aclE2E?.phase), null, {
    timeout: 5 * 60 * 1000,
    polling: 100,
  });
  const wallMs = Date.now() - t0;
  if (timer) clearInterval(timer);
  const out = await page.evaluate(() => ({ hook: window.__aclE2E, longTasks: window.__longTasks }));
  // A session's worth of storage must stay empty (non-negotiables 1, 3).
  const storage = await page.evaluate(async () => ({
    indexedDB: (await indexedDB.databases()).length,
    caches: (await caches.keys()).length,
    localStorage: localStorage.length,
    sessionStorage: sessionStorage.length,
    cookies: document.cookie.length,
  }));
  await page.waitForTimeout(500);
  await context.close();
  return { ...out, wallMs, external, errors, storage, heap, rss };
}

// ---------------------------------------------------------------- comparison
const close = (a, b, tol) => (a == null || b == null ? a == b : Math.abs(a - b) <= tol);

function poseDiff(published, clipId, shift = 0) {
  const stored = readJson(join(root, 'interim/browser_landmarks/gpu', `${clipId}.json`)).result;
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

// ---------------------------------------------------------------- main
await mkdir(spike, { recursive: true });
const longest = (run) => run.longTasks.reduce((m, [, d]) => Math.max(m, d), 0);

if (opt.nfr) {
  const setup = setupOf(opt.nfr);
  const n = Number(opt.runs);
  const runs = [];
  for (let i = 0; i < n; i++) {
    const run = await runUi({ ...setup, measure: true });
    const r = run.hook.result;
    runs.push({
      wallMs: run.wallMs,
      pipelineMs: Object.values(r.stageMs).reduce((a, b) => a + b, 0),
      stageMs: r.stageMs,
      longestTaskMs: longest(run),
      longTasks: run.longTasks.length,
      peakJsHeapBytes: run.heap,
      peakRendererRssBytes: run.rss,
      external: run.external.length,
      storage: run.storage,
      delegate: r.delegate,
      state: r.state,
      frames: r.frames,
    });
    console.log(`${i + 1}/${n} wall ${run.wallMs} ms, longest task ${longest(run).toFixed(0)} ms, heap ${(run.heap / 2 ** 20).toFixed(0)} MiB, rss ${(run.rss / 2 ** 20).toFixed(0)} MiB, ${r.state}`);
  }
  await writeFile(opt.out ?? join(spike, 'nfr_runs.json'), JSON.stringify({ trial: opt.nfr, browser: `chrome ${browserVersion}`, runs }, null, 1));
} else {
  const selected = opt.control ? ['subject10_DJ1'] : trials.filter((t) => t.includes(opt.only));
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
    const two = await runUi(setup);
    const one = await runUi({ frontal: setup.frontal, side: setup.side });
    const c2 = compareTwoView(trial, setup, two);
    const c1 = compareSingle(trial, one);
    const r = two.hook.result ?? {};
    results.push({
      trial,
      side: setup.side,
      twoView: { state: r.state, code: r.code, estimate: r.estimate, lag: r.syncLag, delegate: r.delegate, ...c2 },
      singleView: { state: one.hook.result?.state, ...c1 },
      external: two.external.length + one.external.length,
      pageErrors: [...two.errors, ...one.errors],
      storage: [two.storage, one.storage],
      wallMs: [two.wallMs, one.wallMs],
    });
    console.log(`${String(k + 1).padStart(2)}/${selected.length} ${trial}: two-view ${c2.ok ? 'ok' : `MISMATCH (${c2.first})`} [${r.state}${r.code ? ' ' + r.code : ''}${r.estimate != null ? ' ' + r.estimate.toFixed(3) : ''}], single view ${c1.ok ? 'ok' : `MISMATCH (${c1.first})`}, external ${two.external.length + one.external.length}`);
  }
  const ok = results.filter((r) => !r.control && r.twoView.ok && r.singleView.ok).length;
  const out = { browser: `chrome ${browserVersion}`, model_sha256: modelSha, trials: results.length, reproduced: ok, results };
  await writeFile(opt.out ?? join(spike, opt.control ? 'e2e_control.json' : 'e2e_results.json'), JSON.stringify(out, null, 1));
  if (!opt.control) console.log(`\nthe deployed app reproduces the offline chain on ${ok} / ${results.length} trials`);
}

await browser.close();
server.close();
