"""Regenerate ml/tests/data/pipeline_golden/*.json: the Python pipeline's output after EVERY
stage, for the Dart port in app/lib/pipeline/ (D-007, D-021).

    cd ml && .venv/bin/python tests/data/make_pipeline_golden.py

Direction: Python is the oracle (the frozen code model v1/v1b was trained on); Dart must
reproduce it (app/test/pipeline/golden_test.dart). The opposite of make_app_less_golden.py.

Files:
- filter.json    Butterworth design (b, a, zi, design cutoff) at several fps, and
                 lowpass_filtfilt on random / step / ramp signals of lengths just above padlen.
- spline.json    scipy CubicSpline (not-a-knot) as preprocess.fill_gaps calls it: n = 2, 3, 4
                 and more knots, uneven spacing, several columns.
- geometry.json  geometry functions on hand-made frames: NaN propagation, and one degenerate
                 frame in a series raising DegenerateGeometryError for the whole series.
- <case>.json    synthetic drop-jump trials (frontal + lateral camera) in the browser's pose
                 JSON format, through browser.raw_from_browser -> preprocess (per-view gate)
                 -> sources -> events -> from_blazepose -> less_rules -> feature_row, both views.

Synthetic landmarks are float32 values (the browser's PoseRun holds Float32List), seeded from
GLOBAL_SEED. JSON has no NaN: NaN is the string "NaN", None / MISSING is null.

The `sha256` block lists every file the outputs depend on; tests/test_pipeline_golden.py fails
when one changes, so a stale golden can't pass silently.
"""

from __future__ import annotations

import gzip
import hashlib
import json
import math
from pathlib import Path

import numpy as np
import pandas as pd
import scipy
from scipy import signal
from scipy.interpolate import CubicSpline

from aclscreen.config import PIPELINE
from aclscreen.errors import DegenerateGeometryError
from aclscreen.events import detect as ev
from aclscreen.features import matrix as fm
from aclscreen.kinematics import filtering as flt
from aclscreen.kinematics import geometry as g
from aclscreen.kinematics import normalise as nm
from aclscreen.kinematics import sources as src
from aclscreen.labels import less_rules as lr
from aclscreen.labels.kinematics import SIDES, from_blazepose
from aclscreen.pose import browser as br
from aclscreen.pose import extraction as ex
from aclscreen.pose import preprocess as pp

ML = Path(__file__).resolve().parents[2]
REPO = ML.parent
OUT = ML / "tests" / "data" / "pipeline_golden"
DEPENDS = [
    "ml/src/aclscreen/config.py",
    "ml/src/aclscreen/errors.py",
    "ml/src/aclscreen/kinematics/filtering.py",
    "ml/src/aclscreen/pose/extraction.py",
    "ml/src/aclscreen/pose/browser.py",
    "ml/src/aclscreen/pose/preprocess.py",
    "ml/src/aclscreen/kinematics/geometry.py",
    "ml/src/aclscreen/kinematics/sources.py",
    "ml/src/aclscreen/kinematics/normalise.py",
    "ml/src/aclscreen/events/detect.py",
    "ml/src/aclscreen/labels/kinematics.py",
    "ml/src/aclscreen/labels/less_rules.py",
    "ml/src/aclscreen/features/matrix.py",
    "shared/pipeline_config.json",
    "shared/less_rules.json",
    "ml/tests/data/make_pipeline_golden.py",
]
# Landmarks any stage reads: shoulders, hips, knees, ankles, heels, foot index. Coordinates
# of the others are filtered too but never used, so the goldens store these only.
USED = (11, 12, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32)
COORD_COLS = ex.coordinate_columns()
USED_COLS = [
    *(ex.lm_col(i, f) for i in USED for f in ("x", "y")),  # image z is read by no stage
    *(ex.wlm_col(i, f) for i in USED for f in ex.XYZ),
]


