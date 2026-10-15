"""aclscreen.pose.browser: browser pose JSON -> raw landmark schema, on synthetic input with
known answers (D-020)."""

from __future__ import annotations

import numpy as np
import pytest

from aclscreen.pose import browser as br
from aclscreen.pose import extraction as ex

N = ex.N_LANDMARKS


def result(frames, detected, fps=60.0):
    n = len(frames)
    lm = [float(f * 1000 + i * 10 + k) for f in frames for i in range(N) for k in range(5)]
    wl = [float(-(f * 1000 + i * 10 + k)) for f in frames for i in range(N) for k in range(3)]
    for row, d in enumerate(detected):  # the browser sends null where it found no pose
        if not d:
            lm[row * N * 5 : (row + 1) * N * 5] = [None] * N * 5
            wl[row * N * 3 : (row + 1) * N * 3] = [None] * N * 3
    return {
        "state": "done",
        "browser": "chrome test",
        "result": {
            "frames": list(frames),
            "timestampsMs": [ex.timestamp_ms(f, fps) for f in frames],
            "detected": list(detected),
            "landmarks": lm,
            "world": wl,
            "fps": fps,
            "width": 720,
            "height": 1280,
            "delegate": "CPU",
        },
    }


def test_missing_pts_become_undecoded_rows_and_values_land_on_their_frame():
    # OpenCap pattern with k = 2: no packets at pts 1, 2.
    df = br.raw_from_browser(result([0, 3, 4], [True, False, True]), n_frames=5)
    assert list(df.columns) == ex.raw_columns()
    assert df.frame.tolist() == [0, 1, 2, 3, 4]
    assert df.timestamp_ms.tolist() == [0, 17, 33, 50, 67]
    assert df.decoded.tolist() == [True, False, False, True, True]
    assert df.detected.tolist() == [True, False, False, False, True]
    assert df.loc[4, ex.lm_col(25, "visibility")] == 4000 + 250 + 3
    assert df.loc[0, ex.lm_col(0, "x")] == 0.0
    assert df.loc[4, ex.wlm_col(32, "z")] == -(4000 + 320 + 2)
    # not decoded, or decoded without a pose: NaN everywhere, as extraction.py writes
    assert df.loc[[1, 2, 3], ex.raw_columns()[4:]].isna().all().all()


def test_dtypes_match_extraction():
    df = br.raw_from_browser(result([0, 1], [True, True]), n_frames=2)
    assert df.frame.dtype == np.int64 and df.timestamp_ms.dtype == np.int64
    assert df.decoded.dtype == bool and df.detected.dtype == bool


def test_meta_records_source_delegate_and_missing_frames():
    m = br.browser_meta(result([0, 3, 4], [True, True, True]), n_frames=5, model_sha256="abc")
    assert (m["source"], m["delegate"], m["missing_leading_frames"], m["n_decoded"]) == (
        "browser", "CPU", 2, 3,
    )  # fmt: skip
    assert m["schema"] == ex.RAW_SCHEMA_VERSION


@pytest.mark.parametrize(
    "mutate, n_frames",
    [
        (lambda js: js["result"]["timestampsMs"].__setitem__(1, 16), 5),  # not half-up
        (lambda js: None, 4),  # frame 4 beyond n_frames
        (lambda js: js["result"]["frames"].reverse(), 5),  # not increasing
        (lambda js: js["result"]["landmarks"].pop(), 5),  # wrong length
        (lambda js: js.__setitem__("state", "failed"), 5),
    ],
)
def test_refuses_inconsistent_input(mutate, n_frames):
    js = result([0, 3, 4], [True, True, True])
    mutate(js)
    with pytest.raises(ValueError):
        br.raw_from_browser(js, n_frames)
