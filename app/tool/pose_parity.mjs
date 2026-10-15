// Browser side of the pose parity spike (ml/spikes/2026-10-15-browser-pose-parity, D-019).
//
// Serves build/web, opens /#/dev/pose in installed Google Chrome (headed: headless
// Chromium's GPU is SwiftShader, so its GPU numbers would mean nothing), feeds it each
// clip in the job list through the page's file input, and writes what the page
// publishes on window.__aclPose to <out_dir>/<label>/<id>.json. One fresh page per clip,
// so every clip gets a fresh landmarker (VIDEO-mode tracking state never carries over).
//
// The job list is written by the spike's prepare.py (paths from aclscreen.paths, all
// outside the repo):  {"out_dir": "...", "jobs": [{"id": "...", "clip": "..."}]}
//
// Usage (after tool/build_web.sh):
//   node tool/pose_parity.mjs --jobs <jobs.json> --delegate CPU [--label cpu] [--only subject2_DJ1]
//
// Requires Playwright (PLAYWRIGHT_MODULE as in network_audit.mjs) and Google Chrome.
import { createServer } from 'node:http';
import { mkdir, readFile, stat, writeFile } from 'node:fs/promises';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const { values: opt } = parseArgs({
  options: {
    jobs: { type: 'string' },
    delegate: { type: 'string', default: 'CPU' },
    label: { type: 'string' },
    only: { type: 'string', default: '' },
    headless: { type: 'boolean', default: false },
  },
});
if (!opt.jobs || !['CPU', 'GPU'].includes(opt.delegate)) {
  console.error('usage: node tool/pose_parity.mjs --jobs <jobs.json> --delegate CPU|GPU [--label x] [--only s]');
  process.exit(2);
}
const label = opt.label ?? opt.delegate.toLowerCase();
const { out_dir: outRoot, jobs } = JSON.parse(await readFile(opt.jobs, 'utf8'));
const outDir = join(outRoot, label);
await mkdir(outDir, { recursive: true });

const root = fileURLToPath(new URL('../build/web/', import.meta.url));
const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.ttf': 'font/ttf', '.otf': 'font/otf', '.png': 'image/png',
};
const server = createServer(async (req, res) => {
  try {
    const path = normalize(decodeURIComponent(new URL(req.url, 'http://x').pathname)).replace(/^(\.\.[/\\])+/, '');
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
const browser = await chromium.launch({ channel: 'chrome', headless: opt.headless });
const version = browser.version();

let failed = 0;
const selected = jobs.filter((j) => j.id.includes(opt.only));
for (const [n, job] of selected.entries()) {
  const page = await browser.newPage();
  const external = [];
  page.on('request', (r) => {
    const url = r.url();
    if (!url.startsWith(origin) && !url.startsWith('blob:') && !url.startsWith('data:')) external.push(url);
  });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.goto(`${origin}/#/dev/pose?delegate=${opt.delegate}`);
  await page.waitForSelector('#pose-input', { state: 'attached' });
  await page.setInputFiles('#pose-input', job.clip);
  await page.waitForFunction(() => ['done', 'failed'].includes(window.__aclPose?.state), null, {
    timeout: 15 * 60 * 1000,
    polling: 500,
  });
  const out = await page.evaluate(() => {
    const p = window.__aclPose;
    const plain = (o) => Object.fromEntries(
      Object.entries(o).map(([k, v]) => [k, ArrayBuffer.isView(v) ? Array.from(v) : v]),
    );
    return { ...p, result: p.result ? plain(p.result) : undefined };
  });
  out.id = job.id;
  out.browser = `chrome ${version}`;
  out.headless = opt.headless;
  out.external_requests = external;
  out.page_errors = errors;
  // JSON has no NaN: undetected values become null (read back as NaN by the spike).
  await writeFile(join(outDir, `${job.id}.json`), JSON.stringify(out));
  const ok = out.state === 'done' && !external.length;
  if (!ok) failed++;
  const r = out.result;
  console.log(
    `${String(n + 1).padStart(3)}/${selected.length} ${job.id} ${out.state}` +
      (r ? ` ${r.frames.length} frames, ${(out.elapsedMs / 1000).toFixed(1)} s, load ${r.modelLoadMs.toFixed(0)} ms` : '') +
      (out.failure ? ` ${out.failure.reason}: ${out.failure.detail}` : '') +
      (external.length ? ` EXTERNAL ${external.length}` : '') +
      (errors.length ? ` page errors: ${errors[0].slice(0, 120)}` : ''),
  );
  await page.close();
}

await browser.close();
server.close();
console.log(`${selected.length - failed}/${selected.length} clips done -> ${outDir}`);
process.exit(failed ? 1 : 0);
