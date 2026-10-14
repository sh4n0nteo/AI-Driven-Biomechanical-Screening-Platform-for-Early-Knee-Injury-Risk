"""The 17 LESS items as rules: a port of the app's `scoreLess` (app/lib/domain/less.dart).

Numbering and every threshold come from shared/less_rules.json (Padua et al. 2015, Table 1)
through `aclscreen.config.LESS`; nothing is hard-coded except the definition "shoulder width"
(= 1 shoulder width, items 7/8), which is the published reference, not a threshold (the app's
`_shoulderWidth`).

Each item function takes one `LandingKinematics` and returns its error points, or MISSING
(None) when its input is not available. MISSING is never 0: adding it to a number raises.

Departures from the app, all decided in decisions/D-014 and pinned in the Dart golden vectors
(ml/tests/data/app_less_golden.json):
- One-leg input (D-014 §2): "worst / mean over the AVAILABLE sides". Identical to the app when
  both sides are present. The app's item 1 reads its basis from the left knee only, and its
  items 4, 9, 10 need both feet (app bugs, fixed later in an app session).
- Items 9 / 10 (D-014 §6): foot progression extreme over each foot's [IC, KFmax] window (the
  published definition), not at IC only as the app does.
- Masked items (D-013, D-014 §4): items in `k.masked_items` are MISSING whatever the inputs.

Laterality: inputs are keyed by the participant's anatomical side ("L" / "R").
"""

from __future__ import annotations

import itertools
from collections.abc import Callable, Mapping

from aclscreen.config import LESS
from aclscreen.labels.kinematics import SIDES, LandingKinematics

MISSING = None  # an item whose input is not available; never counted as 0 by accident
SHOULDER_WIDTH = 1.0  # items 7/8 compare stance width with shoulder width itself (definition)


def _t(item: int, key: str) -> float:
    return LESS.threshold(item, key)


def _avail(sided: Mapping[str, float | None]) -> list[float]:
    return [sided[s] for s in SIDES if sided.get(s) is not None]


def _mean(xs: list[float]) -> float | None:
    return sum(xs) / len(xs) if xs else None


def _flag(error: bool) -> int:
    return 1 if error else 0


# ---------------------------------------------------------------- initial contact


def item1_knee_flexion_ic(k: LandingKinematics) -> int | None:
    """1. Knee flexion at initial contact: flexed more than 30° (0) / not (1).

    Rule: smaller (worse) knee flexion at each leg's IC < minDeg -> 1.
    Threshold: minDeg = 30°, published (padua2009). Item tag: published.
    """
    xs = _avail(k.knee_flexion_ic)
    return MISSING if not xs else _flag(min(xs) < _t(1, "minDeg"))


def item2_hip_flexion_ic(k: LandingKinematics) -> int | None:
    """2. Hip flexion at initial contact: thighs flexed on the trunk (0) / not flexed (1).

    Rule: mean trunk-thigh flexion over the legs at trial IC <= inLineMaxDeg -> 1.
    Threshold: inLineMaxDeg = 30°, provisional. Item tag: provisional (operational).
    """
    m = _mean(_avail(k.hip_flexion_ic))
    return MISSING if m is None else _flag(m <= _t(2, "inLineMaxDeg"))


def item3_trunk_flexion_ic(k: LandingKinematics) -> int | None:
    """3. Trunk flexion at initial contact: trunk flexed (0) / not flexed (1).

    Rule: trunk flexion at trial IC <= uprightMaxDeg -> 1.
    Threshold: uprightMaxDeg = 10°, provisional. Item tag: provisional (operational).
    """
    x = k.trunk_flexion_ic
    return MISSING if x is None else _flag(x <= _t(3, "uprightMaxDeg"))


def item4_ankle_plantar_flexion_ic(k: LandingKinematics) -> int | None:
    """4. Ankle plantar flexion at initial contact: toe to heel (0) / heel to toe or flat (1).

    Rule: smaller (worse) foot angle (rear foot -> toe below horizontal) at each foot's IC
    < toeFirstMinDeg -> 1.
    Threshold: toeFirstMinDeg = 5°, provisional. Item tag: provisional (operational).
    """
    xs = _avail(k.foot_angle_ic)
    return MISSING if not xs else _flag(min(xs) < _t(4, "toeFirstMinDeg"))