def sha(rel: str) -> str:
    return hashlib.sha256((REPO / rel).read_bytes()).hexdigest()


def enc(x):
    """JSON-safe: NaN -> "NaN", None stays null, numpy scalars / arrays -> Python."""
    if isinstance(x, dict):
        return {str(k): enc(v) for k, v in x.items()}
    if isinstance(x, list | tuple):
        return [enc(v) for v in x]
    if isinstance(x, np.ndarray):
        return enc(x.tolist())
    if isinstance(x, np.bool_ | bool):
        return bool(x)
    if isinstance(x, np.integer):
        return int(x)
    if isinstance(x, float | np.floating):
        x = float(x)
        if math.isnan(x):
            return "NaN"
        if math.isinf(x):
            raise ValueError("infinite value in a golden")
        return x
    return x


def write(name: str, body: dict) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    doc = {
        "$comment": f"Python pipeline golden ({name}); regenerate with "
        'ml/tests/data/make_pipeline_golden.py. NaN = "NaN", None/MISSING = null.',
        "numpy": np.__version__,
        "scipy": scipy.__version__,
        **body,
    }
    # gzip (mtime 0, so reruns are byte-identical): as plain JSON the float reprs are MBs.
    data = (json.dumps(enc(doc), separators=(",", ":")) + "\n").encode()
    (OUT / f"{name}.json.gz").write_bytes(gzip.compress(data, mtime=0))


# ---------------------------------------------------------------- a) filter


def filter_golden(rng) -> dict:
    designs = []
    for fs in (30.0, 50.0, 59.94, 60.0, 100.0, 120.0):
        b, a = flt.butterworth_coefficients(fs)
        designs.append(
            {
                "fs": fs,
                "design_cutoff_hz": PIPELINE.butterworth_design_cutoff_hz_at(fs),
                "b": b,
                "a": a,
                "zi": signal.lfilter_zi(b, a),
            }
        )
    signals = []
    for fs in (30.0, 60.0, 100.0):
        for n in (10, 11, 12, 20, 27, 100):
            t = np.arange(n, dtype=float)
            for kind, x in (
                ("random", rng.normal(size=n)),
                ("step", np.where(t < n / 2, 0.2, 0.8)),
                ("ramp", 0.01 * t + 0.3),
            ):
                signals.append({"fs": fs, "kind": kind, "x": x, "y": flt.lowpass_filtfilt(x, fs)})
    too_short = []
    for n in (1, 9):
        try:
            flt.lowpass_filtfilt(np.zeros(n), 60.0)
        except ValueError:
            too_short.append(n)
    assert too_short == [1, 9]
    return {
        "padlen": PIPELINE.butterworth_padlen,
        "correction_factor": PIPELINE.butterworth_correction_factor,
        "designs": designs,
        "signals": signals,
        "too_short_raises": too_short,
    }


def spline_golden(rng) -> dict:
    cases = []
    for knots in (
        [0.0, 3.0],
        [0.0, 1.0, 5.0],
        [0.0, 1.0, 2.0, 6.0],
        [0.0, 1.0, 2.0, 3.0, 7.0, 8.0, 9.0],
        [*range(0, 20), *range(24, 40), *range(45, 60)],
    ):
        x = np.asarray(knots, float)
        y = rng.normal(size=(len(x), 3))
        s = CubicSpline(x, y, axis=0, bc_type="not-a-knot", extrapolate=False)
        t = np.setdiff1d(np.arange(x[0], x[-1] + 1), x)
        t = np.concatenate([t, [x[0], x[-1]]])  # the end knots too
        cases.append({"x": x, "y": y, "t": t, "values": s(t)})
    return {"cases": cases}


# ---------------------------------------------------------------- c) geometry

