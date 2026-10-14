"""Clock-offset estimator (D-011): known lags on synthetic signals."""

import numpy as np
import pytest

from aclscreen.config import PIPELINE
from aclscreen.data import opencap_sync as sy

FPS = 60.0


def smooth_signal(t: np.ndarray) -> np.ndarray:
    """A landing-like trace: a drop, a bounce, slow drift."""
    return 300 * np.tanh(4 * (t - 1.0)) + 80 * np.exp(-((t - 1.6) ** 2) / 0.02) + 20 * np.sin(3 * t)


@pytest.mark.parametrize("true_lag", [-12.0, 0.0, 3.4, 9.75])
def test_recovers_a_known_sub_frame_lag_despite_scale_and_offset(true_lag):
    t_ref = np.arange(0, 3.0, 0.01)  # mocap clock, 100 Hz
    ref = smooth_signal(t_ref)
    frames = np.arange(150)
    bp = 0.6 * smooth_signal((frames - true_lag) / FPS) + 400  # other units, other origin
    tl = sy.track_lag(bp, t_ref, ref, FPS)
    assert not tl.on_edge and tl.r > 0.99
    assert tl.lag == pytest.approx(true_lag, abs=0.15)


def test_peak_on_the_search_edge_is_flagged_not_refined():
    t_ref = np.arange(0, 3.0, 0.01)
    lag = PIPELINE.clock_offset_max_lag_frames + 8
    frames = np.arange(150)
    bp = smooth_signal((frames - lag) / FPS)
    tl = sy.track_lag(bp, t_ref, smooth_signal(t_ref), FPS)
    assert tl.on_edge and abs(tl.lag) == PIPELINE.clock_offset_max_lag_frames


def test_classify_and_combine():
    assert sy.classify(0.5) == sy.RESOLVED
    assert sy.classify(PIPELINE.clock_offset_resolved_iqr_frames) == sy.RESOLVED
    assert sy.classify(1.5) == sy.OFFSET_IMPRECISE
    assert sy.classify(2.5) == sy.OFFSET_UNRESOLVED
    assert sy.classify(np.nan) == sy.OFFSET_UNRESOLVED
    off, iqr, status = sy.combine([3.0, 3.2, 2.9, 3.1, np.nan, 30.0])
    assert off == pytest.approx(3.1) and iqr < 1 and status == sy.RESOLVED
    assert sy.combine([np.nan])[2] == sy.OFFSET_UNRESOLVED


def test_too_little_overlap_gives_none():
    t_ref = np.arange(0, 0.3, 0.01)
    assert sy.track_lag(np.arange(150.0), t_ref, smooth_signal(t_ref), FPS) is None
