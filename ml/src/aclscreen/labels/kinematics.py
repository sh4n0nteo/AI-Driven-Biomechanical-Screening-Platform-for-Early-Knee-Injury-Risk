"""LandingKinematics: the one object the LESS rules see, and its two adapters.

Every field maps onto one of the app's FeatureIds (app/lib/domain/features.dart), so the
Python rules and the Dart scorer read the same quantities (the golden-vector harness builds a
FeatureVector from these fields). None = not available (MISSING for the items that need it).
Angles in degrees; frontal distances in hip widths (items 5, 15) or shoulder widths (7, 8).

Laterality: per-leg fields are dicts keyed by the participant's ANATOMICAL side "L" / "R",
never a camera side. The lateral camera's near side comes from opencap_cameras.csv `side`
(subject 8's rig is mirrored); the reference side from the marker prefix (r_ / L_), and
force plates map R -> right foot for every subject (T12).

Events (app LandingEvents): IC and KFmax per leg; trial IC = earlier foot, trial KFmax =
later leg. Knee flexion is taken at each leg's own IC / KFmax; hip, trunk, stance width and
lateral trunk lean at the trial IC / KFmax; frontal windows (items 9, 10, 15) per leg over
[leg IC, leg KFmax].

Adapters (decisions/D-001, D-004, D-009, D-012, D-013, D-014):
- from_mocap: labels. IC = force-plate IC; KFmax from IK knee flexion; everything else from
  markers via `sources.reference` (hip = trunk-thigh angle, frontal on the anatomical frontal
  plane, D-008); item 4's foot angle from calcaneus -> toe markers. The centre-of-pressure
  strike index is carried for the check of item 4's 5 deg rule only (never a rule input).
- from_blazepose: rule-based baseline. IC = the impact detector on the frontal camera's
  ankles, on the VIDEO's own clock (D-004); never force plates, never the D-011 offset.
  two_view: sagittal from the lateral camera's near leg (far leg None); single_view: world
  landmarks (D-012) with D-013 / D-014 masking.
"""

from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass, field, replace

import numpy as np
import pandas as pd
from numpy.typing import NDArray

from aclscreen.events import detect as ev
from aclscreen.kinematics import geometry as g
from aclscreen.kinematics import sources as src

SIDES = ("L", "R")
SOURCES = ("mocap", "blazepose")
VIEWS = ("two_view", "single_view")
Sided = Mapping[str, float | None]

# D-013: sagittal angles at IC are not measurable from one camera (items 1-4).
SINGLE_VIEW_SAGITTAL_IC = frozenset({1, 2, 3, 4})
# D-014 §4, primary: the displacement items are not measurable in single view either.
SINGLE_VIEW_DISPLACEMENT = frozenset({12, 13, 14, 16})


@dataclass(frozen=True)
class LandingKinematics:
    source: str  # "mocap" | "blazepose"
    view: str | None  # "two_view" | "single_view" for blazepose; None for mocap
    ic_time_s: Sided  # per foot, on the source's own clock
    kfmax_time_s: Sided  # per leg
    knee_flexion_ic: Sided  # at the leg's IC
    knee_flexion_kfmax: Sided  # at the leg's KFmax
    hip_flexion_ic: Sided  # trunk-thigh, at trial IC
    hip_flexion_kfmax: Sided  # at trial KFmax
    trunk_flexion_ic: float | None
    trunk_flexion_kfmax: float | None
    foot_angle_ic: Sided  # rear foot -> toe below horizontal, + = toe first, at the foot's IC
    knee_medial_offset_ic: Sided  # hip widths, signed (+ = medial), at the leg's IC
    knee_medial_offset_max: Sided  # max over [leg IC, leg KFmax]
    trunk_lateral_ic: float | None  # unsigned, at trial IC
    stance_width_ic: float | None  # shoulder widths, at trial IC
    foot_progression_ic: Sided  # toe-out +, at the foot's IC (the app's input)
    foot_progression_max: Sided  # max over [foot IC, foot KFmax] (items 9, D-014 §6)
    foot_progression_min: Sided  # min over the same window (item 10)
    strike_index: Sided = field(default_factory=dict)  # mocap only, check of item 4
    masked_items: frozenset[int] = frozenset()  # forced MISSING (D-013, D-014)

    def __post_init__(self):
        if self.source not in SOURCES:
            raise ValueError(f"source must be one of {SOURCES}, got {self.source!r}")
        if (self.source == "blazepose") != (self.view in VIEWS):
            raise ValueError(f"view {self.view!r} does not fit source {self.source!r}")

    @property
    def contact_offset_ms(self) -> float | None:
        """|IC_R - IC_L| in ms (LESS item 11); None without both feet. Rounded to 1 µs: a
        numerical guard so a seconds difference like 1.02 - 1.00 is 20 ms, not 20.000000000000018
        (plates resolve 0.5 ms, video 16.7 ms), never a tolerance."""
        r, left = self.ic_time_s.get("R"), self.ic_time_s.get("L")
        return None if r is None or left is None else round(abs(r - left) * 1000.0, 3)


