"""Model ladder A0 / A / A' / B / C / D / E (D-017) on the frozen partitions; paired comparisons,
subject-level permutation test for D, TreeSHAP for D, single view.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1/run_models.py [--permutations 200]
        [--source python|browser_cpu] [--out DIR]

--source picks the feature matrices (D-020): python = features_v1_* (model v1, default),
browser_cpu = features_v1b_* (model v1b). --out is where the outputs go (default: here for
python, the v1b spike folder for browser_cpu). The frozen-baseline check applies to python.

Partitions come from partitions.json (written by the frozen run_baselines.py, 54bcfab).
Everything exported is mean +- SD over the 20 repeats (rule 6). Writes here: results.csv,
paired.csv, permutation.json, shap_pairs.csv, shap_main.csv, shap_items.csv.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.config import PIPELINE
from aclscreen.eval import cv
from aclscreen.features.matrix import COLUMNS, FEATURES, ITEMS
from aclscreen.labels import make_labels as mk
from aclscreen.model import ladder
from aclscreen.model.baselines import BASELINES

HERE = Path(__file__).resolve().parent
TARGET = f"{mk.PREFIX}total"
TWO_VIEW = {**BASELINES, **ladder.MODELS}
SINGLE_VIEW = {k: TWO_VIEW[k] for k in ("A0", "A", "A'", "C", "D")}
PAIRS = [("D", "A'"), ("D", "A0"), ("D", "A"), ("D", "C"), ("B", "A'"), ("E", "D")]
STABLE_SHARE = 0.5
TOP = 5


TAGS = {
    "python": "v1", "browser_cpu": "v1b", "browser_gpu": "v1b_gpu",
    "browser_cpu_aligned": "v1c",  # D-026: model v1c, camera-aligned two_view rows
}  # fmt: skip
OUT = {
    "python": HERE,
    "browser_cpu": HERE.parent / "2026-10-15-model-v1b-browser",
    "browser_gpu": HERE.parent / "2026-10-15-model-v1b-browser" / "gpu",
    "browser_cpu_aligned": HERE.parent / "2026-10-18-model-v1c-aligned",
}


def load(view, source="python"):
    df = pd.read_parquet(paths.PROCESSED / f"features_{TAGS[source]}_{view}.parquet")
    return df[df.included].reset_index(drop=True)


def mean_mae(df, partitions, model) -> float:
    per_repeat, _ = cv.evaluate({"m": model}, df, partitions)
    m = per_repeat[(per_repeat.subset == "all") & (per_repeat.metric == "mae")]
    return float(m.value.mean())


def permutation_test(df, labels, partitions, n_perm: int) -> dict:
    """Subject-level null for D: whole subjects' targets swapped, outer scheme rerun."""
    true = mean_mae(df, partitions, ladder.MODELS["D"])
    rng = np.random.default_rng(PIPELINE.global_seed + 1)
    subjects = sorted(df.subject_id.unique())
    null = []
    for _ in range(n_perm):
        perm = dict(zip(subjects, rng.permutation(subjects), strict=True))
        y = cv.subject_permuted_targets(df, labels, perm, TARGET)
        null.append(mean_mae(df.assign(y=y), partitions, ladder.MODELS["D"]))
    null = np.array(null)
    return {
        "true_mean_mae": true,
        "null_mean": float(null.mean()),
        "null_sd": float(null.std(ddof=1)),
        "null_q05": float(np.quantile(null, 0.05)),
        "p_value": float((1 + np.sum(null <= true)) / (1 + n_perm)),
        "n_permutations": n_perm,
    }


def _rethreshold(a: str, b: str) -> bool:
    """A pair of an item and a raw measure that feeds that same item."""
    return any(
        item.startswith("item") and not raw.startswith("item") and int(item[4:]) in COLUMNS[raw][2]
        for item, raw in ((a, b), (b, a))
    )