# name -> (function, number of point arguments, extra arguments)
GEOMETRY_FNS = {
    "joint_angle": (g.joint_angle, 3, None),
    "knee_flexion": (g.knee_flexion, 3, None),
    "hip_flexion": (g.hip_flexion, 3, None),
    "signed_angle_from": (g.signed_angle_from, 1, "axes"),
    "trunk_flexion": (g.trunk_flexion, 2, "axes"),
    "foot_angle": (g.foot_angle, 2, "axes"),
    "frontal_coords": (g.frontal_coords, 1, "axes"),
    "fppa": (g.fppa, 3, "side"),
    "kasr": (g.kasr, 4, None),
    "stance_width": (g.stance_width, 4, None),
    "knee_medial_offset": (g.knee_medial_offset, 5, "side"),
    "lateral_trunk_lean": (g.lateral_trunk_lean, 2, None),
    "foot_rotation": (g.foot_rotation, 2, "rot"),
}


def geometry_axes(dim: int) -> dict:
    """The axes the golden passes (Dart reads the same from here)."""
    if dim == 3:
        return {"up": [0.0, -1.0, 0.0], "forward": [0.0, 0.0, -1.0], "right": [-1.0, 0.0, 0.0]}
    return {"up": [0.0, -1.0], "forward": [1.0, 0.0], "right": [-1.0, 0.0]}


def _geometry_call(name: str, pts: list, dim: int):
    fn, _, extra = GEOMETRY_FNS[name]
    ax = {k: np.array(v) for k, v in geometry_axes(dim).items()}
    if extra is None:
        return fn(*pts)
    if extra == "side":
        return fn(*pts, "L")
    if extra == "axes":
        return fn(*pts, ax["up"], ax["forward"])
    return fn(*pts, ax["forward"], ax["right"], "R")


def _make_degenerate(name: str, pts: list) -> None:
    """Zero length (or zero denominator) at frame 1 only."""
    f = 1
    if name in ("joint_angle", "knee_flexion", "hip_flexion", "fppa"):
        pts[0][f] = pts[1][f]  # B -> A has zero length
    elif name in ("signed_angle_from", "frontal_coords"):
        pts[0][f] = 0.0
    elif name in ("trunk_flexion", "foot_angle", "lateral_trunk_lean", "foot_rotation"):
        pts[1][f] = pts[0][f]
    elif name in ("kasr", "stance_width"):
        pts[3][f, 0] = pts[2][f, 0]  # zero denominator
    elif name == "knee_medial_offset":
        pts[2][f, 1] = pts[0][f, 1]  # hip and foot at the same height


def geometry_golden(rng) -> dict:
    """Each function on 4-frame series: clean; one NaN frame (NaN there, no error); one
    degenerate frame (DegenerateGeometryError for the WHOLE series: numpy checks every frame)."""
    cases = []
    for name, (_, n_pts, extra) in GEOMETRY_FNS.items():
        if name == "foot_rotation":
            dims = (3,)
        elif extra == "axes" or name in ("joint_angle", "knee_flexion", "hip_flexion"):
            dims = (2, 3)
        else:
            dims = (2,)
        for dim in dims:
            for variant in ("clean", "nan_frame", "degenerate_frame"):
                pts = [rng.normal(size=(4, dim)) for _ in range(n_pts)]
                if variant == "nan_frame":
                    pts[0][2] = np.nan
                elif variant == "degenerate_frame":
                    _make_degenerate(name, pts)
                try:
                    out, err = _geometry_call(name, pts, dim), None
                except DegenerateGeometryError as e:
                    out, err = None, str(e)
                cases.append(
                    {
                        "fn": name,
                        "dim": dim,
                        "variant": variant,
                        "axes": geometry_axes(dim),
                        "pts": pts,
                        "out": out,
                        "error": err,
                    }
                )
    return {"cases": cases}


# ---------------------------------------------------------------- trials (synthetic)

FPS = 60.0
WIDTH, HEIGHT = 720, 1280
SCALE = 400.0  # px per metre
THIGH, SHANK, TRUNK = 0.45, 0.43, 0.50


