"""Constants come from shared/*.json; these tests read the JSON directly, never retyped values."""

import copy
import dataclasses
import json

import numpy as np
import pytest
from scipy import signal

from aclscreen import config
from aclscreen.config import LESS, PIPELINE, ConfigError, load_pipeline_config


@pytest.fixture
def pipeline_json():
    return json.loads(config.PIPELINE_CONFIG_PATH.read_text())


@pytest.fixture
def less_json():
    return json.loads(config.LESS_RULES_PATH.read_text())


def write(tmp_path, data):
    p = tmp_path / "pipeline_config.json"
    p.write_text(json.dumps(data))
    return p


def test_every_json_constant_is_loaded_unchanged(pipeline_json):
    for name, (attr, _) in config._PIPELINE_FIELDS.items():
        expected = pipeline_json["constants"][name]["value"]
        got = getattr(PIPELINE, attr)
        assert (list(got) if isinstance(got, tuple) else got) == expected, name
        assert PIPELINE.source(name) == pipeline_json["constants"][name]["source"]


def test_config_is_frozen():
    with pytest.raises(dataclasses.FrozenInstanceError):
        PIPELINE.visibility_gate = 0.9  # type: ignore[misc]
    with pytest.raises(dataclasses.FrozenInstanceError):
        LESS.cutoff = 4  # type: ignore[misc]
    with pytest.raises(TypeError):
        PIPELINE.sources["VISIBILITY_GATE"] = "published"  # type: ignore[index]


def test_less_values_come_from_less_rules_json(less_json):
    assert less_json["cutoff"]["value"] == LESS.cutoff
    assert list(LESS.sensitivity_cutoffs) == less_json["sensitivityCutoffs"]
    assert len(less_json["items"]) == LESS.item_count
    assert sum(i["maxPoints"] for i in less_json["items"]) == LESS.max_score
    assert LESS.is_flagged(LESS.cutoff)
    assert not LESS.is_flagged(LESS.cutoff - 1)


def test_missing_source_raises(tmp_path, pipeline_json):
    bad = copy.deepcopy(pipeline_json)
    del bad["constants"]["VISIBILITY_GATE"]["source"]
    with pytest.raises(ConfigError, match="VISIBILITY_GATE"):
        load_pipeline_config(write(tmp_path, bad))


def test_published_without_citation_raises(tmp_path, pipeline_json):
    bad = copy.deepcopy(pipeline_json)
    bad["constants"]["VISIBILITY_GATE"]["source"] = "published"
    with pytest.raises(ConfigError, match="citation"):
        load_pipeline_config(write(tmp_path, bad))


def test_unknown_and_missing_constants_raise(tmp_path, pipeline_json):
    extra = copy.deepcopy(pipeline_json)
    extra["constants"]["NEW_THING"] = {"value": 1, "source": "operational"}
    with pytest.raises(ConfigError, match="unknown"):
        load_pipeline_config(write(tmp_path, extra))
    short = copy.deepcopy(pipeline_json)
    del short["constants"]["GLOBAL_SEED"]
    with pytest.raises(ConfigError, match="missing"):
        load_pipeline_config(write(tmp_path, short))


def test_wrong_type_raises(tmp_path, pipeline_json):
    bad = copy.deepcopy(pipeline_json)
    bad["constants"]["MAX_GAP_FRAMES"]["value"] = 3.5
    with pytest.raises(ConfigError, match="MAX_GAP_FRAMES"):
        load_pipeline_config(write(tmp_path, bad))


def test_required_landmarks_include_shoulders_and_lower_limb():
    # BlazePose indices: shoulders 11-12 (trunk items 3, 6, 14), lower limb 23-32.
    assert PIPELINE.required_landmarks == (11, 12, *range(23, 33))
    assert PIPELINE.source("REQUIRED_LANDMARKS") == "operational"


def test_view_bounds_must_be_ordered(tmp_path, pipeline_json):
    bad = copy.deepcopy(pipeline_json)
    bad["constants"]["VIEW_FRONTAL_MAX_DEG"]["value"] = 80
    with pytest.raises(ConfigError, match="VIEW_FRONTAL_MAX_DEG"):
        load_pipeline_config(write(tmp_path, bad))


# --- Butterworth: derived values -------------------------------------------------


def test_design_order_splits_effective_order_across_passes():
    assert PIPELINE.butterworth_design_order * config.FILTFILT_PASSES == (
        PIPELINE.butterworth_effective_order
    )