def item5_medial_knee_position_ic(k: LandingKinematics) -> int | None:
    """5. Knee valgus at initial contact: knee not medial to the midfoot (0) / medial (1).

    Rule: larger (worse) medial knee offset from the hip-midfoot line at each leg's IC, in hip
    widths, clipped at 0 (lateral = 0, as the app's kneeMedialOffset) > tolerance -> 1.
    Threshold: medialToleranceHipWidths = 0.1, provisional. Item tag: provisional
    (definitionTolerance).
    """
    xs = _avail(k.knee_medial_offset_ic)
    if not xs:
        return MISSING
    return _flag(max(max(x, 0.0) for x in xs) > _t(5, "medialToleranceHipWidths"))


def item6_lateral_trunk_flexion_ic(k: LandingKinematics) -> int | None:
    """6. Lateral trunk flexion at initial contact: trunk vertical (0) / flexed to the side (1).

    Rule: unsigned frontal-plane trunk lean at trial IC > maxDeg -> 1.
    Threshold: maxDeg = 7°, provisional. Item tag: provisional (tolerance).
    """
    x = k.trunk_lateral_ic
    return MISSING if x is None else _flag(x > _t(6, "maxDeg"))


def item7_stance_width_wide(k: LandingKinematics) -> int | None:
    """7. Stance width, wide: feet at most shoulder width apart (0) / wider (1).

    Rule: ankle separation / shoulder separation at trial IC > 1 + margin -> 1.
    Threshold: marginShoulderWidths = 0.2, provisional. Item tag: provisional
    (definitionMargin).
    """
    x = k.stance_width_ic
    return MISSING if x is None else _flag(x > SHOULDER_WIDTH + _t(7, "marginShoulderWidths"))


def item8_stance_width_narrow(k: LandingKinematics) -> int | None:
    """8. Stance width, narrow: feet at least shoulder width apart (0) / narrower (1).

    Rule: ankle separation / shoulder separation at trial IC < 1 - margin -> 1.
    Threshold: marginShoulderWidths = 0.2, provisional. Item tag: provisional
    (definitionMargin).
    """
    x = k.stance_width_ic
    return MISSING if x is None else _flag(x < SHOULDER_WIDTH - _t(8, "marginShoulderWidths"))


def item9_foot_position_toe_out(k: LandingKinematics) -> int | None:
    """9. Foot position, toe-out: foot externally rotated less than 30° (0) / more (1), between
    initial contact and maximum knee flexion.

    Rule: largest toe-out foot progression over each foot's [IC, KFmax] window, worse foot,
    > maxExternalRotationDeg -> 1 (window: D-014 §6; the app uses IC only).
    Threshold: maxExternalRotationDeg = 30°, published (padua2009). Item tag: published.
    """
    xs = _avail(k.foot_progression_max)
    return MISSING if not xs else _flag(max(xs) > _t(9, "maxExternalRotationDeg"))


def item10_foot_position_toe_in(k: LandingKinematics) -> int | None:
    """10. Foot position, toe-in: foot internally rotated less than 30° (0) / more (1), between
    initial contact and maximum knee flexion.

    Rule: largest toe-in (most negative progression) over each foot's [IC, KFmax] window,
    worse foot: -min > maxInternalRotationDeg -> 1 (window: D-014 §6).
    Threshold: maxInternalRotationDeg = 30°, published (padua2009). Item tag: published.
    """
    xs = _avail(k.foot_progression_min)
    return MISSING if not xs else _flag(-min(xs) > _t(10, "maxInternalRotationDeg"))


