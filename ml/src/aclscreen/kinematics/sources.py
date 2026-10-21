"""Three angle sources behind one interface: two_view, single_view, reference (mocap).

Every builder returns a LandingAngles on the VIDEO frame axis (frame index = container pts,
t = frame / fps; T12 correction). Series are per frame; NaN = not measured at that frame
(missing data, outside the IK window, or not measurable from that source).

Laterality: every series is keyed by the participant's ANATOMICAL side (_L / _R): from the
BlazePose landmark index (odd = left) or the marker prefix (r_ / L_ / R_). Never from the
camera: the lateral camera's near side comes from opencap_cameras.csv `side` (subject 8's
rig is mirrored), and in the frontal camera the participant's right is image LEFT.

Sources
- two_view: frontal camera (Cam2, 0.7-7.0 deg from frontal) for frontal-plane measures, in
  pixels; the lateral camera's NEAR-side leg for sagittal measures, in pixels. That camera is
  60-67 deg oblique, not sagittal (D-005): its 2D angles carry projection error by
  construction. Far-side sagittal series are NaN (not gated, D-009).
- single_view: frontal camera only. Frontal measures as in two_view; sagittal from BlazePose
  WORLD landmarks (3D, metres; D-005 "frontal + BlazePose depth"). Secondary knee flexion:
  a port of the app's FrontalKneeFlexionEstimator (foreshortening), key
  knee_flexion_foreshortening_{L,R}.
- reference: knee flexion from the IK .mot (knee_angle_r/l, 1-DOF, positive = flexion; the
  IK window covers IC - 0.3 s to IC + 0.4 s at least). Everything else from markers, never
  via a camera projection (D-008):
    hip flexion  = trunk-thigh angle (mid-shoulder, R/L_HJC_reg, knee marker), projected on
                   the anatomical sagittal plane (forward, up). Not IK hip_flexion, which is
                   thigh-pelvis.
    trunk        = mid-HJC -> mid-shoulder vs vertical in the sagittal plane.
    frontal      = projected on the anatomical frontal plane (right, up), normal = pelvis
                   facing direction (inventory `facing_direction`).
  The knee markers r_knee / L_knee are LATERAL epicondyle markers: the reference knee point
  sits lateral of the joint centre, which biases reference FPPA toward varus (negative) and
  KASR upward. Reported, not corrected (D-008 known limitation).
  Markers are low-passed with the pipeline filter (per NaN-free run) at the .trc rate, then
  linearly interpolated to the video frame times.

Frontal measures from BlazePose take the foot point as mid(ankle, foot index), never the
heel: the frontal heel is not gated (D-009). Foot rotation from BlazePose uses world
landmarks (ankle -> foot index in the x-z plane) and is an ESTIMATE; the reference uses
calcaneus -> toe.
"""

from __future__ import annotations

from collections.abc import Mapping
from dataclasses import dataclass, field

import numpy as np
import pandas as pd
from numpy.typing import NDArray

from aclscreen.kinematics import geometry as g
from aclscreen.pose.extraction import lm_col, wlm_col
from aclscreen.pose.preprocess import filter_runs

SOURCES = ("two_view", "single_view", "reference")
SIDES = ("L", "R")
BP = {  # BlazePose landmark index per anatomical side
    "shoulder": {"L": 11, "R": 12},
    "hip": {"L": 23, "R": 24},
    "knee": {"L": 25, "R": 26},
    "ankle": {"L": 27, "R": 28},
    "heel": {"L": 29, "R": 30},
    "foot_index": {"L": 31, "R": 32},
}
MARKER = {
    "shoulder": {"L": "L_Shoulder", "R": "R_Shoulder"},
    "hip": {"L": "L_HJC_reg", "R": "R_HJC_reg"},
    "knee": {"L": "L_knee", "R": "r_knee"},  # LATERAL knee markers
    "ankle": {"L": "L_ankle", "R": "r_ankle"},
    "calc": {"L": "L_calc", "R": "r_calc"},
    "toe": {"L": "L_toe", "R": "r_toe"},
}
SIDE_WORD = {"left": "L", "right": "R"}
# Frontal camera image facing the participant: participant's right = image -x; image up = -y.
FRONTAL_IMAGE_RIGHT = np.array([-1.0, 0.0])
# BlazePose world landmarks: x = image right, y = image down, z = depth (smaller = closer to
# the camera). For the frontal camera the participant faces it: forward = -z, right = -x.
WORLD_UP = np.array([0.0, -1.0, 0.0])
WORLD_FORWARD = np.array([0.0, 0.0, -1.0])
WORLD_RIGHT = np.array([-1.0, 0.0, 0.0])
TRC_UP = np.array([0.0, 1.0, 0.0])
FORESHORTENING_CALIBRATION_FRAMES = 20  # the app's FrontalKneeFlexionEstimator default


