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
set -euo pipefail
cd "$(dirname "$0")/.."

# Pose runtime (D-019 e): the vendored tasks-vision files (copied from web/ by flutter
# build) and the .task model must be exactly the recorded ones, or the build fails.
tool/check_hashes.sh vendor
tool/check_hashes.sh model

flutter build web --release --no-web-resources-cdn "$@"

mkdir -p build/web/models
cp ../models/pose_landmarker_heavy.task build/web/models/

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

python3 - "$CSP" <<'PY'
import sys, pathlib
csp = sys.argv[1]
p = pathlib.Path('build/web/index.html')
html = p.read_text()
marker = '<!-- CSP_PLACEHOLDER: tool/build_web.sh injects a strict Content-Security-Policy here in release builds. -->'
assert marker in html, 'CSP placeholder missing from web/index.html'
p.write_text(html.replace(marker, f'<meta http-equiv="Content-Security-Policy" content="{csp}">'))
print('CSP injected into build/web/index.html')
PY
