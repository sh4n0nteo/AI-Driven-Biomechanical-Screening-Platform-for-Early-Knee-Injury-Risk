"""Analytic tests for kinematics.geometry: known angles, invariances, laterality."""

import numpy as np
import pytest

from aclscreen.errors import DegenerateGeometryError
from aclscreen.kinematics import geometry as g

UP2 = np.array([0.0, 1.0])  # frontal_coords: (right, up)


def unit(deg: float) -> np.ndarray:
    r = np.radians(deg)
    return np.array([np.cos(r), np.sin(r)])


@pytest.mark.parametrize("deg", [0.0, 45.0, 90.0, 135.0, 180.0])
def test_joint_angle_known_values(deg):
    b = np.array([3.0, -2.0])
    a, c = b + 5 * unit(0), b + 2 * unit(deg)
    assert g.joint_angle(a, b, c) == pytest.approx(deg, abs=0.1)


def test_joint_angle_3d_and_vectorised():
    b = np.zeros((4, 3))
    a = np.tile([1.0, 0, 0], (4, 1))
    c = np.array([[1.0, 0, 0], [0, 1, 0], [0, 0, 1], [-1, 0, 0]])
    np.testing.assert_allclose(g.joint_angle(a, b, c), [0, 90, 90, 180], atol=1e-9)


def test_knee_flexion_zero_when_straight_and_90_at_right_angle():
    hip, knee = np.array([0.0, 2.0]), np.array([0.0, 1.0])
    assert g.knee_flexion(hip, knee, np.array([0.0, 0.0])) == pytest.approx(0, abs=1e-9)
    assert g.knee_flexion(hip, knee, np.array([1.0, 1.0])) == pytest.approx(90, abs=1e-9)


def test_degenerate_segment_raises_but_nan_passes_through():
    p = np.array([1.0, 1.0])
    with pytest.raises(DegenerateGeometryError):
        g.joint_angle(p, p, np.array([2.0, 2.0]))
    assert np.isnan(g.joint_angle(np.array([np.nan, 0.0]), p, np.array([2.0, 2.0])))


def test_pixels_not_normalised_give_the_true_angle():
    # A true 45 deg angle drawn on a 720 x 1280 frame.
    w, h = 720.0, 1280.0
    b_px = np.array([300.0, 600.0])
    a_px, c_px = b_px + [200.0, 0.0], b_px + [150.0, -150.0]
    norm = [p / [w, h] for p in (a_px, b_px, c_px)]
    assert g.joint_angle(*norm) != pytest.approx(45, abs=1)  # wrong space: distorted
    px = [g.to_pixels(p, w, h) for p in norm]
    assert g.joint_angle(*px) == pytest.approx(45, abs=1e-6)


def test_scale_and_translation_invariance():
    rng = np.random.default_rng(0)
    hip, knee, ankle = rng.normal(size=(3, 2))
    base = g.knee_flexion(hip, knee, ankle)
    for s, t in ((3.0, [10.0, -4.0]), (0.01, [0.0, 0.0])):
        assert g.knee_flexion(hip * s + t, knee * s + t, ankle * s + t) == pytest.approx(base)


def test_trunk_flexion_sign_and_plane():
    up, fwd = np.array([0.0, 1.0, 0.0]), np.array([1.0, 0.0, 0.0])
    hip = np.zeros(3)
    assert g.trunk_flexion(hip, [1.0, 1.0, 0.0], up, fwd) == pytest.approx(45)
    assert g.trunk_flexion(hip, [-1.0, 1.0, 0.0], up, fwd) == pytest.approx(-45)
    # A sideways lean is outside the sagittal plane: no flexion.
    assert g.trunk_flexion(hip, [0.0, 1.0, 1.0], up, fwd) == pytest.approx(0)


def test_image_up_is_negative_y():
    hip, shoulder = np.array([100.0, 500.0]), np.array([150.0, 450.0])  # up and to +x
    assert g.trunk_flexion(hip, shoulder, g.IMAGE_UP, [1.0, 0.0]) == pytest.approx(45)


# ---------------------------------------------------------------- frontal plane


