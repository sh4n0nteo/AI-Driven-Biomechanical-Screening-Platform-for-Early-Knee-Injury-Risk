"""Descriptive, NOT pre-registered (written after the v1c results were seen): v1b vs v1c on the
same trials, so that alignment is separated from the row change.

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/like_for_like.py [--permutations 200]

v1c dropped 3 of v1b's 51 rows (sync unresolved), one of them a y = 5 trial. Here the v1b
(unaligned) and v1c (aligned) browser-CPU matrices are both restricted to the 48 trials included
in both, and the same ladder runs on the same 20 partitions with the same code (cv.evaluate,
run_models' permutation_test). The only difference between the two arms is the alignment.
Writes like_for_like_results.csv, like_for_like_paired.csv, like_for_like.json.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
from pathlib import Path

import pandas as pd

from aclscreen.eval import cv
from aclscreen.labels import make_labels as mk

HERE = Path(__file__).resolve().parent
V1 = HERE.parent / "2026-10-15-model-v1"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--permutations", type=int, default=200)
    n_perm = ap.parse_args().permutations
    spec = importlib.util.spec_from_file_location("run_models_v1", V1 / "run_models.py")
    rm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(rm)
    partitions = json.loads((V1 / "partitions.json").read_text())
    labels = pd.read_csv(mk.OUT, comment="#")
    labels = labels[labels.subject != "subject6"]

    b, c = rm.load("two_view", "browser_cpu"), rm.load("two_view", "browser_cpu_aligned")
    keys = set(zip(c.subject_id, c.trial_id, strict=True)) & set(
        zip(b.subject_id, b.trial_id, strict=True)
    )
    def pick(d: pd.DataFrame) -> pd.DataFrame:
        rows = [k in keys for k in zip(d.subject_id, d.trial_id, strict=True)]
        return d[rows].reset_index(drop=True)

    arms = {"v1b_unaligned": pick(b), "v1c_aligned": pick(c)}
    assert arms["v1b_unaligned"][["subject_id", "trial_id", "y"]].equals(
        arms["v1c_aligned"][["subject_id", "trial_id", "y"]]
    )

    results, paired, out = [], [], {"rows": len(keys)}
    for arm, df in arms.items():
        per_repeat, _ = cv.evaluate(rm.TWO_VIEW, df, partitions)
        results.append(cv.summarise(per_repeat).assign(arm=arm))
        paired += [
            {**cv.paired(per_repeat, a, bb), "arm": arm} for a, bb in rm.PAIRS + [("A0", "A'")]
        ]
        out[arm] = rm.permutation_test(df, labels, partitions, n_perm)
    pd.concat(results).to_csv(HERE / "like_for_like_results.csv", index=False)
    pd.DataFrame(paired).to_csv(HERE / "like_for_like_paired.csv", index=False)
    (HERE / "like_for_like.json").write_text(json.dumps(out, indent=1))
    res = pd.concat(results)
    show = res[
        (res.subset == "all") & res.metric.isin(["mae", "icc_2_1", "ba_bias", "ba_lo", "ba_hi"])
    ]
    print(
        show.pivot_table(index=["arm", "model"], columns="metric", values=["mean", "sd"])
        .round(3)
        .to_string()
    )
    print(pd.DataFrame(paired).round(3).to_string())
    print(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
