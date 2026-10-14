"""Joint and segment angles: pure functions, degrees at every boundary.

Reference ("oracle") for the Dart port (D-007): every function is vectorised over frames,
takes points as arrays of shape (..., 2) or (..., 3), and states its axes explicitly instead
of assuming a coordinate system. The same function serves image pixels, BlazePose world
landmarks and mocap markers; the caller passes the axes:
- `up`: unit vector pointing up. Image pixels: (0, -1), because image y increases DOWNWARD.
  .trc: (0, 1, 0). BlazePose world: (0, -1, 0) (y down, like the image).
- `forward`: the participant's facing direction (sagittal measures).
- `right`: the participant's anatomical RIGHT (frontal measures). It is anatomical, never
  "camera right": a camera facing the participant sees the participant's right on the image
  LEFT, so in a frontal image right = (-1, 0).

2D image angles must use PIXELS (x * width, y * height): normalised x and y have
different scales on a 720 x 1280 frame (`to_pixels`).

Missing data (NaN) gives NaN. Degenerate geometry (a zero-length segment between finite
points, a zero denominator) raises DegenerateGeometryError, never returns NaN.

Laterality: functions that need a side take side = "L" | "R" (the participant's anatomical
side). Mirroring an input swaps L and R; it never flips a sign silently.
"""

from __future__ import annotations

import numpy as np
from numpy.typing import ArrayLike, NDArray

from aclscreen.errors import DegenerateGeometryError

SIDES = ("L", "R")
IMAGE_UP = np.array([0.0, -1.0])  # image y grows downward
# Exactly-zero lengths are degenerate; anything else is a real (if tiny) segment. This is a
# numerical guard, not a tuned threshold.
_ZERO = 0.0


def _arr(x: ArrayLike) -> NDArray[np.float64]:
    return np.asarray(x, dtype=np.float64)


def _norm(v: NDArray, what: str) -> NDArray[np.float64]:
    n = np.linalg.norm(v, axis=-1)
    if np.any(np.isfinite(n) & (n <= _ZERO)):
        raise DegenerateGeometryError(f"Zero-length {what}")
    return n


def to_pixels(xy_norm: ArrayLike, width: float, height: float) -> NDArray[np.float64]:
    """Normalised image coordinates (x / width, y / height) -> pixels."""
    p = _arr(xy_norm)
    return p * np.array([width, height])


def _sign_of(side: str) -> float:
    if side not in SIDES:
        raise ValueError(f"side must be 'L' or 'R', got {side!r}")
    return 1.0 if side == "R" else -1.0


# ---------------------------------------------------------------- basic angles


def joint_angle(a: ArrayLike, b: ArrayLike, c: ArrayLike) -> NDArray[np.float64]:
    """Angle ABC at vertex B, degrees in [0, 180]: arccos of the normalised dot product of
    BA and BC, clipped to [-1, 1] against rounding."""
    ba, bc = _arr(a) - _arr(b), _arr(c) - _arr(b)
    cos = np.sum(ba * bc, axis=-1) / (_norm(ba, "segment B->A") * _norm(bc, "segment B->C"))
    return np.degrees(np.arccos(np.clip(cos, -1.0, 1.0)))


def signed_angle_from(v: ArrayLike, up: ArrayLike, toward: ArrayLike) -> NDArray[np.float64]:
    """Angle of v from `up`, degrees, positive when v leans toward `toward`, measured in
    the plane spanned by up and toward (v is projected onto that plane)."""
    v = _arr(v)
    a, b = np.sum(v * _arr(toward), axis=-1), np.sum(v * _arr(up), axis=-1)
    _norm(np.stack([a, b], axis=-1), "segment in the measurement plane")
    return np.degrees(np.arctan2(a, b))


# ---------------------------------------------------------------- sagittal


def knee_flexion(hip: ArrayLike, knee: ArrayLike, ankle: ArrayLike) -> NDArray[np.float64]:
    """180 - hip-knee-ankle angle: 0 = straight leg, positive = flexed."""
    return 180.0 - joint_angle(hip, knee, ankle)


