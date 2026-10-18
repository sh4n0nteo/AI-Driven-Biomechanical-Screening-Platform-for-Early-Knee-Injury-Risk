// Offline cache (D-030 3, 4, 5): the only code in the app that touches Cache Storage.
//
// - install: fetches exactly the files in the build's manifest, checks each SHA-256 and puts
//   it into one cache per build, aclscreen-<build>. Any mismatch fails the install (the cache
//   is deleted) and the old build stays.
// - activate: deletes every other aclscreen-* cache.
// - fetch: answers only same-origin GETs for manifest paths (navigations = index.html), from
//   this build's cache, else from the network WITHOUT caching. Nothing is written to the cache
//   outside install, so a user file, landmark, feature or result can never land in it.
// - No skipWaiting, and no clients.claim on activate: a page is served by the worker it started
//   with, so it never mixes two builds. A new build takes over once every tab is closed.
// - First visit (D-030 addendum): an uncontrolled page of THIS build may ask to be claimed, so
//   its analysis reads the model from this cache instead of downloading it a second time. The
//   worker claims only if the page's build is its own and that page is the only window in
//   scope it doesn't control; otherwise it refuses and the page stays on the network.
//
// tool/build_web.sh replaces the placeholder below with asset_manifest.json; in any other
// build MANIFEST is null, this script throws, and the browser registers nothing.
const MANIFEST = /*MANIFEST*/ null;
const CACHE = `aclscreen-${MANIFEST.build}`;
const base = new URL('./', self.location.href);

// index.html is stored and fetched as the directory URL: static hosts may redirect
// /index.html to /, and a redirected response can't answer a navigation.
const keyOf = (path) => new URL(path === 'index.html' ? './' : path, base).href;
const hex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    try {
      await Promise.all(Object.entries(MANIFEST.files).map(async ([path, sha]) => {
        // Revalidate first (D-030 addendum): what the page already loaded comes back as a 304
        // from the HTTP cache instead of a second download. The hash decides; one full reload
        // on a mismatch (a stale HTTP-cache entry), then the install fails as before.
        let res, body, got;
        for (const mode of ['no-cache', 'reload']) {
          res = await fetch(keyOf(path), { cache: mode });
          if (!res.ok) throw new Error(`${path}: HTTP ${res.status}`);
          body = await res.arrayBuffer();
          got = hex(await crypto.subtle.digest('SHA-256', body));
          if (got === sha) break;
        }
        if (got !== sha) throw new Error(`${path}: SHA-256 ${got}, manifest ${sha}`);
        await cache.put(keyOf(path), new Response(body, { headers: res.headers }));
      }));
    } catch (e) {
      await caches.delete(CACHE);
      throw e;
    }
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const name of await caches.keys()) {
      if (name.startsWith('aclscreen-') && name !== CACHE) await caches.delete(name);
    }
  })());
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET' || !req.url.startsWith(base.href)) return;
  const path = req.mode === 'navigate' ? 'index.html' : new URL(req.url).pathname.slice(base.pathname.length);
  if (!(path in MANIFEST.files)) return;
  event.respondWith((async () => (await (await caches.open(CACHE)).match(keyOf(path))) ?? fetch(req))());
});

// The first-visit hand-off (D-030 addendum). Message {claim: <page build>}; reply {claimed}.
self.addEventListener('message', (event) => {
  if (!event.data || !('claim' in event.data)) return;
  event.waitUntil((async () => {
    const all = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    const mine = new Set((await self.clients.matchAll({ type: 'window' })).map((c) => c.id));
    const uncontrolled = all.filter((c) => !mine.has(c.id));
    const ok = event.data.claim === MANIFEST.build && uncontrolled.length === 1 && uncontrolled[0].id === event.source?.id;
    if (ok) await self.clients.claim();
    event.ports[0]?.postMessage({ claimed: ok });
  })());
});