def _kf(points, n):
    t, v = zip(*points, strict=True)
    return np.interp(np.arange(n), t, v)


def _drop_jump(n=80, t_drop=15, offsets=None, valgus=None, box=0.30, takeoff=58, flight=20):
    """Analytic drop jump in metres, anatomical axes: lat = + toward the participant's LEFT,
    up, fwd = facing direction. Box -> free fall -> landing flexion -> rebound -> second
    landing. offsets: per-side contact delay (frames); valgus: medial knee shift (m).
    Returns ({BlazePose index: (n, 3) array (lat, up, fwd)}, hip centre)."""
    offsets = offsets or {"L": 0, "R": 0}
    valgus = valgus or {"L": 0.03, "R": 0.03}
    t = np.arange(n, dtype=float)
    side_lat = {"L": 1.0, "R": -1.0}
    pts, hips = {}, {}
    for s in SIDES:
        o = offsets[s]
        tau = (t - t_drop - o) / FPS
        h = np.where(t < t_drop + o, box, box - 0.5 * 9.81 * tau**2)
        tc = int(np.argmax(h <= 0)) if (h <= 0).any() else n
        h = np.maximum(h, 0.0)
        tf = (t - takeoff - o) / FPS
        v0 = 9.81 * (flight / FPS) / 2
        hop = v0 * tf - 0.5 * 9.81 * tf**2
        h = np.where((t >= takeoff + o) & (hop > 0), hop, h)
        t2 = takeoff + o + flight
        knee = _kf(
            [(0, 8), (t_drop + o, 8), (t_drop + o + 6, 18), (tc, 22), (tc + 14, 85),
             (takeoff + o - 4, 55), (takeoff + o, 15), (takeoff + o + 10, 12), (t2, 25),
             (t2 + 12, 55), (max(n, t2 + 13), 50)],
            n,
        )  # fmt: skip
        thigh = _kf(
            [(0, 5), (tc, 20), (tc + 14, 60), (takeoff + o, 10), (t2, 15), (t2 + 12, 40),
             (max(n, t2 + 13), 35)],
            n,
        )  # fmt: skip
        val = _kf(
            [(0, 0), (tc, 0), (tc + 14, valgus[s]), (takeoff + o, 0), (max(n, takeoff + o + 1), 0)],
            n,
        )
        at, ak = np.radians(thigh), np.radians(knee)
        ankle_up = h + 0.08
        hip_up = ankle_up + THIGH * np.cos(at) + SHANK * np.cos(at - ak)
        knee_f = THIGH * np.sin(at)
        ankle_f = knee_f + SHANK * np.sin(at - ak)
        sl, ones = side_lat[s], np.ones(n)
        an = np.column_stack([sl * 0.12 * ones, ankle_up, ankle_f])
        toe_drop = np.where(h > 0, 0.03, 0.0)  # toe-first in the air, flat on the ground
        bp = src.BP
        pts[bp["hip"][s]] = hips[s] = np.column_stack([sl * 0.10 * ones, hip_up, 0 * ones])
        pts[bp["knee"][s]] = np.column_stack(
            [sl * (0.10 - val), hip_up - THIGH * np.cos(at), knee_f]
        )
        pts[bp["ankle"][s]] = an
        pts[bp["heel"][s]] = an + np.column_stack([0 * ones, -0.05 * ones, -0.06 * ones])
        pts[bp["foot_index"][s]] = an + np.column_stack(
            [sl * 0.04 * ones, -0.07 - toe_drop, 0.14 * ones]
        )
    hip_mid = (hips["L"] + hips["R"]) / 2
    lean = np.radians(
        _kf([(0, 5), (30, 15), (44, 40), (takeoff, 10), (max(n, takeoff + 1), 30)], n)
    )
    side_lean = np.radians(_kf([(0, 1), (44, 4), (max(n, 45), 2)], n))
    for s in SIDES:
        pts[src.BP["shoulder"][s]] = hip_mid + np.column_stack(
            [
                side_lat[s] * 0.19 + TRUNK * np.sin(side_lean),
                TRUNK * np.cos(lean),
                TRUNK * np.sin(lean),
            ]
        )
    return pts, hip_mid


