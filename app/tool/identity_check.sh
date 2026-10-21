#!/usr/bin/env bash
# D-032 identity check: two-view pose one clip at a time against both clips at once, in the
# same code. The two builds differ only in --dart-define=ACLSCREEN_SEQUENTIAL_POSE=true. Each
# runs every trial on CPU through the real UI (tool/e2e_parity.mjs --dump), then
# tool/compare_dumps.mjs requires every result, landmarks included, to be byte-identical.
#
# Unattended, from app/ (about 1.5 h for the 54 trials):
#   caffeinate -dims tool/identity_check.sh 2>&1 | tee ~/d032_identity.log
# Dry run on generated clip pairs (<dir>/<name>/frontal.mp4 + lateral.mp4), no dataset:
#   SYNTHETIC=/path/to/pairs OUT_DIR=/tmp/idcheck tool/identity_check.sh
#
# Pass: the last line reads "N / N trials byte-identical -> PASS" (N = 54 for the trials).
# e2e_parity.mjs's own MISMATCH lines are expected with --delegate cpu: after pose it compares
# against GPU-built references (D-032). Only compare_dumps decides this check.
set -euo pipefail
cd "$(dirname "$0")/.."

export PLAYWRIGHT_MODULE=${PLAYWRIGHT_MODULE:-$HOME/node_modules/playwright/index.mjs}
OUT_DIR=${OUT_DIR:-$HOME/d032_identity}
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"
source=()
if [ -n "${SYNTHETIC:-}" ]; then source=(--synthetic "$SYNTHETIC"); fi

for mode in seq par; do
  flags=(--dart-define=ACLSCREEN_E2E=true)
  if [ "$mode" = seq ]; then flags+=(--dart-define=ACLSCREEN_SEQUENTIAL_POSE=true); fi
  echo "== $(date '+%F %T') build: $mode"
  OUT=build/web_e2e tool/build_web.sh "${flags[@]}"
  echo "== $(date '+%F %T') run: $mode"
  # ${source[@]+...}: an empty array is "unbound" under set -u in macOS's bash 3.2.
  node tool/e2e_parity.mjs --delegate cpu ${source[@]+"${source[@]}"} \
    --dump "$OUT_DIR/dump_$mode" --out "$OUT_DIR/run_$mode.json"
done

echo "== $(date '+%F %T') compare: sequential vs parallel"
node tool/compare_dumps.mjs "$OUT_DIR/dump_seq" "$OUT_DIR/dump_par"
