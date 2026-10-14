"""Per-trial video <-> mocap clock offset for OpenCap (decisions/D-011). Dataset artefact only.

OpenCap's `_syncdWithMocap.avi` frames are not on the mocap clock: per trial, the pts axis
(frame i <-> i / fps) is offset by up to ~-25 .. +11 frames (T13b). This module estimates
that offset from video alone, against OpenCap's own video keypoints (HRNet, 5 cameras,
`videoAndMocap.trc`), which ARE on the mocap clock (T12). It never uses force plates or IK.
The deployed app has a single clock; nothing in aclscreen.pose / kinematics / events uses
this module.

Convention: offset L means BlazePose frame i shows the instant at mocap time (i - L) / fps.
A force-plate time t therefore falls on video frame t * fps + L.

Method (D-011, pre-registered):
- Tracks: BlazePose ankle, knee, hip, wrist (both sides) vs the keypoint of the same joint
  projected into the same camera with the inventory's H2 projection (opencap.project_trc);
  image x and y in pixels; whole clip; both cameras -> 32 tracks per trial.
- Lag per track: integer L in [-MAX, +MAX] maximising Pearson r between BlazePose[i] and the
  projected keypoint at (i - L) / fps (linear interpolation; >= MIN_OVERLAP finite pairs),
  then parabolic refinement through r(L - 1), r(L), r(L + 1). A peak on the search edge is
  not refined. Pearson r ignores offset and scale, so H2's ~80 px bias does not move the lag.
- Trial offset = median of track lags; precision = IQR of track lags:
  IQR <= RESOLVED -> RESOLVED; <= UNRESOLVED -> OFFSET_IMPRECISE; else OFFSET_UNRESOLVED.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np
import pandas as pd
from numpy.typing import NDArray

from aclscreen.config import PIPELINE
from aclscreen.pose.extraction import lm_col

RESOLVED = "RESOLVED"
OFFSET_IMPRECISE = "OFFSET_IMPRECISE"
OFFSET_UNRESOLVED = "OFFSET_UNRESOLVED"
# BlazePose landmark index <-> OpenCap HRNet keypoint name, per joint and anatomical side.
TRACK_JOINTS = {
    "ankle": {"L": (27, "LAnkle"), "R": (28, "RAnkle")},
    "knee": {"L": (25, "LKnee"), "R": (26, "RKnee")},
    "hip": {"L": (23, "LHip"), "R": (24, "RHip")},
    "wrist": {"L": (15, "LWrist"), "R": (16, "RWrist")},
}


@dataclass(frozen=True)
class TrackLag:
    lag: float  # frames (sub-frame)
    r: float  # Pearson r at the integer peak
    on_edge: bool  # peak at the edge of the search range (not refined)


def _pearson(a: NDArray, b: NDArray) -> float:
    ok = np.isfinite(a) & np.isfinite(b)
    if ok.sum() < PIPELINE.clock_offset_min_overlap_frames:
        return np.nan
    a, b = a[ok], b[ok]
    if a.std() == 0 or b.std() == 0:
        return np.nan
    return float(np.corrcoef(a, b)[0, 1])


def track_lag(bp: NDArray, t_ref: NDArray, ref: NDArray, fps: float) -> TrackLag | None:
    """Lag (frames) aligning a BlazePose series (on frames 0..n-1) with a reference series
    sampled at times t_ref on the mocap clock; None if no lag has enough overlap."""
    bp = np.asarray(bp, float)
    frames = np.arange(len(bp))
    keep = np.isfinite(ref)
    t_ref, ref = np.asarray(t_ref, float)[keep], np.asarray(ref, float)[keep]
    if len(t_ref) < 2:
        return None
    lags = np.arange(
        -PIPELINE.clock_offset_max_lag_frames, PIPELINE.clock_offset_max_lag_frames + 1
    )
    rs = np.array([
        _pearson(bp, np.interp((frames - lag) / fps, t_ref, ref, left=np.nan, right=np.nan))
        for lag in lags
    ])  # fmt: skip
    if not np.isfinite(rs).any():
        return None
    k = int(np.nanargmax(rs))
    if k in (0, len(lags) - 1) or not np.isfinite(rs[k - 1 : k + 2]).all():
        return TrackLag(float(lags[k]), float(rs[k]), True)
    y0, y1, y2 = rs[k - 1], rs[k], rs[k + 1]
    denom = y0 - 2 * y1 + y2
    delta = 0.0 if denom == 0 else 0.5 * (y0 - y2) / denom
    return TrackLag(float(lags[k] + delta), float(y1), False)


def classify(iqr: float) -> str:
    if not np.isfinite(iqr):
        return OFFSET_UNRESOLVED
    if iqr <= PIPELINE.clock_offset_resolved_iqr_frames:
        return RESOLVED
    if iqr <= PIPELINE.clock_offset_unresolved_iqr_frames:
        return OFFSET_IMPRECISE
    return OFFSET_UNRESOLVED


def combine(lags: list[float]) -> tuple[float, float, str]:
    """(offset = median, precision = IQR, status) from the per-track lags."""
    x = np.asarray([v for v in lags if np.isfinite(v)], float)
    if not x.size:
        return np.nan, np.nan, OFFSET_UNRESOLVED
    q25, q75 = np.percentile(x, [25, 75])
    iqr = float(q75 - q25)
    return float(np.median(x)), iqr, classify(iqr)


def camera_tracks(
    filtered: pd.DataFrame, kp_trc, project, width: float, height: float, fps: float
) -> list[dict]:
    """All x / y tracks of one camera. `project(xyz_mm) -> (n, 2) pixels` is the H2 camera
    projection of that camera (opencap.project_trc bound to the camera and position)."""
    out = []
    for joint, sides in TRACK_JOINTS.items():
        for side, (bp_i, kp_name) in sides.items():
            if kp_name not in kp_trc.names:
                continue
            xyz = kp_trc.marker(kp_name)
            ok = np.isfinite(xyz).all(axis=1)
            uv = np.full((len(xyz), 2), np.nan)
            if ok.any():
                uv[ok] = project(xyz[ok])
            for axis, col, scale in (("x", 0, width), ("y", 1, height)):
                bp = filtered[lm_col(bp_i, axis)].to_numpy() * scale
                tl = track_lag(bp, kp_trc.time, uv[:, col], fps)
                out.append({"joint": joint, "side": side, "axis": axis,
                            "lag": np.nan if tl is None else tl.lag,
                            "r": np.nan if tl is None else tl.r,
                            "on_edge": tl is not None and tl.on_edge})  # fmt: skip
    return out
