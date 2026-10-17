"""D-026 c: v1c's GPU evaluation and the re-applied delegate rule (D-020 addendum method).

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/run_gpu_v1c.py --cpu-only
    (commit gpu/thresholds.json in the D-026 addendum, then)
    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/run_gpu_v1c.py

v1c's models exactly as trained (on the aligned browser-CPU features of the training subjects),
evaluated on the test subjects' rows, same 20 partitions, same cross-source loop
(run_mismatch.evaluate_cross). Rows: the v1c CPU-included set restricted to trials whose GPU
sync resolves (CPU-included ∩ GPU-resolved), i.e. what the app on the GPU delegate scores.

--cpu-only: the rule's CPU reference on those rows (CPU features), the thresholds
round(mean MAE, 2) + round(SD, 2) and >= 15 / 20 wins, and the list of trials that differ
between the CPU-included set and the intersection. Reads no GPU feature. Writes
gpu/thresholds.json, gpu/cpu_reference_results.csv.
Default: requires gpu/thresholds.json; evaluates the same rows on GPU features (and CPU again,
which must equal the reference), applies the rule, and writes gpu/gpu_results.csv,
gpu/gpu_paired.csv, gpu/gpu.json. Single view is evaluated the same way for a complete eval JSON
(its matrices equal v1b's; asserted).
"""

from __future__ import annotations

import argparse
import importlib.util
import json
from pathlib import Path

import pandas as pd

from aclscreen.eval import cv
from aclscreen.features.matrix import ITEMS

HERE = Path(__file__).resolve().parent
OUT = HERE / "gpu"
SPIKES = HERE.parent
V1 = SPIKES / "2026-10-15-model-v1"
V1B = SPIKES / "2026-10-15-model-v1b-browser"
CPU, GPU = "browser_cpu_aligned", "browser_gpu_aligned"
MIN_WINS = 15


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def gpu_resolved() -> set[tuple[str, str]]:
    lags = pd.read_csv(HERE / "sync_lags.csv")
    g = lags[(lags.source == "browser_gpu") & lags.resolved]
    return {tuple(t.split("_", 1)) for t in g.trial}


def row_sets(rm) -> tuple[pd.DataFrame, pd.DataFrame, list]:
    """(CPU-included two_view rows, intersection rows, every trial that differs and why)."""
    cpu = rm.load("two_view", CPU)
    ok = gpu_resolved()
    keep = [k in ok for k in zip(cpu.subject_id, cpu.trial_id, strict=True)]
    lags = pd.read_csv(HERE / "sync_lags.csv", dtype={"lag": "Int64"}).set_index(
        ["trial", "source"]
    )
    diff = []
    for s, t in zip(
        cpu.subject_id[[not k for k in keep]], cpu.trial_id[[not k for k in keep]], strict=True
    ):
        r = lags.loc[(f"{s}_{t}", "browser_gpu")]
        diff.append({"trial": f"{s}_{t}", "cpu": f"included, lag {lags.loc[(f'{s}_{t}', 'browser_cpu')].lag}",
                     "gpu": f"sync unresolved: {r.reason}"})  # fmt: skip
    return cpu, cpu[keep].reset_index(drop=True), diff


