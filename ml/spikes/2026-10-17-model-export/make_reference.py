"""Real-data parity inputs (local only, never committed) and near-threshold counts (D-022).

    cd ml && .venv/bin/python spikes/2026-10-17-model-export/make_reference.py

For every stored feature row of features_{v1b_gpu, v1b, v1}_{two_view, single_view}.parquet
(browser_gpu = the headline, the app's default delegate; browser_cpu = v1b's training rows;
python = model v1's landmarks), xgboost's outputs from the shipped model: raw score, estimate,
pred_contribs (base last), pred_leaf. Written to
$ACLSCREEN_DATA_ROOT/processed/model_parity/<source>.json.gz; the Dart test
app/test/pipeline/model/model_parity_test.dart runs over them when the data root is set.

Every row is used (both views, included or not): parity is numerics. The two_view included
rows (what the app would show) are flagged.

Writes here (aggregate counts only, no per-trial values): near_threshold.json. Per source and
view, how many rows / values sit near a split threshold of their feature:
- exact: float32(x) == threshold;
- 1 ulp: float32(x) is a float32 neighbour of the threshold;
- 1e-6: |x - threshold| <= 1e-6 (absolute, in the feature's unit);
- disagree: the double comparison x < threshold differs from xgboost's float32 one;
- leaf_changes: rows where a walk WITHOUT the float32 cast reaches a different leaf in at least
  one tree (the rows a port without the cast would get wrong);
each split into integer-valued columns (items, checklist_total, n_measured) and continuous.
"""

from __future__ import annotations

import gzip
import json
from pathlib import Path

import numpy as np
import pandas as pd
import xgboost as xgb

from aclscreen import paths
from aclscreen.features import matrix as fm
from aclscreen.model import export

HERE = Path(__file__).resolve().parent
SOURCES = {"browser_gpu": "v1b_gpu", "browser_cpu": "v1b", "python": "v1"}
VIEWS = ("two_view", "single_view")
INTEGER = {f"item{n}" for n in fm.ITEMS} | {"checklist_total", "n_measured"}


def enc(x):
    if isinstance(x, float) and np.isnan(x):
        return "NaN"
    return x


def walk(trees: list[dict], x: np.ndarray) -> np.ndarray:
    """Leaf ids per tree, comparing x as given (float64 or float32 values) with the float32
    thresholds. The JSON text is float32's shortest decimal: parsed as a double it is NOT the
    float32 value, so the threshold is rounded to float32 too (the Dart parser does the same)."""
    out = np.empty(len(trees), dtype=np.int64)
    for k, t in enumerate(trees):
        n = 0
        while t["left_children"][n] != -1:
            v = x[t["split_indices"][n]]
            if np.isnan(v):
                n = t["left_children"][n] if t["default_left"][n] else t["right_children"][n]
            else:
                go_left = v < float(np.float32(t["split_conditions"][n]))
                n = t["left_children"][n] if go_left else t["right_children"][n]
        out[k] = n
    return out


def near(x: np.ndarray, thr: dict[int, np.ndarray]) -> dict[str, dict[str, set]]:
    """Per kind -> {"integer"/"continuous" -> set of feature indices hit} for one row."""
    hits = {
        k: {"integer": set(), "continuous": set()} for k in ("exact", "ulp1", "abs1e6", "disagree")
    }
    for f, ts in thr.items():
        v = x[f]
        if np.isnan(v):
            continue
        v32 = np.float32(v)
        t32 = ts.astype(np.float32)
        kind = "integer" if fm.FEATURES[f] in INTEGER else "continuous"
        if (v32 == t32).any():
            hits["exact"][kind].add(f)
        neighbours = (np.nextafter(t32, np.float32(np.inf)) == v32) | (
            np.nextafter(t32, np.float32(-np.inf)) == v32
        )
        if neighbours.any():
            hits["ulp1"][kind].add(f)
        if (np.abs(v - ts) <= 1e-6).any():
            hits["abs1e6"][kind].add(f)
        if ((v < ts) != (np.float64(v32) < ts)).any():
            hits["disagree"][kind].add(f)
    return hits


def main(
    model_path: Path = HERE / "model_v1b_d.json",
    sources: dict[str, str] = SOURCES,
    out_name: str = "model_parity",
    here: Path = HERE,
) -> None:
    """Defaults: model v1b (D-022), shipped until v1c replaced it (D-026 d). D-026's v1c export passes its own model, matrices,
    output folder and spike folder."""
    booster = xgb.Booster(model_file=str(model_path))
    model = export.load_json(model_path)
    trees = model["learner"]["gradient_booster"]["model"]["trees"]
    thr: dict[int, list] = {}
    for t in trees:
        for i, left in enumerate(t["left_children"]):
            if left != -1:
                thr.setdefault(t["split_indices"][i], []).append(t["split_conditions"][i])
    # float32 thresholds, held as float64 (exact): see walk().
    thr_arr = {
        f: np.unique(np.asarray(v, dtype=np.float32)).astype(np.float64) for f, v in thr.items()
    }

    out_dir = paths.PROCESSED / out_name
    out_dir.mkdir(parents=True, exist_ok=True)
    counts = {}
    for source, tag in sources.items():
        records = []
        for view in VIEWS:
            df = pd.read_parquet(paths.PROCESSED / f"features_{tag}_{view}.parquet")
            x = df[fm.FEATURES].to_numpy(float)
            ref = export.reference(booster, x)
            c = {
                "rows": len(df),
                "two_view_included_rows": int(df.included.sum()) if view == "two_view" else 0,
            }
            per_kind = {
                k: {"integer": 0, "continuous": 0, "any": 0}
                for k in ("exact", "ulp1", "abs1e6", "disagree")
            }
            values = {k: {"integer": 0, "continuous": 0} for k in per_kind}
            leaf_changes = 0
            for i in range(len(df)):
                h = near(x[i], thr_arr)
                for k, d in h.items():
                    for kind, fs in d.items():
                        values[k][kind] += len(fs)
                        per_kind[k][kind] += bool(fs)
                    per_kind[k]["any"] += bool(d["integer"] or d["continuous"])
                if (walk(trees, x[i]) != ref["leaves"][i]).any():
                    leaf_changes += 1
                assert (
                    walk(trees, x[i].astype(np.float32).astype(float)) == ref["leaves"][i]
                ).all()
                r = df.iloc[i]
                records.append(
                    {
                        **{k: (bool(r[k]) if k == "included" else str(r[k])) for k in fm.KEYS},
                        "app_row": bool(view == "two_view" and r.included),
                        "row": [enc(float(v)) for v in x[i]],
                        "raw": float(ref["raw"][i]),
                        "estimate": float(ref["estimate"][i]),
                        "contribs": [float(v) for v in ref["contribs"][i]],
                        "leaves": [int(v) for v in ref["leaves"][i]],
                    }
                )
            c.update(
                {"rows_with": per_kind, "values": values, "leaf_changes_without_cast": leaf_changes}
            )
            counts[f"{source}/{view}"] = c
        data = json.dumps(
            {
                "source": source,
                "model_sha256": model_path.with_name(model_path.name + ".sha256")
                .read_text()
                .split()[0],
                "xgboost": xgb.__version__,
                "rows": records,
            },
            separators=(",", ":"),
        )
        (out_dir / f"{source}.json.gz").write_bytes(gzip.compress(data.encode(), mtime=0))
        print(source, len(records), "rows")
    (here / "near_threshold.json").write_text(json.dumps(counts, indent=2) + "\n")
    print(json.dumps(counts, indent=1))


if __name__ == "__main__":
    main()