def near_leg_only(k: LandingKinematics, near: str) -> LandingKinematics:
    """Diagnostic (D-014 §3): drop the far leg's sagittal per-leg inputs (knee and hip
    flexion, foot angle), as two_view sees them. Never used for labels."""

    def keep(d: Sided) -> dict:
        return {s: (v if s == near else None) for s, v in d.items()}

    return replace(
        k,
        knee_flexion_ic=keep(k.knee_flexion_ic),
        knee_flexion_kfmax=keep(k.knee_flexion_kfmax),
        hip_flexion_ic=keep(k.hip_flexion_ic),
        hip_flexion_kfmax=keep(k.hip_flexion_kfmax),
        foot_angle_ic=keep(k.foot_angle_ic),
    )


def _f(x) -> float | None:
    x = float(x)
    return x if np.isfinite(x) else None


def _window(series: NDArray, lo: int, hi: int, fn) -> float | None:
    seg = np.asarray(series[lo : hi + 1], float)
    return _f(fn(seg)) if np.isfinite(seg).any() else None


# ---------------------------------------------------------------- mocap (labels)


def strike_index(cop_mm: NDArray, calc_mm: NDArray, toe_mm: NDArray) -> float:
    """Centre of pressure along the horizontal calcaneus -> toe axis: 0 at the calcaneus
    marker, 1 at the toe marker (.trc frame, Y up). Check of item 4 only (D-014 §1)."""
    up = src.TRC_UP
    axis = (toe_mm - calc_mm) - ((toe_mm - calc_mm) @ up) * up
    rel = (cop_mm - calc_mm) - ((cop_mm - calc_mm) @ up) * up
    return float(rel @ axis / (axis @ axis))


