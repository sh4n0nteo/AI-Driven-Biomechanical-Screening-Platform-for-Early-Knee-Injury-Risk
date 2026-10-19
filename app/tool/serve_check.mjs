// Self-check for tool/serve.mjs (D-030 1): MIME types, the CSP header, gzip, static files only,
// no path out of the root, and the bandwidth shaping. Synthetic root, known answers.
//   node tool/serve_check.mjs
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdtemp, mkdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { startServer } from './serve.mjs';

const root = await mkdtemp(join(tmpdir(), 'serve-check-'));
const csp = "default-src 'self'";
await writeFile(join(root, 'index.html'), `<meta http-equiv="Content-Security-Policy" content="${csp}">`);
const wasm = Buffer.alloc(100_000, 7);
await writeFile(join(root, 'a.wasm'), wasm);
await writeFile(join(root, 'm.task'), Buffer.alloc(1000, 1));
await writeFile(join(root, 'c.json'), '{"x":1}');
await writeFile(join(root, 'w.mjs'), 'export {}');
await mkdir(join(root, 'sub'));
await writeFile(join(root, 'sub', 'index.html'), 'sub');
await writeFile(join(root, '..', 'serve-check-secret.txt'), 'secret').catch(() => {});

const { server, url } = await startServer({ root, port: 0 });
const get = (path, init) => fetch(new URL(path, url), init);
// fetch() can't send ../ or encoded dots literally to the server; a raw request can.
const raw = (path) => new Promise((ok) => {
  import('node:http').then(({ request }) => {
    const r = request({ host: '127.0.0.1', port: server.address().port, path }, (res) => { res.resume(); ok(res.statusCode); });
    r.end();
  });
});

let res = await get('/');
assert.equal(res.status, 200);
assert.equal(res.headers.get('content-type'), 'text/html; charset=utf-8');
assert.equal(res.headers.get('content-security-policy'), csp, 'CSP header from the build index.html');
assert.equal(res.headers.get('cache-control'), 'no-cache');

res = await fetch(new URL('/a.wasm', url), { headers: { 'accept-encoding': 'gzip' } });
assert.equal(res.headers.get('content-type'), 'application/wasm');
assert.equal(res.headers.get('content-encoding'), 'gzip');
assert.ok(Number(res.headers.get('content-length')) < wasm.length / 10, 'wasm sent gzipped');
assert.deepEqual(Buffer.from(await res.arrayBuffer()), wasm, 'fetch decodes the gzip body to the file');

res = await get('/m.task', { headers: { 'accept-encoding': 'gzip' } });
assert.equal(res.headers.get('content-type'), 'application/octet-stream');
assert.equal(res.headers.get('content-encoding'), null, '.task is sent as is');
assert.equal(Number(res.headers.get('content-length')), 1000);

// ETag (D-030 addendum): strong, one per representation; a matching If-None-Match gets a 304.
const sha = createHash('sha256').update(wasm).digest('hex');
assert.equal((await get('/a.wasm', { headers: { 'accept-encoding': 'identity' } })).headers.get('etag'), `"${sha}"`);
const gzTag = (await get('/a.wasm', { headers: { 'accept-encoding': 'gzip' } })).headers.get('etag');
assert.equal(gzTag, `"${sha}-gz"`);
assert.equal((await get('/a.wasm', { headers: { 'accept-encoding': 'gzip', 'if-none-match': gzTag } })).status, 304);
assert.equal((await get('/a.wasm', { headers: { 'accept-encoding': 'identity', 'if-none-match': gzTag } })).status, 200, 'the gzip tag does not match the plain body');
assert.equal((await get('/a.wasm', { headers: { 'if-none-match': '"other"' } })).status, 200);

assert.equal((await get('/c.json')).headers.get('content-type'), 'application/json');
assert.equal((await get('/w.mjs')).headers.get('content-type'), 'text/javascript');
assert.equal(await (await get('/sub/')).text(), 'sub', 'a directory serves its index.html');
assert.equal((await get('/missing.js')).status, 404);
assert.equal((await get('/a.wasm', { method: 'POST' })).status, 405);
assert.equal((await get('/a.wasm', { method: 'HEAD' })).status, 200);
for (const p of ['/../serve-check-secret.txt', '/%2e%2e/serve-check-secret.txt', '/sub/../../serve-check-secret.txt', '/%2e%2e%2fserve-check-secret.txt']) {
  assert.equal(await raw(p), 404, `no path out of the root: ${p}`);
}
server.close();

// Shaping: 1 MB at 20 Mbps = 400 ms, plus the 40 ms first-byte delay.
await writeFile(join(root, 'big.bin'), Buffer.alloc(1_000_000, 3));
const shaped = await startServer({ root, port: 0, gzip: false, throttleMbps: 20, rttMs: 40 });
const t0 = performance.now();
const body = Buffer.from(await (await fetch(new URL('/big.bin', shaped.url))).arrayBuffer());
const ms = performance.now() - t0;
assert.equal(body.length, 1_000_000);
assert.ok(ms > 400 && ms < 700, `1 MB at 20 Mbps + 40 ms took ${ms.toFixed(0)} ms (want ~440)`);
shaped.server.close();

// The shared budget: two 0.5 MB files at once still take ~400 ms in total, not ~200 ms each.
await writeFile(join(root, 'half.bin'), Buffer.alloc(500_000, 4));
const both = await startServer({ root, port: 0, gzip: false, throttleMbps: 20 });
const t1 = performance.now();
await Promise.all([fetch(new URL('/half.bin', both.url)).then((r) => r.arrayBuffer()), fetch(new URL('/half.bin?b', both.url)).then((r) => r.arrayBuffer())]);
const ms2 = performance.now() - t1;
assert.ok(ms2 > 380, `two parallel 0.5 MB took ${ms2.toFixed(0)} ms: the budget must be shared`);
both.server.close();

await rm(root, { recursive: true });
await rm(join(root, '..', 'serve-check-secret.txt')).catch(() => {});
console.log(`serve.mjs: all checks passed (shaped 1 MB in ${ms.toFixed(0)} ms, 2 × 0.5 MB in ${ms2.toFixed(0)} ms)`);
