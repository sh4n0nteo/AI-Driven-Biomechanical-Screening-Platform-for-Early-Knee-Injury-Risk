"""LESS rules, LandingKinematics and labels: analytic cases first, then the Dart golden vectors."""

from __future__ import annotations

import hashlib
import json
from dataclasses import replace

import numpy as np
import pandas as pd
import pytest

from aclscreen.config import LESS
from aclscreen.kinematics import geometry as g
from aclscreen.labels import less_rules as lr
from aclscreen.labels import make_labels as mk
from aclscreen.labels import volleyball as vb
from aclscreen.labels.kinematics import (
    SINGLE_VIEW_DISPLACEMENT,
    SINGLE_VIEW_SAGITTAL_IC,
    LandingKinematics,
    near_leg_only,
    strike_index,
)
from aclscreen.paths import ML_DIR, REPO_ROOT

GOLDEN = ML_DIR / "tests" / "data" / "app_less_golden.json"


def _golden() -> dict:
    return json.loads(GOLDEN.read_text())


CLEAN = _golden()["cases"]["clean"]["input"]


def kin(source="mocap", view=None, masked=frozenset(), **over) -> LandingKinematics:
    fields = {**json.loads(json.dumps(CLEAN)), **over}
    return LandingKinematics(source=source, view=view, masked_items=masked, **fields)


def both(x):
    return {"L": x, "R": x}


# ---------------------------------------------------------------- each rule at its threshold

# (item, field overrides at the threshold, just inside the error, just outside it)
T = LESS.threshold
BOUNDARY = [
    (1, lambda x: {"knee_flexion_ic": both(x)}, T(1, "minDeg"), -0.01, +0.01, "lt"),
    (2, lambda x: {"hip_flexion_ic": both(x)}, T(2, "inLineMaxDeg"), 0.0, +0.01, "le"),
    (3, lambda x: {"trunk_flexion_ic": x}, T(3, "uprightMaxDeg"), 0.0, +0.01, "le"),
    (4, lambda x: {"foot_angle_ic": both(x)}, T(4, "toeFirstMinDeg"), -0.01, +0.01, "lt"),
    (
        5,
        lambda x: {"knee_medial_offset_ic": both(x)},
        T(5, "medialToleranceHipWidths"),
        +0.001,
        -0.001,
        "gt",
    ),
    (6, lambda x: {"trunk_lateral_ic": x}, T(6, "maxDeg"), +0.01, -0.01, "gt"),
    (7, lambda x: {"stance_width_ic": x}, 1 + T(7, "marginShoulderWidths"), +0.001, -0.001, "gt"),
    (8, lambda x: {"stance_width_ic": x}, 1 - T(8, "marginShoulderWidths"), -0.001, +0.001, "lt"),
    (
        9,
        lambda x: {"foot_progression_max": both(x)},
        T(9, "maxExternalRotationDeg"),
        +0.01,
        -0.01,
        "gt",
    ),
    (
        10,
        lambda x: {"foot_progression_min": both(-x)},
        T(10, "maxInternalRotationDeg"),
        +0.01,
        -0.01,
        "gt",
    ),
    (
        11,
        lambda x: {"ic_time_s": {"L": 1.0, "R": 1.0 + x / 1000}},
        T(11, "maxContactOffsetMs"),
        +0.01,
        -0.01,
        "gt",
    ),
    (12, lambda x: {"knee_flexion_kfmax": both(40 + x)}, T(12, "minDeg"), -0.01, +0.01, "lt"),
    (13, lambda x: {"hip_flexion_kfmax": both(40 + x)}, T(13, "minIncreaseDeg"), 0.0, +0.01, "le"),
    (14, lambda x: {"trunk_flexion_kfmax": 20 + x}, T(14, "minIncreaseDeg"), 0.0, +0.01, "le"),
    (
        15,
        lambda x: {"knee_medial_offset_max": both(x)},
        T(15, "medialToleranceHipWidths"),
        +0.001,
        -0.001,
        "gt",
    ),
]


@pytest.mark.parametrize(
    "item,fields,thr,err_step,ok_step,op", BOUNDARY, ids=[f"item{b[0]}" for b in BOUNDARY]
)
def test_rule_at_just_inside_and_just_outside_threshold(item, fields, thr, err_step, ok_step, op):
    f = lr.ITEMS[item]
    at = f(kin(**fields(thr)))
    assert at == (1 if op in ("le", "ge") else 0), "inclusive comparisons flag AT the threshold"
    assert f(kin(**fields(thr + err_step))) == 1
    assert f(kin(**fields(thr + ok_step))) == 0


def test_item16_bands():
    soft, stiff = T(16, "softMinSumDeg"), T(16, "stiffBelowSumDeg")

    # trunk +20, hip +40, so knee displacement = sum - 60.
    def joint(total):
        return lr.item16_joint_displacement(kin(knee_flexion_kfmax=both(40 + total - 60)))

    assert joint(soft) == 0 and joint(soft - 0.01) == 1
    assert joint(stiff) == 1 and joint(stiff - 0.01) == 2


