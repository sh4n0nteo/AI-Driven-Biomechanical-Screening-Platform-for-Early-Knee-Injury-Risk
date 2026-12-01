"""Reproduce D-037 using the archived browser observations and independent mocap manifest."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen.config import LESS
from aclscreen.eval import cv
from aclscreen.model.baselines import BASELINES
from aclscreen.model.item_calibration import predict_from_items
from aclscreen.paths import MANIFESTS, ML_DIR, REPO_ROOT

HERE = Path(__file__).resolve().parent
SPIKES = ML_DIR / "spikes"
VIDEOS = SPIKES / "2026-10-18-model-v1c-aligned/baseline_scores_browser_cpu_aligned.csv"
PARTITIONS = SPIKES / "2026-10-15-model-v1/partitions.json"
ARCHIVED = SPIKES / "2026-10-20-descent-d032/audit/d032/browser_cpu_aligned/results.csv"
METRICS = ["mae", "rmse", *(f"ge{LESS.cutoff}_{m}" for m in ("tp", "fp", "fn", "tn", "sensitivity", "specificity"))]
ITEMS = [f"item{i}" for i in sorted(LESS.items)]
REF = [f"ref_{item}" for item in ITEMS]


def load_pairs(config):
    video = pd.read_csv(VIDEOS)
    video = video.loc[video.included & (video.config == config), ["subject", "trial", "n_measured", "total", *ITEMS]]
    reference = pd.read_csv(MANIFESTS / "mocap_rule_less.csv", comment="#")
    labels = reference[["subject", "trial", "mocap_rule_less_total", *ITEMS]].rename(
        columns={"mocap_rule_less_total": "y", **dict(zip(ITEMS, REF, strict=True))}
    )
    df = video.merge(labels, on=["subject", "trial"], how="left", validate="one_to_one").rename(
        columns={"subject": "subject_id", "total": "checklist_total"}
    )
    assert len(df) == len(video) and df[REF].notna().all().all()
    np.testing.assert_array_equal(df[REF].sum(axis=1), df.y)
    np.testing.assert_array_equal(df[ITEMS].count(axis=1), df.n_measured)
    np.testing.assert_array_equal(df[ITEMS].sum(axis=1), df.checklist_total)
    if config == "two_view":
        assert (df.n_measured == len(ITEMS)).all()
    return df


def item_candidate(train, test):
    return predict_from_items(train[ITEMS], train[REF], train.subject_id, test[ITEMS])


def evaluate():
    partitions = json.loads(PARTITIONS.read_text())
    archived = pd.read_csv(ARCHIVED)
    summary = []
    calibration = None
    for view, config in (("two_view", "two_view"), ("single_view", "single_view_primary")):
        df = load_pairs(config)
        original = archived[(archived.view == view) & (archived.subset == "all")].set_index(["model", "metric"])
        splits = [cv.splits_from(p, df.subject_id) for p in partitions]
        for name, model in {**BASELINES, "item_calibration": item_candidate}.items():
            runs = pd.DataFrame([cv.metrics(cv.out_of_fold(model, df, split), df.y.to_numpy()) for split in splits])
            for metric in METRICS:
                avg, sd = runs[metric].mean(), runs[metric].std(ddof=1)
                if name in BASELINES:
                    expected = original.loc[(name, metric)]
                    np.testing.assert_allclose([avg, sd], [expected["mean"], expected.sd], atol=1e-10)
                summary.append((view, name, metric, avg, sd, len(runs)))
        for metric in METRICS:
            row = original.loc[("D", metric)]
            summary.append((view, "D_archived", metric, row["mean"], row.sd, int(row.n_repeats)))
        if view == "two_view":
            calibration = {"totalExcessPoints": int((df.checklist_total - df.y).sum()), "trials": len(df)}
        high = df[df.y >= LESS.cutoff]
        print(f"{view}: {len(df)} trials, {df.subject_id.nunique()} participants, "
              f"{len(high)} reference-high trials across {high.subject_id.nunique()} participants")
    return pd.DataFrame(summary, columns=["view", "model", "metric", "mean", "sd", "n_repeats"]), calibration


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="regenerate aggregate results.csv")
    args = parser.parse_args()
    summary, calibration = evaluate()
    path = HERE / "results.csv"
    if args.write:
        summary.to_csv(path, index=False, float_format="%.10f")
    else:
        pd.testing.assert_frame_equal(summary, pd.read_csv(path), atol=1e-9, rtol=1e-9)
    print("Full-data CPU two-view calibration for future screenings:", calibration)
    if not args.write:
        for file in ("shared/model_v1_eval.json", "app/assets/shared/model_v1_eval.json"):
            release = json.loads((REPO_ROOT / file).read_text())["checklistReview"]
            assert calibration == {key: release[key] for key in calibration}
            source = release["source"]
            assert hashlib.sha256((REPO_ROOT / source["path"]).read_bytes()).hexdigest() == source["readme_sha256"]
    print(summary.pivot(index=["view", "model"], columns="metric", values="mean").round(3).to_string())


if __name__ == "__main__":
    main()