def hip_flexion(shoulder_mid: ArrayLike, hip: ArrayLike, knee: ArrayLike) -> NDArray[np.float64]:
    """Trunk-thigh flexion (LESS item 2): 180 - shoulder-hip-knee angle, 0 = trunk and thigh
    in line. NOT the thigh-pelvis angle OpenSim calls hip_flexion (that one excludes the
    pelvis tilt and lumbar extension)."""
    return 180.0 - joint_angle(shoulder_mid, hip, knee)


def trunk_flexion(
    hip_mid: ArrayLike, shoulder_mid: ArrayLike, up: ArrayLike, forward: ArrayLike
) -> NDArray[np.float64]:
    """Hip-centre -> shoulder-centre line from vertical in the sagittal plane (up, forward),
    positive = leaning forward."""
    return signed_angle_from(_arr(shoulder_mid) - _arr(hip_mid), up, forward)


def foot_angle(rear: ArrayLike, toe: ArrayLike, up: ArrayLike, forward: ArrayLike):
    """Foot angle below horizontal in the sagittal plane, degrees, + = toe LOWER than the rear
    foot (plantar flexed: a toe-first landing; LESS items 4 and 11).

    Port of the app's footAngle (kinematics.dart: atan2(v.y, |v.x|) on heel -> foot index in
    the side image, image y DOWN). Here v = toe - rear; down = -(v . up); horizontal =
    |v . forward|, so the direction of travel does not change the sign. Image: up = IMAGE_UP,
    forward = (1, 0). Mocap: rear = calcaneus, toe = toe marker, up = .trc +Y, forward = the
    pelvis facing direction (D-008).
    """
    v = _arr(toe) - _arr(rear)
    down, horiz = -np.sum(v * _arr(up), axis=-1), np.abs(np.sum(v * _arr(forward), axis=-1))
    _norm(np.stack([down, horiz], axis=-1), "foot segment in the sagittal plane")
    return np.degrees(np.arctan2(down, horiz))


# ---------------------------------------------------------------- frontal

# Frontal measures take points already expressed in a 2D frontal frame: column 0 = position
# along the participant's RIGHT (mediolateral), column 1 = height (UP). `frontal_coords`
# builds that frame from any input.


def frontal_coords(p: ArrayLike, right: ArrayLike, up: ArrayLike) -> NDArray[np.float64]:
    """Project points onto the frontal plane: (..., 2) = (along right, along up)."""
    p = _arr(p)
    return np.stack([np.sum(p * _arr(right), axis=-1), np.sum(p * _arr(up), axis=-1)], axis=-1)


def fppa(hip: ArrayLike, knee: ArrayLike, ankle: ArrayLike, side: str) -> NDArray[np.float64]:
    """Frontal-plane projection angle, degrees, MEDIAL deviation positive (dynamic valgus).

    Inputs in frontal_coords (right, up). Magnitude = angle between thigh (hip->knee) and
    shank (knee->ankle) directions. Sign: + when the knee lies medial to the hip-ankle line
    at the knee's height. Medial is toward the midline: for the RIGHT leg that is -right,
    for the LEFT leg +right. Same rule as the app's fppa(); the app finds medial from the
    hip midline, which gives the same direction for a non-crossed stance.
    """
    hip, knee, ankle = _arr(hip), _arr(knee), _arr(ankle)
    magnitude = 180.0 - joint_angle(hip, knee, ankle)
    dz = ankle[..., 1] - hip[..., 1]
    if np.any(np.isfinite(dz) & (dz == 0)):
        raise DegenerateGeometryError("Hip and ankle at the same height: no hip-ankle line")
    line_x = hip[..., 0] + (ankle[..., 0] - hip[..., 0]) * (knee[..., 1] - hip[..., 1]) / dz
    medial = -_sign_of(side)  # right leg: medial = -right
    offset = (knee[..., 0] - line_x) * medial
    return np.where(offset >= 0, magnitude, -magnitude)


