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
# From empty: a file left by an older build would otherwise enter the offline manifest (D-028 3).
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

# Offline build (D-028 2, 3), after the CSP so index.html is hashed as served:
# - the .task in parts under 20 MiB (the static host refuses files over 25 MiB), with
#   <model>.parts.json naming them and the whole file's SHA-256 (checked against MODELS.md above);
# - asset_manifest.json: every file the app can load with its SHA-256, plus the pattern of the
#   files left out (never loaded by a JS build, or not app files). Inlined into sw.js, so a new
#   build is a new worker;
# - _headers (Cloudflare Pages): the same CSP as a response header, which also reaches workers.
python3 - "$OUT" "$CSP" <<'PY'
import hashlib, json, pathlib, re, sys
out, csp = pathlib.Path(sys.argv[1]), sys.argv[2]
sha = lambda b: hashlib.sha256(b).hexdigest()

task = pathlib.Path('../models/pose_landmarker_heavy.task').read_bytes()
size = 20 * 2**20
(out / 'models').mkdir(exist_ok=True)
parts = []
for i in range(0, len(task), size):
    name = f'pose_landmarker_heavy.task.{i // size}'
    (out / 'models' / name).write_bytes(task[i:i + size])
    parts.append(name)
(out / 'models/pose_landmarker_heavy.task.parts.json').write_text(json.dumps({'sha256': sha(task), 'parts': parts}))

exclude = (r'\.symbols$|^canvaskit/(skwasm|skwasm_heavy|wimp)\.|^canvaskit/webparagraph/'
           r'|^flutter_service_worker\.js$|^sw\.js$|^asset_manifest\.json$|^_headers$|^\.last_build_id$')
files = {
    p.relative_to(out).as_posix(): sha(p.read_bytes())
    for p in sorted(out.rglob('*'))
    if p.is_file() and not re.search(exclude, p.relative_to(out).as_posix())
}
build = sha(json.dumps(files, sort_keys=True).encode())[:16]
manifest = {'build': build, 'files': files}
(out / 'asset_manifest.json').write_text(json.dumps({**manifest, 'exclude': exclude}, indent=1))

sw = out / 'sw.js'
marker = '/*MANIFEST*/ null'
text = sw.read_text()
assert marker in text, 'manifest placeholder missing from web/sw.js'
sw.write_text(text.replace(marker, json.dumps(manifest, sort_keys=True)))

(out / '_headers').write_text(f'/*\n  Content-Security-Policy: {csp}\n')
print(f'manifest: {len(files)} files, build {build}')
PY

tool/check_hashes.sh build "$OUT"
