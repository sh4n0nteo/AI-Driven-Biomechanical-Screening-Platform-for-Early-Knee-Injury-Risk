"""Initial contact (IC) and peak knee flexion (KFmax): the three D-004 candidates, per foot.

Reference ("oracle") for the Dart port (D-007). Inputs are per-frame series on the video
frame axis (frame index = container pts, 60 fps), already gated, filled and filtered.

Sign convention: every candidate except the app port works on vertical HEIGHT, UP positive.
Video: height = -(image y in pixels), because image y increases DOWNWARD. Mocap: height =
the .trc Y (up). So downward velocity is NEGATIVE.

Candidates (decisions/D-004; parameters in decisions/D-010, shared/pipeline_config.json):
(i)   cp1_velocity: CP1 3.4.2. After the peak downward velocity of THE DESCENT, the first
      frame at which v crosses from < 0 to >= 0 and stays >= 0 for IC_VELOCITY_HOLD_FRAMES,
      refined to the lowest ankle height within +-IC_REFINE_HALF_WINDOW_FRAMES.
(ii)  app_port: a literal port of app/lib/domain/landing_events.dart detectLandingEvents
      (lowest image point of heel / foot index, ground = its largest image y over the clip,
      tolerance and drop height as fractions of image height). Not "improved".
(iii) impact: peak upward acceleration (deceleration of the fall) of the ankle within the
      descent window, between peak downward velocity and the window's end.

The descent (D-010): the first fall from the starting height (first valid frame) through
start - IC_DESCENT_MIDPOINT_FRACTION * (start - lowest); its window ends at the first frame
after that midpoint crossing whose velocity is >= 0, which excludes the rebound landing.

v(t) = [h(t + dt) - h(t - dt)] / (2 dt) (CP1's central difference); undefined (NaN) at the
first and last frame and next to missing data. NaN comparisons are False, so a crossing or
a hold is never accepted across missing data.

D-032 adds two conditions to the descent (rule "d032", the default):
- a minimum drop: the ankle must fall at least MIN_DESCENT_DROP_LEG_FRACTION leg lengths from
  its starting to its lowest height, else NO_DESCENT (a foot that stays on the box: jitter is
  not a descent). `leg` is that leg's hip-to-ankle length per frame, in the same units as h;
  it is read at the descent's first valid frame;
- no gap bridging: any missing frame (an unfilled gap, NaN) from the first valid frame to the
  window's end gives DESCENT_GAP, since the fall or the contact was not seen.
Rule "d010" is the previous descent, pinned for the frozen v1 / v1b / v1c reproductions; it
needs no `leg`.

Failures return a typed reason code instead of a frame: NO_DESCENT, DESCENT_GAP, NO_IC,
NO_KFMAX_IN_WINDOW.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np
from numpy.typing import ArrayLike, NDArray

from aclscreen.config import PIPELINE

NO_DESCENT = "NO_DESCENT"
DESCENT_GAP = "DESCENT_GAP"
NO_IC = "NO_IC"
NO_KFMAX_IN_WINDOW = "NO_KFMAX_IN_WINDOW"
CANDIDATES = ("cp1_velocity", "app_port", "impact")
DESCENT_RULES = ("d010", "d032")
DEFAULT_RULE = "d032"


@dataclass(frozen=True)
class Event:
    frame: int | None
    reason: str | None = None  # set iff frame is None

    @property
    def ok(self) -> bool:
        return self.frame is not None


@dataclass(frozen=True)
class Descent:
    start: int  # first valid frame
    midpoint: int  # first frame at or below the midpoint height
    peak_down: int  # frame of most negative velocity in [start, end]
    end: int  # first frame after `midpoint` with v >= 0 (window end, inclusive)


def central_velocity(h: ArrayLike, fps: float) -> NDArray[np.float64]:
    """CP1's v(t) = [h(t + dt) - h(t - dt)] / (2 dt), units per second; NaN at both ends."""
    h = np.asarray(h, dtype=np.float64)
    v = np.full_like(h, np.nan)
    v[1:-1] = (h[2:] - h[:-2]) * fps / 2.0
    return v


def descent_window(
    h: ArrayLike, fps: float, leg: ArrayLike | None = None, rule: str = DEFAULT_RULE
) -> Descent | str:
    """The drop's descent window (D-010, plus D-032 under rule "d032"), or a reason code."""
    if rule not in DESCENT_RULES:
        raise ValueError(f"rule must be one of {DESCENT_RULES}, got {rule!r}")
    if rule == "d032" and leg is None:
        raise ValueError("rule d032 needs the leg length per frame (D-032)")
    h = np.asarray(h, dtype=np.float64)
    finite = np.flatnonzero(np.isfinite(h))
    if not finite.size:
        return NO_DESCENT
    start = int(finite[0])
    h0, low = h[start], np.nanmin(h)
    if not h0 > low:
        return NO_DESCENT
    if rule == "d032":
        leg_len = float(np.asarray(leg, dtype=np.float64)[start])
        if not (h0 - low >= PIPELINE.min_descent_drop_leg_fraction * leg_len):  # NaN: fails
            return NO_DESCENT
    mid_level = h0 - PIPELINE.ic_descent_midpoint_fraction * (h0 - low)
    below = np.flatnonzero(h <= mid_level)
    if not below.size:
        return NO_DESCENT
    mid = int(below[0])
    v = central_velocity(h, fps)
    up = np.flatnonzero(v[mid:] >= 0)
    if not up.size:
        return NO_DESCENT
    end = mid + int(up[0])
    if rule == "d032" and not np.isfinite(h[start : end + 1]).all():
        return DESCENT_GAP
    seg = v[start : end + 1]
    if not np.isfinite(seg).any():
        return NO_DESCENT
    return Descent(start, mid, start + int(np.nanargmin(seg)), end)


