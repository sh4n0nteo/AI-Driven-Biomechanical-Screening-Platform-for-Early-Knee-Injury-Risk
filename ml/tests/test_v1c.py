"""Model v1c (D-026): the camera-alignment option must leave every earlier path unchanged, lag 0
must be the identity, and a real lag must change the two_view rows (positive control)."""

from __future__ import annotations

import importlib.util
from pathlib import Path

import pandas as pd
import pytest

from aclscreen import paths
from aclscreen.labels import make_labels as mk

SPIKES = Path(__file__).resolve().parents[1] / "spikes"


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


@pytest.fixture(scope="module")
def bf():
    return _module(SPIKES / "2026-10-15-model-v1" / "build_features.py", "build_features_v1c")


def test_earlier_sources_are_not_aligned(bf):
    for s in ("python", "browser_cpu", "browser_gpu"):
        assert bf.sync_lags(s) is None
    assert bf.output_path("two_view", "browser_cpu_aligned").name == "features_v1c_two_view.parquet"
    assert bf.SOURCES["browser_cpu_aligned"]["root"] == bf.SOURCES["browser_cpu"]["root"]
    assert bf.SOURCES["browser_cpu_aligned"]["stage"] == "features_v1c"


@pytest.mark.data
def test_v1c_lag_table_is_complete(bf):
    for s in ("browser_cpu_aligned", "browser_gpu_aligned", "python_aligned"):
        lags = bf.sync_lags(s)
        assert len(lags) == 54
        assert all((lag is None) == (reason is not None) for lag, reason in lags.values())


@pytest.mark.data
def test_alignment_off_and_lag_zero_give_v1b_byte_for_byte(bf, tmp_path, monkeypatch):
    """Default path (no lags) and every lag = 0 both give v1b's stored checklist, inclusion and
    matrices byte for byte; lag +7 everywhere changes the two_view rows (positive control)."""
    lab = _module(bf.LABELS_SPIKE / "run.py", "labels_run_v1c")
    trials = lab._t13b().trials_table()
    mocap_kin = {(s, t): k for s, t, _, k in mk.load_mocap_trials()}
    root = bf.landmark_root("browser_cpu")
    labels = pd.read_csv(mk.OUT, comment="#")
    stored = (bf.V1B / "baseline_scores_browser_cpu.csv").read_text()
    keys = list(zip(trials.subject_id, trials.trial_id, strict=True))

    def run(lags):
        base, _ = lab.baseline_scores(trials, mocap_kin, root, lags)
        monkeypatch.setattr(bf, "sync_lags", lambda source: lags)
        mats, _ = bf.build("browser_cpu_aligned" if lags is not None else "browser_cpu")
        return base, {v: bf.attach(df, v, base, labels) for v, df in mats.items()}

    for lags in (None, {k: (0, None) for k in keys}):
        base, mats = run(lags)
        out = tmp_path / "base.csv"
        base.to_csv(out, index=False)
        assert out.read_text() == stored
        for view, df in mats.items():
            out = tmp_path / f"{view}.parquet"
            df.to_parquet(out, index=False)
            assert out.read_bytes() == bf.output_path(view, "browser_cpu").read_bytes(), view

    _, shifted = run({k: (7, None) for k in keys})
    v1b = pd.read_parquet(bf.output_path("two_view", "browser_cpu"))
    assert not shifted["two_view"].equals(v1b)
    assert shifted["single_view"].equals(
        pd.read_parquet(bf.output_path("single_view", "browser_cpu"))
    )
    assert paths.PROCESSED.exists()
