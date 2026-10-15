"""Browser pose output in the raw landmark schema (D-019, D-020).

The app's pose runtime (`@mediapipe/tasks-vision` 1.1.0 in a Web Worker, WebCodecs frames) is
run on the OpenCap clips by app/tool/pose_parity.mjs, which writes one JSON per clip:
{"state", "result": {"frames", "timestampsMs", "detected", "landmarks", "world", "fps",
"width", "height", "delegate", ...}, "browser", ...}. `landmarks` is frames x 33 x
(x, y, z, visibility, presence) and `world` frames x 33 x (x, y, z), row-major, with null where
the model found no pose.

`raw_from_browser` puts it, value for value, into extraction.raw_columns(): one row per frame
index 0..n_frames-1, decoded=False rows for pts the container doesn't have (OpenCap's 1..k),
NaN where no pose was found. Conventions are extraction.py's (normalised x, y with image y
down; MediaPipe's anatomical left/right indices; world metres, hip-centred), because the
browser runs the same model on the same frames with the same timestamps (D-019 b), which
this module checks.
"""

from __future__ import annotations

import math

import numpy as np
import pandas as pd

from aclscreen.data.opencap import missing_leading_frames
from aclscreen.pose import extraction as ex


def raw_from_browser(js: dict, n_frames: int) -> pd.DataFrame:
    """Browser result -> raw landmark frame (extraction.raw_columns(), rows 0..n_frames-1)."""
    if js.get("state") != "done":
        raise ValueError(f"browser run did not finish: {js.get('state')} {js.get('failure')}")
    r = js["result"]
    frames = np.asarray(r["frames"], int)
    fps = float(r["fps"])
    n = len(frames)
    if n == 0 or np.any(np.diff(frames) <= 0) or frames[0] < 0 or frames[-1] >= n_frames:
        raise ValueError(f"frame indices not strictly increasing within 0..{n_frames - 1}")
    want = [ex.timestamp_ms(int(f), fps) for f in frames]
    if list(r["timestampsMs"]) != want:
        raise ValueError("browser timestamps are not extraction.timestamp_ms(frame, fps)")

    def values(key: str, k: int) -> np.ndarray:
        v = np.array([math.nan if x is None else x for x in r[key]], float)
        if v.size != n * ex.N_LANDMARKS * k:
            raise ValueError(f"{key}: {v.size} values, expected {n} x {ex.N_LANDMARKS} x {k}")
        return v.reshape(n, ex.N_LANDMARKS, k)

    lm = values("landmarks", len(ex.LANDMARK_FIELDS))
    wl = values("world", len(ex.WORLD_FIELDS))
    cols = {c: j for j, c in enumerate(ex.raw_columns())}
    rows = np.full((n_frames, len(cols)), np.nan)
    rows[:, cols["frame"]] = np.arange(n_frames)
    rows[:, cols["timestamp_ms"]] = [ex.timestamp_ms(i, fps) for i in range(n_frames)]
    rows[:, cols["decoded"]] = 0
    rows[:, cols["detected"]] = 0
    rows[frames, cols["decoded"]] = 1
    detected = np.asarray(r["detected"], bool)
    rows[frames, cols["detected"]] = detected
    for i in range(ex.N_LANDMARKS):
        for j, f in enumerate(ex.LANDMARK_FIELDS):
            rows[frames, cols[ex.lm_col(i, f)]] = lm[:, i, j]
        for j, f in enumerate(ex.WORLD_FIELDS):
            rows[frames, cols[ex.wlm_col(i, f)]] = wl[:, i, j]
    # As extraction.py: a frame without a pose carries NaN, whatever the browser sent.
    rows[frames[~detected], 4:] = np.nan
    df = pd.DataFrame(rows, columns=ex.raw_columns())
    return df.astype({"frame": "int64", "timestamp_ms": "int64", "decoded": bool, "detected": bool})


def browser_meta(js: dict, n_frames: int, model_sha256: str) -> dict:
    """Provenance for the parquet's schema metadata (same keys as extraction.py, plus the
    browser and the source)."""
    r = js["result"]
    return {
        "schema": ex.RAW_SCHEMA_VERSION,
        "source": "browser",
        "browser": js.get("browser"),
        "model_file": ex.MODEL_PATH.name,
        "model_sha256": model_sha256,
        "delegate": r["delegate"],
        "running_mode": "VIDEO",
        "fps": float(r["fps"]),
        "width": int(r["width"]),
        "height": int(r["height"]),
        "n_frames": n_frames,
        "n_decoded": len(r["frames"]),
        "missing_leading_frames": missing_leading_frames(np.asarray(r["frames"]), n_frames),
    }
