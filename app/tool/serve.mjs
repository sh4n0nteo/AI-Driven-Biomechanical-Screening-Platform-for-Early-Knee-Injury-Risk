// The app's static host (D-030 1): serves a release build, nothing else. Node built-ins only.
//
//   node tool/serve.mjs                                   # build/web on http://127.0.0.1:8080
//   node tool/serve.mjs --https --cert c.pem --key k.pem  # LAN (iPhone), see the D-030 spike README
//   node tool/serve.mjs --throttle-mbps 20 --rtt-ms 40    # measurement only (D-030 8)
//
// - GET / HEAD of files inside the root only; anything else is 404 (405 for other methods).
//   Paths can never leave the root. No other routes, no backend.
// - MIME types: .wasm application/wasm, .js/.mjs text/javascript, .json application/json,
//   the .task model application/octet-stream.
// - The CSP of the build's index.html <meta> is also sent as a header (it then reaches workers).
// - gzip only (CP1 Table 3.17 says "gzipped"), when the request accepts it and the file is
//   compressible; compressed once per file version and kept in memory.
// - Cache-Control: no-cache and a strong ETag (the SHA-256, "-gz" for gzip) on every response:
//   the browser revalidates (304 when unchanged), and offline use is the
//   service worker's job (web/sw.js), not the HTTP cache's.
// - Binds 127.0.0.1 (a secure context, no certificate). Only --https binds the LAN (0.0.0.0).
// - --throttle-mbps / --rtt-ms: server-side bandwidth shaping, NOT full network emulation. All
//   responses share one bandwidth budget (like one access link), and each response's first byte
//   waits rtt-ms. Applies identically to every browser and to the service worker's precache.
//
// Self-check: node tool/serve_check.mjs
import { readFile, stat } from 'node:fs/promises';
import { readFileSync } from 'node:fs';
import { createServer as createHttp } from 'node:http';
import { createServer as createHttps } from 'node:https';
import { networkInterfaces } from 'node:os';
import { extname, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { gzipSync } from 'node:zlib';
import { createHash } from 'node:crypto';

export const TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript',
  '.json': 'application/json', '.wasm': 'application/wasm', '.task': 'application/octet-stream',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.png': 'image/png', '.md': 'text/markdown; charset=utf-8',
  '.bin': 'application/octet-stream', '.frag': 'application/octet-stream', '.mp4': 'video/mp4',
};
// Already compressed, or (the .task) incompressible: sent as is.
const STORED = new Set(['.task', '.png', '.jpg', '.webp', '.mp4', '.ico']);

/// The bandwidth budget shared by every response of one server (null = unthrottled).
export function shaper(mbps, rttMs = 0) {
  if (!mbps) return { rttMs, send: async (res, buf) => res.end(buf) };
  const bytesPerMs = (mbps * 1e6) / 8 / 1000;
  let nextFree = 0;
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  return {
    rttMs,
    async send(res, buf) {
      for (let at = 0; at < buf.length && !res.destroyed; at += 16384) {
        const chunk = buf.subarray(at, at + 16384);
        const start = Math.max(performance.now(), nextFree);
        nextFree = start + chunk.length / bytesPerMs;
        await sleep(nextFree - performance.now());
        res.write(chunk);
      }
      res.end();
    },
  };
}

