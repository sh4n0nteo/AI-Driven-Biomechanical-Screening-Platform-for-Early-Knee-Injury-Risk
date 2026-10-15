"""Model v1b (D-020): the landmark-source parameter must leave the v1 path unchanged, and v1's
frozen results must reproduce exactly before anything new runs."""

from __future__ import annotations

import importlib.util
from pathlib import Path

import pandas as pd
import pytest

from aclscreen.labels import make_labels as mk

SPIKES = Path(__file__).resolve().parents[1] / "spikes"


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


@pytest.fixture(scope="module")
def bf():
    return _module(SPIKES / "2026-10-15-model-v1" / "build_features.py", "build_features_v1")


def test_sources_are_separate_files_and_stages(bf):
    assert bf.output_path("two_view") == bf.output_path("two_view", "python")
    assert bf.output_path("two_view", "python").name == "features_v1_two_view.parquet"
    assert bf.output_path("two_view", "browser_cpu").name == "features_v1b_two_view.parquet"
    assert bf.SOURCES["python"]["stage"] == "features_v1"
    assert bf.SOURCES["browser_cpu"]["stage"] == "features_v1b"
    assert bf.landmark_root("python") is None  # labels spike default: INTERIM, as before


@pytest.mark.data
def test_python_source_rebuilds_the_v1_matrices_byte_for_byte(bf, tmp_path):
    """The default (python) path through the parameterised code writes the same bytes as the
    stored v1 matrices: nothing about v1 changed."""
    labels = pd.read_csv(mk.OUT, comment="#")
    base, extra = bf.baseline_table("python")
    assert extra == []
    mats, _ = bf.build("python")
    for view, df in mats.items():
        out = tmp_path / f"{view}.parquet"
        bf.attach(df, view, base, labels).to_parquet(out, index=False)
        assert out.read_bytes() == bf.output_path(view, "python").read_bytes(), view


@pytest.mark.data
def test_model_v1_results_reproduce_byte_for_byte():
    """The D-020 gate: v1's run_models.py (default source) reproduces every stored output,
    including the 200-permutation test, byte for byte (about 2 minutes)."""
    rp = _module(SPIKES / "2026-10-15-model-v1b-browser" / "reproduce_v1.py", "reproduce_v1")
    assert rp.reproduce(200) == []


@pytest.mark.data
def test_model_v1b_results_reproduce_byte_for_byte():
    """D-020 addendum gate: v1b (browser-CPU matrices) reproduces every stored output too."""
    rp = _module(SPIKES / "2026-10-15-model-v1b-browser" / "reproduce_v1.py", "reproduce_v1b")
    assert rp.reproduce(200, "browser_cpu") == []


def test_cross_source_evaluation_equals_cv_evaluate_when_sources_coincide():
    """Analysis (a)'s fold loop: trained and tested on the same frame it must give exactly
    cv.evaluate's numbers (same folds, same models, same metrics)."""
    import numpy as np

    from aclscreen.eval import cv
    from aclscreen.model.baselines import BASELINES

    mm = _module(SPIKES / "2026-10-15-model-v1b-browser" / "run_mismatch.py", "run_mismatch")
    rng = np.random.default_rng(0)
    subjects = [f"s{i}" for i in range(9)]
    df = pd.DataFrame(
        {
            "subject_id": np.repeat(subjects, 4),
            "trial_id": [f"t{i}" for i in range(4)] * 9,
            "trial_variant": ["bilateral", "asymmetric"] * 18,
            "checklist_total": rng.integers(0, 8, 36).astype(float),
            "y": rng.integers(1, 7, 36).astype(float),
        }
    )
    parts = cv.repeated_partitions(df.subject_id, df.y, n_repeats=5)
    want, _ = cv.evaluate(BASELINES, df, parts)
    got = mm.evaluate_cross(BASELINES, df, df, parts)
    pd.testing.assert_frame_equal(got, want)