def from_mocap(
    trc,
    ik: pd.DataFrame,
    forces: pd.DataFrame | None,
    ic_time_s: Mapping[str, float],
    kfmax_time_s: Mapping[str, float],
) -> LandingKinematics:
    """Reference kinematics for the labels (D-001). ic_time_s: force-plate IC per foot
    (opencap_contacts.csv); kfmax_time_s: peak IK knee flexion in KFMAX_WINDOW_MS after each
    leg's IC (opencap_trials.csv). forces: the plate .mot (CoP check only; None skips it)."""
    from aclscreen.data import opencap as oc  # data I/O stays out of the rules' import path

    ic = {s: float(ic_time_s[s]) for s in SIDES}
    kf = {s: float(kfmax_time_s[s]) for s in SIDES}
    t_ic, t_kf = min(ic.values()), max(kf.values())
    facing = oc.facing_direction(trc, t_ic)
    grid = {s: trc.time[(trc.time > ic[s]) & (trc.time < kf[s])] for s in SIDES}
    times = np.unique(np.concatenate([[*ic.values(), *kf.values()], *grid.values()]))
    ref = src.reference(trc, ik, facing, np.arange(len(times)), 1.0, times)

    def at(name: str, t: float) -> float | None:
        return _f(ref[name][np.searchsorted(times, t)])

    def win(name: str, s: str, fn) -> float | None:
        lo, hi = np.searchsorted(times, ic[s]), np.searchsorted(times, kf[s])
        return _window(ref[name], lo, hi, fn)

    sag_up, fwd = src.TRC_UP, np.asarray(facing, float)
    foot_angle, strike = {}, {}
    for s in SIDES:
        m = src.resample_markers(
            trc, [src.MARKER["calc"][s], src.MARKER["toe"][s]], np.array([ic[s]])
        )
        calc, toe = m[src.MARKER["calc"][s]][0], m[src.MARKER["toe"][s]][0]
        foot_angle[s] = _f(g.foot_angle(calc, toe, sag_up, fwd))
        if forces is not None:
            ft = forces.time.to_numpy()
            i = int(np.searchsorted(ft, ic[s]))
            cop = 1000.0 * forces.loc[i, [f"{s}_ground_force_p{a}" for a in "xyz"]].to_numpy(float)
            strike[s] = strike_index(cop, calc, toe)

    return LandingKinematics(
        source="mocap",
        view=None,
        ic_time_s=ic,
        kfmax_time_s=kf,
        knee_flexion_ic={s: at(f"knee_flexion_{s}", ic[s]) for s in SIDES},
        knee_flexion_kfmax={s: at(f"knee_flexion_{s}", kf[s]) for s in SIDES},
        hip_flexion_ic={s: at(f"hip_flexion_{s}", t_ic) for s in SIDES},
        hip_flexion_kfmax={s: at(f"hip_flexion_{s}", t_kf) for s in SIDES},
        trunk_flexion_ic=at("trunk_flexion", t_ic),
        trunk_flexion_kfmax=at("trunk_flexion", t_kf),
        foot_angle_ic=foot_angle,
        knee_medial_offset_ic={s: at(f"knee_medial_offset_{s}", ic[s]) for s in SIDES},
        knee_medial_offset_max={s: win(f"knee_medial_offset_{s}", s, np.nanmax) for s in SIDES},
        trunk_lateral_ic=None if at("trunk_lean", t_ic) is None else abs(at("trunk_lean", t_ic)),
        stance_width_ic=at("stance_width", t_ic),
        foot_progression_ic={s: at(f"foot_rotation_{s}", ic[s]) for s in SIDES},
        foot_progression_max={s: win(f"foot_rotation_{s}", s, np.nanmax) for s in SIDES},
        foot_progression_min={s: win(f"foot_rotation_{s}", s, np.nanmin) for s in SIDES},
        strike_index=strike,
    )


# ---------------------------------------------------------------- BlazePose (baseline)


def blazepose_events(
    frontal: pd.DataFrame,
    knee: Mapping[str, NDArray],
    width: float,
    height: float,
    fps: float,
    descent_rule: str = ev.DEFAULT_RULE,
):
    """Per-foot IC (impact detector on the frontal ankle, D-004 / D-010, descent per D-032;
    no bias correction: its LOSO offset is 0 frames) and per-leg KFmax from the
    configuration's knee series. Frames on the video's own pts axis; None where a detector
    fails. descent_rule "d010" only for the frozen reproductions (D-032)."""
    ic = {
        s: ev.impact(
            src.ankle_height_image(frontal, s, height),
            fps,
            src.leg_length_image(frontal, s, width, height),
            descent_rule,
        ).frame
        for s in SIDES
    }
    kf = {s: (ev.kfmax(knee[s], ic[s], fps).frame if ic[s] is not None else None) for s in SIDES}
    return ic, kf


