#!/usr/bin/env bash
# Release build for the privacy audit.
#
#   --no-web-resources-cdn  CanvasKit and other engine files are served from
#                           this origin instead of www.gstatic.com (hard rule 1).
#
# Then injects a strict Content-Security-Policy into index.html, so the browser
# itself refuses any request to another origin. object-src allows blob: only:
# printing the report loads the PDF the app just built (an in-memory blob)
# into the browser's PDF viewer, which counts as an embedded object. The CSP is release-only: the
# debug server (flutter run) needs eval and a websocket that a strict policy
# would block.
#
#   OUT=build/web_e2e tool/build_web.sh --dart-define=ACLSCREEN_E2E=true
# builds the end-to-end parity harness's copy (D-027 8): same flags, mode and CSP,
# plus the window.__aclE2E test hook. Without that define the hook is a false
# constant that dart2js removes; this script then checks that it is absent.
set -euo pipefail
cd "$(dirname "$0")/.."

# Pose runtime (D-019 e): the vendored tasks-vision files (copied from web/ by flutter
# build) and the .task model must be exactly the recorded ones, or the build fails.
tool/check_hashes.sh vendor
tool/check_hashes.sh model

OUT=${OUT:-build/web}
# From empty: a file left by an older build would otherwise enter the offline manifest (D-030 3).
rm -rf "${OUT:?}"
flutter build web --release --no-web-resources-cdn --output "$OUT" "$@"

if [[ " $* " != *"ACLSCREEN_E2E=true"* ]] && grep -q '__aclE2E' "$OUT/main.dart.js"; then
  echo "the e2e test hook (__aclE2E) is in a build made without ACLSCREEN_E2E" >&2
  exit 1
fi

CSP="default-src 'self'; \
script-src 'self' 'wasm-unsafe-eval'; \
style-src 'self' 'unsafe-inline'; \
img-src 'self' data: blob:; \
font-src 'self' data: blob:; \
media-src 'self' blob:; \
connect-src 'self' data: blob:; \
worker-src 'self' blob:; \
frame-src 'self' blob:; \
object-src blob:; \
base-uri 'self'; \
form-action 'none'"

python3 - "$CSP" "$OUT" <<'PY'
import sys, pathlib
csp = sys.argv[1]
p = pathlib.Path(sys.argv[2]) / 'index.html'
html = p.read_text()
marker = '<!-- CSP_PLACEHOLDER: tool/build_web.sh injects a strict Content-Security-Policy here in release builds. -->'
assert marker in html, 'CSP placeholder missing from web/index.html'
p.write_text(html.replace(marker, f'<meta http-equiv="Content-Security-Policy" content="{csp}">'))
print(f'CSP injected into {p}')
PY

mkdir -p "$OUT/models"
cp ../models/pose_landmarker_heavy.task "$OUT/models/"

# Offline build (D-030 3, 6), after the CSP so index.html is hashed as served:
# - the service-worker registration, added to the BUILD's flutter_bootstrap.js only: web/ has
#   none, so `flutter run` never registers a worker (no stale cache in dev);
# - asset_manifest.json: every file the app can load with its SHA-256, plus the pattern of the
#   files left out (never loaded by a JS build, or not app files);
# - build.json ({"build": <hash of the file list>}): what the app shows as "Build" (D-030 6).
#   It is itself a manifest file, so the hash shown is the cached build that is running;
# - the manifest inlined into sw.js, so a new build is a new worker.
python3 - "$OUT" <<'PY'
import hashlib, json, pathlib, re, sys
out = pathlib.Path(sys.argv[1])
sha = lambda b: hashlib.sha256(b).hexdigest()

boot = out / 'flutter_bootstrap.js'
boot.write_text(boot.read_text() + """
// Offline cache (D-030 3 and addendum): release builds only (added by tool/build_web.sh).
// Registered after load, so the precache never competes with the app. On a first visit (no
// controller), window.__aclOffline settles once this build's worker has taken the page over,
// refused, or failed to install; the pose stage waits for it, so the model is downloaded once,
// into the cache. A returning visit is already controlled and settles at once.
window.__aclOffline = new Promise((settle) => {
  const sw = navigator.serviceWorker;
  if (!sw) return settle();
  const firstVisit = !sw.controller;
  if (!firstVisit) settle();
  window.addEventListener('load', () => sw.register('sw.js').then((reg) => {
    if (!firstVisit) return;
    const ask = () => {
      const reply = new MessageChannel();
      reply.port1.onmessage = () => settle(); // claimed or refused: go on either way
      reg.active.postMessage({ claim: '__ACL_BUILD__' }, [reply.port2]);
    };
    const w = reg.installing ?? reg.waiting;
    if (reg.active && !w) return ask();
    if (!w) return settle();
    w.addEventListener('statechange', () => {
      if (w.state === 'activated') ask();
      if (w.state === 'redundant') settle();
    });
  }, () => settle()));
});
""")

exclude = (r'\.symbols$|^canvaskit/(skwasm|skwasm_heavy|wimp)\.|^canvaskit/webparagraph/'
           r'|^flutter_service_worker\.js$|^sw\.js$|^asset_manifest\.json$|^\.last_build_id$')
files = {
    p.relative_to(out).as_posix(): sha(p.read_bytes())
    for p in sorted(out.rglob('*'))
    if p.is_file() and not re.search(exclude, p.relative_to(out).as_posix())
}
# The build id covers the bootstrap with its placeholder; the id is then written into it, so the
# page knows its own build for the first-visit hand-off (D-030 addendum).
build = sha(json.dumps(files, sort_keys=True).encode())[:16]
boot.write_text(boot.read_text().replace('__ACL_BUILD__', build))
files['flutter_bootstrap.js'] = sha(boot.read_bytes())
(out / 'build.json').write_text(json.dumps({'build': build}))
files['build.json'] = sha((out / 'build.json').read_bytes())
manifest = {'build': build, 'files': dict(sorted(files.items()))}
(out / 'asset_manifest.json').write_text(json.dumps({**manifest, 'exclude': exclude}, indent=1))

sw = out / 'sw.js'
marker = '/*MANIFEST*/ null'
text = sw.read_text()
assert marker in text, 'manifest placeholder missing from web/sw.js'
sw.write_text(text.replace(marker, json.dumps(manifest, sort_keys=True)))
print(f'manifest: {len(files)} files, build {build}')
PY

tool/check_hashes.sh build "$OUT"