def _ratio(num: NDArray, den: NDArray, what: str) -> NDArray[np.float64]:
    if np.any(np.isfinite(den) & (den == 0)):
        raise DegenerateGeometryError(f"Zero {what}")
    return num / den


def kasr(knee_l: ArrayLike, knee_r: ArrayLike, ankle_l: ArrayLike, ankle_r: ArrayLike):
    """Knee-to-ankle separation ratio = |x_kneeL - x_kneeR| / |x_ankleL - x_ankleR|, x along
    the mediolateral axis (column 0 of frontal_coords). < 1 = knees closer than ankles."""
    num = np.abs(_arr(knee_l)[..., 0] - _arr(knee_r)[..., 0])
    den = np.abs(_arr(ankle_l)[..., 0] - _arr(ankle_r)[..., 0])
    return _ratio(num, den, "ankle separation")


def stance_width(ankle_l, ankle_r, shoulder_l, shoulder_r) -> NDArray[np.float64]:
    """Ankle separation / shoulder separation, mediolateral (LESS items 7, 8)."""
    num = np.abs(_arr(ankle_l)[..., 0] - _arr(ankle_r)[..., 0])
    den = np.abs(_arr(shoulder_l)[..., 0] - _arr(shoulder_r)[..., 0])
    return _ratio(num, den, "shoulder width")


def knee_medial_offset(hip, knee, foot, hip_l, hip_r, side: str) -> NDArray[np.float64]:
    """Knee position medial to the hip->foot line at the knee's height, in HIP WIDTHS
    (less_rules.json lengthNormaliser = hipWidth; LESS items 5, 15). Signed, + = medial.

    Same construction as the app's kneeMedialOffset, except the foot point is passed in
    (the app uses mid(heel, foot index); under D-009 the frontal heel is not gated, so the
    pipeline passes mid(ankle, foot index)) and the result is signed rather than clipped
    at 0 (clipping is a LESS-rule step, not geometry).
    """
    hip, knee, foot = _arr(hip), _arr(knee), _arr(foot)
    dz = foot[..., 1] - hip[..., 1]
    if np.any(np.isfinite(dz) & (dz == 0)):
        raise DegenerateGeometryError("Hip and foot at the same height")
    line_x = hip[..., 0] + (foot[..., 0] - hip[..., 0]) * (knee[..., 1] - hip[..., 1]) / dz
    width = np.abs(_arr(hip_l)[..., 0] - _arr(hip_r)[..., 0])
    return _ratio((knee[..., 0] - line_x) * -_sign_of(side), width, "hip width")


def lateral_trunk_lean(hip_mid, shoulder_mid) -> NDArray[np.float64]:
    """Trunk line from vertical in the frontal plane (frontal_coords input), degrees,
    positive = leaning toward the participant's RIGHT. LESS item 6 uses the magnitude."""
    return signed_angle_from(_arr(shoulder_mid) - _arr(hip_mid), (0.0, 1.0), (1.0, 0.0))


def foot_rotation(rear: ArrayLike, toe: ArrayLike, forward, right, side: str):
    """Foot progression angle in the transverse plane, degrees, TOE-OUT positive (LESS 9/10).

    The rear->toe vector (rear = ankle in the pipeline, D-009; calcaneus in the mocap
    reference) is projected onto (forward, right) and measured from `forward`. Toe-out is
    toward +right for the right foot and -right for the left. Straight ahead = 0.
    """
    v = _arr(toe) - _arr(rear)
    out = _sign_of(side) * _arr(right)
    return signed_angle_from(v, forward, out)


def symmetry_index(left: ArrayLike, right: ArrayLike, eps: float = 1e-9) -> NDArray[np.float64]:
    """SI = 2 |L - R| / (L + R) * 100. Raises if |L + R| <= eps (undefined near 0; eps is
    a numerical guard, not a tuned threshold)."""
    left, right = _arr(left), _arr(right)
    s = left + right
    if np.any(np.isfinite(s) & (np.abs(s) <= eps)):
        raise DegenerateGeometryError("Symmetry index undefined: L + R is ~0")
    return 2.0 * np.abs(left - right) / s * 100.0
