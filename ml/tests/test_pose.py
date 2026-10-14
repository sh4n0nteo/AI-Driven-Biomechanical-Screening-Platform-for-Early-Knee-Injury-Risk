"""Pose extraction and Stage B preprocessing: analytic tests first, then data."""

import cv2
import numpy as np
import pandas as pd
import pytest

from aclscreen import paths
from aclscreen.config import PIPELINE
from aclscreen.pose import extraction as ex
from aclscreen.pose import preprocess as pp

FS = 60.0
REQ = PIPELINE.required_landmarks


def visibilities(n: int, value: float = 0.95) -> np.ndarray:
    return np.full((n, ex.N_LANDMARKS), value)


# ---------------------------------------------------------------- gate


def test_gate_flags_the_known_failing_frame():
    v = visibilities(10)
    v[4, REQ[3]] = 0.3
    assert np.flatnonzero(~pp.gate(v)).tolist() == [4]


def test_gate_uses_weakest_landmark_not_mean():
    v = visibilities(1)
    v[0, REQ[0]] = 0.1  # mean over the 12 required = (11 * 0.95 + 0.1) / 12 ~ 0.88
    assert v[0, list(REQ)].mean() > PIPELINE.visibility_gate
    assert not pp.gate(v)[0]


def test_gate_threshold_is_inclusive_and_ignores_unrequired_landmarks():
    v = visibilities(2, PIPELINE.visibility_gate)
    unrequired = next(i for i in range(ex.N_LANDMARKS) if i not in REQ)
    v[1, unrequired] = 0.0
    assert pp.gate(v).tolist() == [True, True]


def test_gate_fails_frames_without_pose():
    v = visibilities(3)
    v[1] = np.nan
    assert pp.gate(v).tolist() == [True, False, True]


# ---------------------------------------------------------------- fill


def cubic(t: np.ndarray) -> np.ndarray:
    return np.column_stack([0.002 * t**3 - 0.1 * t**2 + t + 5, -0.001 * t**3 + 0.5 * t])


@pytest.mark.parametrize("gap", [1, 3])
def test_short_interior_gap_reproduces_a_cubic_exactly(gap):
    t = np.arange(40.0)
    x = cubic(t)
    ok = np.ones(40, bool)
    ok[10 : 10 + gap] = False
    out, filled, gaps = pp.fill_gaps(x, ok)
    np.testing.assert_allclose(out, x, atol=1e-9)
    assert np.flatnonzero(filled).tolist() == list(range(10, 10 + gap))
    assert gaps == []


def test_gap_longer_than_max_is_not_filled_and_reported():
    x = cubic(np.arange(40.0))
    ok = np.ones(40, bool)
    ok[20:24] = False  # 4 frames > MAX_GAP_FRAMES = 3
    out, filled, gaps = pp.fill_gaps(x, ok)
    assert pp.GAP_TOO_LONG == "GAP_GT_3"
    assert gaps == [pp.Gap("GAP_GT_3", 20, 23)]
    assert np.isnan(out[20:24]).all() and not filled.any()
    np.testing.assert_array_equal(out[ok], x[ok])


def test_short_gap_at_an_edge_is_not_extrapolated():
    x = cubic(np.arange(20.0))
    ok = np.ones(20, bool)
    ok[:2] = False
    ok[-1] = False
    _, filled, gaps = pp.fill_gaps(x, ok)
    assert gaps == [pp.Gap(pp.GAP_AT_EDGE, 0, 1), pp.Gap(pp.GAP_AT_EDGE, 19, 19)]
    assert not filled.any()


def test_false_runs():
    m = np.array([0, 0, 1, 1, 0, 1, 0], bool)
    assert pp.false_runs(m) == [(0, 1), (4, 4), (6, 6)]
    assert pp.false_runs(np.ones(3, bool)) == []


# ---------------------------------------------------------------- filter


def sine(freq_hz: float, n: int = 1200) -> np.ndarray:
    return np.sin(2 * np.pi * freq_hz * np.arange(n) / FS)


def amplitude(y: np.ndarray, freq_hz: float, margin: int = 240) -> float:
    t = np.arange(len(y))[margin:-margin] / FS
    basis = np.column_stack([np.sin(2 * np.pi * freq_hz * t), np.cos(2 * np.pi * freq_hz * t)])
    (s, c), *_ = np.linalg.lstsq(basis, y[margin:-margin], rcond=None)
    return float(np.hypot(s, c))


def test_filter_passes_slow_sine_within_one_percent():
    out, short = pp.filter_runs(sine(1.5)[:, None], FS)
    assert short == []
    assert amplitude(out[:, 0], 1.5) == pytest.approx(1.0, rel=0.01)


def test_filter_is_minus_3db_at_cutoff_at_60fps():
    fc = PIPELINE.butterworth_cutoff_hz
    out, _ = pp.filter_runs(sine(fc)[:, None], FS)
    assert amplitude(out[:, 0], fc) == pytest.approx(1 / np.sqrt(2), abs=0.01)


def test_lowpass_raises_on_nan():
    from aclscreen.kinematics.filtering import lowpass_filtfilt

    x = sine(2.0)
    x[100] = np.nan
    with pytest.raises(ValueError, match="NaN"):
        lowpass_filtfilt(x, FS)


