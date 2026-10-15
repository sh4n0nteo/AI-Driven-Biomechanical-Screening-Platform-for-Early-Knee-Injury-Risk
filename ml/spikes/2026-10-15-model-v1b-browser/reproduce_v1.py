"""Gate before anything new runs (D-020): stored model results reproduce exactly.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1b-browser/reproduce_v1.py
        [--source python|browser_cpu]

Runs v1's own run_models.py with --source (python = model v1, default; browser_cpu = model
v1b) into a temporary folder and requires every output file to be byte-identical to the stored
ones. Exits 1 on any difference. The v1 matrices are checked byte for byte by tests/test_v1b.py.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

V1 = Path(__file__).resolve().parent.parent / "2026-10-15-model-v1"
STORED = {"python": V1, "browser_cpu": Path(__file__).resolve().parent}
FILES = ("results.csv", "paired.csv", "shap_main.csv", "shap_pairs.csv", "shap_items.csv",
         "permutation.json")  # fmt: skip


def reproduce(permutations: int = 200, source: str = "python") -> list[str]:
    """Names of the stored output files that differ (empty = exact reproduction)."""
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(
            [sys.executable, str(V1 / "run_models.py"), "--permutations", str(permutations),
             "--source", source, "--out", tmp],
            check=True, stdout=subprocess.DEVNULL,
        )  # fmt: skip
        files = FILES if permutations == 200 else FILES[:-1]
        ref = STORED[source]
        return [f for f in files if (Path(tmp) / f).read_bytes() != (ref / f).read_bytes()]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--permutations", type=int, default=200)
    ap.add_argument("--source", choices=sorted(STORED), default="python")
    args = ap.parse_args()
    diff = reproduce(args.permutations, args.source)
    if diff:
        sys.exit(f"{args.source}: results do NOT reproduce: {diff} differ. Stop (D-020).")
    print(f"{args.source}: results reproduce exactly:", ", ".join(FILES))


if __name__ == "__main__":
    main()
