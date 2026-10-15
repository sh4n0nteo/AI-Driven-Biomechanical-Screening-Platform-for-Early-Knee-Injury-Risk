"""Learned models of the D-017 ladder, with fixed configurations (no tuning, no early stopping).

Each model is fit_predict(train, test) -> predicted mocap-rule LESS total for the test rows,
on the D-016 feature columns (NaN = MISSING). The harness (`aclscreen.eval.cv`) clips to
[0, 19] and never shows a model its test rows' targets.

- B: ridge, alpha 1.0, on standardised features; median imputation (ridge can't take NaN),
  imputer and scaler fitted on the training fold only. All-NaN training columns are dropped by
  the imputer (single_view's masked columns), constant ones get scale 1.
- C / D / E: XGBoost depth 1 / 2 (PRIMARY) / 3 (secondary), identical otherwise, so the only
  difference is whether feature combinations are allowed.

TreeSHAP comes from XGBoost itself (`pred_contribs`, `pred_interactions`); no shap package.
"""

from __future__ import annotations

from functools import partial

import numpy as np
import pandas as pd
import xgboost as xgb
from sklearn.impute import SimpleImputer
from sklearn.linear_model import Ridge
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

from aclscreen.config import PIPELINE
from aclscreen.features.matrix import FEATURES

RIDGE_ALPHA = 1.0
XGB_CONFIG = {
    "objective": "reg:squarederror",
    "n_estimators": 200,
    "learning_rate": 0.05,
    "min_child_weight": 3,
    "subsample": 0.8,
    "colsample_bytree": 0.8,
    "reg_lambda": 5.0,
    "reg_alpha": 0.0,
    "missing": np.nan,
    "n_jobs": 1,
    "random_state": PIPELINE.global_seed,
}
# XGBoost predicts in float32 (eps 1.2e-7): sums over ~46 attributions x 200 trees near y ~ 3
# carry ~1e-6 of rounding, so 1e-6 is below float32 precision (D-017 amendment).
ADDITIVITY_TOL = 1e-5


def ridge(train: pd.DataFrame, test: pd.DataFrame, features=FEATURES) -> np.ndarray:
    m = make_pipeline(SimpleImputer(strategy="median"), StandardScaler(), Ridge(alpha=RIDGE_ALPHA))
    m.fit(train[features].to_numpy(float), train.y.to_numpy(float))
    return m.predict(test[features].to_numpy(float))


def fit_xgb(train: pd.DataFrame, depth: int, features=FEATURES) -> xgb.XGBRegressor:
    y = train.y.to_numpy(float)
    m = xgb.XGBRegressor(max_depth=depth, base_score=float(y.mean()), **XGB_CONFIG)
    return m.fit(train[features].to_numpy(float), y)


def xgb_depth(train: pd.DataFrame, test: pd.DataFrame, depth: int, features=FEATURES):
    return fit_xgb(train, depth, features).predict(test[features].to_numpy(float))


def shap_values(m: xgb.XGBRegressor, test: pd.DataFrame, features=FEATURES):
    """(main effects n x p, interactions n x p x p, base value, unclipped prediction).
    Asserts additivity: base + sum of attributions = prediction within ADDITIVITY_TOL."""
    d = xgb.DMatrix(test[features].to_numpy(float), missing=np.nan, feature_names=list(features))
    booster = m.get_booster()
    contribs = booster.predict(d, pred_contribs=True).astype(float)
    inter = booster.predict(d, pred_interactions=True).astype(float)
    pred = booster.predict(d, output_margin=True).astype(float)
    base = contribs[:, -1]
    err = np.abs(base + contribs[:, :-1].sum(axis=1) - pred).max()
    if err > ADDITIVITY_TOL:
        raise AssertionError(f"SHAP additivity off by {err:.2e} > {ADDITIVITY_TOL}")
    err_i = np.abs(inter.sum(axis=(1, 2)) - pred).max()
    if err_i > ADDITIVITY_TOL:
        raise AssertionError(f"SHAP interaction additivity off by {err_i:.2e}")
    return contribs[:, :-1], inter[:, :-1, :-1], base, pred


MODELS = {
    "B": ridge,
    "C": partial(xgb_depth, depth=1),
    "D": partial(xgb_depth, depth=2),
    "E": partial(xgb_depth, depth=3),
}
