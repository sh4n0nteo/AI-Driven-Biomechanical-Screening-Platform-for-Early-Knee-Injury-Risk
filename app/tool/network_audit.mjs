// Automated version of the "record the DevTools network panel" privacy audit.
//
// Serves build/web on a local port, loads each route in headless Chromium and
// records every request the page makes. Fails (exit 1) if any request goes to
// another origin. blob: and data: URLs are in-memory reads, not network
// traffic, and are reported separately.
//
// Usage (after tool/build_web.sh):
//   node tool/network_audit.mjs                 # every route, then the user flow
//   node tool/network_audit.mjs /design-system  # specific routes only
//
// The user flow clicks through a whole session in one tab: demo trial A,
// results, the report, PDF download and print, the Runtime details drawer,
// one real clip through the pose worker (needs ffmpeg), then a failed trial (C). Requests are recorded for the whole session.
//
// Requires Playwright: `npm i -g playwright` (or set PLAYWRIGHT_MODULE to its
// path). Uses an already-installed Chromium; it never downloads one.
import { execFileSync } from 'node:child_process';
import { createServer } from 'node:http';
import { mkdtemp, readFile, rm, stat } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../build/web/', import.meta.url));
const args = process.argv.slice(2);
const routes = args.length ? args : ['/', '/new', '/session', '/methodology', '/design-system'];
const runFlow = args.length === 0;
const settleMs = 2500;

const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.ttf': 'font/ttf', '.otf': 'font/otf', '.png': 'image/png',
  '.frag': 'application/octet-stream', '.bin': 'application/octet-stream', '.symbols': 'text/plain',
};

const server = createServer(async (req, res) => {
  try {
    let path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname)).replace(/^(\.\.[/\\])+/, '');
    let file = join(root, path);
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
const browser = await chromium.launch({
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'],
});

let failed = false;
for (const route of routes) {
  const page = await browser.newPage({ locale: 'en-GB' });
  const external = [];
  const local = [];
  const inMemory = [];
  page.on('request', (r) => {
    const url = r.url();
    if (url.startsWith('blob:') || url.startsWith('data:')) inMemory.push(url.slice(0, 60));
    else if (url.startsWith(origin)) local.push(url.slice(origin.length));
    else external.push(url);
  });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });

  await page.goto(`${origin}/#${route}`, { waitUntil: 'networkidle' });
  const afterLoad = local.length;
  await page.waitForTimeout(settleMs);
  const lateRequests = local.slice(afterLoad);

  console.log(`\nroute #${route}`);
  console.log(`  same-origin requests during load: ${afterLoad}`);
  console.log(`  same-origin requests after load:  ${lateRequests.length}${lateRequests.length ? ' ' + JSON.stringify(lateRequests) : ''}`);
  console.log(`  in-memory (blob:/data:) reads:    ${inMemory.length}`);
  console.log(`  EXTERNAL requests:                ${external.length}`);
  for (const u of external) console.log(`    - ${u}`);
  for (const e of errors) console.log(`  page error: ${e.slice(0, 200)}`);
  if (external.length || errors.length) failed = true;
  await page.close();
}

