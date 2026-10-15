"""Feature matrix v1: one row per BlazePose video trial (decisions/D-016).

Inputs are BlazePose-only (CLAUDE.md rule 9, D-001): every column is computed from a
`LandingKinematics` built by `labels.kinematics.from_blazepose` (impact IC on the video's own
clock, D-004) and the same configuration's `LandingAngles` series (FPPA, KASR). Never mocap,
force plates or the D-011 clock offsets; `feature_row` refuses any other source.

Every column is listed in COLUMNS with its unit, source and the LESS item it feeds or the
literature it rests on. A column without a justification is not in the matrix.

Laterality (D-016): per-leg values keyed by the participant's ANATOMICAL side L / R inside
LandingKinematics, but no column is tied to a side:
- sagittal per-leg features (knee and hip flexion, foot angle) use the D-014 §2 one-leg
  aggregation the item's rule uses (worst = min at IC; mean for KFmax and displacements);
  two_view has only the lateral camera's near leg, which is R for 8 of 9 subjects;
- frontal per-leg features (both legs from the frontal camera) are the worse leg plus |L - R|
  (|L - R| is NaN unless both legs are measured).

MISSING is NaN, never 0 (D-016): XGBoost learns a default branch for it; 0 would claim "no
error observed". single_view: the raw features behind items masked by D-013 / D-014 §4 are
NaN like the items themselves.
"""

from __future__ import annotations

from collections.abc import Callable

import numpy as np
import pandas as pd

from aclscreen.kinematics.sources import LandingAngles
from aclscreen.labels import less_rules as lr
from aclscreen.labels.kinematics import SIDES, LandingKinematics
from aclscreen.labels.less_rules import _hip_increase, _knee_displacement, _trunk_increase

ITEMS = range(1, 18)
KEYS = ["subject_id", "trial_id", "trial_variant", "view", "included"]
BP = "blazepose"

