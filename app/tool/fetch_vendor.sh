#!/usr/bin/env bash
# Fetches the pinned @mediapipe/tasks-vision into web/vendor/ (gitignored), D-019 e).
#
# Version 1.1.0 = the Python mediapipe 1.1.0 in ml/uv.lock (same GitHub release v1.1.0).
# The tarball's npm integrity hash is checked before anything is extracted; the copied
# files must then match the SHA-256 values in web/vendor/VENDOR.md, which
# tool/build_web.sh checks again on every build.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=1.1.0
URL="https://registry.npmjs.org/@mediapipe/tasks-vision/-/tasks-vision-$VERSION.tgz"
INTEGRITY='sha512-ZJqh0wMKOINorfSffvDAxzyO1//c+FiG3IkzOdNDnLqvBB3DbMfj0bB/tys2SNf9S914sgoIbIpF4HTOi336cg=='
FILES=(vision_bundle.mjs wasm/vision_wasm_module_internal.js wasm/vision_wasm_module_internal.wasm)
DEST=web/vendor/tasks-vision

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL "$URL" -o "$tmp/pkg.tgz"
got="sha512-$(openssl dgst -sha512 -binary "$tmp/pkg.tgz" | base64 | tr -d '\n')"
[[ "$got" == "$INTEGRITY" ]] || { echo "integrity mismatch: $got" >&2; exit 1; }

tar xzf "$tmp/pkg.tgz" -C "$tmp"
rm -rf "$DEST"
for f in "${FILES[@]}"; do
  mkdir -p "$DEST/$(dirname "$f")"
  cp "$tmp/package/$f" "$DEST/$f"
done
tool/check_hashes.sh vendor
echo "tasks-vision $VERSION vendored into $DEST"