def item11_symmetric_foot_contact(k: LandingKinematics) -> int | None:
    """11. Symmetric initial foot contact: feet land together (0) / not (1), i.e. one foot lands
    before the other, or one lands heel-to-toe and the other toe-to-heel.

    Rule (app `_symmetricContact`): |IC_R - IC_L| > maxContactOffsetMs, OR the two feet's
    toe-first patterns differ (foot angle >= item 4's toeFirstMinDeg), judged only when both
    foot angles are known; otherwise timing only. MISSING without both ICs.
    Threshold: maxContactOffsetMs = 20 ms, provisional. Item tag: provisional (tolerance).
    """
    off = k.contact_offset_ms
    if off is None:
        return MISSING
    a = k.foot_angle_ic
    toe_first = _t(4, "toeFirstMinDeg")
    differ = (
        a.get("L") is not None
        and a.get("R") is not None
        and (a["L"] >= toe_first) != (a["R"] >= toe_first)
    )
    return _flag(off > _t(11, "maxContactOffsetMs") or differ)


# ---------------------------------------------------------------- maximum knee flexion


def _knee_displacement(k: LandingKinematics) -> float | None:
    return _mean(
        [
            k.knee_flexion_kfmax[s] - k.knee_flexion_ic[s]
            for s in SIDES
            if k.knee_flexion_kfmax.get(s) is not None and k.knee_flexion_ic.get(s) is not None
        ]
    )


def _hip_increase(k: LandingKinematics) -> float | None:
    sides = [
        s
        for s in SIDES
        if k.hip_flexion_ic.get(s) is not None and k.hip_flexion_kfmax.get(s) is not None
    ]
    if not sides:
        return None
    return _mean([k.hip_flexion_kfmax[s] for s in sides]) - _mean(
        [k.hip_flexion_ic[s] for s in sides]
    )


def _trunk_increase(k: LandingKinematics) -> float | None:
    a, b = k.trunk_flexion_kfmax, k.trunk_flexion_ic
    return None if a is None or b is None else a - b


def item12_knee_flexion_displacement(k: LandingKinematics) -> int | None:
    """12. Knee flexion displacement: more than 45° (0) / 45° or less (1).

    Rule: mean over the legs of (knee flexion at the leg's KFmax - at its IC) < minDeg -> 1.
    Threshold: minDeg = 45°, published (padua2009). Item tag: published.
    """
    x = _knee_displacement(k)
    return MISSING if x is None else _flag(x < _t(12, "minDeg"))


def item13_hip_flexion_displacement(k: LandingKinematics) -> int | None:
    """13. Hip flexion at maximum knee flexion: thighs flexed more than at IC (0) / not (1).

    Rule: mean hip flexion at trial KFmax - at trial IC <= minIncreaseDeg -> 1.
    Threshold: minIncreaseDeg = 0°, published (padua2009). Item tag: published (definition).
    """
    x = _hip_increase(k)
    return MISSING if x is None else _flag(x <= _t(13, "minIncreaseDeg"))


def item14_trunk_flexion_displacement(k: LandingKinematics) -> int | None:
    """14. Trunk flexion at maximum knee flexion: trunk flexed more than at IC (0) / not (1).

    Rule: trunk flexion at trial KFmax - at trial IC <= minIncreaseDeg -> 1.
    Threshold: minIncreaseDeg = 0°, published (padua2009). Item tag: published (definition).
    """
    x = _trunk_increase(k)
    return MISSING if x is None else _flag(x <= _t(14, "minIncreaseDeg"))


def item15_medial_knee_displacement(k: LandingKinematics) -> int | None:
    """15. Knee valgus displacement: at maximum medial knee position, knee not medial to the
    midfoot (0) / medial (1).

    Rule: largest medial knee offset (clipped at 0) over each leg's [IC, KFmax] window, worse
    leg, in hip widths > tolerance -> 1.
    Threshold: medialToleranceHipWidths = 0.1, provisional. Item tag: provisional
    (definitionTolerance).
    """
    xs = _avail(k.knee_medial_offset_max)
    if not xs:
        return MISSING
    return _flag(max(max(x, 0.0) for x in xs) > _t(15, "medialToleranceHipWidths"))


# ---------------------------------------------------------------- overall


