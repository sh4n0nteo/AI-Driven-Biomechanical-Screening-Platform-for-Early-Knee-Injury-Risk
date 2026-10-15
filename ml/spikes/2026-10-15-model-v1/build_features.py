"""Feature matrix v1 (D-016) on the 54 OpenCap video trials.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1/build_features.py

Reuses the labels spike's per-view preprocessing and the T13b trials table; the kinematics come
from the frozen `from_blazepose` adapter. Asserts the checklist items equal the labels spike's
`baseline_scores.csv` (same frozen baseline) and takes its D-014 §7 `included` flag.
Writes $ACLSCREEN_DATA_ROOT/processed/features_v1_{two_view,single_view}.parquet, and here
feature_dictionary.csv and matrix_report.json. Exclusions (stage features_v1) are logged.
"""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.errors import DegenerateGeometryError
from aclscreen.features import matrix as fm
from aclscreen.kinematics import sources as src
from aclscreen.labels import make_labels as mk
from aclscreen.labels.kinematics import from_blazepose

HERE = Path(__file__).resolve().parent
LABELS_SPIKE = HERE.parent / "2026-10-14-labels"
STAGE = "features_v1"
# Baseline config in baseline_scores.csv that each view's checklist must equal.
VIEWS = {"two_view": "two_view", "single_view": "single_view_primary"}
TARGETS = {"y": f"{mk.PREFIX}total", **{f"y_ge{c}": f"{mk.PREFIX}ge{c}" for c in (4, 5, 6)}}


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def output_path(view: str) -> Path:
    return paths.PROCESSED / f"features_v1_{view}.parquet"


def build() -> tuple[dict[str, pd.DataFrame], list]:
    lab = _module(LABELS_SPIKE / "run.py", "labels_run")
    trials = lab._t13b().trials_table()
    rows = {v: [] for v in VIEWS}
    excluded = []
    for t in trials.itertuples():
        f_pv, _ = lab.per_view(t.subject_id, t.trial_id, t.frontal_cam, "frontal", None, t.fps)
        l_pv, _ = lab.per_view(
            t.subject_id, t.trial_id, t.lateral_cam, "lateral", t.near_side, t.fps
        )
        for view in VIEWS:
            try:
                k = from_blazepose(f_pv, l_pv, t.near_side, t.width, t.height, t.fps, view)
                a = (
                    src.two_view(f_pv, l_pv, t.near_side, t.width, t.height, t.fps)
                    if view == "two_view"
                    else src.single_view(f_pv, t.width, t.height, t.fps)
                )
                r = fm.feature_row(k, a)
            except DegenerateGeometryError as e:
                excluded.append((t.subject_id, t.trial_id, view, "DEGENERATE_GEOMETRY", str(e)))
                continue
            rows[view].append(
                {
                    "subject_id": t.subject_id,
                    "trial_id": t.trial_id,
                    "trial_variant": t.variant,
                    "view": view,
                    **r,
                }
            )
    return {v: pd.DataFrame(r) for v, r in rows.items()}, excluded


def attach(df: pd.DataFrame, view: str, base: pd.DataFrame, labels: pd.DataFrame) -> pd.DataFrame:
    b = base[base.config == VIEWS[view]].set_index(["subject", "trial"])
    key = list(zip(df.subject_id, df.trial_id, strict=True))
    for n in fm.ITEMS:  # same frozen checklist as the labels spike, NaN where it was MISSING
        np.testing.assert_array_equal(df[f"item{n}"].to_numpy(), b.loc[key, f"item{n}"].to_numpy())
    np.testing.assert_array_equal(df.checklist_total.to_numpy(), b.loc[key, "total"].to_numpy())
    df["included"] = b.loc[key, "included"].to_numpy().astype(bool)
    lab = labels.set_index(["subject", "trial"])
    for name, col in TARGETS.items():
        df[name] = lab.loc[key, col].to_numpy()
    fm.check_sources([c for c in df.columns if c not in fm.KEYS and c not in TARGETS])
    return df[fm.KEYS + fm.FEATURES + list(TARGETS)]


def report(df: pd.DataFrame) -> dict:
    inc = df[df.included]
    n_rows, n_cols = len(inc), len(fm.FEATURES)
    per_subject = inc.groupby("subject_id").size()
    train_rows = n_rows * 2 / 3  # 3-fold outer CV (D-017)
    return {
        "rows_all": len(df),
        "rows_included": n_rows,
        "columns": n_cols,
        "subjects": int(per_subject.size),
        "rows_per_subject": per_subject.to_dict(),
        "columns_per_row": n_cols / n_rows,
        "warn_columns_gt_rows_over_2": n_cols > n_rows / 2,
        "warn_columns_gt_training_rows_over_2": n_cols > train_rows / 2,
        "all_nan_columns": [c for c in fm.FEATURES if inc[c].isna().all()],
        "constant_columns": [c for c in fm.FEATURES if inc[c].nunique(dropna=True) == 1],
        "nan_share": {
            c: round(float(inc[c].isna().mean()), 3) for c in fm.FEATURES if inc[c].isna().any()
        },
    }


def _log_exclusions(excluded) -> None:
    path = paths.MANIFESTS / "exclusions.csv"
    ex_ = pd.read_csv(path, dtype=str)
    ex_ = ex_[ex_.stage != STAGE]
    new = pd.DataFrame([(s, t, v, STAGE, c, d) for s, t, v, c, d in excluded], columns=ex_.columns)
    pd.concat([ex_, new]).to_csv(path, index=False)


def main() -> None:
    labels = pd.read_csv(mk.OUT, comment="#")
    base = pd.read_csv(LABELS_SPIKE / "baseline_scores.csv")
    mats, excluded = build()
    _log_exclusions(excluded)
    out = {}
    for view, df in mats.items():
        df = attach(df, view, base, labels)
        paths.PROCESSED.mkdir(parents=True, exist_ok=True)
        df.to_parquet(output_path(view), index=False)
        out[view] = report(df)
        if out[view]["warn_columns_gt_rows_over_2"]:
            print(
                f"WARNING {view}: {len(fm.FEATURES)} columns > "
                f"{out[view]['rows_included']} rows / 2"
            )
    fm.dictionary().to_csv(HERE / "feature_dictionary.csv", index=False)
    out["excluded"] = [list(e) for e in excluded]
    (HERE / "matrix_report.json").write_text(json.dumps(out, indent=2, default=str))
    print(json.dumps(out, indent=2, default=str))


if __name__ == "__main__":
    main()