def _camera(pts, hip_mid, cam: str, near: str):
    """Anatomical points -> normalised image (x, y, z) and world (x, y, z) per landmark.
    Image y is DOWN: v = 1000 - SCALE * up. Frontal: the participant faces the camera, so their
    LEFT is image +x. Lateral camera on the participant's right: forward = image +x (on their
    left: -x, mirrored). World (MediaPipe): x = image right, y DOWN, z = depth, hip-centred;
    for the frontal camera forward = -z."""
    img, wld = {}, {}
    for i, p in pts.items():
        lat, up, fwd = p[:, 0], p[:, 1], p[:, 2]
        dl, du, df = lat - hip_mid[:, 0], up - hip_mid[:, 1], fwd - hip_mid[:, 2]
        if cam == "frontal":
            u, z = 360 + SCALE * lat, 0 * lat  # image z is read by no stage
            w = np.column_stack([dl, -du, -df])
        else:
            sign = 1.0 if near == "right" else -1.0
            u, z = 360 + sign * (SCALE * fwd - 60), 0 * lat
            w = np.column_stack([sign * df, -du, sign * dl])
        img[i] = np.column_stack([u / WIDTH, (1000 - SCALE * up) / HEIGHT, z])
        wld[i] = w
    return img, wld


def _visibility(cam: str, near: str) -> dict:
    vis = dict.fromkeys(USED, 0.9375)  # values exact in float32 keep the JSON short
    if cam == "frontal":
        vis[29] = vis[30] = 0.25  # heels are behind the foot from the front (not gated, D-009)
    else:
        far = "L" if near == "right" else "R"
        for k in ("heel", "foot_index"):
            vis[src.BP[k][far]] = 0.375
    return vis


def browser_json(img, wld, vis, n, drop=(), undetected=(), low=None) -> dict:
    """The browser's pose result (app/tool/pose_parity.mjs format) for frames 0..n-1 minus
    `drop` (pts the container doesn't have). Values are float32, as the browser's Float32List.
    `low`: {(frame, landmark): visibility} overrides."""
    low = low or {}
    frames = [f for f in range(n) if f not in drop]
    lm, wl, det = [], [], []
    for f in frames:
        d = f not in undetected
        det.append(d)
        for i in range(ex.N_LANDMARKS):
            if i in img:
                x, y, z = img[i][f]
                vv, w = low.get((f, i), vis[i]), list(wld[i][f])
            else:  # landmarks no stage reads: constant
                x = y = z = 0.5
                vv, w = 0.875, [0.0, 0.0, 0.0]
            lm += [x, y, z, vv, 1.0] if d else [None] * 5
            wl += w if d else [None] * 3
    return {
        "state": "done",
        "result": {
            "frames": frames,
            "timestampsMs": [ex.timestamp_ms(f, FPS) for f in frames],
            "detected": det,
            "landmarks": [None if v is None else float(np.float32(v)) for v in lm],
            "world": [None if v is None else float(np.float32(v)) for v in wl],
            "fps": FPS,
            "width": WIDTH,
            "height": HEIGHT,
            "delegate": "CPU",
        },
    }