def test_item17_three_branches():
    base = {n: 0 for n in range(1, 17)}
    assert lr.item17_overall_impression(base) == 0
    assert lr.item17_overall_impression({**base, 6: 1}) == 1  # soft, some frontal motion
    assert lr.item17_overall_impression({**base, 16: 1}) == 1  # average, no frontal
    assert lr.item17_overall_impression({**base, 16: 2}) == 1  # stiff, no frontal
    assert lr.item17_overall_impression({**base, 16: 2, 9: 1}) == 2  # stiff + frontal
    assert lr.item17_overall_impression({**base, 15: 1}) == 2  # large motion


def test_item17_enumerates_unknown_inputs():
    base = {n: 0 for n in range(1, 17)}
    assert lr.item17_overall_impression({**base, 16: None}) is None  # 0 or 1
    assert lr.item17_overall_impression({**base, 16: None, 15: 1}) == 2
    assert lr.item17_overall_impression({**base, 16: 1, 5: None}) == 1  # 1 either way
    assert lr.item17_overall_impression({**base, 15: None}) is None  # 0 or 2


def test_item11_pattern_needs_both_feet():
    differ = {"foot_angle_ic": {"L": 10.0, "R": 2.0}}
    assert lr.item11_symmetric_foot_contact(kin(**differ)) == 1
    assert lr.item11_symmetric_foot_contact(kin(foot_angle_ic={"L": None, "R": 2.0})) == 0
    assert lr.item11_symmetric_foot_contact(kin(ic_time_s={"L": None, "R": 1.0})) is None


# ---------------------------------------------------------------- MISSING


@pytest.mark.parametrize("item", range(1, 17))
def test_missing_input_is_missing_never_zero(item):
    k = kin(
        ic_time_s=both(None),
        kfmax_time_s=both(None),
        knee_flexion_ic=both(None),
        knee_flexion_kfmax=both(None),
        hip_flexion_ic=both(None),
        hip_flexion_kfmax=both(None),
        trunk_flexion_ic=None,
        trunk_flexion_kfmax=None,
        foot_angle_ic=both(None),
        knee_medial_offset_ic=both(None),
        knee_medial_offset_max=both(None),
        trunk_lateral_ic=None,
        stance_width_ic=None,
        foot_progression_ic=both(None),
        foot_progression_max=both(None),
        foot_progression_min=both(None),
    )
    assert lr.ITEMS[item](k) is None
    s = lr.score(k)
    assert s[17] is None and lr.total(s) == 0 and lr.n_measured(s) == 0
    assert np.isnan(lr.prorated_total(s))


def test_missing_propagates_through_displacements():
    s = lr.score(kin(trunk_flexion_ic=None))
    assert s[3] is None and s[14] is None and s[16] is None
    with pytest.raises(TypeError):
        _ = s[16] + 1  # MISSING can't be silently used as a number


def test_masked_items_and_single_view_sets():
    assert ({1, 2, 3, 4}, {12, 13, 14, 16}) == (SINGLE_VIEW_SAGITTAL_IC, SINGLE_VIEW_DISPLACEMENT)
    k = kin(
        source="blazepose",
        view="single_view",
        masked=SINGLE_VIEW_SAGITTAL_IC | SINGLE_VIEW_DISPLACEMENT,
    )
    s = lr.score(k)
    assert all(s[n] is None for n in (1, 2, 3, 4, 12, 13, 14, 16))
    assert s[17] is None  # 16 unknown and could be 0 or 1 on a clean landing
    assert lr.n_measured(s) == 8


def test_totals():
    s = {**{n: 0 for n in range(1, 18)}, 1: 1, 5: 1, 15: 1, 16: 2, 17: 2, 3: None}
    assert lr.total(s) == 7 and lr.n_measured(s) == 16
    assert lr.prorated_total(s) == pytest.approx(7 * 17 / 16)
    assert lr.total(s, mk.SENSITIVITY_EXCLUDE) == 5
    assert lr.prorated_total(s, mk.SENSITIVITY_EXCLUDE) == pytest.approx(5 * 15 / 14)


# ---------------------------------------------------------------- one-leg semantics (D-014 §2)


def test_available_sides_aggregation():
    assert lr.item1_knee_flexion_ic(kin(knee_flexion_ic={"L": None, "R": 25.0})) == 1
    assert lr.item1_knee_flexion_ic(kin(knee_flexion_ic={"L": 50.0, "R": 25.0})) == 1  # worse leg
    assert lr.item2_hip_flexion_ic(kin(hip_flexion_ic={"L": 20.0, "R": 50.0})) == 0  # mean 35


def test_near_leg_only_keeps_frontal_inputs():
    k = near_leg_only(kin(), "R")
    assert k.knee_flexion_ic == {"L": None, "R": 40.0} and k.foot_angle_ic["L"] is None
    assert k.knee_medial_offset_ic == both(-0.1)  # frontal stays bilateral


# ---------------------------------------------------------------- labels are mocap only (D-001)


