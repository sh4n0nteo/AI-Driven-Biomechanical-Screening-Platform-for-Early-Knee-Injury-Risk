"""Feature matrix v1 (D-016) on the 54 OpenCap video trials.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1/build_features.py [--source browser_cpu]

--source picks the landmarks (D-020): "python" (default, model v1: the T13a extraction in
INTERIM/landmarks) or "browser_cpu" (model v1b: the browser's WASM-CPU landmarks converted to
the same schema in INTERIM/browser_cpu/landmarks). The *_aligned sources (D-026, model v1c)
are the same landmarks with the lateral camera moved onto the frontal axis by the app sync's
k = 0 lag (the v1c spike's sync_lags.csv); a trial whose sync is unresolved has no two_view row.
Same code either way; for browser_cpu the
checklist and the D-014 §7 inclusion are recomputed on the browser landmarks by the labels
spike's own baseline_scores(), written to the v1b spike folder, and asserted against below.

Reuses the labels spike's per-view preprocessing and the T13b trials table; the kinematics come
from the frozen `from_blazepose` adapter. Asserts the checklist items equal the labels spike's
`baseline_scores.csv` (same frozen baseline) and takes its D-014 §7 `included` flag.
Writes $ACLSCREEN_DATA_ROOT/processed/features_v1_{two_view,single_view}.parquet, and here
feature_dictionary.csv and matrix_report.json. Exclusions (stage features_v1) are logged.
"""

from __future__ import annotations

import argparse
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
V1B = HERE.parent / "2026-10-15-model-v1b-browser"
V1C = HERE.parent / "2026-10-18-model-v1c-aligned"
# landmark root (under INTERIM; None = INTERIM itself), file tag, exclusions stage, output folder
SOURCES = {
    "python": {"root": None, "tag": "v1", "stage": "features_v1", "out": HERE},
    "browser_cpu": {"root": "browser_cpu", "tag": "v1b", "stage": "features_v1b", "out": V1B},
    # D-020 addendum: GPU-delegate landmarks, evaluation inputs only (v1b is not retrained)
    "browser_gpu": {
        "root": "browser_gpu",
        "tag": "v1b_gpu",
        "stage": "features_v1b_gpu",
        "out": V1B / "gpu",
    },
    # D-026: the same landmarks with the lateral camera aligned by the app sync's k = 0 lag,
    # estimated on that source's own landmarks (V1C/sync_lags.csv). v1c trains on browser_cpu.
    "browser_cpu_aligned": {
        "root": "browser_cpu", "tag": "v1c", "stage": "features_v1c", "out": V1C,
        "lags": "browser_cpu",
    },
    "browser_gpu_aligned": {
        "root": "browser_gpu", "tag": "v1c_gpu", "stage": "features_v1c_gpu", "out": V1C / "gpu",
        "lags": "browser_gpu",
    },
    "python_aligned": {
        "root": None, "tag": "v1c_python", "stage": "features_v1c_python",
        "out": V1C / "python", "lags": "python",
    },
}  # fmt: skip
STAGE = SOURCES["python"]["stage"]
# Baseline config in baseline_scores.csv that each view's checklist must equal.
VIEWS = {"two_view": "two_view", "single_view": "single_view_primary"}
# D-032: the v1 / v1b / v1c matrices were built with the D-010 descent. Pinned here so they
# reproduce byte for byte; the D-032 audit sets this to "d032" to rebuild under the new rule.
DESCENT_RULE = "d010"
TARGETS = {"y": f"{mk.PREFIX}total", **{f"y_ge{c}": f"{mk.PREFIX}ge{c}" for c in (4, 5, 6)}}


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def landmark_root(source: str = "python") -> Path | None:
    r = SOURCES[source]["root"]
    return None if r is None else paths.INTERIM / r


def output_path(view: str, source: str = "python") -> Path:
    return paths.PROCESSED / f"features_{SOURCES[source]['tag']}_{view}.parquet"


