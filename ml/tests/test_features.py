"""Feature matrix v1 (D-016): analytic values on synthetic kinematics, NaN never 0, single-view
masking, leakage guard."""

from __future__ import annotations

import numpy as np
import pytest

from aclscreen.features import matrix as fm
from aclscreen.kinematics.sources import LandingAngles
from aclscreen.labels.kinematics import (
    SINGLE_VIEW_DISPLACEMENT,
    SINGLE_VIEW_SAGITTAL_IC,
    LandingKinematics,
)

FPS = 60.0


def kin(view="two_view", source="blazepose", masked=frozenset(), **over) -> LandingKinematics:
    """two_view-like trial: sagittal on the near (R) leg only, frontal on both legs.
    IC_L frame 10, IC_R frame 12 (offset 33.333 ms); KFmax_R frame 30."""
    f = dict(
        ic_time_s={"L": 10 / FPS, "R": 12 / FPS},
        kfmax_time_s={"L": None, "R": 30 / FPS},
        knee_flexion_ic={"L": None, "R": 20.0},
        knee_flexion_kfmax={"L": None, "R": 80.0},
        hip_flexion_ic={"L": None, "R": 25.0},
        hip_flexion_kfmax={"L": None, "R": 60.0},
        trunk_flexion_ic=5.0,
        trunk_flexion_kfmax=25.0,
        foot_angle_ic={"L": None, "R": 12.0},
        knee_medial_offset_ic={"L": 0.05, "R": -0.10},
        knee_medial_offset_max={"L": 0.20, "R": 0.00},
        trunk_lateral_ic=3.0,
        stance_width_ic=0.9,
        foot_progression_ic={"L": 5.0, "R": 10.0},
        foot_progression_max={"L": 15.0, "R": 35.0},
        foot_progression_min={"L": -5.0, "R": 0.0},
    )
    f.update(over)
    return LandingKinematics(
        source=source, view=None if source == "mocap" else view, masked_items=masked, **f
    )


def angles(view="two_view") -> LandingAngles:
    n = 60
    i = np.arange(n, dtype=float)
    return LandingAngles(
        view,
        np.arange(n),
        FPS,
        {
            "fppa_L": i,  # value = frame index
            "fppa_R": 2 * i,
            "kasr": 1.0 - i / 100,
        },
    )


def test_analytic_values():
    r = fm.feature_row(kin(), angles())
    assert r["knee_flex_ic"] == 20.0 and r["knee_flex_kfmax"] == 80.0
    assert r["knee_flex_disp"] == 60.0
    assert r["hip_flex_disp"] == 35.0 and r["trunk_flex_disp"] == 20.0
    assert r["sagittal_disp_total"] == 115.0
    assert r["time_to_kfmax_ms"] == pytest.approx(18 / FPS * 1000)  # R leg only
    assert r["knee_medial_offset_ic_worse"] == 0.05
    assert r["knee_medial_offset_ic_asym"] == pytest.approx(0.15)
    assert r["knee_medial_offset_max_worse"] == 0.20
    assert r["knee_medial_offset_change"] == pytest.approx(0.15)  # L: 0.20 - 0.05
    # FPPA: L at IC 10, window end = trial KFmax 30 (no own KFmax); R at 12 -> 24, 30 -> 60
    assert r["fppa_ic_worse"] == 24.0 and r["fppa_kfmax_worse"] == 60.0
    assert r["fppa_change"] == 36.0  # R 60 - 24 beats L 30 - 10
    assert r["kasr_ic"] == pytest.approx(0.90) and r["kasr_kfmax"] == pytest.approx(0.70)
    assert r["foot_prog_max_worse"] == 35.0 and r["foot_prog_min_worse"] == -5.0
    assert r["contact_offset_ms"] == pytest.approx(33.333)
    assert r["item11"] == 1.0  # > 20 ms
    assert set(r) == set(fm.FEATURES)


def test_laterality_does_not_matter():
    """Mirroring L <-> R (near leg left instead of right) gives the same row."""
    k = kin()

    def swap(d):
        return {"L": d["R"], "R": d["L"]}

    sided = [
        "ic_time_s",
        "kfmax_time_s",
        "knee_flexion_ic",
        "knee_flexion_kfmax",
        "hip_flexion_ic",
        "hip_flexion_kfmax",
        "foot_angle_ic",
        "knee_medial_offset_ic",
        "knee_medial_offset_max",
        "foot_progression_ic",
        "foot_progression_max",
        "foot_progression_min",
    ]
    km = kin(**{f: swap(getattr(k, f)) for f in sided})
    a = angles()
    am = LandingAngles(
        "two_view", a.frame, FPS, {"fppa_L": a["fppa_R"], "fppa_R": a["fppa_L"], "kasr": a["kasr"]}
    )
    assert fm.feature_row(km, am) == pytest.approx(fm.feature_row(k, a), nan_ok=True)


def test_missing_is_nan_never_zero():
    k = kin(trunk_flexion_ic=None, foot_angle_ic={"L": None, "R": None}, stance_width_ic=None)
    r = fm.feature_row(k, angles())
    for c in [
        "trunk_flex_ic",
        "trunk_flex_disp",
        "foot_angle_ic",
        "stance_width_ic",
        "sagittal_disp_total",
        "item3",
        "item4",
        "item7",
        "item8",
        "item14",
        "item16",
    ]:
        assert np.isnan(r[c]), c
    assert np.isfinite(r["knee_medial_offset_ic_asym"])  # both legs present
    assert r["n_measured"] == 17 - 6


def test_single_view_masks_items_and_their_raw_features():
    masked = SINGLE_VIEW_SAGITTAL_IC | SINGLE_VIEW_DISPLACEMENT
    r = fm.feature_row(kin("single_view", masked=masked), angles("single_view"))
    for n in masked:
        assert np.isnan(r[f"item{n}"])
    for c in [
        "knee_flex_ic",
        "knee_flex_kfmax",
        "knee_flex_disp",
        "hip_flex_ic",
        "hip_flex_disp",
        "trunk_flex_ic",
        "trunk_flex_kfmax",
        "foot_angle_ic",
        "sagittal_disp_total",
        "time_to_kfmax_ms",
    ]:
        assert np.isnan(r[c]), c
    for c in ["fppa_change", "kasr_ic", "stance_width_ic", "trunk_lateral_ic", "item11"]:
        assert np.isfinite(r[c]), c
    assert r["n_measured"] == 17 - len(masked)


def test_leakage_guard_refuses_mocap():
    with pytest.raises(ValueError, match="BlazePose"):
        fm.feature_row(kin(source="mocap"), angles())
    with pytest.raises(ValueError, match="BlazePose"):
        fm.feature_row(kin(), LandingAngles("reference", np.arange(3), FPS, {}))


def test_leakage_guard_on_columns():
    fm.check_sources(fm.FEATURES)
    assert all(src == "blazepose" for _, src, _, _ in fm.COLUMNS.values())
    with pytest.raises(AssertionError, match="ic_time_R"):
        fm.check_sources([*fm.FEATURES, "ic_time_R"])  # a force-plate column merged in
    assert all(j for *_, j in fm.COLUMNS.values())  # every column justified