def mean(res, feat, model, metric, view="two_view") -> dict:
    r = res[
        (res.features == feat) & (res.model == model) & (res.subset == "all") & (res.view == view)
    ]
    return r[r.metric == metric].iloc[0][["mean", "sd"]].astype(float).to_dict()


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cpu-only", action="store_true")
    cpu_only = ap.parse_args().cpu_only
    rm = _module(V1 / "run_models.py", "run_models_v1")
    mm = _module(V1B / "run_mismatch.py", "run_mismatch")
    partitions = json.loads((V1 / "partitions.json").read_text())
    OUT.mkdir(exist_ok=True)
    cpu_all, cpu, diff = row_sets(rm)

    if cpu_only:
        models = {k: rm.TWO_VIEW[k] for k in ("A0", "D")}
        per_repeat = mm.evaluate_cross(models, cpu_all, cpu, partitions)
        res = cv.summarise(per_repeat).assign(features="cpu", view="two_view")
        res.to_csv(OUT / "cpu_reference_results.csv", index=False)
        d = mean(res, "cpu", "D", "mae")
        pair = cv.paired(per_repeat, "D", "A0")
        thresholds = {
            "rows_cpu_included": len(cpu_all),
            "rows_intersection": len(cpu),
            "subjects_intersection": int(cpu.subject_id.nunique()),
            "differ": diff,
            "cpu_reference_d_mae_mean": d["mean"],
            "cpu_reference_d_mae_sd": d["sd"],
            "cpu_reference_d_beats_a0_wins": round(pair["a_wins_share"] * pair["n_repeats"]),
            "mae_max": round(d["mean"], 2) + round(d["sd"], 2),
            "min_wins": MIN_WINS,
        }
        (OUT / "thresholds.json").write_text(json.dumps(thresholds, indent=1))
        print(json.dumps(thresholds, indent=1))
        return

    thresholds = json.loads((OUT / "thresholds.json").read_text())  # committed before this run
    views = {
        "two_view": {k: rm.TWO_VIEW[k] for k in ("A0", "A", "A'", "C", "D", "E")},
        "single_view": {k: rm.SINGLE_VIEW[k] for k in ("A0", "A", "A'", "C", "D")},
    }
    rows, paired = [], []
    for view, models in views.items():
        gpu_all = pd.read_parquet(rm.paths.PROCESSED / f"features_v1c_gpu_{view}.parquet")
        if view == "two_view":
            train, ref = cpu_all, cpu
        else:  # single view does not sync: v1b's matrices (asserted), all 54 CPU-included rows
            v1b = pd.read_parquet(rm.paths.PROCESSED / "features_v1b_gpu_single_view.parquet")
            pd.testing.assert_frame_equal(gpu_all, v1b)
            train = ref = rm.load(view, CPU)
        keys = list(zip(ref.subject_id, ref.trial_id, strict=True))
        gpu = gpu_all.set_index(["subject_id", "trial_id"]).loc[keys].reset_index()[ref.columns]
        for name, test in (("cpu", ref), ("gpu", gpu)):
            per_repeat = mm.evaluate_cross(models, train, test, partitions)
            rows.append(cv.summarise(per_repeat).assign(features=name, view=view))
            paired += [
                {**cv.paired(per_repeat, a, b), "features": name, "view": view}
                for a, b in (("D", "A0"), ("D", "A'"))
            ]
    res = pd.concat(rows)
    pair = pd.DataFrame(paired)
    res.to_csv(OUT / "gpu_results.csv", index=False)
    pair.to_csv(OUT / "gpu_paired.csv", index=False)

    # The CPU arm on the intersection must equal the committed reference.
    ref_d = mean(res, "cpu", "D", "mae")
    assert ref_d["mean"] == thresholds["cpu_reference_d_mae_mean"], "CPU reference changed"

    # Inclusion and checklist, GPU vs CPU landmarks (both aligned, both through baseline_scores()).
    bc = pd.read_csv(HERE / "baseline_scores_browser_cpu_aligned.csv")
    bg = pd.read_csv(OUT / "baseline_scores_browser_gpu_aligned.csv")
    m = bc.merge(bg, on=["subject", "trial", "config"], suffixes=("_cpu", "_gpu"), how="outer")
    changes = {}
    for cfg in ("two_view", "single_view_primary"):
        c = m[m.config == cfg]
        both = c[c.total_cpu.notna() & c.total_gpu.notna()]
        a = both[[f"item{n}_cpu" for n in ITEMS]].to_numpy()
        b = both[[f"item{n}_gpu" for n in ITEMS]].to_numpy()
        flips = (a != b) & ~(pd.isna(a) & pd.isna(b))
        changes[cfg] = {
            "only_one_delegate_scored": c[c.total_cpu.isna() | c.total_gpu.isna()][
                ["subject", "trial"]
            ].values.tolist(),
            "inclusion_changed": both[both.included_cpu != both.included_gpu][
                ["subject", "trial", "inclusion_reason_cpu", "inclusion_reason_gpu"]
            ].values.tolist(),
            "trials_with_item_changes": int(flips.any(axis=1).sum()),
            "item_changes": {int(n): int(flips[:, i].sum()) for i, n in enumerate(ITEMS) if flips[:, i].any()},
            "total_changed": int((both.total_cpu != both.total_gpu).sum()),
            "trials_scored_by_both": len(both),
        }  # fmt: skip

    tv = pair[pair.view == "two_view"]
    d_vs_a0 = tv[(tv.features == "gpu") & (tv.a == "D") & (tv.b == "A0")].iloc[0]
    gpu_mae = mean(res, "gpu", "D", "mae")["mean"]
    wins = round(d_vs_a0.a_wins_share * d_vs_a0.n_repeats)
    rule = {
        "mae_gpu_unrounded": gpu_mae,
        "mae_max": thresholds["mae_max"],
        "condition_1_mae": gpu_mae <= thresholds["mae_max"],
        "d_beats_a0_wins": wins,
        "condition_2_wins": wins >= thresholds["min_wins"],
    }
    rule["gpu_stays_default"] = rule["condition_1_mae"] and rule["condition_2_wins"]
    summary = {"rows": len(cpu), "rule": rule, "changes": changes, "differ": thresholds["differ"]}
    for feat in ("cpu", "gpu"):
        summary[feat] = {
            mdl: {k: mean(res, feat, mdl, k) for k in ("mae", "icc_2_1", "ba_bias", "ba_lo", "ba_hi")}
            for mdl in ("A0", "A", "A'", "D")
        }  # fmt: skip
    (OUT / "gpu.json").write_text(json.dumps(summary, indent=1, default=str))
    print(json.dumps(summary, indent=1, default=str))
    print(pair.round(3).to_string())


if __name__ == "__main__":
    main()