if (runFlow) {
  const ctx = await browser.newContext({ locale: 'en-GB', acceptDownloads: true, viewport: { width: 1440, height: 1000 } });
  const page = await ctx.newPage();
  const external = [];
  const inMemory = [];
  let local = 0;
  page.on('request', (r) => {
    const url = r.url();
    if (url.startsWith('blob:') || url.startsWith('data:')) inMemory.push(url.slice(0, 60));
    else if (url.startsWith(origin)) local++;
    else external.push(url);
  });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  // MediaPipe's wasm writes TFLite's informational log ("INFO: Created
  // TensorFlow Lite XNNPACK delegate for CPU.") to stderr, which surfaces as
  // console.error. Only lines starting with "INFO: " are exempt.
  page.on('console', (m) => { if (m.type() === 'error' && !m.text().startsWith('INFO: ')) errors.push(m.text()); });
  const steps = [];
  let poseDelegate = 'not run';
  const step = async (name, fn) => {
    try {
      await fn();
      steps.push(`ok    ${name}`);
    } catch (e) {
      steps.push(`FAIL  ${name}: ${String(e.message).split('\n')[0]}`);
      failed = true;
    }
  };

  await step('load New screening', async () => {
    await page.goto(`${origin}/#/new`, { waitUntil: 'networkidle' });
    await page.waitForTimeout(1500);
    // Turn on Flutter's semantics tree so controls are addressable by label.
    await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
    await page.waitForTimeout(800);
  });
  await step('run demo trial A to its result', async () => {
    await page.getByRole('button', { name: /^A ·/ }).first().click();
    await page.waitForURL(/results/, { timeout: 30000 });
    await page.waitForTimeout(1000);
  });
  await step('open the report', async () => {
    await page.getByRole('button', { name: 'Report' }).first().click();
    await page.waitForURL(/report/, { timeout: 10000 });
    await page.waitForTimeout(1000);
  });
  await step('download the PDF', async () => {
    const [download] = await Promise.all([
      page.waitForEvent('download', { timeout: 20000 }),
      page.getByRole('button', { name: 'Download PDF' }).click(),
    ]);
    if (!download.suggestedFilename().endsWith('.pdf')) throw new Error(download.suggestedFilename());
  });
  await step('print the PDF (hidden blob: frame)', async () => {
    await page.getByRole('button', { name: 'Print' }).click();
    await page.waitForTimeout(2000);
  });
  await step('open Runtime details (Ctrl + .)', async () => {
    await page.keyboard.press('Control+Period');
    await page.waitForTimeout(600);
    await page.keyboard.press('Control+Period');
  });
  await step('run a real clip through the pose worker (#/dev/pose)', async () => {
    // A synthetic test pattern made by ffmpeg now (no person in it, nothing
    // committed): loads the vendored wasm, the .task model and the worker, runs
    // PoseLandmarker on every frame (expected outcome: NO_POSE), then closes the
    // landmarker, which is when tasks-vision flushes its telemetry (D-019).
    const dir = await mkdtemp(join(tmpdir(), 'aclscreen-audit-'));
    const clip = join(dir, 'pattern.mp4');
    execFileSync('ffmpeg', ['-v', 'error', '-f', 'lavfi', '-i', 'testsrc2=size=720x1280:rate=60:duration=1',
      '-c:v', 'libvpx-vp9', '-pix_fmt', 'yuv420p', '-deadline', 'realtime', clip]);
    await page.goto(`${origin}/#/dev/pose`);
    await page.waitForSelector('#pose-input', { state: 'attached', timeout: 20000 });
    await page.setInputFiles('#pose-input', clip);
    await page.waitForFunction(() => ['done', 'failed'].includes(window.__aclPose?.state), null, { timeout: 120000 });
    const pose = await page.evaluate(() => ({
      state: window.__aclPose.state,
      reason: window.__aclPose.failure?.reason,
      delegate: window.__aclPose.failure?.delegate ?? window.__aclPose.result?.delegate,
      fallback: window.__aclPose.failure?.fallback ?? window.__aclPose.result?.fallback,
    }));
    poseDelegate = `${pose.delegate}${pose.fallback ? ` (fallback: ${pose.fallback})` : ''}`;
    await page.waitForTimeout(3000);
    await rm(dir, { recursive: true });
    if (pose.reason !== 'NO_POSE') throw new Error(`expected NO_POSE, got ${pose.state} ${pose.reason ?? ''}`);
  });
  await step('run demo trial C (failure screen)', async () => {
    await page.goto(`${origin}/#/new`);
    await page.waitForTimeout(1000);
    await page.getByRole('button', { name: /^C ·/ }).first().click();
    await page.waitForURL(/results/, { timeout: 30000 });
    await page.waitForTimeout(1000);
  });

  console.log('\nuser flow (one tab, whole session)');
  console.log(`  pose delegate that ran:           ${poseDelegate}`);
  for (const s of steps) console.log(`  ${s}`);
  console.log(`  same-origin requests:             ${local}`);
  console.log(`  in-memory (blob:/data:) reads:    ${inMemory.length}`);
  console.log(`  EXTERNAL requests:                ${external.length}`);
  for (const u of external) console.log(`    - ${u}`);
  for (const e of errors) console.log(`  page error: ${e.slice(0, 200)}`);
  if (external.length || errors.length) failed = true;
  await ctx.close();
}

await browser.close();
server.close();
console.log(failed ? '\nFAIL: external requests or page errors detected' : '\nPASS: no request left the origin');
process.exit(failed ? 1 : 0);
