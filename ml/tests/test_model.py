"""Learned models (D-017): the depth ladder detects a combination when one exists; SHAP
additivity; ridge handles NaN with training-fold imputation."""

from __future__ import annotations

import numpy as np
import pandas as pd
import pytest

from aclscreen.eval import cv
from aclscreen.model import ladder as ladder_mod

FEATS = ["x1", "x2", "noise1", "noise2"]


def synthetic(fn, n_subjects=9, per=40, seed=0) -> pd.DataFrame:
    rng = np.random.default_rng(seed)
    n = n_subjects * per
    x = rng.uniform(-1, 1, size=(n, len(FEATS)))
    df = pd.DataFrame(x, columns=FEATS)
    df["subject_id"] = np.repeat([f"s{i}" for i in range(n_subjects)], per)
    df["trial_variant"] = "bilateral"
    df["y"] = 3.0 + fn(df.x1, df.x2) + rng.normal(0, 0.05, n)
    return df


def ladder(df, n_repeats=5):
    models = {f"d{d}": lambda tr, te, d=d: ladder_mod.xgb_depth(tr, te, d, FEATS) for d in (1, 2)}
    parts = cv.repeated_partitions(df.subject_id, df.y, n_repeats=n_repeats)
    per_repeat, _ = cv.evaluate(models, df, parts)
    out = cv.summarise(per_repeat)
    m = out[(out.subset == "all") & (out.metric == "mae")].set_index("model")["mean"]
    return m.to_dict(), cv.paired(per_repeat, "d2", "d1")


def test_depth2_beats_depth1_on_a_product():
    """y = 2 * x1 * x2 with zero-mean, independent x: no additive function of x1 and x2 explains
    it, so depth 1 stays at the null MAE and depth 2 must win in every repeat (same folds)."""
    df = synthetic(lambda a, b: 2 * a * b)
    m, p = ladder(df)
    null = np.mean(np.abs(df.y - df.y.mean()))
    assert m["d1"] > 0.8 * null
    assert p["a_wins_share"] == 1.0 and m["d2"] < 0.8 * m["d1"]


def test_depth2_also_beats_depth1_on_a_sum():
    """Caveat for the verdict, measured: with a fixed 200-tree budget, depth 2 fits a purely
    ADDITIVE target faster than depth 1 too. So D beating C is not by itself evidence of
    combinations; the SHAP interaction values are (D-017)."""
    m, p = ladder(synthetic(lambda a, b: a + b))
    assert p["a_wins_share"] == 1.0 and m["d2"] < m["d1"]


def test_shap_additivity():
    df = synthetic(lambda a, b: 2 * a * b)
    df.loc[::7, "x2"] = np.nan  # missing values take XGBoost's default branch
    tr, te = df.iloc[:200], df.iloc[200:]
    m = ladder_mod.fit_xgb(tr, 2, FEATS)
    main, inter, base, pred = ladder_mod.shap_values(m, te, FEATS)
    assert main.shape == (len(te), 4) and inter.shape == (len(te), 4, 4)
    assert np.allclose(base + main.sum(axis=1), pred, atol=ladder_mod.ADDITIVITY_TOL)
    assert np.allclose(inter.sum(axis=2), main, atol=1e-5)  # rows of the matrix = main effects
    assert np.allclose(pred, m.predict(te[FEATS].to_numpy(float)), atol=1e-5)
    # the product's credit sits off the diagonal
    off = np.abs(inter[:, 0, 1]).mean()
    assert off > np.abs(inter[:, 2, 3]).mean() * 10


def test_ridge_imputes_on_training_fold_only():
    df = synthetic(lambda a, b: a + b)
    tr, te = df.iloc[:200].copy(), df.iloc[200:].copy()
    te["x1"] = np.nan  # test rows MISSING -> training median, never 0 by accident
    p = ladder_mod.ridge(tr, te, FEATS)
    assert np.all(np.isfinite(p))
    tr_all_nan = tr.assign(noise1=np.nan)  # an all-NaN column (single_view) is dropped
    assert np.all(np.isfinite(ladder_mod.ridge(tr_all_nan, te, FEATS)))


def test_fixed_config_is_deterministic():
    df = synthetic(lambda a, b: a * b)
    tr, te = df.iloc[:200], df.iloc[200:]
    a = ladder_mod.xgb_depth(tr, te, 2, FEATS)
    b = ladder_mod.xgb_depth(tr, te, 2, FEATS)
    assert np.array_equal(a, b)


@pytest.mark.parametrize("name", ["C", "D", "E"])
def test_ladder_depths(name):
    depth = {"C": 1, "D": 2, "E": 3}[name]
    assert ladder_mod.MODELS[name].keywords["depth"] == depth