def synthetic_cases(rng) -> dict:
    def trial(n=80, near="right", noise=0.0, f_kw=None, l_kw=None, mutate=None, **fig):
        pts, hip_mid = _drop_jump(n=n, **fig)
        if mutate:
            mutate(pts)
        out = {"n_frames": n, "near_side": near, "width": WIDTH, "height": HEIGHT, "fps": FPS}
        for cam, kw in (("frontal", f_kw), ("lateral", l_kw)):
            img, wld = _camera(pts, hip_mid, cam, near)
            if noise:
                img = {i: p + rng.normal(scale=noise, size=p.shape) for i, p in img.items()}
                wld = {i: p + rng.normal(scale=2.5 * noise, size=p.shape) for i, p in wld.items()}
            out[cam] = browser_json(img, wld, _visibility(cam, near), n, **(kw or {}))
        return out

    def coincident_knee_hip(pts):  # left knee exactly on the left hip, every frame
        pts[src.BP["knee"]["L"]] = pts[src.BP["hip"]["L"]].copy()

    def low(frames, landmarks, v=0.1875):
        return {(f, i): v for f in frames for i in landmarks}

    missing = (1, 2, 3, 4, 5)
    return {
        "clean_bilateral": trial(),
        "asymmetric": trial(offsets={"L": 3, "R": 0}, valgus={"L": 0.07, "R": 0.01}),
        "noisy": trial(noise=0.0015),
        "gap1": trial(noise=0.0015, f_kw={"low": low([50], [25])}),
        "gap3": trial(noise=0.0015, f_kw={"undetected": (40, 41, 42)}),
        "gap4": trial(noise=0.0015, f_kw={"low": low([36, 37, 38, 39], [27])}),
        "leading_missing_pts": trial(noise=0.0015, f_kw={"drop": missing}, l_kw={"drop": missing}),
        # Protocol-height drop (30 cm, D-032) in a short clip: IC = 15 (free fall 0.247 s),
        # KFmax = 29 by construction; 32 frames so the peak has a later, lower frame and is
        # not a truncation at the clip's end.
        "short_clip": trial(n=32, t_drop=0, box=0.30, takeoff=200),
        # A 10 cm step: below D-032's minimum drop, so no foot has a descent (NO_DESCENT).
        "low_step": trial(n=30, t_drop=0, box=0.1, takeoff=200),
        "degenerate": trial(mutate=coincident_knee_hip),
        "far_leg_missing": trial(
            noise=0.0015, l_kw={"low": low(range(80), [23, 25, 27, 29, 31], 0.125)}
        ),
        "near_left": trial(near="left", noise=0.0015, offsets={"L": 0, "R": 2}),
        # D-033 goldens; outputs stated in decisions/D-033 before generating.
        # The far (left) leg's knee and ankle below the frontal gate from the fall through
        # contact (frames 14-34): the frame-level gate loses every landmark, the gap is not
        # filled, so both feet's descents cross it: DESCENT_GAP, DESCENT_GAP -> NO_EVENTS.
        "far_leg_no_ic": trial(noise=0.0015, f_kw={"low": low(range(14, 35), [25, 27])}),
        # The left foot never leaves the box (its drop delayed past the clip), with 2 px-scale
        # jitter: NO_DESCENT. The right foot drops 30 cm from frame 15: IC 30. One foot, so
        # the app shows checklist only (D-033).
        "one_foot_on_box": trial(noise=0.0015, offsets={"L": 200, "R": 0}),
    }


# ---------------------------------------------------------------- stage dump (+ parity spike)


def dump_preprocessed(df: pd.DataFrame, gaps) -> dict:
    return {
        "gate_pass": df.gate_pass.to_numpy(),
        "filled": df.filled.to_numpy(),
        "gaps": [[gp.code, gp.start, gp.end] for gp in gaps],
        "coords": df[USED_COLS].to_numpy(),
    }


