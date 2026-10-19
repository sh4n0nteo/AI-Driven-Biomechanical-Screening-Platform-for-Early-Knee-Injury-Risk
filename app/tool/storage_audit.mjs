// The storage rule (D-030 5), shared by network_audit.mjs, e2e_parity.mjs and load_offline.mjs.
//
// Cache Storage may hold only the current build's cache, aclscreen-<build>, and every entry in
// it must be a manifest path whose body has the manifest SHA-256. A subset is fine (the worker
// may still be installing; it puts a file only after checking it). Nothing in IndexedDB,
// localStorage, sessionStorage, OPFS or cookies. Anything else, such as a user file, landmark,
// feature or result, is a failure.
import { readFileSync } from 'node:fs';

export const readManifest = (dir) => JSON.parse(readFileSync(`${dir}/asset_manifest.json`, 'utf8'));

/// Runs in the page (Playwright page.evaluate, or a WebDriver async script body): what the
/// origin has stored, with every cache entry hashed in the page itself.
export async function collectStorage() {
  const hex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
  const base = new URL('./', location.href).href;
  const cachesFound = [];
  for (const name of await caches.keys()) {
    const cache = await caches.open(name);
    const entries = [];
    for (const req of await cache.keys()) {
      const body = await (await cache.match(req)).arrayBuffer();
      const path = req.url.startsWith(base) ? req.url.slice(base.length) || 'index.html' : req.url;
      entries.push([path, hex(await crypto.subtle.digest('SHA-256', body))]);
    }
    cachesFound.push({ name, entries });
  }
  let opfs = 0;
  try {
    for await (const _ of (await navigator.storage.getDirectory()).keys()) opfs++;
  } catch { opfs = -1; } // no OPFS in this browser or context: nothing can be in it
  return {
    caches: cachesFound,
    indexedDB: indexedDB.databases ? (await indexedDB.databases()).length : -1,
    localStorage: localStorage.length,
    sessionStorage: sessionStorage.length,
    opfs,
    cookies: document.cookie.length,
  };
}

/// Judges what collectStorage found against the manifest. Returns {ok, summary, problems}.
export function judgeStorage(s, manifest) {
  const problems = [];
  for (const k of ['indexedDB', 'localStorage', 'sessionStorage', 'opfs', 'cookies']) {
    if (s[k] > 0) problems.push(`${k}: ${s[k]}`);
  }
  const want = `aclscreen-${manifest.build}`;
  let cached = 0;
  for (const c of s.caches) {
    if (c.name !== want) {
      problems.push(`cache ${c.name} (only ${want} is allowed)`);
      continue;
    }
    for (const [path, sha] of c.entries) {
      if (!(path in manifest.files)) problems.push(`cache entry not in the manifest: ${path}`);
      else if (manifest.files[path] !== sha) problems.push(`cache entry with another SHA-256: ${path}`);
      else cached++;
    }
  }
  const total = Object.keys(manifest.files).length;
  const summary = `cache ${cached}/${total} manifest files${cached === total ? ' (offline-ready)' : ''}; ` +
    `IndexedDB ${s.indexedDB}, localStorage ${s.localStorage}, sessionStorage ${s.sessionStorage}, ` +
    `OPFS ${s.opfs}, cookies ${s.cookies}`;
  return { ok: problems.length === 0, summary, problems, cached, total };
}

/// The path of a same-origin URL relative to the app's base, as the manifest names it.
export const manifestPath = (url, base) => {
  const u = new URL(url);
  return u.href.startsWith(base) ? decodeURIComponent(u.pathname.slice(new URL(base).pathname.length)) || 'index.html' : null;
};