def shap_analysis(df, partitions):
    """TreeSHAP of D on every outer test fold; per repeat: mean |main|, mean |interaction| per
    pair, and each item's effective weight (mean SHAP when scored 1 minus when scored 0)."""
    p = len(FEATURES)
    iu = np.triu_indices(p, k=1)
    main_r, pair_r, item_r = [], [], []
    for part in partitions:
        mains, inters, rows = [], [], []
        for tr, te in cv.splits_from(part, df.subject_id):
            m = ladder.fit_xgb(df.iloc[tr], 2)
            main, inter, _, _ = ladder.shap_values(m, df.iloc[te])  # asserts additivity
            mains.append(main)
            inters.append(inter)
            rows.append(te)
        main, inter = np.vstack(mains), np.vstack(inters)
        x = df.iloc[np.concatenate(rows)]
        main_r.append(np.abs(main).mean(axis=0))
        pair_r.append(2 * np.abs(inter[:, iu[0], iu[1]]).mean(axis=0))  # phi_ij + phi_ji
        w = {}
        for n in ITEMS:
            j = FEATURES.index(f"item{n}")
            v = x[f"item{n}"].to_numpy()
            on, off = main[v == 1, j], main[v == 0, j]
            w[n] = on.mean() - off.mean() if on.size and off.size else np.nan
        item_r.append(w)

    main_r = np.array(main_r)
    pair_r = np.array(pair_r)
    names = [f"{FEATURES[i]} x {FEATURES[j]}" for i, j in zip(*iu, strict=True)]
    top5 = np.argsort(-pair_r, axis=1)[:, :TOP]
    share = np.array([np.mean([k in t for t in top5]) for k in range(len(names))])
    order = np.argsort(-pair_r.mean(axis=0))[:10]
    pairs = pd.DataFrame(
        {
            "pair": [names[k] for k in order],
            "mean_abs_interaction": pair_r.mean(axis=0)[order],
            "sd": pair_r.std(axis=0, ddof=1)[order],
            "top5_share": share[order],
            "stable": share[order] >= STABLE_SHARE,
            "rethreshold": [_rethreshold(*names[k].split(" x ")) for k in order],
        }
    )
    main = pd.DataFrame(
        {
            "feature": FEATURES,
            "mean_abs_shap": main_r.mean(axis=0),
            "sd": main_r.std(axis=0, ddof=1),
            "kind": [
                "checklist"
                if f.startswith("item") or f in ("checklist_total", "n_measured")
                else "raw"
                for f in FEATURES
            ],
        }
    ).sort_values("mean_abs_shap", ascending=False)
    items = pd.DataFrame(item_r)
    weights = pd.DataFrame(
        {
            "item": list(ITEMS),
            "checklist_weight": 1.0,
            "model_weight_mean": items.mean().to_numpy(),
            "model_weight_sd": items.std(ddof=1).to_numpy(),
            "repeats_defined": items.notna().sum().to_numpy(),
        }
    )
    return pairs, main, weights


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--permutations", type=int, default=200)
    ap.add_argument("--source", choices=sorted(TAGS), default="python")
    ap.add_argument("--out", type=Path)
    args = ap.parse_args()
    out = args.out or OUT[args.source]
    out.mkdir(parents=True, exist_ok=True)
    partitions = json.loads((HERE / "partitions.json").read_text())
    labels = pd.read_csv(mk.OUT, comment="#")
    labels = labels[labels.subject != "subject6"]  # no video; permute over video subjects only

    results, paired = [], []
    for view, models in (("two_view", TWO_VIEW), ("single_view", SINGLE_VIEW)):
        df = load(view, args.source)
        per_repeat, _ = cv.evaluate(models, df, partitions)
        results.append(cv.summarise(per_repeat).assign(view=view))
        paired += [
            {**cv.paired(per_repeat, a, b), "view": view}
            for a, b in PAIRS + [("A0", "A'")]
            if a in models and b in models
        ]
    now = pd.concat(results)
    if args.source == "python":
        # the frozen baselines must reproduce exactly (same folds, same code)
        frozen = pd.read_csv(HERE / "baseline_results.csv")
        chk = frozen.merge(now, on=["view", "model", "subset", "metric"], suffixes=("_f", "_n"))
        assert len(chk) == len(frozen)
        assert np.allclose(chk.mean_f, chk.mean_n, equal_nan=True)
    now.to_csv(out / "results.csv", index=False)
    pd.DataFrame(paired).to_csv(out / "paired.csv", index=False)

    tv = load("two_view", args.source)
    pairs, main_eff, weights = shap_analysis(tv, partitions)
    pairs.to_csv(out / "shap_pairs.csv", index=False)
    main_eff.to_csv(out / "shap_main.csv", index=False)
    weights.to_csv(out / "shap_items.csv", index=False)

    perm = permutation_test(tv, labels, partitions, args.permutations)
    (out / "permutation.json").write_text(json.dumps(perm, indent=2))

    key = ["mae", "rmse", "icc_2_1", "ba_bias", "ba_lo", "ba_hi", "ge5_kappa"]
    show = now[(now.subset == "all") & now.metric.isin(key)].copy()
    show["v"] = show["mean"].round(2).astype(str) + " ± " + show.sd.round(2).astype(str)
    print(show.pivot_table(index=["view", "model"], columns="metric", values="v", aggfunc="first"))
    print(pd.DataFrame(paired).round(3).to_string())
    print(pairs.round(4).to_string())
    print(main_eff.head(15).round(4).to_string())
    print(weights.round(3).to_string())
    print(json.dumps(perm, indent=2))


if __name__ == "__main__":
    main()
