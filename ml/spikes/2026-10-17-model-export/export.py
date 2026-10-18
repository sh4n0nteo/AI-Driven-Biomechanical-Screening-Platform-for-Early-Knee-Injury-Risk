"""Fit and export the shipped model (D-022): model D on all browser-CPU two_view included rows.

    cd ml && .venv/bin/python spikes/2026-10-17-model-export/export.py

Writes model_v1b_d.json and its .sha256 into this folder (they were in shared/ until v1c
replaced them, D-026 d), then prints the
models/MODELS.md row. Computes no metric: the fit has seen every row it could be scored on;
its performance is the cross-validated estimate in the v1b READMEs.
"""

from __future__ import annotations

import xgboost as xgb

from aclscreen import paths
from aclscreen.features import matrix as fm
from aclscreen.model import export

HERE = paths.REPO_ROOT / "ml" / "spikes" / "2026-10-17-model-export"
MODEL = HERE / "model_v1b_d.json"
SOURCE = "browser_cpu"  # v1b's training source (D-020); GPU is the default delegate, not retrained
MATRIX = "features_v1b_two_view.parquet"
DICTIONARY = paths.REPO_ROOT / "ml" / "spikes" / "2026-10-15-model-v1" / "feature_dictionary.csv"


def main() -> None:
    import pandas as pd

    df = pd.read_parquet(paths.PROCESSED / MATRIX)
    # The stored matrix is exactly keys + inputs + targets; only the inputs reach the fit.
    if sorted(df.columns) != sorted([*fm.FEATURES, *export.NON_INPUTS]):
        raise AssertionError(f"unexpected columns in {MATRIX}: {list(df.columns)}")
    booster = export.final_fit(df, SOURCE)
    booster.set_attr(model_version="model-v1b-d")  # export.VERSION is the shipped v1c now
    sha = export.save(booster, MODEL)
    doc = export.load_json(MODEL)
    export.check_feature_names(doc, DICTIONARY)
    n = booster.attr("n_training_rows")
    size = MODEL.stat().st_size
    print(f"rows in matrix {len(df)}, included (trained on) {n}")
    print(
        f"| `shared/{MODEL.name}` | app/lib/pipeline/model/ (Dart evaluator + "
        f"TreeSHAP, D-022) | fitted here: `ml/spikes/2026-10-17-model-export/export.py`, xgboost "
        f"{xgb.__version__}, {n} {SOURCE} two_view rows | `{sha}` | {size:,} B | 2026-10-17 |"
    )


if __name__ == "__main__":
    main()
