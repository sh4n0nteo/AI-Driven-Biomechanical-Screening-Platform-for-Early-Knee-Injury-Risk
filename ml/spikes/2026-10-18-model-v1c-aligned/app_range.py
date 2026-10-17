"""D-018 states the app would show with v1c's limits (as the v1b READMEs reported).

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/app_range.py

Out-of-fold estimates of v1c D (20 repeats, same partitions, same models as the evaluations):
CPU features of the full CPU-included set, and GPU features of the GPU rows (CPU-included ∩
GPU-resolved). With each delegate's limits rounded to 2 decimals as the app shows them, the
mocap-rule LESS value lies in [estimate - upper, estimate - lower]; vs the cut-off (5):
below if estimate - lower < 5, above if estimate - upper >= 5, else inconclusive.
Writes app_range.json.
"""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen.config import LESS
from aclscreen.eval import cv

HERE = Path(__file__).resolve().parent
V1 = HERE.parent / "2026-10-15-model-v1"


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def oof(model, train, test, partitions) -> np.ndarray:
    """repeats x rows of clipped out-of-fold estimates (evaluate_cross's fold loop)."""
    out = []
    for part in partitions:
        pred = np.full(len(test), np.nan)
        for f in sorted(set(part.values())):
            tr = np.flatnonzero([part[s] != f for s in train.subject_id])
            te = np.flatnonzero([part[s] == f for s in test.subject_id])
            pred[te] = model(train.iloc[tr], test.iloc[te])
        assert not np.isnan(pred).any()
        out.append(np.clip(pred, *cv.CLIP))
    return np.vstack(out)


def states(est: np.ndarray, lo: float, hi: float) -> dict:
    c = LESS.cutoff
    below = est - lo < c
    above = est - hi >= c
    return {"limits": [lo, hi], "below_if_estimate_lt": round(c + lo, 2),
            "above_if_estimate_ge": round(c + hi, 2), "n": int(est.size),
            "min": float(est.min()), "max": float(est.max()),
            "below": int(below.sum()), "above": int(above.sum()),
            "inconclusive": int((~below & ~above).sum())}  # fmt: skip


def main() -> None:
    rm = _module(V1 / "run_models.py", "run_models_v1")
    gv = _module(HERE / "run_gpu_v1c.py", "run_gpu_v1c")
    partitions = json.loads((V1 / "partitions.json").read_text())
    cpu_all, inter, _ = gv.row_sets(rm)
    gpu_all = pd.read_parquet(rm.paths.PROCESSED / "features_v1c_gpu_two_view.parquet")
    keys = list(zip(inter.subject_id, inter.trial_id, strict=True))
    gpu = gpu_all.set_index(["subject_id", "trial_id"]).loc[keys].reset_index()[inter.columns]
    d = rm.TWO_VIEW["D"]

    res = pd.read_csv(HERE / "results.csv")
    gres = pd.read_csv(HERE / "gpu" / "gpu_results.csv")

    def lim(r):
        r = r[(r.model == "D") & (r.subset == "all") & (r.view == "two_view")].set_index("metric")[
            "mean"
        ]
        return round(r["ba_lo"], 2), round(r["ba_hi"], 2)

    out = {
        "cpu_full_set": states(oof(d, cpu_all, cpu_all, partitions), *lim(res)),
        "gpu_rows": states(oof(d, cpu_all, gpu, partitions), *lim(gres[gres.features == "gpu"])),
    }
    (HERE / "app_range.json").write_text(json.dumps(out, indent=1))
    print(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
