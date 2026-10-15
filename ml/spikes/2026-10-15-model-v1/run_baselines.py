"""Baselines A0, A, A' (D-017) on the outer validation scheme, frozen before any learned model.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1/run_baselines.py

Reads the feature matrices written by build_features.py (included rows only, D-014 §7).
Partitions are drawn once from the two_view matrix (subjects stratified by mean target) and
applied unchanged to single_view. Writes here: partitions.json, baseline_results.csv
(mean +- SD over 20 repeats only, rule 6), baseline_paired.csv.
"""

from __future__ import annotations

import json
from pathlib import Path

import pandas as pd

from aclscreen import paths
from aclscreen.eval import cv
from aclscreen.model.baselines import BASELINES

HERE = Path(__file__).resolve().parent
VIEWS = ("two_view", "single_view")


def load(view: str) -> pd.DataFrame:
    df = pd.read_parquet(paths.PROCESSED / f"features_v1_{view}.parquet")
    return df[df.included].reset_index(drop=True)


def partitions() -> list[dict[str, int]]:
    tv = load("two_view")
    return cv.repeated_partitions(tv.subject_id, tv.y)


def main() -> None:
    parts = partitions()
    (HERE / "partitions.json").write_text(json.dumps(parts, indent=1))
    results, paired = [], []
    for view in VIEWS:
        per_repeat, _ = cv.evaluate(BASELINES, load(view), parts)
        results.append(cv.summarise(per_repeat).assign(view=view))
        paired += [
            {**cv.paired(per_repeat, a, b), "view": view}
            for a, b in [("A'", "A"), ("A'", "A0"), ("A", "A0")]
        ]
    out = pd.concat(results)
    out.to_csv(HERE / "baseline_results.csv", index=False)
    pd.DataFrame(paired).to_csv(HERE / "baseline_paired.csv", index=False)
    key = ["mae", "rmse", "icc_2_1", "ba_bias", "ge5_kappa"]
    show = out[(out.subset == "all") & out.metric.isin(key)]
    print(
        show.pivot_table(index=["view", "model"], columns="metric", values=["mean", "sd"]).round(3)
    )
    print(pd.DataFrame(paired).round(3))


if __name__ == "__main__":
    main()
