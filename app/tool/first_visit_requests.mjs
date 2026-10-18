// Per-request evidence for the first visit (D-030 addendum): one cold Chrome visit and its first
// analysis (the NFR trial), served by serve.mjs's handler shaped to 20 Mbps / 40 ms. Every
// response is logged at the server (path, bytes on the wire, status, start / end, sec-fetch-dest,
// cache-control) and attributed to page or service worker by Playwright. Also: when sw.js is
// requested relative to the page's load event.
//
//   OUT=... node tool/first_visit_requests.mjs --label after     # first_visit_requests_<label>.json
import { createServer } from 'node:http';
import { mkdir, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { parseArgs } from 'node:util';
import { app, dataRoot, NFR_TRIAL, repo, trialSetup } from './opencap_trials.mjs';
import { createHandler } from './serve.mjs';

const { values: opt } = parseArgs({ options: { label: { type: 'string', default: 'run' } } });
const setup = trialSetup(dataRoot())(NFR_TRIAL);
const handler = createHandler({ root: join(app, 'build/web'), throttleMbps: 20, rttMs: 40 });
const T0 = Date.now();
const log = [];
const server = createServer((req, res) => {
  const start = Date.now() - T0;
  let bytes = 0;
  const write = res.write.bind(res);
  const end = res.end.bind(res);
  res.write = (c, ...a) => { if (c) bytes += c.length; return write(c, ...a); };
  res.end = (c, ...a) => { if (c && typeof c !== 'function') bytes += c.length; return end(c, ...a); };
  res.on('finish', () => log.push({
    path: req.url, status: res.statusCode, start, end: Date.now() - T0, bytes,
    dest: req.headers['sec-fetch-dest'] ?? null, cacheControl: req.headers['cache-control'] ?? null,
  }));
  handler(req, res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const origin = `http://127.0.0.1:${server.address().port}`;

const { chromium } = await import(process.env.PLAYWRIGHT_MODULE ?? 'playwright');
const browser = await chromium.launch({ channel: 'chrome', headless: false });
const ctx = await browser.newContext({ viewport: { width: 1440, height: 1000 } });
const who = [];
ctx.on('requestfinished', async (r) => {
  const s = await r.sizes().catch(() => null);
  who.push({ path: r.url().replace(origin, ''), by: r.serviceWorker() ? 'service worker' : 'page', body: s?.responseBodySize ?? null });
});
const page = await ctx.newPage();
const navAt = Date.now() - T0;
await page.goto(`${origin}/#/new`, { waitUntil: 'load' });
const loadEventEnd = await page.evaluate(() => performance.getEntriesByType('navigation')[0].loadEventEnd);
await page.waitForFunction(() => document.querySelector('flt-semantics-placeholder'), null, { timeout: 120000 });
await page.waitForTimeout(800);
await page.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click());
await page.waitForTimeout(500);
const button = (n) => page.getByRole('button', { name: n, exact: true }).first();
await page.getByRole('button', { name: /^Two-view/ }).first().click();
await button(setup.side === 'left' ? 'Left' : 'Right').click();
for (const clip of [setup.frontal, setup.lateral]) {
  const [chooser] = await Promise.all([page.waitForEvent('filechooser'), button('Choose file').click()]);
  await chooser.setFiles(clip);
  await page.waitForTimeout(700);
}
await button('Run screening').click();
const label = page.getByText(/^Estimate [\d.]+, range/).or(page.getByLabel(/^Estimate [\d.]+, range/)).first();
await label.waitFor({ state: 'attached', timeout: 300000 });
const resultAt = Date.now() - T0 - navAt;
const shown = (await label.getAttribute('aria-label')) ?? (await label.textContent());
await page.evaluate(() => navigator.serviceWorker.ready);
await page.waitForTimeout(2000);
const controlled = await page.evaluate(() => !!navigator.serviceWorker.controller);
await browser.close();
server.close();

const perPath = {};
for (const l of log) {
  const k = l.path.split('?')[0];
  perPath[k] ??= { requests: 0, status: [], bytes: 0 };
  perPath[k].requests++;
  perPath[k].status.push(l.status);
  perPath[k].bytes += l.bytes;
}
const total = log.reduce((a, l) => a + l.bytes, 0);
const swAt = log.filter((l) => l.path === '/sw.js').map((l) => l.start - navAt);
const out = {
  label: opt.label, browser: `Google Chrome ${browser.version()}`, shaping: '20 Mbps shared, 40 ms first byte (serve.mjs)',
  loadEventEndMs: loadEventEnd, swRequestedMs: swAt, firstResultMs: resultAt, shown, controlledAtEnd: controlled,
  totalBytesOnWire: total, responses: log.length, perPath, server: log, playwright: who,
};
const spike = join(repo, 'ml/spikes/2026-10-18-local-serving-offline-browsers');
await mkdir(spike, { recursive: true });
await writeFile(join(spike, `first_visit_requests_${opt.label}.json`), JSON.stringify(out, null, 1));
console.log(`${opt.label}: ${(total / 1e6).toFixed(2)} MB on the wire in ${log.length} responses; first result ${(resultAt / 1000).toFixed(1)} s (${shown.split(',')[0]}); ` +
  `load event ${Math.round(loadEventEnd)} ms, sw.js requested at ${swAt.map(Math.round).join(', ')} ms after navigation; controlled at the end: ${controlled}`);
for (const [k, v] of Object.entries(perPath).filter(([k, v]) => v.bytes > 1e6 || v.requests > 1 && /task|wasm|main\.dart/.test(k)).sort((a, b) => b[1].bytes - a[1].bytes)) {
  console.log(`  ${k}: ${v.requests} request(s) [${v.status.join(', ')}], ${(v.bytes / 1e6).toFixed(2)} MB; by ${who.filter((w) => w.path.split('?')[0] === k).map((w) => w.by).join(', ')}`);
}