def test_filter_never_crosses_a_gap():
    x = sine(2.0, 120)[:, None].copy()
    x[50:55] = np.nan
    a, _ = pp.filter_runs(x, FS)
    x2 = x.copy()
    x2[55:] += 10.0  # change only the run after the gap
    b, _ = pp.filter_runs(x2, FS)
    np.testing.assert_array_equal(a[:50], b[:50])
    assert np.isnan(a[50:55]).all()


def test_run_too_short_to_pad_becomes_nan():
    padlen = PIPELINE.butterworth_padlen
    x = sine(2.0, 100)[:, None].copy()
    x[30] = np.nan
    x[31 + padlen] = np.nan  # run 31..31+padlen-1 has exactly padlen frames
    out, short = pp.filter_runs(x, FS)
    assert short == [pp.Gap(pp.RUN_LE_PADLEN, 31, 30 + padlen)]
    assert np.isnan(out[31 : 31 + padlen]).all()
    assert np.isfinite(out[:30]).all() and np.isfinite(out[32 + padlen :]).all()


def test_preprocess_order_gate_then_fill_then_filter():
    n = 120
    t = np.arange(n, dtype=float)
    coords = np.column_stack([np.sin(2 * np.pi * 1.0 * t / FS), 1000.0 * np.ones(n)])
    coords[60] = [50.0, -50.0]  # garbage the model returned on a low-visibility frame
    v = visibilities(n)
    v[60, REQ[0]] = 0.2
    p = pp.preprocess(coords, v, FS)
    assert not p.gate_pass[60] and p.filled[60] and p.gaps == []
    # The garbage never reaches the filter: frame 60 comes back close to the clean signal.
    assert p.coords[60, 0] == pytest.approx(np.sin(2 * np.pi * 60 / FS), abs=0.01)
    np.testing.assert_allclose(p.coords[:, 1], 1000.0, atol=1e-9)


# ---------------------------------------------------------------- time and schema


@pytest.mark.parametrize("fps", [60.0, 30.0, 59.94, 120.0])
def test_timestamps_strictly_increasing(fps):
    ts = [ex.timestamp_ms(i, fps) for i in range(2000)]
    assert all(b > a for a, b in zip(ts, ts[1:], strict=False))
    assert ts[0] == 0 and ex.timestamp_ms(3, 60.0) == 50


def test_frame_of_time_rounds_half_up():
    assert ex.frame_of_time(0.025, 60.0) == 2  # 1.5 -> 2 (Python's round() would give 2 too)
    assert ex.frame_of_time(0.0416666, 60.0) == 2  # 2.4999 -> 2
    assert ex.frame_of_time(1.5585, 60.0) == 94  # 93.51 -> 94


def test_raw_schema_is_stable():
    cols = ex.raw_columns()
    assert len(cols) == 4 + 33 * 5 + 33 * 3 == 268
    assert cols[:9] == [
        "frame",
        "timestamp_ms",
        "decoded",
        "detected",
        "lm00_x",
        "lm00_y",
        "lm00_z",
        "lm00_visibility",
        "lm00_presence",
    ]
    assert cols[-3:] == ["wlm32_x", "wlm32_y", "wlm32_z"]
    assert len(set(cols)) == len(cols)
    assert ex.RAW_SCHEMA_VERSION == "pose-raw 1"


@pytest.mark.skipif(not ex.MODEL_PATH.exists(), reason="model file not downloaded (models/)")
def test_extraction_on_synthetic_video_keeps_every_frame(tmp_path):
    # A blank 720 x 1280 clip: decoded, no pose -> rows kept, detected False, NaNs.
    path = tmp_path / "blank.avi"
    w = cv2.VideoWriter(str(path), cv2.VideoWriter_fourcc(*"MJPG"), FS, (720, 1280))
    for _ in range(15):
        w.write(np.full((1280, 720, 3), 128, np.uint8))
    w.release()
    e = ex.extract_video(path)
    df = e.landmarks
    assert list(df.columns) == ex.raw_columns()
    assert df.frame.tolist() == list(range(15))
    assert df.decoded.all() and not df.detected.any()
    assert df[ex.coordinate_columns()].isna().all().all()
    assert (np.diff(df.timestamp_ms) > 0).all()
    assert e.meta["model_sha256"] == ex.sha256(ex.MODEL_PATH)
    out = tmp_path / "x.parquet"
    ex.write_parquet(df, out, e.meta)
    back = pd.read_parquet(out)
    assert list(back.columns) == ex.raw_columns()
    assert back.dtypes["decoded"].kind == "b" and back.dtypes["frame"].kind == "i"
    assert ex.read_meta(out)["mediapipe_version"] == e.meta["mediapipe_version"]


# ---------------------------------------------------------------- data


@pytest.mark.data
def test_every_selected_video_has_raw_and_filtered_landmarks():
    sel = ex.select_videos(
        pd.read_csv(paths.MANIFESTS / "opencap_videos.csv"),
        pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv"),
    )
    assert len(sel) == 108
    assert sel.groupby("role").size().to_dict() == {"frontal": 54, "lateral": 54}
    missing = [
        p
        for v in sel.itertuples()
        for p in (
            ex.landmark_path(paths.INTERIM, v.subject_id, v.trial_id, v.camera, filtered=f)
            for f in (False, True)
        )
        if not p.is_file()
    ]
    assert not missing, missing[:3]