# name: (unit, source, LESS items fed, justification). Items drive single-view masking: a raw
# feature is NaN when every item it feeds is masked.
COLUMNS: dict[str, tuple[str, str, tuple[int, ...], str]] = {
    "knee_flex_ic": ("deg", BP, (1,), "LESS item 1; worse (smaller) leg at its IC"),
    "knee_flex_kfmax": (
        "deg",
        BP,
        (12, 16),
        "LESS items 12, 16; low peak knee flexion = stiff landing (Blackburn & Padua 2008)",
    ),
    "knee_flex_disp": ("deg", BP, (12, 16), "LESS item 12 (mean over legs, as the rule)"),
    "hip_flex_ic": ("deg", BP, (2,), "LESS item 2 (mean over legs, trunk-thigh)"),
    "hip_flex_kfmax": ("deg", BP, (13, 16), "LESS items 13, 16"),
    "hip_flex_disp": ("deg", BP, (13, 16), "LESS item 13"),
    "trunk_flex_ic": (
        "deg",
        BP,
        (3,),
        "LESS item 3; upright trunk = higher knee load (Blackburn & Padua 2008)",
    ),
    "trunk_flex_kfmax": ("deg", BP, (14, 16), "LESS item 14"),
    "trunk_flex_disp": ("deg", BP, (14, 16), "LESS item 14"),
    "foot_angle_ic": ("deg", BP, (4,), "LESS item 4; worse (smaller) foot"),
    "sagittal_disp_total": (
        "deg",
        BP,
        (16,),
        "LESS item 16 (knee + hip + trunk displacement, CP1 total sagittal displacement)",
    ),
    "time_to_kfmax_ms": (
        "ms",
        BP,
        (16,),
        "LESS item 16 (stiff vs soft); shorter time to peak flexion = stiffer landing",
    ),
    "knee_medial_offset_ic_worse": ("hip widths", BP, (5,), "LESS item 5; + = medial"),
    "knee_medial_offset_ic_asym": (
        "hip widths",
        BP,
        (5,),
        "LESS item 5; |L - R| (CP1 symmetry index)",
    ),
    "knee_medial_offset_max_worse": ("hip widths", BP, (15,), "LESS item 15"),
    "knee_medial_offset_max_asym": ("hip widths", BP, (15,), "LESS item 15; |L - R|"),
    "knee_medial_offset_change": (
        "hip widths",
        BP,
        (15,),
        "LESS item 15; max - IC, worse leg (validated r 0.86, T13b)",
    ),
    "fppa_ic_worse": ("deg", BP, (5,), "dynamic valgus at IC (Hewett et al. 2005); + = medial"),
    "fppa_kfmax_worse": ("deg", BP, (15,), "dynamic valgus at KFmax (Hewett et al. 2005)"),
    "fppa_change": (
        "deg",
        BP,
        (15,),
        "valgus displacement IC -> KFmax, worse leg (app valgusDisplacement)",
    ),
    "kasr_ic": (
        "ratio",
        BP,
        (5,),
        "knee-to-ankle separation ratio at IC (Barber-Westin et al. 2005)",
    ),
    "kasr_kfmax": (
        "ratio",
        BP,
        (15,),
        "knee-to-ankle separation ratio at KFmax (Barber-Westin et al. 2005)",
    ),
    "trunk_lateral_ic": ("deg", BP, (6,), "LESS item 6; lateral trunk lean (Hewett et al. 2009)"),
    "stance_width_ic": ("shoulder widths", BP, (7, 8), "LESS items 7, 8"),
    "foot_prog_max_worse": (
        "deg",
        BP,
        (9,),
        "LESS item 9; toe-out +, IC -> KFmax window (D-014 §6)",
    ),
    "foot_prog_min_worse": ("deg", BP, (10,), "LESS item 10; toe-in -, IC -> KFmax window"),
    "contact_offset_ms": ("ms", BP, (11,), "LESS item 11; IC asymmetry |IC_R - IC_L|"),
    **{
        f"item{n}": ("points", BP, (n,), f"video checklist LESS item {n}, frozen rules (D-016)")
        for n in ITEMS
    },
    "checklist_total": (
        "points",
        BP,
        tuple(ITEMS),
        "video checklist total, measurable-only (D-014 §7, D-016)",
    ),
    "n_measured": ("count", BP, (), "number of checklist items measured (D-016)"),
}
FEATURES = list(COLUMNS)


def _avail(d) -> list[float]:
    return [d[s] for s in SIDES if d.get(s) is not None]


def _agg(d, fn: Callable) -> float:
    xs = _avail(d)
    return float(fn(xs)) if xs else np.nan


def _asym(d) -> float:
    xs = _avail(d)
    return abs(xs[0] - xs[1]) if len(xs) == 2 else np.nan


def _n(x) -> float:
    return np.nan if x is None else float(x)


def _frames(k: LandingKinematics, fps: float):
    """Per-leg IC and KFmax frames on the video axis, trial IC / KFmax (app LandingEvents), and
    each leg's frontal-window end (a leg without its own KFmax uses the trial KFmax, D-014 §7)."""

    def fr(t):
        return {s: None if t.get(s) is None else round(t[s] * fps) for s in SIDES}

    ic, kf = fr(k.ic_time_s), fr(k.kfmax_time_s)
    ics, kfs = [f for f in ic.values() if f is not None], [f for f in kf.values() if f is not None]
    t_ic, t_kf = (min(ics) if ics else None), (max(kfs) if kfs else None)
    end = {s: kf[s] if kf[s] is not None else t_kf for s in SIDES}
    return ic, kf, t_ic, t_kf, end


