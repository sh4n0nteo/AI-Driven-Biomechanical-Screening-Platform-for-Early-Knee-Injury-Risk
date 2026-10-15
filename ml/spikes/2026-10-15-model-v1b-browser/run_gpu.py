"""D-020 addendum (pre-registered 2026-10-16): what running the app's pose on the GPU delegate
costs model v1b.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1b-browser/run_gpu.py

v1b's models exactly as trained (on browser-CPU features of the training subjects), evaluated
on GPU-landmark features of the test subjects, same 20 partitions, same code
(run_mismatch.evaluate_cross). Primary rows: the browser-CPU included set (two_view). No
retraining, no config change. Writes gpu/gpu_results.csv, gpu/gpu_paired.csv, gpu/gpu.json.

Rule (fixed in the addendum): GPU becomes the default only if D's unrounded mean MAE on GPU
features is <= 1.07 + 0.06 = 1.13 AND D beats A0 in >= 15 of 20 repeats.
"""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import pandas as pd

from aclscreen.eval import cv
from aclscreen.features.matrix import ITEMS

HERE = Path(__file__).resolve().parent
OUT = HERE / "gpu"
V1 = HERE.parent / "2026-10-15-model-v1"
MODELS = ("A0", "A", "A'", "D")
MAE_MAX = 1.07 + 0.06  # v1b's reported MAE + one resampling SD (addendum)
MIN_WINS = 15


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main() -> None:
    rm = _module(V1 / "run_models.py", "run_models_v1")
    mm = _module(HERE / "run_mismatch.py", "run_mismatch")
    partitions = json.loads((V1 / "partitions.json").read_text())
    # Rule models (two_view, A0 and D) plus descriptive ones for a complete eval JSON:
    # C and E (the "C, D, E" read-out) and single view. The rule uses two_view D vs A0 only.
    views = {
        "two_view": {k: rm.TWO_VIEW[k] for k in ("A0", "A", "A'", "C", "D", "E")},
        "single_view": {k: rm.SINGLE_VIEW[k] for k in ("A0", "A", "A'", "C", "D")},
    }
    rows, paired = [], []
    for view, models in views.items():
        cpu = rm.load(view, "browser_cpu")  # included rows: training and reference rows
        gpu_all = pd.read_parquet(rm.paths.PROCESSED / f"features_v1b_gpu_{view}.parquet")
        keys = list(zip(cpu.subject_id, cpu.trial_id, strict=True))
        gpu = gpu_all.set_index(["subject_id", "trial_id"]).loc[keys].reset_index()
        gpu = gpu[cpu.columns]  # same rows, same order as the CPU evaluation
        for name, test in (("cpu", cpu), ("gpu", gpu)):
            per_repeat = mm.evaluate_cross(models, cpu, test, partitions)
            rows.append(cv.summarise(per_repeat).assign(features=name, view=view))
            paired += [
                {**cv.paired(per_repeat, a, b), "features": name, "view": view}
                for a, b in (("D", "A0"), ("D", "A'"))
            ]
        if view == "two_view":
            n_rows = len(cpu)
    res = pd.concat(rows)
    pair = pd.DataFrame(paired)
    OUT.mkdir(exist_ok=True)
    res.to_csv(OUT / "gpu_results.csv", index=False)
    pair.to_csv(OUT / "gpu_paired.csv", index=False)

    # Inclusion and checklist items, GPU vs CPU landmarks (both through baseline_scores()).
    bc = pd.read_csv(HERE / "baseline_scores_browser_cpu.csv")
    bg = pd.read_csv(OUT / "baseline_scores_browser_gpu.csv")
    m = bc.merge(bg, on=["subject", "trial", "config"], suffixes=("_cpu", "_gpu"))
    changes = {}
    for cfg in ("two_view", "single_view_primary"):
        c = m[m.config == cfg]
        flips = (
            c[[f"item{n}_cpu" for n in ITEMS]].to_numpy()
            != c[[f"item{n}_gpu" for n in ITEMS]].to_numpy()
        )
        both_nan = (
            c[[f"item{n}_cpu" for n in ITEMS]].isna().to_numpy()
            & c[[f"item{n}_gpu" for n in ITEMS]].isna().to_numpy()
        )
        flips &= ~both_nan
        changes[cfg] = {
            "inclusion_changed": c[c.included_cpu != c.included_gpu][
                ["subject", "trial", "inclusion_reason_cpu", "inclusion_reason_gpu"]
            ].values.tolist(),
            "trials_with_item_changes": int(flips.any(axis=1).sum()),
            "item_changes": {
                int(n): int(flips[:, i].sum()) for i, n in enumerate(ITEMS) if flips[:, i].any()
            },
            "total_changed": int((c.total_cpu != c.total_gpu).sum()),
            "trials": len(c),
        }

    def mean(feat, model, metric, view="two_view"):
        r = res[
            (res.features == feat)
            & (res.model == model)
            & (res.subset == "all")
            & (res.view == view)
        ]
        return r[r.metric == metric].iloc[0][["mean", "sd"]].astype(float).to_dict()

    tv = pair[pair.view == "two_view"]
    d_vs_a0 = tv[(tv.features == "gpu") & (tv.a == "D") & (tv.b == "A0")].iloc[0]
    gpu_mae = mean("gpu", "D", "mae")["mean"]
    wins = round(d_vs_a0.a_wins_share * d_vs_a0.n_repeats)
    rule = {
        "mae_gpu_unrounded": gpu_mae,
        "mae_max": MAE_MAX,
        "condition_1_mae": gpu_mae <= MAE_MAX,
        "d_beats_a0_wins": wins,
        "condition_2_wins": wins >= MIN_WINS,
    }
    rule["gpu_becomes_default"] = rule["condition_1_mae"] and rule["condition_2_wins"]
    summary = {"rows": n_rows, "rule": rule, "changes": changes}
    for feat in ("cpu", "gpu"):
        summary[feat] = {
            mdl: {k: mean(feat, mdl, k) for k in ("mae", "icc_2_1", "ba_bias", "ba_lo", "ba_hi")}
            for mdl in MODELS
        }
    (OUT / "gpu.json").write_text(json.dumps(summary, indent=1, default=str))
    print(json.dumps(summary, indent=1, default=str))
    print(pair.round(3).to_string())


if __name__ == "__main__":
    main()