def sync_lags(source: str) -> dict | None:
    """D-026: (subject, trial) -> (lag, reason) for an aligned source; None = no alignment
    (every source before v1c). lag None = the app's sync is unresolved for that trial."""
    which = SOURCES[source].get("lags")
    if which is None:
        return None
    df = pd.read_csv(V1C / "sync_lags.csv", dtype={"lag": "Int64"})
    df = df[df.source == which]
    assert len(df) == 54 and df.trial.is_unique, which
    out = {}
    for r in df.itertuples():
        subject, trial = r.trial.split("_", 1)
        out[(subject, trial)] = (int(r.lag), None) if r.resolved else (None, r.reason)
    return out


def build(source: str = "python") -> tuple[dict[str, pd.DataFrame], list]:
    lab = _module(LABELS_SPIKE / "run.py", "labels_run")
    t13b = lab._t13b()
    trials = t13b.trials_table()
    root = landmark_root(source)
    lags = sync_lags(source)
    rows = {v: [] for v in VIEWS}
    excluded = []
    for t in trials.itertuples():
        f_pv, _ = lab.per_view(
            t.subject_id, t.trial_id, t.frontal_cam, "frontal", None, t.fps, root
        )
        l_pv, _ = lab.per_view(
            t.subject_id, t.trial_id, t.lateral_cam, "lateral", t.near_side, t.fps, root
        )
        lag = 0 if lags is None else lags[(t.subject_id, t.trial_id)][0]
        if lags is not None and lag is not None:
            l_pv, _ = t13b.shift_lateral(l_pv, [], lag, f_pv.frame.to_numpy())
        for view in VIEWS:
            if lag is None and view == "two_view":  # unresolved sync: logged by baseline_scores
                continue
            try:
                k = from_blazepose(
                    f_pv, l_pv, t.near_side, t.width, t.height, t.fps, view,
                    descent_rule=DESCENT_RULE,
                )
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


def _log_exclusions(excluded, stage: str = STAGE) -> None:
    path = paths.MANIFESTS / "exclusions.csv"
    ex_ = pd.read_csv(path, dtype=str)
    ex_ = ex_[ex_.stage != stage]
    new = pd.DataFrame([(s, t, v, stage, c, d) for s, t, v, c, d in excluded], columns=ex_.columns)
    pd.concat([ex_, new]).to_csv(path, index=False)


def baseline_table(source: str = "python") -> tuple[pd.DataFrame, list]:
    """The checklist and inclusion each view's matrix is asserted against: the stored labels
    spike output for python; recomputed with the same function on the browser landmarks."""
    if source == "python":
        return pd.read_csv(LABELS_SPIKE / "baseline_scores.csv"), []
    lab = _module(LABELS_SPIKE / "run.py", "labels_run")
    mocap_kin = {(s, t): k for s, t, _, k in mk.load_mocap_trials()}
    base, excluded = lab.baseline_scores(
        lab._t13b().trials_table(), mocap_kin, landmark_root(source), sync_lags(source)
    )
    SOURCES[source]["out"].mkdir(parents=True, exist_ok=True)
    base.to_csv(SOURCES[source]["out"] / f"baseline_scores_{source}.csv", index=False)
    return base, excluded


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", choices=sorted(SOURCES), default="python")
    source = ap.parse_args().source
    cfg = SOURCES[source]
    labels = pd.read_csv(mk.OUT, comment="#")
    base, base_excluded = baseline_table(source)
    mats, excluded = build(source)
    _log_exclusions(base_excluded + excluded, cfg["stage"])
    out = {}
    for view, df in mats.items():
        df = attach(df, view, base, labels)
        paths.PROCESSED.mkdir(parents=True, exist_ok=True)
        df.to_parquet(output_path(view, source), index=False)
        out[view] = report(df)
        if out[view]["warn_columns_gt_rows_over_2"]:
            print(
                f"WARNING {view}: {len(fm.FEATURES)} columns > "
                f"{out[view]['rows_included']} rows / 2"
            )
    if source == "python":
        fm.dictionary().to_csv(HERE / "feature_dictionary.csv", index=False)
    out["excluded"] = [list(e) for e in excluded]
    (cfg["out"] / "matrix_report.json").write_text(json.dumps(out, indent=2, default=str))
    print(json.dumps(out, indent=2, default=str))


if __name__ == "__main__":
    main()
