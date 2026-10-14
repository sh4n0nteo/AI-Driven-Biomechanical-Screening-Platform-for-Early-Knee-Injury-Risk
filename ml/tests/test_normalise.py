"""Landing window, resampling and the CP1 inclusion rule."""

import numpy as np
import pytest

from aclscreen.config import PIPELINE
from aclscreen.kinematics import normalise as nm
from aclscreen.kinematics.sources import LandingAngles
from aclscreen.pose.preprocess import GAP_AT_EDGE, GAP_TOO_LONG, RUN_LE_PADLEN, Gap


def test_landing_window_is_earliest_ic_to_latest_kfmax():
    assert nm.landing_window({"L": 40, "R": 42}, {"L": 60, "R": 58}) == (40, 60)
    assert nm.landing_window({"L": None, "R": 42}, {"L": None, "R": 58}) == (42, 58)
    assert nm.landing_window({"L": None, "R": None}, {"L": 5, "R": 6}) == nm.NO_EVENTS
    assert nm.landing_window({"L": 40}, {"L": 40}) == nm.DEGENERATE_LANDING_WINDOW


def test_resample_linear_series_is_exact_and_keeps_frames():
    frames = np.arange(10, 80)
    series = 2.0 * frames + 1
    a = LandingAngles("x", frames, 60.0, {"s": series})
    n = nm.normalise(a, 20, 70)
    assert len(n.curves["s"]) == PIPELINE.resample_points
    np.testing.assert_allclose(n.curves["s"], 2 * np.linspace(20, 70, 101) + 1)
    assert (n.ic_frame, n.kfmax_frame) == (20, 70)
    assert n.ic_time_s == pytest.approx(20 / 60) and n.kfmax_time_s == pytest.approx(70 / 60)


def test_inclusion_rule():
    gaps = [Gap(GAP_TOO_LONG, 1, 9), Gap(RUN_LE_PADLEN, 0, 0), Gap(GAP_AT_EDGE, 150, 151)]
    assert nm.inclusion(gaps, 40, 70) is None  # the leading pts gap is outside the landing
    assert nm.inclusion([*gaps, Gap(GAP_TOO_LONG, 65, 72)], 40, 70) == "LANDING_GAP_GT_3"
    assert nm.inclusion([Gap(RUN_LE_PADLEN, 30, 40)], 40, 70) == "LANDING_RUN_LE_PADLEN"
