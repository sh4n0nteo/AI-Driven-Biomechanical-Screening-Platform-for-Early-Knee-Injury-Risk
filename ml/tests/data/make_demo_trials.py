"""Regenerate app/assets/demo/<id>.json: the built-in demo trials' synthetic browser pose
results, which the app replays through its real pipeline (D-039).

    cd ml && .venv/bin/python tests/data/make_demo_trials.py

The drop jump, cameras, visibility and JSON format are make_pipeline_golden.py's; each trial
sets the parameters D-039 §3 lists. A trial's noise is seeded from GLOBAL_SEED and its index,
so every file is reproducible on its own.
"""

from __future__ import annotations

import json

import numpy as np
from make_pipeline_golden import (
    FPS,
    HEIGHT,
    REPO,
    WIDTH,
    _camera,
    _drop_jump,
    _visibility,
    browser_json,
    enc,
)

from aclscreen.config import PIPELINE

OUT = REPO / "app" / "assets" / "demo"
NOISE = 0.0015
STIFF = {"knee_ic": 10, "knee_peak": 60, "thigh_peak": 40, "lean_peak": 20}
SOFT = {"knee_ic": 35, "knee_peak": 100, "thigh_peak": 75}
# Frontal ankles and toes (BlazePose 27, 28, 31, 32) below the gate for frames 36-41.
FEET_LOW = {(f, i): 0.1875 for f in range(36, 42) for i in (27, 28, 31, 32)}

TRIALS = {
    "A": ({"near": "right"}, STIFF),
    "B": ({"near": None}, SOFT),
    "C": ({"near": "right", "frontal_low": FEET_LOW}, {}),
    "D": ({"near": "right"}, SOFT),
    "E": ({"near": "right"}, {"box": 0.1}),
}


def trial(index: int, near: str | None, figure: dict, frontal_low: dict | None = None) -> dict:
    rng = np.random.default_rng([PIPELINE.global_seed, index])
    n = 80
    pts, hip_mid = _drop_jump(n=n, **figure)
    out = {"n_frames": n, "near_side": near, "width": WIDTH, "height": HEIGHT, "fps": FPS}
    for cam in ("frontal",) if near is None else ("frontal", "lateral"):
        img, wld = _camera(pts, hip_mid, cam, near or "right")
        img = {i: p + rng.normal(scale=NOISE, size=p.shape) for i, p in img.items()}
        wld = {i: p + rng.normal(scale=2.5 * NOISE, size=p.shape) for i, p in wld.items()}
        low = frontal_low if cam == "frontal" else None
        out[cam] = browser_json(img, wld, _visibility(cam, near or "right"), n, low=low)
    return out


def document(name: str) -> dict:
    kw, figure = TRIALS[name]
    return enc(
        {
            "$comment": f"Synthetic demo trial {name} (D-039); regenerate with "
            'ml/tests/data/make_demo_trials.py. NaN = "NaN", missing = null.',
            **trial(list(TRIALS).index(name), figure=figure, **kw),
        }
    )


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name in TRIALS:
        path = OUT / f"{name}.json"
        path.write_text(json.dumps(document(name), separators=(",", ":")) + "\n")
        print(path, path.stat().st_size)


if __name__ == "__main__":
    main()
