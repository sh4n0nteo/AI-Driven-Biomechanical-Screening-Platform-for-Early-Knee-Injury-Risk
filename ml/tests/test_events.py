"""IC candidates and KFmax: analytic trajectories first, then the Dart golden vectors."""

import hashlib
import json

import numpy as np
import pytest

from aclscreen.config import PIPELINE
from aclscreen.events import detect as ev
from aclscreen.paths import ML_DIR, REPO_ROOT

FPS = 60.0
GOLDEN = ML_DIR / "tests" / "data" / "app_landing_events_golden.json"


def drop_jump(contact: int = 40, box_m: float = 0.30, rebound_m: float = 0.50, n: int = 160):
    """Ankle height (m, UP): standing on the box, free fall, dead stop on the ground at frame
    `contact`, 20 frames on the ground, a rebound jump HIGHER than the box, second landing.
    The rebound's landing is faster than the drop, so a 'global peak downward velocity'
    rule would pick it; the descent window must not."""
    g, dt = 9.81, 1 / FPS
    t_fall = np.sqrt(2 * box_m / g)
    h = np.full(n, box_m)
    fall = int(np.ceil(t_fall / dt))
    for i in range(contact - fall, contact):
        t = (contact - i) * dt  # time before contact
        # free fall from rest on the box, reaching 0 at `contact` with speed g * t_fall
        h[i] = max(0.0, box_m - 0.5 * g * max(t_fall - t, 0.0) ** 2)
    h[contact : contact + 20] = 0.0
    t_air = 2 * np.sqrt(2 * rebound_m / g)
    up = contact + 20
    for i in range(up, n):
        t = (i - up) * dt
        h[i] = max(0.0, np.sqrt(2 * g * rebound_m) * t - 0.5 * g * t**2) if t < t_air else 0.0
    return h


def test_synthetic_drop_has_a_faster_rebound_landing():
    h = drop_jump()
    v = ev.central_velocity(h, FPS)
    assert np.nanargmin(v) > 60  # global peak downward velocity is the rebound landing


@pytest.mark.parametrize("contact", [40, 47])
def test_cp1_velocity_finds_the_first_contact(contact):
    assert ev.cp1_velocity(drop_jump(contact), FPS).frame == contact


@pytest.mark.parametrize("contact", [40, 47])
def test_impact_finds_the_first_contact(contact):
    assert ev.impact(drop_jump(contact), FPS).frame == contact


def test_descent_window_excludes_the_rebound():
    d = ev.descent_window(drop_jump(40), FPS)
    assert d.start == 0 and d.peak_down == 39 and d.end == 41  # v >= 0 from frame 41


def test_single_frame_crossing_is_rejected_by_the_hold():
    h = drop_jump(40)
    h[34] = h[33] + 0.02  # a one-frame upward blip mid-fall: v[33] >= 0 for one frame only
    v = ev.central_velocity(h, FPS)
    assert v[33] >= 0 and v[34] < 0 or v[35] < 0
    assert ev.cp1_velocity(h, FPS).frame == 40


def test_app_port_finds_contact_on_image_coordinates():
    h = drop_jump(40)
    y_px = 1100 - h * 1000  # image y DOWN, 1000 px per metre
    assert ev.app_port(y_px, y_px, 1280).frame == 40


def test_failures_return_reason_codes():
    flat = np.full(100, 0.3)
    assert ev.cp1_velocity(flat, FPS) == ev.Event(None, ev.NO_DESCENT)
    assert ev.impact(np.full(100, np.nan), FPS) == ev.Event(None, ev.NO_DESCENT)
    falling = np.linspace(0.3, 0.0, 30)  # still falling when the clip ends
    assert ev.cp1_velocity(falling, FPS).reason == ev.NO_DESCENT
    assert ev.app_port(np.full(50, 900.0), np.full(50, 900.0), 1280).reason == ev.NO_IC


def test_kfmax_window_and_missing_data():
    flex = np.concatenate([np.linspace(10, 80, 30), np.linspace(80, 20, 30)])
    assert ev.kfmax(flex, 5, FPS).frame == 29
    window = round(PIPELINE.kfmax_window_ms / 1000 * FPS)
    assert ev.kfmax(flex, 0, FPS).frame == window  # still rising: last frame of the window
    gap = flex.copy()
    gap[5:40] = np.nan
    assert ev.kfmax(gap, 5, FPS).reason == ev.NO_KFMAX_IN_WINDOW


def test_dart_round_is_half_away_from_zero():
    assert ev._dart_round(2.5) == 3 and ev._dart_round(-2.5) == -3 and ev._dart_round(24.0) == 24


# ---------------------------------------------------------------- Dart golden vectors


def _golden():
    return json.loads(GOLDEN.read_text())


def test_golden_matches_current_dart_source():
    g = _golden()
    src = REPO_ROOT / g["dart_source"]
    assert hashlib.sha256(src.read_bytes()).hexdigest() == g["dart_source_sha256"], (
        "landing_events.dart changed: regenerate the golden vectors from the Dart code"
    )


@pytest.mark.parametrize("name", list(json.loads(GOLDEN.read_text())["cases"]))
def test_app_port_matches_dart_on_golden_vectors(name):
    g = _golden()
    c, h, fps = g["cases"][name], g["image_height"], g["fps"]

    def col(k):
        return np.array([np.nan if v is None else v for v in c["input"][k]]) * (
            h if k[0] in "ht" else 1
        )

    got = {}
    for side, heel, toe, knee in (("left", "hl", "tl", "kl"), ("right", "hr", "tr", "kr")):
        e = ev.app_port(col(heel), col(toe), h)
        if not e.ok:
            got = None
            break
        got[f"{side}_ic"] = e.frame
        got[f"{side}_kfmax"] = ev.app_port_kfmax(col(knee), e.frame, fps)
    assert got == c["dart_output"]
