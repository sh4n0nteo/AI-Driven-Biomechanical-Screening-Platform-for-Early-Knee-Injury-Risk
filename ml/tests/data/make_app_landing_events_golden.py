"""Regenerate ml/tests/data/app_landing_events_golden.json from the REAL Dart
detectLandingEvents.

    cd ml && .venv/bin/python tests/data/make_app_landing_events_golden.py

Copies app/ (without build/) to a scratch folder, drops
ml/tests/dart/landing_events_golden_test.dart and the cases into its test/, runs
`flutter test`, and records the outputs with the SHA-256 of landing_events.dart. app/
itself is never modified.

The cases' inputs are hand-made and live only in the golden file itself (it predates this
script, d6e8993), so they are read from there and written back unchanged; only the Dart
outputs, the hash and the Flutter version are refreshed.
"""

from __future__ import annotations

import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ML = Path(__file__).resolve().parents[2]
REPO = ML.parent
OUT = ML / "tests" / "data" / "app_landing_events_golden.json"
HARNESS = ML / "tests" / "dart" / "landing_events_golden_test.dart"
DART_SOURCE = "app/lib/domain/landing_events.dart"


def main() -> None:
    old = json.loads(OUT.read_text())
    spec = {k: old[k] for k in ("fps", "image_width", "image_height")}
    spec["cases"] = {n: {"input": c["input"]} for n, c in old["cases"].items()}

    tmp = Path(os.environ.get("CLAUDE_JOB_DIR", tempfile.gettempdir())) / "events_golden_app"
    shutil.rmtree(tmp, ignore_errors=True)
    shutil.copytree(REPO / "app", tmp, ignore=shutil.ignore_patterns("build", ".dart_tool"))
    shutil.copy(HARNESS, tmp / "test" / HARNESS.name)
    (tmp / "test" / "landing_events_golden_cases.json").write_text(json.dumps(spec))
    subprocess.run(["flutter", "test", f"test/{HARNESS.name}"], cwd=tmp, check=True)
    dart = json.loads((tmp / "test" / "landing_events_golden_out.json").read_text())
    version = subprocess.run(["flutter", "--version"], capture_output=True, text=True).stdout

    golden = {
        "$comment": old["$comment"],
        "dart_source": DART_SOURCE,
        "dart_source_sha256": hashlib.sha256((REPO / DART_SOURCE).read_bytes()).hexdigest(),
        "flutter": version.splitlines()[0],
        **spec,
        "cases": {
            n: {"input": c["input"], "dart_output": dart[n]} for n, c in old["cases"].items()
        },
    }
    # Same layout as the original file (indent 1, ASCII, no trailing newline).
    OUT.write_text(json.dumps(golden, indent=1))
    print(f"{len(golden['cases'])} cases -> {OUT}")


if __name__ == "__main__":
    main()
