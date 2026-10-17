"""D-026 d / D-022 a: final fit of model v1c D, exported to THIS spike folder (not shared/).

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/export_v1c.py

Model D's fixed D-017 configuration, fitted once on all included aligned browser-CPU two_view
rows (features_v1c_two_view.parquet). No metric of the fit is computed: its performance is the
cross-validated estimate in this spike's READMEs. Writes model_v1c_d.json (+ .sha256) and
MODELS_row.md here, then the Python reference outputs with the export spike's own
make_reference.main: per-row xgboost raw score, contribs and leaves for every stored v1c row
(gpu, cpu, python) to $ACLSCREEN_DATA_ROOT/processed/model_parity_v1c/ (local only) and the
near-threshold counts to near_threshold.json here. Installing any of it is the app session's.
"""

from __future__ import annotations

import importlib.util
from pathlib import Path

import pandas as pd
import xgboost as xgb

from aclscreen import paths
from aclscreen.features import matrix as fm
from aclscreen.model import export

HERE = Path(__file__).resolve().parent
SOURCE = "browser_cpu_aligned"  # D-026: v1c trains on aligned browser-CPU rows (D-020 source)
MATRIX = "features_v1c_two_view.parquet"
NAME = "model_v1c_d"
VERSION = "model-v1c-d"
MODEL = HERE / f"{NAME}.json"
DICTIONARY = HERE.parent / "2026-10-15-model-v1" / "feature_dictionary.csv"
REFERENCE_SOURCES = {"browser_gpu": "v1c_gpu", "browser_cpu": "v1c", "python": "v1c_python"}


def main() -> None:
    df = pd.read_parquet(paths.PROCESSED / MATRIX)
    if sorted(df.columns) != sorted([*fm.FEATURES, *export.NON_INPUTS]):
        raise AssertionError(f"unexpected columns in {MATRIX}: {list(df.columns)}")
    booster = export.final_fit(df, SOURCE)
    # final_fit stamps the shipped v1b version; ml/src stays unchanged (its goldens pin it).
    booster.set_attr(model_version=VERSION)
    sha = export.save(booster, MODEL)
    export.check_feature_names(export.load_json(MODEL), DICTIONARY)
    n = booster.attr("n_training_rows")
    row = (
        f"| `shared/{MODEL.name}` | app/lib/pipeline/model/ (Dart evaluator + TreeSHAP, D-022) | "
        f"fitted: `ml/spikes/2026-10-18-model-v1c-aligned/export_v1c.py`, xgboost "
        f"{xgb.__version__}, model D (D-017 config) on all {n} `{SOURCE}` two_view included rows "
        f"(`{MATRIX}`, D-026) | `{sha}` | {MODEL.stat().st_size:,} B | 2026-10-18 (fitted) |"
    )
    (HERE / "MODELS_row.md").write_text(
        "Row for `models/MODELS.md`, to add in the app session that copies model_v1c_d.json to "
        "`shared/` (check_hashes resolves `shared/` rows, so it can't be added before):\n\n"
        + row + "\n"
    )  # fmt: skip
    print(f"rows in matrix {len(df)}, included (trained on) {n}\n{row}")

    spec = importlib.util.spec_from_file_location(
        "make_reference", HERE.parent / "2026-10-17-model-export" / "make_reference.py"
    )
    mr = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mr)
    mr.main(MODEL, REFERENCE_SOURCES, "model_parity_v1c", HERE)


if __name__ == "__main__":
    main()
