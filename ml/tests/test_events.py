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
LEG_M = 0.9  # hip-to-ankle length for the synthetic trajectories below (same units: m)


def leg(h) -> np.ndarray:
    """A constant leg length, one value per frame (D-032 reads it at the descent's start)."""
    return np.full(len(h), LEG_M)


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
    h = drop_jump(contact)
    assert ev.cp1_velocity(h, FPS, leg(h)).frame == contact


@pytest.mark.parametrize("contact", [40, 47])
def test_impact_finds_the_first_contact(contact):
    h = drop_jump(contact)
    assert ev.impact(h, FPS, leg(h)).frame == contact


def test_descent_window_excludes_the_rebound():
    h = drop_jump(40)
    d = ev.descent_window(h, FPS, leg(h))
    assert d.start == 0 and d.peak_down == 39 and d.end == 41  # v >= 0 from frame 41


def test_single_frame_crossing_is_rejected_by_the_hold():
    h = drop_jump(40)
    h[34] = h[33] + 0.02  # a one-frame upward blip mid-fall: v[33] >= 0 for one frame only
    v = ev.central_velocity(h, FPS)
    assert v[33] >= 0 and v[34] < 0 or v[35] < 0
    assert ev.cp1_velocity(h, FPS, leg(h)).frame == 40


def test_app_port_finds_contact_on_image_coordinates():
    h = drop_jump(40)
    y_px = 1100 - h * 1000  # image y DOWN, 1000 px per metre
    assert ev.app_port(y_px, y_px, 1280).frame == 40


def test_failures_return_reason_codes():
    flat = np.full(100, 0.3)
    assert ev.cp1_velocity(flat, FPS, leg(flat)) == ev.Event(None, ev.NO_DESCENT)
    nan = np.full(100, np.nan)
    assert ev.impact(nan, FPS, leg(nan)) == ev.Event(None, ev.NO_DESCENT)
    falling = np.linspace(0.3, 0.0, 30)  # still falling when the clip ends
    assert ev.cp1_velocity(falling, FPS, leg(falling)).reason == ev.NO_DESCENT
    assert ev.app_port(np.full(50, 900.0), np.full(50, 900.0), 1280).reason == ev.NO_IC


# ---------------------------------------------------------------- D-032: physical drop, no gap


def test_jitter_only_foot_on_the_box_has_no_ic():
    """A foot that never leaves the box: 2 mm jitter on a 0.9 m leg (~0.002 leg lengths)."""
    h = 0.30 + np.random.default_rng(0).normal(0, 0.002, 160)
    assert ev.impact(h, FPS, leg(h)) == ev.Event(None, ev.NO_DESCENT)
    assert ev.cp1_velocity(h, FPS, leg(h)).reason == ev.NO_DESCENT
    # The pinned D-010 rule (frozen reproductions) takes the jitter for a descent: the bug.
    assert ev.impact(h, FPS, rule="d010").ok


def test_descent_across_an_unfilled_gap_has_no_ic():
    """Landmarks missing from mid-fall to after contact (an unfilled gap, NaN): no IC."""
    h = drop_jump(40)
    h[30:46] = np.nan  # frames 30-45: the second half of the fall and the contact
    assert ev.impact(h, FPS, leg(h)) == ev.Event(None, ev.DESCENT_GAP)
    assert ev.cp1_velocity(h, FPS, leg(h)) == ev.Event(None, ev.DESCENT_GAP)
    assert ev.descent_window(h, FPS, leg(h)) == ev.DESCENT_GAP
    # D-010 bridged the gap: it accepted a descent window across the missing frames (on
    # noisy landmarks the impact search then found an IC on the box, 2026-10-19).
    assert isinstance(ev.descent_window(h, FPS, rule="d010"), ev.Descent)


def test_gap_after_the_descent_window_is_not_bridging():
    """A gap after the window ends (on the ground) leaves the IC alone."""
    h = drop_jump(40)
    h[50:56] = np.nan
    assert ev.impact(h, FPS, leg(h)).frame == 40


@pytest.mark.parametrize("contact", [40, 47])
def test_clean_drop_keeps_its_ic(contact):
    h = drop_jump(contact)
    for f in (ev.impact, ev.cp1_velocity):
        assert f(h, FPS, leg(h)).frame == f(h, FPS, rule="d010").frame == contact
    assert ev.descent_window(h, FPS, leg(h)) == ev.descent_window(h, FPS, rule="d010")


def test_minimum_drop_boundary():
    """Drop just above / just below MIN_DESCENT_DROP_LEG_FRACTION leg lengths."""
    need = PIPELINE.min_descent_drop_leg_fraction * LEG_M
    above, below = drop_jump(40, box_m=need * 1.03), drop_jump(40, box_m=need * 0.97)
    assert ev.impact(above, FPS, leg(above)).ok
    assert ev.impact(below, FPS, leg(below)) == ev.Event(None, ev.NO_DESCENT)


def test_d032_needs_the_leg_length():
    with pytest.raises(ValueError, match="leg"):
        ev.impact(drop_jump(40), FPS)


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
