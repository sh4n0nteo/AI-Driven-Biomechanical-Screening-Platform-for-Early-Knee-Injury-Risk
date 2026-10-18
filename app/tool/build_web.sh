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
flutter build web --release --no-web-resources-cdn --output "$OUT" "$@"

if [[ " $* " != *"ACLSCREEN_E2E=true"* ]] && grep -q '__aclE2E' "$OUT/main.dart.js"; then
  echo "the e2e test hook (__aclE2E) is in a build made without ACLSCREEN_E2E" >&2
  exit 1
fi

mkdir -p "$OUT/models"
cp ../models/pose_landmarker_heavy.task "$OUT/models/"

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