def from_blazepose(
    frontal: pd.DataFrame,
    lateral: pd.DataFrame | None,
    near_side: str | None,
    width: float,
    height: float,
    fps: float,
    view: str,
    single_view_displacement: bool = False,
    descent_rule: str = ev.DEFAULT_RULE,
) -> LandingKinematics:
    """Rule-based baseline inputs from per-view-gated, filtered landmarks (D-009).

    view = "two_view": frontal-plane measures from the frontal camera, sagittal from the
    lateral camera's near leg (near_side = "left" | "right", from opencap_cameras.csv).
    view = "single_view": frontal camera only, sagittal from world landmarks (D-012); items
    descent_rule: D-032 by default; "d010" only for the frozen reproductions.
    1-4 masked (D-013) and, unless single_view_displacement (the D-014 §4 SECONDARY
    analysis), items 12, 13, 14 and 16 too (the PRIMARY).
    """
    if view == "two_view":
        a = src.two_view(frontal, lateral, near_side, width, height, fps)
        masked = frozenset()
    elif view == "single_view":
        a = src.single_view(frontal, width, height, fps)
        masked = SINGLE_VIEW_SAGITTAL_IC | (
            frozenset() if single_view_displacement else SINGLE_VIEW_DISPLACEMENT
        )
    else:
        raise ValueError(f"view must be one of {VIEWS}, got {view!r}")

    ic, kf = blazepose_events(
        frontal, {s: a[f"knee_flexion_{s}"] for s in SIDES}, width, height, fps, descent_rule
    )
    ics = [f for f in ic.values() if f is not None]
    kfs = [f for f in kf.values() if f is not None]
    t_ic = min(ics) if ics else None
    t_kf = max(kfs) if kfs else None
    # A leg without its own KFmax (two_view far leg) uses the trial KFmax for its frontal
    # window (D-014 §7).
    end = {s: kf[s] if kf[s] is not None else t_kf for s in SIDES}

    def at(name: str, f: int | None) -> float | None:
        return None if f is None else _f(a[name][f])

    def win(name: str, s: str, fn) -> float | None:
        if ic[s] is None or end[s] is None or end[s] < ic[s]:
            return None
        return _window(a[name], ic[s], end[s], fn)

    foot_angle: dict[str, float | None] = {s: None for s in SIDES}
    if view == "two_view":
        near = src.SIDE_WORD[near_side]
        if ic[near] is not None:
            heel = src.px(lateral, src.BP["heel"][near], width, height)[ic[near]]
            toe = src.px(lateral, src.BP["foot_index"][near], width, height)[ic[near]]
            foot_angle[near] = _f(
                g.foot_angle(heel, toe, g.IMAGE_UP, src.lateral_forward(near_side))
            )

    lean = at("trunk_lean", t_ic)
    return LandingKinematics(
        source="blazepose",
        view=view,
        ic_time_s={s: (None if ic[s] is None else ic[s] / fps) for s in SIDES},
        kfmax_time_s={s: (None if kf[s] is None else kf[s] / fps) for s in SIDES},
        knee_flexion_ic={s: at(f"knee_flexion_{s}", ic[s]) for s in SIDES},
        knee_flexion_kfmax={s: at(f"knee_flexion_{s}", kf[s]) for s in SIDES},
        hip_flexion_ic={s: at(f"hip_flexion_{s}", t_ic) for s in SIDES},
        hip_flexion_kfmax={s: at(f"hip_flexion_{s}", t_kf) for s in SIDES},
        trunk_flexion_ic=at("trunk_flexion", t_ic),
        trunk_flexion_kfmax=at("trunk_flexion", t_kf),
        foot_angle_ic=foot_angle,
        knee_medial_offset_ic={s: at(f"knee_medial_offset_{s}", ic[s]) for s in SIDES},
        knee_medial_offset_max={s: win(f"knee_medial_offset_{s}", s, np.nanmax) for s in SIDES},
        trunk_lateral_ic=None if lean is None else abs(lean),
        stance_width_ic=at("stance_width", t_ic),
        foot_progression_ic={s: at(f"foot_rotation_{s}", ic[s]) for s in SIDES},
        foot_progression_max={s: win(f"foot_rotation_{s}", s, np.nanmax) for s in SIDES},
        foot_progression_min={s: win(f"foot_rotation_{s}", s, np.nanmin) for s in SIDES},
        masked_items=masked,
    )
