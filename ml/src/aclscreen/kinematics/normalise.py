"""Landing-phase segmentation, time normalisation and the CP1 inclusion rule.

Scale normalisation lives in the measures themselves (kinematics.geometry): stance width is
divided by shoulder width (LESS items 7, 8) and the medial knee offset by hip width in the
same frame (items 5, 15; less_rules.json lengthNormaliser = hipWidth). Angles need none.

Landing phase = trial-level IC (earliest foot) -> trial-level KFmax (latest of the sides'
KFmax), as the app defines them (LandingEvents.icFrame / kfmaxFrame). Each series is
resampled to RESAMPLE_POINTS points (0..100 %) by linear interpolation over frames; the
original IC / KFmax frame indices (pts) and times are kept with the result.

Inclusion (CP1 3.3.1, verbatim): "mean visibility score across the lower-limb landmarks
exceeds 0.5 for every frame of the landing phase ... excluded ... if a landmark gap
exceeding three consecutive frames occurs within the landing phase." As amended: the
weakest landmark decides, not the mean (D-006), over the per-view landmark set (D-009,
primary; the original set is reported alongside). Gate-failing runs of <= MAX_GAP_FRAMES are
filled (D-007), so "every frame passes" means: no unfilled gap (GAP_GT_3, GAP_AT_EDGE) and
no unfilterable run (RUN_LE_PADLEN) overlaps [IC, KFmax]. The reason code is
"LANDING_" + the first overlapping gap's code.
"""

from __future__ import annotations

from collections.abc import Iterable, Mapping
from dataclasses import dataclass

import numpy as np
from numpy.typing import NDArray

from aclscreen.config import PIPELINE
from aclscreen.kinematics.sources import LandingAngles
from aclscreen.pose.preprocess import Gap

NO_EVENTS = "NO_EVENTS"
DEGENERATE_LANDING_WINDOW = "DEGENERATE_LANDING_WINDOW"


def landing_window(
    ic: Mapping[str, int | None], kfmax: Mapping[str, int | None]
) -> tuple[int, int] | str:
    """(IC, KFmax) of the trial from per-side frames; a reason code if not defined."""
    ics = [f for f in ic.values() if f is not None]
    kfs = [f for f in kfmax.values() if f is not None]
    if not ics or not kfs:
        return NO_EVENTS
    start, end = min(ics), max(kfs)
    if end <= start:
        return DEGENERATE_LANDING_WINDOW
    return start, end


def resample(series: NDArray, start: int, end: int, frames: NDArray, points: int | None = None):
    """Series (on `frames`) resampled to `points` evenly spaced frames over [start, end]."""
    points = points or PIPELINE.resample_points
    x = np.linspace(start, end, points)
    idx = np.searchsorted(frames, [start, end])
    if frames[idx[0]] != start or frames[min(idx[1], len(frames) - 1)] != end:
        raise ValueError("start / end must be frames of the series")
    seg_f, seg_v = frames[idx[0] : idx[1] + 1], np.asarray(series, float)[idx[0] : idx[1] + 1]
    return np.interp(x, seg_f, seg_v)  # NaN in the segment propagates to its neighbours


@dataclass(frozen=True)
class Normalised:
    source: str
    ic_frame: int
    kfmax_frame: int
    ic_time_s: float
    kfmax_time_s: float
    curves: dict[str, NDArray[np.float64]]  # name -> RESAMPLE_POINTS values


def normalise(angles: LandingAngles, start: int, end: int) -> Normalised:
    curves = {k: resample(v, start, end, angles.frame) for k, v in angles.series.items()}
    return Normalised(angles.source, start, end, start / angles.fps, end / angles.fps, curves)


def inclusion(gaps: Iterable[Gap], start: int, end: int) -> str | None:
    """None if the landing phase [start, end] passes the CP1 rule; else the reason code."""
    for gp in sorted(gaps, key=lambda gp: gp.start):
        if gp.start <= end and gp.end >= start:
            return f"LANDING_{gp.code}"
    return None