@dataclass(frozen=True)
class LandingAngles:
    source: str
    frame: NDArray[np.int64]  # video frame index (pts)
    fps: float
    series: Mapping[str, NDArray[np.float64]] = field(repr=False)

    def __getitem__(self, name: str) -> NDArray[np.float64]:
        return self.series[name]

    @property
    def time_s(self) -> NDArray[np.float64]:
        return self.frame / self.fps


# ---------------------------------------------------------------- BlazePose helpers


def px(df: pd.DataFrame, i: int, width: float, height: float) -> NDArray[np.float64]:
    """Landmark i in pixels, (n, 2), image y DOWN."""
    return g.to_pixels(df[[lm_col(i, "x"), lm_col(i, "y")]].to_numpy(), width, height)


def world(df: pd.DataFrame, i: int) -> NDArray[np.float64]:
    return df[[wlm_col(i, c) for c in "xyz"]].to_numpy(dtype=np.float64)


def _mid(a: NDArray, b: NDArray) -> NDArray[np.float64]:
    return (a + b) / 2.0


def frontal_from_image(df: pd.DataFrame, width: float, height: float) -> dict:
    """Frontal-plane measures from the frontal camera (pixels -> anatomical frontal coords)."""

    def fc(i):
        return g.frontal_coords(px(df, i, width, height), FRONTAL_IMAGE_RIGHT, g.IMAGE_UP)

    p = {k: {s: fc(BP[k][s]) for s in SIDES} for k in BP if k != "heel"}
    out = {}
    for s in SIDES:
        foot = _mid(p["ankle"][s], p["foot_index"][s])
        out[f"fppa_{s}"] = g.fppa(p["hip"][s], p["knee"][s], p["ankle"][s], s)
        out[f"knee_medial_offset_{s}"] = g.knee_medial_offset(
            p["hip"][s], p["knee"][s], foot, p["hip"]["L"], p["hip"]["R"], s
        )
        out[f"foot_rotation_{s}"] = g.foot_rotation(
            world(df, BP["ankle"][s]),
            world(df, BP["foot_index"][s]),
            WORLD_FORWARD,
            WORLD_RIGHT,
            s,
        )
    out["kasr"] = g.kasr(p["knee"]["L"], p["knee"]["R"], p["ankle"]["L"], p["ankle"]["R"])
    out["stance_width"] = g.stance_width(
        p["ankle"]["L"], p["ankle"]["R"], p["shoulder"]["L"], p["shoulder"]["R"]
    )
    out["trunk_lean"] = g.lateral_trunk_lean(
        _mid(p["hip"]["L"], p["hip"]["R"]), _mid(p["shoulder"]["L"], p["shoulder"]["R"])
    )
    return out


def _nan_like(n: int) -> NDArray[np.float64]:
    return np.full(n, np.nan)


# ---------------------------------------------------------------- two_view


def lateral_forward(near_side: str) -> NDArray[np.float64]:
    """Participant's forward direction in the lateral camera's image.

    A camera on the participant's RIGHT (front-right oblique, 60-67 deg) sees their forward
    direction toward image +x; a camera on their LEFT sees it toward -x. Derived from the
    viewing geometry; the spike checks it against the direction of travel off the box.
    """
    return np.array([1.0, 0.0]) if near_side == "right" else np.array([-1.0, 0.0])


def two_view(
    frontal: pd.DataFrame,
    lateral: pd.DataFrame,
    near_side: str,
    width: float,
    height: float,
    fps: float,
) -> LandingAngles:
    """frontal / lateral: filtered landmark tables of the same trial (same pts axis)."""
    if not np.array_equal(frontal.frame.to_numpy(), lateral.frame.to_numpy()):
        raise ValueError("Frontal and lateral cameras are not on the same frame axis")
    n = len(frontal)
    out = frontal_from_image(frontal, width, height)
    near = SIDE_WORD[near_side]
    sh_mid = _mid(px(lateral, 11, width, height), px(lateral, 12, width, height))
    hip_mid = _mid(px(lateral, 23, width, height), px(lateral, 24, width, height))
    for s in SIDES:
        if s != near:
            out[f"knee_flexion_{s}"] = out[f"hip_flexion_{s}"] = _nan_like(n)
            continue
        hip, knee, ankle = (px(lateral, BP[k][s], width, height) for k in ("hip", "knee", "ankle"))
        out[f"knee_flexion_{s}"] = g.knee_flexion(hip, knee, ankle)
        out[f"hip_flexion_{s}"] = g.hip_flexion(sh_mid, hip, knee)
    out["trunk_flexion"] = g.trunk_flexion(hip_mid, sh_mid, g.IMAGE_UP, lateral_forward(near_side))
    return LandingAngles("two_view", frontal.frame.to_numpy(), fps, out)