def test_winter_correction_factor():
    # Analytic: C = (sqrt(2) - 1)^(1/4) for two passes of a 2nd-order filter.
    c = (2**0.5 - 1) ** 0.25
    assert PIPELINE.butterworth_correction_factor == pytest.approx(c, rel=1e-12)
    assert c == pytest.approx(0.802, abs=5e-4)


def test_only_the_sample_rate_aware_design_cutoff_is_exposed():
    # The analogue 12 / C property was removed on purpose (wrong at video rates).
    assert not hasattr(PIPELINE, "butterworth_design_cutoff_hz")


def _dual_pass_gain_at_cutoff(design_cutoff_hz: float, fs: float) -> float:
    b, a = signal.butter(PIPELINE.butterworth_design_order, design_cutoff_hz, fs=fs)
    _, h = signal.freqz(b, a, worN=[PIPELINE.butterworth_cutoff_hz], fs=fs)
    # filtfilt applies H twice (once reversed): amplitude gain |H|^2.
    return float(np.abs(h[0]) ** 2)


@pytest.mark.parametrize("fs", [60.0, 100.0, 240.0])
def test_sample_rate_aware_design_cutoff_hits_minus_3db_exactly(fs):
    fd = PIPELINE.butterworth_design_cutoff_hz_at(fs)
    assert _dual_pass_gain_at_cutoff(fd, fs) == pytest.approx(1 / np.sqrt(2), abs=1e-9)


def test_analogue_design_cutoff_would_drift_at_video_frame_rates():
    # Documents why only _at(fs) exists: Winter's analogue 12 / C (~14.96 Hz)
    # overshoots at 60 fps, putting the effective cutoff above 12 Hz.
    analogue = PIPELINE.butterworth_cutoff_hz / PIPELINE.butterworth_correction_factor
    assert analogue == pytest.approx(14.96, abs=0.01)
    assert _dual_pass_gain_at_cutoff(analogue, 60.0) > 1 / np.sqrt(2) + 0.02
    assert PIPELINE.butterworth_design_cutoff_hz_at(60.0) == pytest.approx(14.05, abs=0.01)
    assert PIPELINE.butterworth_design_cutoff_hz_at(100.0) == pytest.approx(14.60, abs=0.01)
    # Far below Nyquist the two agree.
    assert PIPELINE.butterworth_design_cutoff_hz_at(10_000.0) == pytest.approx(analogue, rel=1e-3)


def test_cutoff_above_nyquist_is_rejected():
    with pytest.raises(ValueError, match="Nyquist"):
        PIPELINE.butterworth_design_cutoff_hz_at(2 * PIPELINE.butterworth_cutoff_hz)


def test_unknown_padtype_raises(tmp_path, pipeline_json):
    bad = copy.deepcopy(pipeline_json)
    bad["constants"]["BUTTERWORTH_PADTYPE"]["value"] = "gust"
    with pytest.raises(ConfigError, match="PADTYPE"):
        load_pipeline_config(write(tmp_path, bad))


# --- Per-view gate (D-009) and IC parameters (D-010) -------------------------------


def test_per_view_gate_sets_follow_d009():
    spec = set(PIPELINE.required_landmarks)
    assert set(PIPELINE.gate_landmarks("frontal")) == spec - {29, 30}  # no heels
    left_leg, right_leg = {23, 25, 27, 29, 31}, {24, 26, 28, 30, 32}  # odd = left
    assert set(PIPELINE.gate_landmarks("lateral", "left")) == {11, 12} | left_leg
    assert set(PIPELINE.gate_landmarks("lateral", "right")) == {11, 12} | right_leg
    assert PIPELINE.gate_landmarks("spec") == PIPELINE.required_landmarks
    with pytest.raises(ValueError):
        PIPELINE.gate_landmarks("lateral")  # side must be given, never guessed


def test_ic_parameters_have_their_sources():
    assert PIPELINE.source("IC_VELOCITY_HOLD_FRAMES") == "cp1-proposal"
    assert PIPELINE.source("IC_REFINE_HALF_WINDOW_FRAMES") == "cp1-proposal"
    assert PIPELINE.source("IC_DESCENT_MIDPOINT_FRACTION") == "operational"


@pytest.mark.parametrize("name", ["IC_DESCENT_MIDPOINT_FRACTION", "APP_GROUND_TOLERANCE_FRACTION"])
def test_fractions_must_be_in_unit_interval(tmp_path, pipeline_json, name):
    bad = copy.deepcopy(pipeline_json)
    bad["constants"][name]["value"] = 1.5
    with pytest.raises(ConfigError, match=name):
        load_pipeline_config(write(tmp_path, bad))
