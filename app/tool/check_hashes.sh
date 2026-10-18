#!/usr/bin/env bash
# Verifies binaries against their committed SHA-256 tables (D-019 e).
#   check_hashes.sh vendor   web/vendor/tasks-vision/* against web/vendor/VENDOR.md
#   check_hashes.sh model    ../models/pose_landmarker_heavy.task against ../models/MODELS.md
#   check_hashes.sh build [dir]  the offline manifest of a release build (D-030), default build/web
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

# The offline build (D-030 3, 6): every manifest file has its SHA-256; every other built file
# matches the manifest's exclude pattern and no listed one does; the .task has MODELS.md's
# hash; build.json names the build; the build registers the worker; sw.js embeds this manifest.
check_build() { # dir
  python3 - "$1" <<'PY'
import hashlib, json, pathlib, re, sys
out = pathlib.Path(sys.argv[1])
sha = lambda b: hashlib.sha256(b).hexdigest()
m = json.loads((out / 'asset_manifest.json').read_text())
files, exclude = m['files'], m['exclude']
built = {p.relative_to(out).as_posix() for p in out.rglob('*') if p.is_file()}
errors = [f'{f}: SHA-256 mismatch or missing' for f, h in files.items()
          if not (out / f).is_file() or sha((out / f).read_bytes()) != h]
errors += [f'{f}: listed but matches exclude' for f in files if re.search(exclude, f)]
errors += [f'{f}: built but neither listed nor excluded' for f in built - files.keys() if not re.search(exclude, f)]
row = re.search(r'^\| `pose_landmarker_heavy\.task` \|.*`([0-9a-f]{64})`', pathlib.Path('../models/MODELS.md').read_text(), re.M)
if not (row and files.get('models/pose_landmarker_heavy.task') == row[1]):
    errors.append(f'models/pose_landmarker_heavy.task: manifest {files.get("models/pose_landmarker_heavy.task")}, MODELS.md {row and row[1]}')
if json.loads((out / 'build.json').read_text()) != {'build': m['build']}:
    errors.append('build.json does not name this build')
boot = (out / 'flutter_bootstrap.js').read_text()
if "sw.register('sw.js')" not in boot or f"claim: '{m['build']}'" not in boot:
    errors.append('the build has no service-worker registration naming this build')
embedded = json.dumps({'build': m['build'], 'files': files}, sort_keys=True)
if f'const MANIFEST = {embedded};' not in (out / 'sw.js').read_text():
    errors.append('sw.js does not embed asset_manifest.json')
if errors:
    sys.exit('\n'.join(errors))
print(f'{len(files)} manifest file(s) match {out}/asset_manifest.json (build {m["build"]}); .task = MODELS.md')
PY
}

case "${1:-}" in
  vendor) check web/vendor/VENDOR.md web/vendor/tasks-vision ;;
  model) check ../models/MODELS.md ../models ;;
  build) check_build "${2:-build/web}" ;;
  *) echo "usage: $0 vendor|model|build [dir]" >&2; exit 2 ;;
esac