def dump_view(view, f_pv, l_pv, f_gaps, l_gaps, near, width, height, fps) -> dict:
    """One view: from_blazepose -> sources -> feature_row, DegenerateGeometryError caught where
    build_features.py catches it; then events, rules and inclusion (labels spike
    baseline_scores) for the stage-by-stage comparison."""
    try:
        k = from_blazepose(f_pv, l_pv, near, width, height, fps, view)
        a = (
            src.two_view(f_pv, l_pv, near, width, height, fps)
            if view == "two_view"
            else src.single_view(f_pv, width, height, fps)
        )
        row = fm.feature_row(k, a)
    except DegenerateGeometryError as e:
        return {"error": str(e)}
    events = {}
    for s in SIDES:
        h = src.ankle_height_image(f_pv, s, height)
        leg = src.leg_length_image(f_pv, s, width, height)
        d = ev.descent_window(h, fps, leg)
        imp = ev.impact(h, fps, leg)
        kf = ev.kfmax(a[f"knee_flexion_{s}"], imp.frame, fps) if imp.ok else None
        events[s] = {
            "descent": d if isinstance(d, str) else [d.start, d.midpoint, d.peak_down, d.end],
            "ic": imp.frame,
            "ic_reason": imp.reason,
            "kfmax": None if kf is None else kf.frame,
            "kfmax_reason": None if kf is None else kf.reason,
        }
    scores = lr.score(k)
    ic = {s: None if k.ic_time_s[s] is None else round(k.ic_time_s[s] * fps) for s in SIDES}
    kf = {s: None if k.kfmax_time_s[s] is None else round(k.kfmax_time_s[s] * fps) for s in SIDES}
    win = nm.landing_window(ic, kf)
    gaps = f_gaps + (l_gaps if view == "two_view" else [])
    skip = ("source", "view", "strike_index", "masked_items")
    kin = {f: getattr(k, f) for f in k.__dataclass_fields__ if f not in skip}
    return {
        "error": None,
        # knee_flexion_foreshortening_* is not ported: nothing downstream reads it (D-012).
        "angles": {n: v for n, v in a.series.items() if "foreshortening" not in n},
        "events": events,
        "kinematics": {
            **kin,
            "masked_items": sorted(k.masked_items),
            "contact_offset_ms": k.contact_offset_ms,
        },
        "scores": {str(n): v for n, v in scores.items()},
        "total": lr.total(scores),
        "n_measured": lr.n_measured(scores),
        "window": win if isinstance(win, str) else list(win),
        "inclusion": win if isinstance(win, str) else nm.inclusion(gaps, *win),
        "feature_row": [[c, row[c]] for c in fm.FEATURES],
    }


def dump_trial(t: dict) -> dict:
    """Every stage of one trial. t: {"frontal", "lateral" (browser JSON), "n_frames",
    "near_side", "width", "height", "fps"}, as synthetic_cases() builds it and the parity
    spike builds it from stored landmarks."""
    fps, w, h, near = t["fps"], t["width"], t["height"], t["near_side"]
    raw_f = br.raw_from_browser(t["frontal"], t["n_frames"])
    f_pv, f_gaps = pp.preprocess_raw(raw_f, fps, PIPELINE.gate_landmarks("frontal"))
    raw_l = br.raw_from_browser(t["lateral"], t["n_frames"])
    l_pv, l_gaps = pp.preprocess_raw(raw_l, fps, PIPELINE.gate_landmarks("lateral", near))
    return {
        "frontal": dump_preprocessed(f_pv, f_gaps),
        "lateral": dump_preprocessed(l_pv, l_gaps),
        "views": {
            v: dump_view(v, f_pv, l_pv, f_gaps, l_gaps, near, w, h, fps)
            for v in ("two_view", "single_view")
        },
    }


# ---------------------------------------------------------------- main


def main() -> None:
    rng = np.random.default_rng(PIPELINE.global_seed)
    hashes = {p: sha(p) for p in DEPENDS}
    write("filter", {"sha256": hashes, **filter_golden(rng)})
    write("spline", {"sha256": hashes, **spline_golden(rng)})
    write("geometry", {"sha256": hashes, **geometry_golden(rng)})
    cases = synthetic_cases(rng)
    for name, t in cases.items():
        write(name, {"sha256": hashes, "input": t, "stages": dump_trial(t)})
    (OUT / "cases.json").write_text(json.dumps(sorted(cases)) + "\n")
    print(f"goldens -> {OUT}")


if __name__ == "__main__":
    main()
