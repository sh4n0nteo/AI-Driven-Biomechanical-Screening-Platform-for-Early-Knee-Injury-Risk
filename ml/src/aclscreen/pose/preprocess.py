"""Stage B: raw landmarks -> gated, gap-filled, low-pass filtered landmarks.

Order is gate -> fill -> filter, and it matters:
- filtfilt cannot take NaNs, so missing frames must be filled (or the signal split
  around them) before filtering;
- a filter run before gating would smear a bad frame (a landmark the model guessed
  with low visibility) into its good neighbours, and the gate could no longer find it.

This module is the Python reference for the Dart port (decisions/D-007): pure numpy,
deterministic, every constant from shared/pipeline_config.json, every edge case
stated here rather than left to a library default.

1. Gate. A frame passes if EVERY landmark in REQUIRED_LANDMARKS has visibility
   >= VISIBILITY_GATE, i.e. the weakest landmark decides (min, not mean; D-006).
   Frames with no image (missing pts) or no detected pose have NaN visibility and fail.
   A failing frame loses ALL its coordinates (all 33 landmarks, image and world).
2. Fill. Each run of failing frames is filled if it has <= MAX_GAP_FRAMES frames and
   valid frames on both sides. Fill values come from one cubic spline per coordinate
   through ALL gate-passing frames of the trial (scipy CubicSpline, bc_type
   "not-a-knot", interpolation only), evaluated at the gap frames; passing frames are
   unchanged. Unfilled runs are reported, never rejected here (the CP1 inclusion rule
   needs the landing phase, P3):
     GAP_GT_<MAX_GAP_FRAMES>  longer than MAX_GAP_FRAMES
     GAP_AT_EDGE              <= MAX_GAP_FRAMES but touching the first or last frame
                              (would need extrapolation)
3. Filter. Each maximal NaN-free run is filtered separately with
   kinematics.filtering.lowpass_filtfilt (zero-lag Butterworth, explicit padding;
   see that module). Never across an unfilled gap. A run of <= padlen frames cannot
   be padded and becomes NaN with reason RUN_LE_PADLEN.
Visibility and presence are not filtered (they are not positions).
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np
import pandas as pd
from numpy.typing import NDArray
from scipy.interpolate import CubicSpline

from aclscreen.config import PIPELINE
from aclscreen.kinematics.filtering import lowpass_filtfilt
from aclscreen.pose.extraction import coordinate_columns, visibility_columns

GAP_TOO_LONG = f"GAP_GT_{PIPELINE.max_gap_frames}"
GAP_AT_EDGE = "GAP_AT_EDGE"
RUN_LE_PADLEN = "RUN_LE_PADLEN"
FILTERED_SCHEMA_VERSION = "pose-filtered 1"


@dataclass(frozen=True)
class Gap:
    code: str
    start: int  # first frame (inclusive)
    end: int  # last frame (inclusive)

    @property
    def length(self) -> int:
        return self.end - self.start + 1


def gate(
    visibility: NDArray,
    landmarks: tuple[int, ...] = PIPELINE.required_landmarks,
    threshold: float = PIPELINE.visibility_gate,
) -> NDArray[np.bool_]:
    """True where a frame passes: min visibility over `landmarks` >= threshold.

    visibility: (n_frames, 33). NaN (no image / no pose) fails. `landmarks` is a
    parameter only so the pose spike can report diagnostic landmark sets; the
    pipeline always uses the default.
    """
    v = np.asarray(visibility, dtype=np.float64)[:, list(landmarks)]
    # NaN >= threshold is False, so a NaN anywhere fails the frame, like a NaN-aware min.
    return np.all(v >= threshold, axis=1)


def false_runs(mask: NDArray[np.bool_]) -> list[tuple[int, int]]:
    """(start, end) inclusive of every maximal run of False in mask."""
    m = np.concatenate([[True], np.asarray(mask, dtype=bool), [True]])
    d = np.diff(m.astype(np.int8))
    starts = np.flatnonzero(d == -1)
    ends = np.flatnonzero(d == 1) - 1
    return [(int(s), int(e)) for s, e in zip(starts, ends, strict=True)]


def fill_gaps(
    x: NDArray, ok: NDArray[np.bool_], max_gap: int = PIPELINE.max_gap_frames
) -> tuple[NDArray[np.float64], NDArray[np.bool_], list[Gap]]:
    """Blank frames where ok is False, then spline-fill the short interior gaps.

    x: (n_frames, n_coords). Returns (filled x, mask of frames that were filled,
    unfilled gaps). Rule in the module docstring.
    """
    out = np.array(x, dtype=np.float64)
    ok = np.asarray(ok, dtype=bool)
    n = len(out)
    out[~ok] = np.nan
    filled = np.zeros(n, dtype=bool)
    gaps: list[Gap] = []
    for s, e in false_runs(ok):
        if e - s + 1 > max_gap:
            gaps.append(Gap(GAP_TOO_LONG, s, e))
        elif s == 0 or e == n - 1:
            gaps.append(Gap(GAP_AT_EDGE, s, e))
        else:
            filled[s : e + 1] = True
    if filled.any():
        t = np.flatnonzero(ok)
        spline = CubicSpline(t, out[ok], axis=0, bc_type="not-a-knot", extrapolate=False)
        out[filled] = spline(np.flatnonzero(filled))
    return out, filled, gaps


def filter_runs(x: NDArray, fs_hz: float) -> tuple[NDArray[np.float64], list[Gap]]:
    """Low-pass each maximal run of all-finite rows separately; too-short runs -> NaN."""
    x = np.asarray(x, dtype=np.float64)
    out = np.full_like(x, np.nan)
    short: list[Gap] = []
    finite = np.isfinite(x).all(axis=1)
    for s, e in false_runs(~finite):  # runs of finite rows
        if e - s + 1 > PIPELINE.butterworth_padlen:
            out[s : e + 1] = lowpass_filtfilt(x[s : e + 1], fs_hz, axis=0)
        else:
            short.append(Gap(RUN_LE_PADLEN, s, e))
    return out, short


@dataclass(frozen=True)
class Preprocessed:
    gate_pass: NDArray[np.bool_]
    filled: NDArray[np.bool_]
    coords: NDArray[np.float64]  # after gate + fill + filter
    gaps: list[Gap]  # unfilled gaps and unfilterable runs, in frame order


def preprocess(
    coords: NDArray,
    visibility: NDArray,
    fs_hz: float,
    landmarks: tuple[int, ...] = PIPELINE.required_landmarks,
) -> Preprocessed:
    """Gate -> fill -> filter on one trial x camera. coords: (n_frames, n_coords).

    `landmarks` is the gate's landmark set: PIPELINE.gate_landmarks(role, near_side) for
    the per-view gate (D-009, primary from P3), the default for the original spec gate.
    """
    ok = gate(visibility, landmarks)
    filled_x, filled, gaps = fill_gaps(coords, ok)
    out, short = filter_runs(filled_x, fs_hz)
    return Preprocessed(ok, filled, out, sorted(gaps + short, key=lambda g: g.start))


def filtered_columns() -> list[str]:
    return ["frame", "timestamp_ms", "gate_pass", "filled", "valid", *coordinate_columns()]


def preprocess_raw(
    raw: pd.DataFrame, fs_hz: float, landmarks: tuple[int, ...] = PIPELINE.required_landmarks
) -> tuple[pd.DataFrame, list[Gap]]:
    """Raw landmark table (extraction.raw_columns()) -> filtered table (filtered_columns())."""
    p = preprocess(
        raw[coordinate_columns()].to_numpy(),
        raw[visibility_columns()].to_numpy(),
        fs_hz,
        landmarks,
    )
    df = pd.DataFrame(p.coords, columns=coordinate_columns())
    df.insert(0, "valid", np.isfinite(p.coords).all(axis=1))
    df.insert(0, "filled", p.filled)
    df.insert(0, "gate_pass", p.gate_pass)
    df.insert(0, "timestamp_ms", raw["timestamp_ms"].to_numpy())
    df.insert(0, "frame", raw["frame"].to_numpy())
    return df[filtered_columns()], p.gaps