def item16_joint_displacement(k: LandingKinematics) -> int | None:
    """16. Joint displacement: soft (0) / average (1) / stiff (2).

    Rule: sum = trunk flexion increase + hip flexion increase + knee flexion displacement (IC
    -> KFmax); sum >= softMinSumDeg -> 0, sum < stiffBelowSumDeg -> 2, else 1. MISSING if any
    part is.
    Thresholds: softMinSumDeg = 130°, stiffBelowSumDeg = 90°, provisional. Item tag:
    provisional (bands).
    """
    parts = [_trunk_increase(k), _hip_increase(k), _knee_displacement(k)]
    if any(p is None for p in parts):
        return MISSING
    total = sum(parts)
    if total >= _t(16, "softMinSumDeg"):
        return 0
    return 2 if total < _t(16, "stiffBelowSumDeg") else 1


def item17_overall_impression(scores: Mapping[int, int | None]) -> int | None:
    """17. Overall impression: excellent (0) / average (1) / poor (2). Published: poor = large
    frontal-plane or transverse-plane motion, or a stiff landing with some frontal- or
    transverse-plane motion; excellent = soft landing with none.

    Rule (less_rules.json item 17 rule): 0 if item 16 = 0 and none of frontalTransverseItems
    is flagged; 2 if largeMotionItem is flagged, or item 16 = 2 and any of
    frontalTransverseItems is flagged; 1 otherwise. When inputs are MISSING, every value they
    could take is tried; the item is scored only if all give the same answer (app
    `_overallImpression`).
    Thresholds: none. Item tag: operationalised (rule).
    """
    rule = LESS.items[17].rule
    frontal = list(rule["frontalTransverseItems"])
    large = rule["largeMotionItem"]

    def score(joint: int, flagged: set[int]) -> int:
        any_frontal = any(i in flagged for i in frontal)
        if large in flagged or (joint == 2 and any_frontal):
            return 2
        return 0 if joint == 0 and not any_frontal else 1

    joints = [0, 1, 2] if scores[16] is None else [scores[16]]
    known = {i for i in frontal if scores[i] is not None and scores[i] > 0}
    unknown = [i for i in frontal if scores[i] is None]
    outcomes = {
        score(j, known | {i for i, on in zip(unknown, mask, strict=True) if on})
        for j in joints
        for mask in itertools.product((False, True), repeat=len(unknown))
    }
    return outcomes.pop() if len(outcomes) == 1 else MISSING


ITEMS: dict[int, Callable[[LandingKinematics], int | None]] = {
    1: item1_knee_flexion_ic,
    2: item2_hip_flexion_ic,
    3: item3_trunk_flexion_ic,
    4: item4_ankle_plantar_flexion_ic,
    5: item5_medial_knee_position_ic,
    6: item6_lateral_trunk_flexion_ic,
    7: item7_stance_width_wide,
    8: item8_stance_width_narrow,
    9: item9_foot_position_toe_out,
    10: item10_foot_position_toe_in,
    11: item11_symmetric_foot_contact,
    12: item12_knee_flexion_displacement,
    13: item13_hip_flexion_displacement,
    14: item14_trunk_flexion_displacement,
    15: item15_medial_knee_displacement,
    16: item16_joint_displacement,
}


def score(k: LandingKinematics) -> dict[int, int | None]:
    """All 17 items, numbered as less_rules.json. Masked items (D-013, D-014) are MISSING."""
    out = {n: (MISSING if n in k.masked_items else f(k)) for n, f in ITEMS.items()}
    out[17] = MISSING if 17 in k.masked_items else item17_overall_impression(out)
    assert len(out) == LESS.item_count
    return out


def total(scores: Mapping[int, int | None], exclude: frozenset[int] = frozenset()) -> int:
    """Primary "measurable-only" total: sum over measured items, MISSING = no evidence of an
    error (the app's LessResult.score). `exclude`: the D-014 §5 sensitivity analysis."""
    return sum(v for n, v in scores.items() if v is not None and n not in exclude)


def n_measured(scores: Mapping[int, int | None], exclude: frozenset[int] = frozenset()) -> int:
    return sum(v is not None for n, v in scores.items() if n not in exclude)


def prorated_total(
    scores: Mapping[int, int | None], exclude: frozenset[int] = frozenset()
) -> float:
    """Secondary total: measurable-only x (items considered) / n_measured. NaN if none measured."""
    n = n_measured(scores, exclude)
    considered = LESS.item_count - len(exclude)
    return total(scores, exclude) * considered / n if n else float("nan")
