"""Angle sources on synthetic landmark tables with known answers."""

import numpy as np
import pandas as pd
import pytest

from aclscreen.kinematics import sources as src
from aclscreen.pose.extraction import N_LANDMARKS, lm_col, wlm_col

W, H = 720.0, 1280.0


FEET_WORLD = {  # straight-ahead feet, toes toward the camera (-z), metres
    27: (0.1, 0.8, 0.0), 31: (0.1, 0.85, -0.15), 28: (-0.1, 0.8, 0.0), 32: (-0.1, 0.85, -0.15),
}  # fmt: skip


def table(points_px: dict[int, tuple[float, float]], n: int = 1, world=None) -> pd.DataFrame:
    """Filtered-landmark table with the given landmarks in PIXELS (others at the centre)."""
    world = {**FEET_WORLD, **(world or {})}
    data = {"frame": np.arange(n)}
    for i in range(N_LANDMARKS):
        x, y = points_px.get(i, (W / 2, H / 2))
        data[lm_col(i, "x")] = np.full(n, x / W)
        data[lm_col(i, "y")] = np.full(n, y / H)
        wx, wy, wz = (world or {}).get(i, (0.0, 0.0, 0.0))
        data[wlm_col(i, "x")], data[wlm_col(i, "y")], data[wlm_col(i, "z")] = (
            np.full(n, wx), np.full(n, wy), np.full(n, wz)
        )  # fmt: skip
    return pd.DataFrame(data)


def facing_camera(knee_medial_px: float) -> dict:
    """Participant facing the frontal camera: their RIGHT leg is on image LEFT (smaller x).
    Knees shifted toward the midline by knee_medial_px."""
    pts = {11: (440, 300), 12: (280, 300)}  # left shoulder image-right, right image-left
    for side, x in (("L", 410.0), ("R", 310.0)):
        toward_mid = -1 if side == "L" else 1
        pts[src.BP["hip"][side]] = (x, 600)
        pts[src.BP["knee"][side]] = (x + toward_mid * knee_medial_px, 800)
        pts[src.BP["ankle"][side]] = (x, 1000)
        pts[src.BP["foot_index"][side]] = (x, 1040)
    return pts


@pytest.mark.parametrize("side", ["L", "R"])
def test_frontal_camera_fppa_is_medial_positive_on_the_anatomical_side(side):
    out = src.frontal_from_image(table(facing_camera(20.0)), W, H)
    expected = 2 * np.degrees(np.arctan2(20.0, 200.0))
    assert out[f"fppa_{side}"][0] == pytest.approx(expected)
    valgus_free = src.frontal_from_image(table(facing_camera(-20.0)), W, H)
    assert valgus_free[f"fppa_{side}"][0] == pytest.approx(-expected)


def test_frontal_ratios():
    out = src.frontal_from_image(table(facing_camera(20.0)), W, H)
    assert out["kasr"][0] == pytest.approx((100 - 40) / 100)
    assert out["stance_width"][0] == pytest.approx(100 / 160)
    assert out["trunk_lean"][0] == pytest.approx(0.0)


def test_foreshortening_port_known_tilts():
    # Standing frames calibrate thigh 200 px, shank 200 px; then both segments at 60 deg
    # tilt look half as tall: flexion estimate = 60 + 60.
    stand = {23: (400, 600), 25: (400, 800), 27: (400, 1000)}
    bent = {23: (400, 600), 25: (400, 700), 27: (400, 800)}
    rows = [table(stand) for _ in range(20)] + [table(bent)]
    df = pd.concat(rows, ignore_index=True)
    est = src.foreshortening_knee_flexion(df, "L", W, H)
    assert est[0] == pytest.approx(0.0) and est[-1] == pytest.approx(120.0)


def test_foreshortening_calibrates_on_valid_frames_only():
    stand = table({23: (400, 600), 25: (400, 800), 27: (400, 1000)}, n=25)
    stand.loc[1:4, [lm_col(25, "y")]] = np.nan  # missing frames 1-4 (leading pts gap)
    est = src.foreshortening_knee_flexion(stand, "L", W, H)
    assert np.isnan(est[1:5]).all() and est[0] == pytest.approx(0) and est[-1] == pytest.approx(0)


@pytest.mark.parametrize(("near", "sign"), [("right", 1.0), ("left", -1.0)])
def test_lateral_forward_direction(near, sign):
    assert src.lateral_forward(near)[0] == sign


def test_two_view_far_side_sagittal_is_not_measured():
    pts = facing_camera(0.0)
    f = table(pts, n=3)
    lat = table({23: (300, 600), 24: (310, 600), 26: (360, 800), 28: (310, 1000),
                 11: (300, 300), 12: (310, 300)}, n=3)  # fmt: skip
    a = src.two_view(f, lat, "right", W, H, 60.0)
    assert np.isnan(a["knee_flexion_L"]).all() and np.isfinite(a["knee_flexion_R"]).all()
    assert a["knee_flexion_R"][0] > 0