# ---------------------------------------------------------------- single_view


def foreshortening_knee_flexion(
    frontal: pd.DataFrame, side: str, width: float, height: float
) -> NDArray[np.float64]:
    """Port of the app's FrontalKneeFlexionEstimator (app/lib/domain/kinematics.dart).

    Thigh and shank image heights are calibrated as their maxima over the first
    FORESHORTENING_CALIBRATION_FRAMES frames; flexion ~ acos(thigh / thigh0) +
    acos(shank / shank0), ratios clamped to [0, 1]; 0 if a calibration length is 0.
    One documented deviation: calibration uses the first 20 VALID frames. The app's input
    has no missing frames; here pts 1..k are missing in most clips (T12 correction) and the
    filter leaves frame 0 alone, so a literal "first 20 frames" would be all-NaN.
    """
    hip, knee, ankle = (
        px(frontal, BP[k][side], width, height)[:, 1] for k in ("hip", "knee", "ankle")
    )
    thigh_h, shank_h = np.abs(knee - hip), np.abs(ankle - knee)
    valid = np.flatnonzero(np.isfinite(thigh_h) & np.isfinite(shank_h))
    calib = valid[:FORESHORTENING_CALIBRATION_FRAMES]
    if not calib.size:
        return np.full(len(frontal), np.nan)
    thigh0, shank0 = thigh_h[calib].max(), shank_h[calib].max()
    if thigh0 == 0 or shank0 == 0:
        return np.zeros(len(frontal))

    def tilt(apparent, full):
        return np.degrees(np.arccos(np.clip(apparent / full, 0.0, 1.0)))

    return tilt(thigh_h, thigh0) + tilt(shank_h, shank0)


def single_view(frontal: pd.DataFrame, width: float, height: float, fps: float) -> LandingAngles:
    out = frontal_from_image(frontal, width, height)
    sh_mid = _mid(world(frontal, 11), world(frontal, 12))
    hip_mid = _mid(world(frontal, 23), world(frontal, 24))
    for s in SIDES:
        hip, knee, ankle = (world(frontal, BP[k][s]) for k in ("hip", "knee", "ankle"))
        out[f"knee_flexion_{s}"] = g.knee_flexion(hip, knee, ankle)
        out[f"hip_flexion_{s}"] = g.hip_flexion(sh_mid, hip, knee)
        out[f"knee_flexion_foreshortening_{s}"] = foreshortening_knee_flexion(
            frontal, s, width, height
        )
    out["trunk_flexion"] = g.trunk_flexion(hip_mid, sh_mid, WORLD_UP, WORLD_FORWARD)
    return LandingAngles("single_view", frontal.frame.to_numpy(), fps, out)


# ---------------------------------------------------------------- reference (mocap)


def resample_markers(trc, names: list[str], t_video: NDArray) -> dict[str, NDArray]:
    """Filter each marker (pipeline low-pass per NaN-free run, at the .trc rate) and
    interpolate linearly to the video times. NaN outside the .trc time range."""
    out = {}
    for name in names:
        xyz, _ = filter_runs(trc.marker(name), trc.rate_hz)
        out[name] = np.column_stack(
            [np.interp(t_video, trc.time, xyz[:, c], left=np.nan, right=np.nan) for c in range(3)]
        )
    return out


def _interp_ik(ik: pd.DataFrame, col: str, t: NDArray) -> NDArray[np.float64]:
    return np.interp(t, ik.time.to_numpy(), ik[col].to_numpy(), left=np.nan, right=np.nan)