def test_make_labels_rejects_blazepose():
    bp = kin(source="blazepose", view="two_view")
    with pytest.raises(ValueError, match="D-001"):
        mk.make_labels([("s", "t", "bilateral", bp)])
    with pytest.raises(AssertionError):
        mk.label_row(bp)


def test_make_labels_row():
    df = mk.make_labels([("s", "t", "bilateral", kin())])
    r = df.iloc[0]
    assert r.mocap_rule_less_total == 0 and r.n_measured == 17 and r.mocap_rule_less_ge5 == 0
    assert {f"mocap_rule_less_ge{c}" for c in (4, 5, 6)} <= set(df.columns)


def test_view_must_match_source():
    with pytest.raises(ValueError):
        kin(source="mocap", view="two_view")
    with pytest.raises(ValueError):
        kin(source="blazepose", view=None)


# ---------------------------------------------------------------- docstrings state the JSON tags


@pytest.mark.parametrize("item", range(1, 18))
def test_docstring_states_json_tag_and_thresholds(item):
    f = lr.ITEMS.get(item, lr.item17_overall_impression)
    spec = LESS.items[item]
    doc = " ".join(f.__doc__.split())
    assert f"Item tag: {spec.tag}" in doc
    for key, t in spec.thresholds.items():
        assert key in doc and t.source in doc


# ---------------------------------------------------------------- geometry used by the adapters


def test_foot_angle_analytic():
    up, fwd = np.array([0.0, 1.0, 0.0]), np.array([0.0, 0.0, 1.0])
    rear = np.zeros(3)
    assert g.foot_angle(rear, [0, -1, np.sqrt(3)], up, fwd) == pytest.approx(30.0)  # toe lower
    assert g.foot_angle(rear, [0, 1, -1], up, fwd) == pytest.approx(-45.0)  # toe higher
    # Image: y DOWN, so a toe 10 px below the heel is +; direction of travel irrelevant.
    assert g.foot_angle([100, 500], [90, 510], g.IMAGE_UP, [1, 0]) == pytest.approx(45.0)


def test_strike_index_analytic():
    calc, toe = np.array([0.0, 50.0, 0.0]), np.array([0.0, 30.0, 200.0])
    assert strike_index(np.array([5.0, 0.0, 0.0]), calc, toe) == pytest.approx(0.0)
    assert strike_index(np.array([0.0, 0.0, 150.0]), calc, toe) == pytest.approx(0.75)


# ---------------------------------------------------------------- Dart golden vectors


def test_golden_matches_current_dart_sources():
    for rel, digest in _golden()["sha256"].items():
        assert hashlib.sha256((REPO_ROOT / rel).read_bytes()).hexdigest() == digest, (
            f"{rel} changed: regenerate with ml/tests/data/make_app_less_golden.py"
        )


@pytest.mark.parametrize("name", sorted(_golden()["cases"]))
def test_port_matches_dart_except_documented_divergences(name):
    gold = _golden()
    c = gold["cases"][name]
    got = lr.score(LandingKinematics(source="mocap", view=None, **c["input"]))
    dart = {int(k): v for k, v in c["dart_output"].items() if k != "score"}
    differs = {int(k): v for k, v in gold["port_differs"].get(name, {}).items()}
    for n in range(1, 18):
        if n in differs:
            assert got[n] == differs[n] and dart[n] != differs[n], f"item {n}"
        else:
            assert got[n] == dart[n], f"item {n}: port {got[n]} vs Dart {dart[n]}"
    if not differs:
        assert lr.total(got) == c["dart_output"]["score"]


# ---------------------------------------------------------------- volleyball CSV by column name


def test_volleyball_columns_mapped_by_name(tmp_path):
    order = ["L1", "L2", "L3", "L4", "L10", "L5", "L6", "L7", "L8", "L9", "L11", "L12", "L14",
             "L13", "L15", "L16", "L17"]  # fmt: skip
    rows = [
        {"Subj ID": "1", **{c: str(int(c[1:]) / 100) for c in order}, "Score": "1.53"},
        {"Subj ID": "2", **{c: "0" for c in order}, "L16": "#DIV/0!", "Score": "0"},
        {"Subj ID": "3", **{c: "0" for c in order}, "L13": "1", "Score": "3"},
    ]
    p = tmp_path / "v.csv"
    pd.DataFrame(rows, columns=["Subj ID", *order, "Score"]).to_csv(p, index=False)
    items, log = vb.read(p)
    assert list(items.columns) == [*range(1, 18), "total"]
    assert items.loc[0, 10] == pytest.approx(0.10) and items.loc[0, 13] == pytest.approx(0.13)
    assert items.loc[2, 13] == 1 and items.loc[2, 14] == 0
    assert [d["subject"] for d in log["dropped"]] == ["2"]
    assert log["score_mismatch"] == 1  # subject 3: Score 3 vs item sum 1
    assert set(vb.MAPPING_UNCERTAIN) == {"L9", "L10"}


def test_kinematics_is_frozen():
    with pytest.raises(AttributeError):
        kin().source = "blazepose"  # type: ignore[misc]
    assert replace(kin(), stance_width_ic=2.0).stance_width_ic == 2.0