def feature_row(k: LandingKinematics, a: LandingAngles) -> dict[str, float]:
    """All FEATURES for one trial. k and a must come from the same BlazePose configuration."""
    if k.source != BP or a.source not in ("two_view", "single_view") or a.source != k.view:
        raise ValueError(f"features take BlazePose inputs only (D-001), got {k.source}/{a.source}")
    ic, kf, t_ic, t_kf, end = _frames(k, a.fps)

    def at(name, f):
        return np.nan if f is None else float(a[name][f])

    fppa_ic = {s: at(f"fppa_{s}", ic[s]) for s in SIDES}
    fppa_kf = {s: at(f"fppa_{s}", end[s]) for s in SIDES}
    fin = {s: np.isfinite(fppa_ic[s]) and np.isfinite(fppa_kf[s]) for s in SIDES}
    mo_ic, mo_max = k.knee_medial_offset_ic, k.knee_medial_offset_max
    knee_d, hip_d, trunk_d = _knee_displacement(k), _hip_increase(k), _trunk_increase(k)
    parts = [knee_d, hip_d, trunk_d]
    ttk = [kf[s] - ic[s] for s in SIDES if kf[s] is not None and ic[s] is not None]
    scores = lr.score(k)

    row = {
        "knee_flex_ic": _agg(k.knee_flexion_ic, min),
        "knee_flex_kfmax": _agg(k.knee_flexion_kfmax, np.mean),
        "knee_flex_disp": _n(knee_d),
        "hip_flex_ic": _agg(k.hip_flexion_ic, np.mean),
        "hip_flex_kfmax": _agg(k.hip_flexion_kfmax, np.mean),
        "hip_flex_disp": _n(hip_d),
        "trunk_flex_ic": _n(k.trunk_flexion_ic),
        "trunk_flex_kfmax": _n(k.trunk_flexion_kfmax),
        "trunk_flex_disp": _n(trunk_d),
        "foot_angle_ic": _agg(k.foot_angle_ic, min),
        "sagittal_disp_total": np.nan if None in parts else float(sum(parts)),
        "time_to_kfmax_ms": float(np.mean(ttk)) * 1000.0 / a.fps if ttk else np.nan,
        "knee_medial_offset_ic_worse": _agg(mo_ic, max),
        "knee_medial_offset_ic_asym": _asym(mo_ic),
        "knee_medial_offset_max_worse": _agg(mo_max, max),
        "knee_medial_offset_max_asym": _asym(mo_max),
        "knee_medial_offset_change": _agg(
            {
                s: (mo_max[s] - mo_ic[s])
                if mo_max.get(s) is not None and mo_ic.get(s) is not None
                else None
                for s in SIDES
            },
            max,
        ),
        "fppa_ic_worse": _agg({s: v for s, v in fppa_ic.items() if np.isfinite(v)}, max),
        "fppa_kfmax_worse": _agg({s: v for s, v in fppa_kf.items() if np.isfinite(v)}, max),
        "fppa_change": _agg({s: fppa_kf[s] - fppa_ic[s] for s in SIDES if fin[s]}, max),
        "kasr_ic": at("kasr", t_ic),
        "kasr_kfmax": at("kasr", t_kf),
        "trunk_lateral_ic": _n(k.trunk_lateral_ic),
        "stance_width_ic": _n(k.stance_width_ic),
        "foot_prog_max_worse": _agg(k.foot_progression_max, max),
        "foot_prog_min_worse": _agg(k.foot_progression_min, min),
        "contact_offset_ms": _n(k.contact_offset_ms),
        **{f"item{n}": _n(scores[n]) for n in ITEMS},
        "checklist_total": float(lr.total(scores)),
        "n_measured": float(lr.n_measured(scores)),
    }
    # single_view (D-013, D-014 §4): a raw feature whose items are all masked is NaN too.
    for name, (_, _, items, _) in COLUMNS.items():
        if items and not name.startswith("item") and set(items) <= k.masked_items:
            row[name] = np.nan
    return row


def check_sources(columns) -> None:
    """Leakage guard (CLAUDE.md rule 9): every input column traces to BlazePose."""
    bad = [c for c in columns if c not in COLUMNS or COLUMNS[c][1] != BP]
    if bad:
        raise AssertionError(f"input columns not traced to source 'blazepose': {bad}")


def dictionary() -> pd.DataFrame:
    return pd.DataFrame(
        [(n, u, s, " ".join(map(str, it)), j) for n, (u, s, it, j) in COLUMNS.items()],
        columns=["name", "unit", "source", "less_items", "justification"],
    )
