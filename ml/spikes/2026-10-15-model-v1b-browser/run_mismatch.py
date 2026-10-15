"""D-020 analysis (a): the cost of shipping model v1 as is.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1b-browser/run_mismatch.py

Every v1 configuration (the D-017 ladder, same code, same 20 partitions from the v1 spike) is
trained on the PYTHON-landmark features of the training subjects and evaluated on the
BROWSER-landmark features of the test subjects: what the app would do with v1. Two test-row
sets:
- browser_included (primary): the rows included on browser landmarks, what the app processes;
- both_included: rows included under both sources, separating the feature shift from the
  inclusion change.
Training rows are always v1's (Python, included). Metrics per repeat on pooled out-of-fold
predictions, exported as mean +- SD over the 20 repeats only (rule 6). Writes here:
mismatch_results.csv, mismatch_paired.csv.
"""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen.eval import cv

HERE = Path(__file__).resolve().parent
V1 = HERE.parent / "2026-10-15-model-v1"
PAIRS = [("D", "A'"), ("D", "A0"), ("D", "A"), ("D", "C"), ("B", "A'"), ("E", "D"), ("A0", "A'")]


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def evaluate_cross(models, train_df, test_df, partitions) -> pd.DataFrame:
    """cv.evaluate, except that each fold trains on train_df's rows of the training subjects and
    predicts test_df's rows of the test subjects (subject-disjoint, rule 5)."""
    y = test_df.y.to_numpy(float)
    sub = cv.subsets(test_df)
    tr_subj, te_subj = train_df.subject_id.to_numpy(), test_df.subject_id.to_numpy()
    rows = []
    for name, model in models.items():
        for r, part in enumerate(partitions):
            pred = np.full(len(test_df), np.nan)
            for f in sorted(set(part.values())):
                tr = np.flatnonzero([part[s] != f for s in tr_subj])
                te = np.flatnonzero([part[s] == f for s in te_subj])
                both = set(tr_subj[tr]) & set(te_subj[te])
                if both:
                    raise AssertionError(f"subjects in train and test: {sorted(both)}")
                pred[te] = model(train_df.iloc[tr], test_df.iloc[te])
            if np.isnan(pred).any():
                raise AssertionError("a test row was not predicted exactly once")
            pred = np.clip(pred, *cv.CLIP)
            for sname, m in sub.items():
                rows += [(name, r, sname, k, v) for k, v in cv.metrics(pred[m], y[m]).items()]
    return pd.DataFrame(rows, columns=["model", "repeat", "subset", "metric", "value"])


def main() -> None:
    rm = _module(V1 / "run_models.py", "run_models_v1")
    partitions = json.loads((V1 / "partitions.json").read_text())
    results, paired = [], []
    for view, models in (("two_view", rm.TWO_VIEW), ("single_view", rm.SINGLE_VIEW)):
        py, bw = rm.load(view, "python"), rm.load(view, "browser_cpu")
        keys = set(zip(py.subject_id, py.trial_id, strict=True))
        both = bw[[k in keys for k in zip(bw.subject_id, bw.trial_id, strict=True)]]
        for rowset, test in (
            ("browser_included", bw),
            ("both_included", both.reset_index(drop=True)),
        ):
            per_repeat = evaluate_cross(models, py, test, partitions)
            results.append(
                cv.summarise(per_repeat).assign(view=view, rowset=rowset, n_rows=len(test))
            )
            paired += [
                {**cv.paired(per_repeat, a, b), "view": view, "rowset": rowset}
                for a, b in PAIRS
                if a in models and b in models
            ]
    out = pd.concat(results)
    out.to_csv(HERE / "mismatch_results.csv", index=False)
    pd.DataFrame(paired).to_csv(HERE / "mismatch_paired.csv", index=False)
    key = ["mae", "rmse", "icc_2_1", "ba_bias", "ba_lo", "ba_hi"]
    show = out[(out.subset == "all") & out.metric.isin(key)].copy()
    show["v"] = show["mean"].round(2).astype(str) + " ± " + show.sd.round(2).astype(str)
    print(
        show.pivot_table(
            index=["view", "rowset", "model"], columns="metric", values="v", aggfunc="first"
        )
    )
    print(pd.DataFrame(paired).round(3).to_string())


if __name__ == "__main__":
    main()