def reference(
    trc, ik: pd.DataFrame, facing: NDArray, frames: NDArray, fps: float, times_s=None
) -> LandingAngles:
    """Mocap reference on the video frame axis. `facing` = horizontal unit vector (.trc
    frame) from opencap.facing_direction; right = facing x up (inventory convention).

    times_s: the mocap time each video frame shows (default frames / fps). The caller
    passes it explicitly when the video is off the mocap clock (OpenCap, D-011); this
    module never decides the clock itself.
    """
    t = frames / fps if times_s is None else np.asarray(times_s, float)
    names = sorted({m for d in MARKER.values() for m in d.values()})
    m = resample_markers(trc, names, t)
    fwd = np.asarray(facing, float)
    right = np.cross(fwd, TRC_UP)

    def mk(kind, s):
        return m[MARKER[kind][s]]

    def sag(p):  # anatomical sagittal plane coordinates (forward, up)
        return np.stack([p @ fwd, p @ TRC_UP], axis=-1)

    def fr(p):
        return g.frontal_coords(p, right, TRC_UP)

    sh_mid = _mid(mk("shoulder", "L"), mk("shoulder", "R"))
    hip_mid = _mid(mk("hip", "L"), mk("hip", "R"))
    out = {}
    for s in SIDES:
        out[f"knee_flexion_{s}"] = _interp_ik(ik, f"knee_angle_{'r' if s == 'R' else 'l'}", t)
        out[f"knee_flexion_markers_{s}"] = g.knee_flexion(
            mk("hip", s), mk("knee", s), mk("ankle", s)
        )
        out[f"hip_flexion_{s}"] = g.hip_flexion(sag(sh_mid), sag(mk("hip", s)), sag(mk("knee", s)))
        foot = _mid(mk("ankle", s), mk("toe", s))
        out[f"fppa_{s}"] = g.fppa(fr(mk("hip", s)), fr(mk("knee", s)), fr(mk("ankle", s)), s)
        out[f"knee_medial_offset_{s}"] = g.knee_medial_offset(
            fr(mk("hip", s)), fr(mk("knee", s)), fr(foot), fr(mk("hip", "L")), fr(mk("hip", "R")), s
        )
        out[f"foot_rotation_{s}"] = g.foot_rotation(mk("calc", s), mk("toe", s), fwd, right, s)
    out["kasr"] = g.kasr(
        fr(mk("knee", "L")), fr(mk("knee", "R")), fr(mk("ankle", "L")), fr(mk("ankle", "R"))
    )
    out["stance_width"] = g.stance_width(
        fr(mk("ankle", "L")), fr(mk("ankle", "R")), fr(mk("shoulder", "L")), fr(mk("shoulder", "R"))
    )
    out["trunk_lean"] = g.lateral_trunk_lean(fr(hip_mid), fr(sh_mid))
    out["trunk_flexion"] = g.trunk_flexion(hip_mid, sh_mid, TRC_UP, fwd)
    return LandingAngles("reference", np.asarray(frames), fps, out)


# ---------------------------------------------------------------- event inputs


def ankle_height_image(df: pd.DataFrame, side: str, height: float) -> NDArray[np.float64]:
    """Ankle height UP in pixels (= -image y): input of IC candidates (i) and (iii)."""
    return -df[lm_col(BP["ankle"][side], "y")].to_numpy() * height


def leg_length_image(df: pd.DataFrame, side: str, width: float, height: float) -> NDArray:
    """Hip-to-ankle distance in pixels per frame (D-032's leg length, same units as
    ankle_height_image). Pixels are isotropic, so this is a length, not a vertical extent."""
    hip, ankle = (px(df, BP[k][side], width, height) for k in ("hip", "ankle"))
    return np.linalg.norm(hip - ankle, axis=1)


def app_foot_y_px(df: pd.DataFrame, side: str, height: float) -> tuple[NDArray, NDArray]:
    """Heel and foot-index image y in pixels (DOWN): input of the app port (ii)."""
    return (
        df[lm_col(BP["heel"][side], "y")].to_numpy() * height,
        df[lm_col(BP["foot_index"][side], "y")].to_numpy() * height,
    )


def ankle_height_mocap(trc, side: str, frames: NDArray, fps: float) -> NDArray[np.float64]:
    """Ankle marker height (mm, UP) resampled to the video frame times, then low-passed at
    the video rate, exactly like the BlazePose path. The mocap floor for (i) and (iii)."""
    y = np.interp(
        frames / fps, trc.time, trc.marker(MARKER["ankle"][side])[:, 1], left=np.nan, right=np.nan
    )
    out, _ = filter_runs(y[:, None], fps)
    return out[:, 0]
