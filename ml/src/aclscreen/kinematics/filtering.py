"""Zero-lag Butterworth low-pass for landmark and marker trajectories.

Runs after the visibility gate and gap fill (decisions/D-007): input must have
no NaNs. Every parameter comes from shared/pipeline_config.json through
aclscreen.config. The edge handling (padtype, padlen, steady-state initial
conditions via method="pad") is passed explicitly, never left to scipy's
defaults, because the Dart port has to reproduce it exactly (D-007).
"""

from __future__ import annotations

import numpy as np
from numpy.typing import ArrayLike, NDArray
from scipy import signal

from aclscreen.config import PIPELINE


def butterworth_coefficients(fs_hz: float) -> tuple[NDArray[np.float64], NDArray[np.float64]]:
    """Per-pass (b, a) whose forward-backward application has its -3 dB point at
    BUTTERWORTH_CUTOFF_HZ for a signal sampled at fs_hz."""
    return signal.butter(
        PIPELINE.butterworth_design_order,
        PIPELINE.butterworth_design_cutoff_hz_at(fs_hz),
        btype="lowpass",
        fs=fs_hz,
    )


def lowpass_filtfilt(x: ArrayLike, fs_hz: float, axis: int = 0) -> NDArray[np.float64]:
    """Filter x along `axis` (time) with the pipeline's zero-lag Butterworth.

    Raises ValueError if x contains NaN (fill gaps first) or is not longer than
    the edge padding (PIPELINE.butterworth_padlen samples).
    """
    arr = np.asarray(x, dtype=np.float64)
    if np.isnan(arr).any():
        raise ValueError("Input contains NaN: gate and fill gaps before filtering (D-007).")
    padlen = PIPELINE.butterworth_padlen
    if arr.shape[axis] <= padlen:
        raise ValueError(
            f"Signal has {arr.shape[axis]} samples along axis {axis}; the filter needs "
            f"more than padlen = {padlen}."
        )
    b, a = butterworth_coefficients(fs_hz)
    return signal.filtfilt(
        b,
        a,
        arr,
        axis=axis,
        padtype=PIPELINE.butterworth_padtype,
        padlen=padlen,
        method="pad",
    )