def leg(side: str, knee_medial: float) -> tuple[np.ndarray, ...]:
    """Hip above ankle at x = +-10 (right leg at +x = participant's right), knee shifted
    toward the midline by knee_medial."""
    s = 1.0 if side == "R" else -1.0
    hip, ankle = np.array([10.0 * s, 10.0]), np.array([10.0 * s, 0.0])
    knee = np.array([10.0 * s - knee_medial * s, 5.0])
    return hip, knee, ankle


@pytest.mark.parametrize("side", ["L", "R"])
def test_fppa_medial_positive_on_both_sides(side):
    expected = 2 * np.degrees(np.arctan2(1.0, 5.0))  # knee 1 unit off a 10-unit vertical leg
    assert g.fppa(*leg(side, 1.0), side) == pytest.approx(expected)
    assert g.fppa(*leg(side, -1.0), side) == pytest.approx(-expected)
    assert g.fppa(*leg(side, 0.0), side) == pytest.approx(0.0)


def test_mirroring_swaps_left_and_right():
    hl, kl, al = leg("L", 1.5)
    hr, kr, ar = leg("R", 0.5)
    mirror = np.array([-1.0, 1.0])
    # Mirror the image: the left leg's points become a right leg and vice versa.
    assert g.fppa(hl * mirror, kl * mirror, al * mirror, "R") == pytest.approx(
        g.fppa(hl, kl, al, "L")
    )
    assert g.fppa(hr * mirror, kr * mirror, ar * mirror, "L") == pytest.approx(
        g.fppa(hr, kr, ar, "R")
    )
    # Using the wrong side label flips the sign: the side is never inferred.
    assert g.fppa(hl, kl, al, "R") == pytest.approx(-g.fppa(hl, kl, al, "L"))


def test_kasr_and_stance_width():
    assert g.kasr([-3.0, 5], [3.0, 5], [-5.0, 0], [5.0, 0]) == pytest.approx(0.6)
    assert g.stance_width([-6.0, 0], [6.0, 0], [-5.0, 15], [5.0, 15]) == pytest.approx(1.2)
    with pytest.raises(DegenerateGeometryError):
        g.kasr([-3.0, 5], [3.0, 5], [1.0, 0], [1.0, 0])


@pytest.mark.parametrize("side", ["L", "R"])
def test_knee_medial_offset_in_hip_widths(side):
    hip, knee, ankle = leg(side, 2.0)
    # Hips at +-10: hip width 20; knee 2 units medial -> 0.1 hip widths.
    off = g.knee_medial_offset(hip, knee, ankle, [-10.0, 10], [10.0, 10], side)
    assert off == pytest.approx(0.1)


def test_lateral_trunk_lean_toward_right_is_positive():
    assert g.lateral_trunk_lean([0.0, 0.0], [1.0, 1.0]) == pytest.approx(45)
    assert g.lateral_trunk_lean([0.0, 0.0], [-1.0, 1.0]) == pytest.approx(-45)


def test_frontal_coords_from_an_image_facing_the_participant():
    # Participant faces the camera: their right is image -x; image up is -y.
    p = np.array([[100.0, 900.0]])
    fc = g.frontal_coords(p, right=[-1.0, 0.0], up=g.IMAGE_UP)
    np.testing.assert_allclose(fc, [[-100.0, -900.0]])


@pytest.mark.parametrize("side", ["L", "R"])
def test_foot_rotation_toe_out_positive(side):
    fwd, right = np.array([1.0, 0, 0]), np.array([0, 0, 1.0])
    out = 1.0 if side == "R" else -1.0
    toe = np.array([np.cos(np.radians(20)), 0, out * np.sin(np.radians(20))])
    assert g.foot_rotation(np.zeros(3), toe, fwd, right, side) == pytest.approx(20)
    toe_in = toe * [1, 1, -1]
    assert g.foot_rotation(np.zeros(3), toe_in, fwd, right, side) == pytest.approx(-20)


def test_symmetry_index_and_guard():
    assert g.symmetry_index(40.0, 60.0) == pytest.approx(40.0)
    assert g.symmetry_index(50.0, 50.0) == pytest.approx(0.0)
    with pytest.raises(DegenerateGeometryError):
        g.symmetry_index(1.0, -1.0)


def test_unknown_side_raises():
    with pytest.raises(ValueError):
        g.fppa(*leg("L", 1.0), "left")
