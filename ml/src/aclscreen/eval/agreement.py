"""Agreement between a measurement and its reference: MAE, RMSE, Pearson r, ICC(2,1),
Bland-Altman. Pairs with a NaN on either side are dropped; every result carries its n.

Pooling: these functions treat their inputs as independent pairs. Points within one trial's
101-point landing window are NOT independent, so window-level results are computed per trial
and summarised across trials; point-pooled numbers are labelled as such by the caller.
"""

from __future__ import annotations

import numpy as np
from numpy.typing import ArrayLike


def _pairs(x: ArrayLike, y: ArrayLike) -> tuple[np.ndarray, np.ndarray]:
    x, y = np.asarray(x, float).ravel(), np.asarray(y, float).ravel()
    keep = np.isfinite(x) & np.isfinite(y)
    return x[keep], y[keep]


def mae(x, y) -> float:
    x, y = _pairs(x, y)
    return float(np.mean(np.abs(x - y))) if x.size else np.nan


def rmse(x, y) -> float:
    x, y = _pairs(x, y)
    return float(np.sqrt(np.mean((x - y) ** 2))) if x.size else np.nan


def pearson_r(x, y) -> float:
    x, y = _pairs(x, y)
    if x.size < 3 or np.std(x) == 0 or np.std(y) == 0:
        return np.nan
    return float(np.corrcoef(x, y)[0, 1])


def icc_2_1(ratings: ArrayLike) -> float:
    """ICC(2,1): two-way random effects, absolute agreement, single measurement
    (Shrout & Fleiss 1979; McGraw & Wong ICC(A,1)). ratings: (n targets, k raters);
    rows with any NaN are dropped."""
    y = np.asarray(ratings, float)
    y = y[np.isfinite(y).all(axis=1)]
    n, k = y.shape
    if n < 2:
        return np.nan
    grand = y.mean()
    ssr = k * np.sum((y.mean(axis=1) - grand) ** 2)
    ssc = n * np.sum((y.mean(axis=0) - grand) ** 2)
    sse = np.sum((y - grand) ** 2) - ssr - ssc
    msr, msc, mse = ssr / (n - 1), ssc / (k - 1), sse / ((n - 1) * (k - 1))
    return float((msr - mse) / (msr + (k - 1) * mse + k * (msc - mse) / n))


def bland_altman(x, y) -> tuple[float, float, float]:
    """(bias, lower, upper) of x - y: bias = mean difference, limits = bias +- 1.96 SD
    (sample SD, ddof = 1)."""
    x, y = _pairs(x, y)
    if x.size < 2:
        return (np.nan, np.nan, np.nan)
    d = x - y
    bias, sd = float(d.mean()), float(d.std(ddof=1))
    return bias, bias - 1.96 * sd, bias + 1.96 * sd


def summary(measured, reference) -> dict:
    """All metrics for one measure; measured - reference is the error."""
    x, y = _pairs(measured, reference)
    bias, lo, hi = bland_altman(x, y)
    return {
        "n": int(x.size),
        "mae": mae(x, y),
        "rmse": rmse(x, y),
        "r": pearson_r(x, y),
        "icc_2_1": icc_2_1(np.column_stack([x, y])) if x.size else np.nan,
        "ba_bias": bias,
        "ba_lo": lo,
        "ba_hi": hi,
    }


def cohen_kappa(x, y) -> tuple[float, float, int]:
    """(Cohen's kappa, % agreement, n) for two categorical ratings of the same targets
    (unweighted; Cohen 1960). Pairs with a NaN / None on either side are dropped (MISSING
    items are counted by the caller, never scored). kappa is NaN when chance agreement is 1
    (both raters constant on the same category); it is still defined (and 0 or negative)
    when only one rater is constant."""
    x, y = _pairs(x, y)
    if not x.size:
        return np.nan, np.nan, 0
    po = float(np.mean(x == y))
    cats = np.union1d(x, y)
    pe = float(sum(np.mean(x == c) * np.mean(y == c) for c in cats))
    kappa = np.nan if pe == 1 else (po - pe) / (1 - pe)
    return kappa, 100 * po, int(x.size)
