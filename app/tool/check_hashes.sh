#!/usr/bin/env bash
# Verifies binaries against their committed SHA-256 tables (D-019 e).
#   check_hashes.sh vendor   web/vendor/tasks-vision/* against web/vendor/VENDOR.md
#   check_hashes.sh model    ../models/pose_landmarker_heavy.task against ../models/MODELS.md
# A table row is "| `path` | ... | `<64 hex>` | ...": the first backticked cell is the
# file, the backticked 64-hex cell is its hash.
set -euo pipefail
cd "$(dirname "$0")/.."

check() { # table base_dir
  local n=0 file want got
  while IFS=$'\t' read -r file want; do
    local path="$2/$file"
    # MODELS.md lists the shipped model as shared/model_v1c_d.json (D-022, D-026): repo-root relative.
    [[ "$file" == shared/* ]] && path="../$file"
    got=$(shasum -a 256 "$path" 2>/dev/null | cut -d' ' -f1) || true
    [[ "$got" == "$want" ]] || { echo "SHA-256 mismatch for $path: got ${got:-missing}, want $want" >&2; exit 1; }
    # The shipped model's .sha256 (what the app's loader checks) must say the same.
    if [[ "$file" == shared/* ]]; then
      local line; line=$(cut -d' ' -f1 "$path.sha256" 2>/dev/null) || true
      [[ "$line" == "$want" ]] || { echo "$path.sha256 says ${line:-missing}, MODELS.md says $want" >&2; exit 1; }
    fi
    n=$((n + 1))
  done < <(sed -nE 's/^\| `([^`]+)` \|.*`([0-9a-f]{64})`.*/\1	\2/p' "$1")
  [[ $n -gt 0 ]] || { echo "no hash rows in $1" >&2; exit 1; }
  echo "$n file(s) match $1"
}

case "${1:-}" in
  vendor) check web/vendor/VENDOR.md web/vendor/tasks-vision ;;
  model) check ../models/MODELS.md ../models ;;
  *) echo "usage: $0 vendor|model" >&2; exit 2 ;;
esac