def cp1_velocity(
    h: ArrayLike, fps: float, leg: ArrayLike | None = None, rule: str = DEFAULT_RULE
) -> Event:
    """Candidate (i), CP1 3.4.2 as operationalised in D-010 (descent: D-032 by default)."""
    h = np.asarray(h, dtype=np.float64)
    d = descent_window(h, fps, leg, rule)
    if isinstance(d, str):
        return Event(None, d)
    v = central_velocity(h, fps)
    k = PIPELINE.ic_velocity_hold_frames
    for i in range(d.peak_down + 1, len(h) - k + 1):
        if v[i - 1] < 0 and np.all(v[i : i + k] >= 0):
            half = PIPELINE.ic_refine_half_window_frames
            lo, hi = max(i - half, 0), min(i + half, len(h) - 1)
            nb = h[lo : hi + 1]
            if not np.isfinite(nb).any():
                return Event(None, NO_IC)
            return Event(lo + int(np.nanargmin(nb)))  # lowest ankle = local min of height
    return Event(None, NO_IC)


def impact(
    h: ArrayLike, fps: float, leg: ArrayLike | None = None, rule: str = DEFAULT_RULE
) -> Event:
    """Candidate (iii): peak upward acceleration within [peak_down, end] of the descent."""
    h = np.asarray(h, dtype=np.float64)
    d = descent_window(h, fps, leg, rule)
    if isinstance(d, str):
        return Event(None, d)
    a = central_velocity(central_velocity(h, fps), fps)
    seg = a[d.peak_down : d.end + 1]
    if not np.isfinite(seg).any():
        return Event(None, NO_IC)
    return Event(d.peak_down + int(np.nanargmax(seg)))


# ---------------------------------------------------------------- (ii) app port


def app_port(heel_y_px: ArrayLike, foot_index_y_px: ArrayLike, image_height: float) -> Event:
    """Candidate (ii): literal port of `detect(side)` in detectLandingEvents
    (app/lib/domain/landing_events.dart). Image y in pixels, DOWN positive, as in Dart.

        y[f]   = heel.y > footIndex.y ? heel.y : footIndex.y      (lowest foot point)
        ground = y.reduce((a, b) => a > b ? a : b)                (largest y in the clip)
        first f with (ground - y[f] >= dropHeight seen before) and ground - y[f] <= tolerance

    Kept literal, including how Dart's comparisons treat NaN (always False), so it agrees
    with the app frame for frame on the same input (tested on golden vectors produced by
    the Dart code itself). Returns NO_IC where Dart returns null.
    """
    heel, toe = np.asarray(heel_y_px, float), np.asarray(foot_index_y_px, float)
    y = [heel[f] if heel[f] > toe[f] else toe[f] for f in range(len(heel))]
    if not y:
        return Event(None, NO_IC)
    ground = y[0]
    for b in y[1:]:
        ground = ground if ground > b else b
    tolerance = PIPELINE.app_ground_tolerance_fraction * image_height
    drop_height = PIPELINE.app_min_drop_height_fraction * image_height
    was_elevated = False
    for f, yf in enumerate(y):
        if ground - yf >= drop_height:
            was_elevated = True
        if was_elevated and ground - yf <= tolerance:
            return Event(f)
    return Event(None, NO_IC)


def app_port_kfmax(flexion: ArrayLike, ic: int, fps: float) -> int:
    """Literal port of the KFmax loop in detectLandingEvents: first frame of the largest
    flexion in [ic, clamp(ic + round(kfmaxSearchSeconds * fps), 0, n - 1)], comparing with
    `>` (so NaN never wins and ties keep the earlier frame)."""
    flexion = np.asarray(flexion, float)
    window = _dart_round(PIPELINE.kfmax_window_ms / 1000.0 * fps)
    end = min(max(ic + window, 0), len(flexion) - 1)
    peak = ic
    for g in range(ic, end + 1):
        if flexion[g] > flexion[peak]:
            peak = g
    return peak


def _dart_round(x: float) -> int:
    """Dart's double.round(): half away from zero."""
    return int(np.sign(x) * np.floor(abs(x) + 0.5))


# ---------------------------------------------------------------- KFmax (oracle)


def kfmax(flexion: ArrayLike, ic: int, fps: float) -> Event:
    """Frame of maximum knee flexion within KFMAX_WINDOW_MS after IC (window inclusive of
    IC, round half away from zero as in the app). NaN frames are skipped; a window with no
    finite flexion gives NO_KFMAX_IN_WINDOW."""
    flexion = np.asarray(flexion, float)
    end = min(ic + _dart_round(PIPELINE.kfmax_window_ms / 1000.0 * fps), len(flexion) - 1)
    seg = flexion[ic : end + 1]
    if ic < 0 or not np.isfinite(seg).any():
        return Event(None, NO_KFMAX_IN_WINDOW)
    return Event(ic + int(np.nanargmax(seg)))


def detect(candidate: str, fps: float, **series) -> Event:
    """Dispatch by candidate name. cp1_velocity / impact take `height` (UP positive), `leg`
    and `rule` (D-032); app_port takes heel_y_px, foot_index_y_px, image_height (image y
    DOWN)."""
    rule = series.get("rule", DEFAULT_RULE)
    if candidate == "cp1_velocity":
        return cp1_velocity(series["height"], fps, series.get("leg"), rule)
    if candidate == "impact":
        return impact(series["height"], fps, series.get("leg"), rule)
    if candidate == "app_port":
        return app_port(series["heel_y_px"], series["foot_index_y_px"], series["image_height"])
    raise ValueError(f"Unknown candidate {candidate!r}; one of {CANDIDATES}")