/// The request handler. `root`: the build directory. Options: gzip (default true),
/// throttleMbps, rttMs.
export function createHandler({ root, gzip = true, throttleMbps = 0, rttMs = 0 }) {
  root = resolve(root);
  const csp = readFileSync(resolve(root, 'index.html'), 'utf8').match(/http-equiv="Content-Security-Policy" content="([^"]+)"/)?.[1];
  const versions = new Map(); // path -> {mtimeMs, raw, sha, gz}
  const net = shaper(throttleMbps, rttMs);
  return async (req, res) => {
    if (req.method !== 'GET' && req.method !== 'HEAD') return res.writeHead(405, { allow: 'GET, HEAD' }).end();
    let path;
    try {
      path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    } catch {
      return res.writeHead(400).end();
    }
    let file = resolve(root, `.${path}`);
    if (file !== root && !file.startsWith(root + sep)) return res.writeHead(404).end();
    let info = await stat(file).catch(() => null);
    if (info?.isDirectory()) {
      file = resolve(file, 'index.html');
      info = await stat(file).catch(() => null);
    }
    if (!info?.isFile()) return res.writeHead(404).end();

    const ext = extname(file);
    const headers = { 'content-type': TYPES[ext] ?? 'application/octet-stream', 'cache-control': 'no-cache', vary: 'accept-encoding' };
    if (csp) headers['content-security-policy'] = csp;
    let hit = versions.get(file);
    if (hit?.mtimeMs !== info.mtimeMs) {
      const raw = await readFile(file);
      versions.set(file, (hit = { mtimeMs: info.mtimeMs, raw, sha: createHash('sha256').update(raw).digest('hex') }));
    }
    let body = hit.raw;
    let etag = `"${hit.sha}"`;
    if (gzip && !STORED.has(ext) && /\bgzip\b/.test(req.headers['accept-encoding'] ?? '')) {
      hit.gz ??= gzipSync(hit.raw, { level: 9 });
      body = hit.gz;
      etag = `"${hit.sha}-gz"`;
      headers['content-encoding'] = 'gzip';
    }
    // Strong ETag per representation (D-030 addendum): the worker's install revalidates what the
    // page already loaded and gets a 304 instead of the whole file again.
    headers.etag = etag;
    if (net.rttMs) await new Promise((r) => setTimeout(r, net.rttMs));
    if ((req.headers['if-none-match'] ?? '').split(/\s*,\s*/).includes(etag)) return res.writeHead(304, headers).end();
    headers['content-length'] = body.length;
    res.writeHead(200, headers);
    if (req.method === 'HEAD') return res.end();
    await net.send(res, body);
  };
}

/// Starts a server. Returns {server, url}.
export async function startServer({ root, port = 8080, host, https, cert, key, ...opts }) {
  const handler = createHandler({ root, ...opts });
  const server = https ? createHttps({ cert: readFileSync(cert), key: readFileSync(key) }, handler) : createHttp(handler);
  host ??= https ? '0.0.0.0' : '127.0.0.1';
  await new Promise((r, j) => server.once('error', j).listen(port, host, r));
  const shown = host === '0.0.0.0' ? 'localhost' : host;
  return { server, url: `${https ? 'https' : 'http'}://${shown}:${server.address().port}/` };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { values: o } = parseArgs({
    options: {
      root: { type: 'string', default: fileURLToPath(new URL('../build/web/', import.meta.url)) },
      port: { type: 'string', default: '8080' },
      host: { type: 'string' },
      https: { type: 'boolean', default: false },
      cert: { type: 'string' },
      key: { type: 'string' },
      'throttle-mbps': { type: 'string', default: '0' },
      'rtt-ms': { type: 'string', default: '0' },
      'no-gzip': { type: 'boolean', default: false },
    },
  });
  if (o.https && !(o.cert && o.key)) throw new Error('--https needs --cert and --key (mkcert, see the D-030 spike README)');
  const { url } = await startServer({
    root: o.root, port: Number(o.port), host: o.host, https: o.https, cert: o.cert, key: o.key,
    gzip: !o['no-gzip'], throttleMbps: Number(o['throttle-mbps']), rttMs: Number(o['rtt-ms']),
  });
  console.log(`serving ${resolve(o.root)} at ${url}`);
  if (o.https) {
    for (const nets of Object.values(networkInterfaces())) {
      for (const n of nets ?? []) if (n.family === 'IPv4' && !n.internal) console.log(`  LAN: https://${n.address}:${o.port}/`);
    }
  }
  if (Number(o['throttle-mbps'])) console.log(`  shaping: ${o['throttle-mbps']} Mbps shared, ${o['rtt-ms']} ms first-byte delay (not full network emulation)`);
}
