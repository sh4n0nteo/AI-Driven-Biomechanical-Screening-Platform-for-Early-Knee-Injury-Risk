"""IC accuracy against force-plate initial contact, and the leave-one-subject-out bias
correction pre-registered in D-004.

Error = detected time - force-plate IC time, in ms (positive = detected late). Detected
time = frame / fps on the pts axis. "Within +-1 / +-2 frames" = |error| <= 1 / 2 frame
periods (16.7 / 33.3 ms at 60 fps).

Bias correction (D-004, pre-registered): one constant offset per candidate x source,
estimated by leave-one-subject-out. The offset applied to subject s is the MEDIAN error of
the OTHER subjects' feet, converted to frames and rounded half-up to a WHOLE frame (a
deployed detector can only move IC by whole frames). It is never estimated with the
held-out subject, and never on all data at once.
"""

from __future__ import annotations

import math

import numpy as np
from numpy.typing import ArrayLike


def error_ms(frame: ArrayLike, ic_time_s: ArrayLike, fps: float) -> np.ndarray:
    return (np.asarray(frame, float) / fps - np.asarray(ic_time_s, float)) * 1000.0


def summarise(err_ms: ArrayLike, fps: float) -> dict:
    e = np.asarray(err_ms, float)
    n_total = e.size
    e = e[np.isfinite(e)]
    period = 1000.0 / fps
    if not e.size:
        return {"n": 0, "n_total": n_total}
    q25, q75 = np.percentile(e, [25, 75])
    return {
        "n": int(e.size),
        "n_total": int(n_total),
        "median_ms": float(np.median(e)),
        "mean_ms": float(np.mean(e)),
        "iqr_lo_ms": float(q25),
        "iqr_hi_ms": float(q75),
        # tiny tolerance so an error of exactly one frame period counts as within
        "pct_within_1": float(100 * np.mean(np.abs(e) <= period + 1e-9)),
        "pct_within_2": float(100 * np.mean(np.abs(e) <= 2 * period + 1e-9)),
    }


def loso_offset_frames(err_ms: ArrayLike, groups: ArrayLike, fps: float) -> np.ndarray:
    """Per-row offset (whole frames) estimated without the row's own subject.

    groups: subject id per row. A subject with no other subject's finite errors gets NaN.
    """
    e = np.asarray(err_ms, float)
    groups = np.asarray(groups)
    if e.shape != groups.shape:
        raise ValueError("err_ms and groups must have the same shape")
    out = np.full(e.shape, np.nan)
    for s in np.unique(groups):
        held_out = groups == s
        train = ~held_out
        assert not np.any(train & held_out)  # the held-out subject is never in its own fit
        others = e[train][np.isfinite(e[train])]
        if others.size:
            out[held_out] = math.floor(np.median(others) / (1000.0 / fps) + 0.5)
    return out


def corrected_frames(frame: ArrayLike, offset_frames: ArrayLike) -> np.ndarray:
    """Detected frame shifted by the (whole-frame) offset: earlier if the detector is late."""
    return np.asarray(frame, float) - np.asarray(offset_frames, float)
