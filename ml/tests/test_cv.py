"""Outer validation (D-017): split disjointness, stratification, distinct partitions, pooled
out-of-fold predictions, mean +- SD-only export, baselines on known inputs."""

from __future__ import annotations

import numpy as np
import pandas as pd
import pytest

from aclscreen.eval import cv
from aclscreen.model import baselines as bl


def frame(n_subjects=9, per=6) -> pd.DataFrame:
    s = np.repeat([f"s{i}" for i in range(n_subjects)], per)
    y = np.repeat(np.arange(n_subjects, dtype=float), per)  # subject i has mean y = i
    return pd.DataFrame({
        "subject_id": s, "y": y, "checklist_total": y + 2.0,
        "trial_variant": np.tile(["bilateral", "asymmetric"], n_subjects * per // 2),
    })  # fmt: skip


def test_folds_disjoint_and_stratified():
    df = frame()
    for part in cv.repeated_partitions(df.subject_id, df.y):
        splits = cv.splits_from(part, df.subject_id)
        assert len(splits) == 3
        test_rows = np.concatenate([te for _, te in splits])
        assert sorted(test_rows) == list(range(len(df)))  # every row tested exactly once
        for tr, te in splits:
            cv.assert_disjoint(df.subject_id, tr, te)
            # one subject from each tertile (means 0-2, 3-5, 6-8) per fold
            tert = sorted(int(m) // 3 for m in df.iloc[te].groupby("subject_id").y.mean())
            assert tert == [0, 1, 2]


def test_partitions_distinct_and_deterministic():
    df = frame()
    a = cv.repeated_partitions(df.subject_id, df.y)
    assert a == cv.repeated_partitions(df.subject_id, df.y)  # seeded from GLOBAL_SEED
    keys = {frozenset(frozenset(s for s in p if p[s] == f) for f in range(3)) for p in a}
    assert len(keys) == cv.N_REPEATS
    with pytest.raises(ValueError, match="distinct"):
        cv.repeated_partitions(df.subject_id, df.y, n_repeats=37)  # only 3! * 3! = 36 exist


def test_same_partition_applies_to_another_matrix():
    """single_view reuses two_view's partitions even with different rows per subject."""
    df = frame()
    part = cv.repeated_partitions(df.subject_id, df.y, n_repeats=1)[0]
    fewer = df[(df.subject_id != "s0") | (df.index % 6 < 2)].reset_index(drop=True)
    full = [set(df.subject_id.iloc[te]) for _, te in cv.splits_from(part, df.subject_id)]
    less = [set(fewer.subject_id.iloc[te]) for _, te in cv.splits_from(part, fewer.subject_id)]
    assert full == less


def test_disjointness_assertion_fires():
    with pytest.raises(AssertionError, match="s1"):
        cv.assert_disjoint(["s0", "s1", "s1"], np.array([0, 1]), np.array([2]))


def test_baselines_on_known_inputs():
    df = frame()
    tr, te = df.iloc[:30], df.iloc[30:]
    assert np.all(bl.null_mean(tr, te) == tr.y.mean())
    assert np.array_equal(bl.checklist(tr, te), te.y + 2.0)
    assert np.allclose(bl.checklist_bias_corrected(tr, te), te.y)  # bias -2 removed exactly


def test_evaluate_exports_only_mean_sd():
    df = frame()
    parts = cv.repeated_partitions(df.subject_id, df.y)
    per_repeat, preds = cv.evaluate(bl.BASELINES, df, parts)
    assert preds["A"].shape == (cv.N_REPEATS, len(df))
    out = cv.summarise(per_repeat)
    assert list(out.columns) == ["model", "subset", "metric", "mean", "sd", "n_repeats"]
    assert (out.n_repeats == cv.N_REPEATS).all()
    a = out[(out.model == "A") & (out.subset == "all")].set_index("metric")
    assert a.loc["mae", "mean"] == 2.0 and a.loc["mae", "sd"] == 0.0  # A has no training
    assert a.loc["ba_bias", "mean"] == 2.0
    ap = out[(out.model == "A'") & (out.subset == "all")].set_index("metric")
    assert ap.loc["mae", "mean"] == pytest.approx(0.0, abs=1e-12)
    p = cv.paired(per_repeat, "A'", "A")
    assert p["diff_mean"] == pytest.approx(-2.0) and p["a_wins_share"] == 1.0


def test_predictions_are_clipped():
    df = frame()
    part = cv.repeated_partitions(df.subject_id, df.y, n_repeats=1)[0]
    splits = cv.splits_from(part, df.subject_id)
    p = cv.out_of_fold(lambda tr, te: np.full(len(te), 99.0), df, splits)
    assert p.max() == cv.CLIP[1]


def test_binary_counts():
    m = cv.metrics(np.array([6.0, 5.0, 1.0, 1.0]), np.array([5.0, 1.0, 5.0, 1.0]))
    assert (m["ge5_tp"], m["ge5_fp"], m["ge5_fn"], m["ge5_tn"]) == (1, 1, 1, 1)
    assert m["ge5_sensitivity"] == 0.5 and m["ge5_specificity"] == 0.5


def test_subject_permutation_swaps_whole_subjects():
    labels = pd.DataFrame({
        "subject": ["a"] * 4 + ["b"] * 4,
        "trial": ["DJ1", "DJ2", "DJAsym1", "DJAsym2"] * 2,
        "variant": ["bilateral", "bilateral", "asymmetric", "asymmetric"] * 2,
        "t": [1.0, 2.0, 3.0, 4.0, 10.0, 20.0, 30.0, 40.0],
    })  # fmt: skip
    # subject a lost DJ1 (excluded); its DJ2 must still map to b's DJ2, not b's DJ1
    df = pd.DataFrame({
        "subject_id": ["a", "a", "a", "b"], "trial_id": ["DJ2", "DJAsym1", "DJAsym2", "DJ1"],
        "trial_variant": ["bilateral", "asymmetric", "asymmetric", "bilateral"],
    })  # fmt: skip
    same = cv.subject_permuted_targets(df, labels, {"a": "a", "b": "b"}, "t")
    assert list(same) == [2.0, 3.0, 4.0, 10.0]
    swap = cv.subject_permuted_targets(df, labels, {"a": "b", "b": "a"}, "t")
    assert list(swap) == [20.0, 30.0, 40.0, 1.0]
