"""Agreement statistics and IC accuracy / leave-one-subject-out bias, on known data."""

import numpy as np
import pytest

from aclscreen.eval import agreement as ag
from aclscreen.events import accuracy as acc

FPS = 60.0


def test_icc_2_1_matches_shrout_fleiss_1979():
    # Shrout & Fleiss (1979) Table 2: 6 targets x 4 judges; ICC(2,1) = 0.29.
    y = [[9, 2, 5, 8], [6, 1, 3, 2], [8, 4, 6, 8], [7, 1, 2, 6], [10, 5, 6, 9], [6, 2, 4, 7]]
    assert ag.icc_2_1(y) == pytest.approx(0.29, abs=0.005)


def test_perfect_agreement_and_constant_bias():
    x = np.array([10.0, 20.0, 35.0, 50.0])
    s = ag.summary(x, x)
    assert s["mae"] == 0 and s["r"] == pytest.approx(1) and s["icc_2_1"] == pytest.approx(1)
    biased = ag.summary(x + 5, x)
    assert biased["ba_bias"] == pytest.approx(5) and biased["ba_lo"] == pytest.approx(5)
    assert biased["r"] == pytest.approx(1) and biased["icc_2_1"] < 1  # absolute agreement


def test_nan_pairs_are_dropped():
    s = ag.summary([1.0, np.nan, 3.0, 4.0], [1.0, 2.0, np.nan, 4.0])
    assert s["n"] == 2 and s["mae"] == 0


def test_error_and_within_frames():
    err = acc.error_ms([61, 62, 63], [1.0, 1.0, 1.0], FPS)
    np.testing.assert_allclose(err, [1000 / 60, 2000 / 60, 3000 / 60])
    s = acc.summarise(err, FPS)
    assert s["pct_within_1"] == pytest.approx(100 / 3) and s["pct_within_2"] == pytest.approx(
        200 / 3
    )


def test_loso_never_uses_the_held_out_subject():
    # Subject C is wildly late; its own offset must come only from A and B.
    frame_ms = 1000 / FPS
    err = np.array([2, 2, 2, 2, 50, 50]) * frame_ms
    groups = np.array(["A", "A", "B", "B", "C", "C"])
    off = acc.loso_offset_frames(err, groups, FPS)
    np.testing.assert_array_equal(off[groups == "C"], [2, 2])  # median of A and B only
    # A's offset uses B and C: median of [2, 2, 50, 50] = 26 frames.
    np.testing.assert_array_equal(off[groups == "A"], [26, 26])
    # Changing C's errors never changes C's own offset.
    err2 = err.copy()
    err2[groups == "C"] = -40 * frame_ms
    np.testing.assert_array_equal(acc.loso_offset_frames(err2, groups, FPS)[groups == "C"], [2, 2])


def test_corrected_frames_shift_late_detections_earlier():
    np.testing.assert_array_equal(acc.corrected_frames([100, 50], [2, -1]), [98, 51])


def test_cohen_kappa_analytic():
    # 2x2 table [[20, 5], [10, 15]]: po = 0.7, pe = 0.5*0.6 + 0.5*0.4 = 0.5 -> kappa 0.4.
    x = [1] * 25 + [0] * 25
    y = [1] * 20 + [0] * 5 + [1] * 10 + [0] * 15
    k, pct, n = ag.cohen_kappa(x, y)
    assert k == pytest.approx(0.4) and pct == pytest.approx(70.0) and n == 50
    assert ag.cohen_kappa([0, 1, 2], [0, 1, 2])[0] == pytest.approx(1.0)
    assert np.isnan(ag.cohen_kappa([0, 0], [0, 0])[0])  # chance agreement = 1
    assert ag.cohen_kappa([np.nan, 1, 0], [1, 1, 0])[2] == 2  # missing pairs dropped
