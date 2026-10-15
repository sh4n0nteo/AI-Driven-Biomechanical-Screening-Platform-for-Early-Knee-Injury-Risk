"""Gate before anything new runs (D-020): model v1's frozen results reproduce exactly.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1b-browser/reproduce_v1.py [--permutations 200]

Runs v1's own run_models.py (default source: the Python-landmark matrices) into a temporary
folder and requires every output file to be byte-identical to the stored v1 files. Exits 1 on
any difference. The matrices themselves are checked byte for byte by tests/test_v1b.py.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

V1 = Path(__file__).resolve().parent.parent / "2026-10-15-model-v1"
FILES = ("results.csv", "paired.csv", "shap_main.csv", "shap_pairs.csv", "shap_items.csv",
         "permutation.json")  # fmt: skip


def reproduce(permutations: int = 200) -> list[str]:
    """Names of the v1 output files that differ (empty = exact reproduction)."""
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(
            [sys.executable, str(V1 / "run_models.py"), "--permutations", str(permutations),
             "--out", tmp],
            check=True, stdout=subprocess.DEVNULL,
        )  # fmt: skip
        files = FILES if permutations == 200 else FILES[:-1]
        return [f for f in files if (Path(tmp) / f).read_bytes() != (V1 / f).read_bytes()]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--permutations", type=int, default=200)
    diff = reproduce(ap.parse_args().permutations)
    if diff:
        sys.exit(f"Model v1 does NOT reproduce: {diff} differ. Stop (D-020).")
    print("Model v1 reproduces exactly:", ", ".join(FILES))


if __name__ == "__main__":
    main()
