"""Pose extraction (Stage A + raw output): video -> raw BlazePose landmarks per frame.

Model: MediaPipe Tasks PoseLandmarker, pose_landmarker_heavy.task, VIDEO running mode,
CPU delegate pinned. The browser app loads the same .task file through
@mediapipe/tasks-vision (D-003); the backends are not bit-identical, so parity is
guaranteed from stored landmarks onward, not for this raw output (D-007).

Frames and conventions
- Frame index = the frame's container pts in frames, never the decode counter: most
  OpenCap synced videos have no packets at pts 1..k (opencap_videos.csv
  `missing_leading_frames`). Every index 0..n_frames-1 gets a row; a missing pts has
  decoded=False, a decoded frame with no pose has detected=False; both carry NaNs.
- timestamp_ms = floor(frame * 1000 / fps + 0.5) (half-up, as Dart's round()); strictly
  increasing in frame.
- Normalised landmarks: x, y in [0, 1] of image width / height, image y DOWN; z is
  relative depth (hip-centred, same scale as x). Distances or angles in the image must
  use pixels (x * width, y * height): x and y have different scales on 720 x 1280.
- World landmarks: metres, hip-centred, model's own axes (y down).
- Laterality: MediaPipe's left/right indices (11 left shoulder, 12 right, 23/24 hips,
  25/26 knees, 27/28 ankles, 29/30 heels, 31/32 foot index; odd = left) are the
  participant's ANATOMICAL sides as labelled by the model. The model can swap them;
  the pose spike reports the swap rate on the frontal camera.
- Raw output only: no gating, filling or filtering here (aclscreen.pose.preprocess).
"""

from __future__ import annotations

import hashlib
import json
import math
import time
from dataclasses import dataclass
from pathlib import Path

import cv2
import mediapipe as mp
import numpy as np
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq
from mediapipe.tasks.python import BaseOptions, vision

from aclscreen.config import PIPELINE
from aclscreen.data.opencap import ffprobe_video, missing_leading_frames, packet_frame_indices
from aclscreen.paths import REPO_ROOT

MODEL_PATH = REPO_ROOT / "models" / "pose_landmarker_heavy.task"
N_LANDMARKS = 33
LANDMARK_FIELDS = ("x", "y", "z", "visibility", "presence")
XYZ = ("x", "y", "z")
WORLD_FIELDS = XYZ
RAW_SCHEMA_VERSION = "pose-raw 1"
META_KEY = b"aclscreen"


def lm_col(i: int, field: str) -> str:
    return f"lm{i:02d}_{field}"


def wlm_col(i: int, field: str) -> str:
    return f"wlm{i:02d}_{field}"


def raw_columns() -> list[str]:
    """Column order of every raw landmark parquet (schema version RAW_SCHEMA_VERSION)."""
    return [
        "frame",
        "timestamp_ms",
        "decoded",
        "detected",
        *(lm_col(i, f) for i in range(N_LANDMARKS) for f in LANDMARK_FIELDS),
        *(wlm_col(i, f) for i in range(N_LANDMARKS) for f in WORLD_FIELDS),
    ]


def coordinate_columns() -> list[str]:
    """The columns preprocessing gates, fills and filters (positions only)."""
    return [
        *(lm_col(i, f) for i in range(N_LANDMARKS) for f in XYZ),
        *(wlm_col(i, f) for i in range(N_LANDMARKS) for f in XYZ),
    ]


def visibility_columns() -> list[str]:
    return [lm_col(i, "visibility") for i in range(N_LANDMARKS)]


def round_half_up(x: float) -> int:
    return math.floor(x + 0.5)


def timestamp_ms(frame: int, fps: float) -> int:
    return round_half_up(frame * 1000.0 / fps)


def frame_of_time(t_s: float, fps: float) -> int:
    """Video frame nearest to time t_s (same t = 0 as the .trc for synced videos)."""
    return round_half_up(t_s * fps)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


# ---------------------------------------------------------------- Stage A


def assert_decodes_consistently(decoded_frames: list[int], packet_frames: np.ndarray) -> None:
    """Step 1, transcoding: a documented no-op unless this fails.

    Transcoding would only be needed if OpenCV could not decode the frames the container
    holds (the inventory found mpeg4, 720 x 1280, no rotation for all 270 videos).
    Re-encoding is lossy and changes what the pose model sees, so it is not done "just in
    case": instead every decoded frame's pts must equal the container's packet list. A
    mismatch stops the run so a person decides how to transcode.
    """
    if list(decoded_frames) != [int(f) for f in packet_frames]:
        raise RuntimeError(
            f"OpenCV decoded frames {decoded_frames[:12]}... but the container holds "
            f"{list(packet_frames[:12])}...: transcoding needed, decide explicitly."
        )


def assert_no_rotation(probe: dict) -> None:
    """Step 2, rotation: phone video can carry a rotation flag that some decoders apply
    and others ignore, which would silently swap image axes. None is present in this
    dataset; fail loudly rather than guess if one appears."""
    if probe["rotation"] != 0:
        raise RuntimeError(f"Video has rotation metadata {probe['rotation']}; handle explicitly.")


def assert_short_edge(probe: dict) -> None:
    """Step 3, size: the pipeline feeds frames with short edge TARGET_SHORT_EDGE_PX.
    These videos are already 720 px, so assert instead of resizing (a resize would be
    an extra resampling of every frame for no reason)."""
    short = min(probe["width"], probe["height"])
    if short != PIPELINE.target_short_edge_px:
        raise RuntimeError(
            f"Short edge {short} px != TARGET_SHORT_EDGE_PX {PIPELINE.target_short_edge_px}; "
            "resizing is not implemented."
        )


def native_fps(probe: dict) -> float:
    """Step 4, frame rate: keep the native rate (60 fps). Frames are never dropped or
    resampled: timing against force-plate IC and the filter's design cutoff both depend
    on the real rate."""
    fps = float(probe["fps"])
    if not fps > 0:
        raise RuntimeError(f"Invalid fps {fps}")
    return fps


# ---------------------------------------------------------------- extraction


@dataclass(frozen=True)
class Extraction:
    landmarks: pd.DataFrame  # raw_columns(), one row per frame index 0..n_frames-1
    meta: dict  # provenance, stored in the parquet's schema metadata
    infer_ms: np.ndarray  # wall time of each detect_for_video call (not in the parquet)


def new_landmarker(model_path: Path) -> vision.PoseLandmarker:
    """One instance per video: VIDEO mode carries tracking state between frames, so a
    reused instance would leak the previous video's pose into the next one."""
    opts = vision.PoseLandmarkerOptions(
        base_options=BaseOptions(
            model_asset_path=str(model_path), delegate=BaseOptions.Delegate.CPU
        ),
        running_mode=vision.RunningMode.VIDEO,
        num_poses=1,
    )
    return vision.PoseLandmarker.create_from_options(opts)


def extract_video(video_path: Path, model_path: Path = MODEL_PATH) -> Extraction:
    probe = ffprobe_video(video_path)
    assert_no_rotation(probe)
    assert_short_edge(probe)
    fps = native_fps(probe)
    n = probe["n_frames"]
    packets = packet_frame_indices(video_path, fps)
    k = missing_leading_frames(packets, n)

    rows = np.full((n, len(raw_columns())), np.nan)
    cols = {c: j for j, c in enumerate(raw_columns())}
    rows[:, cols["frame"]] = np.arange(n)
    rows[:, cols["timestamp_ms"]] = [timestamp_ms(i, fps) for i in range(n)]
    rows[:, cols["decoded"]] = 0
    rows[:, cols["detected"]] = 0
    decoded, infer_ms = [], []
    cap = cv2.VideoCapture(str(video_path))
    try:
        with new_landmarker(model_path) as lm:
            while True:
                ok, bgr = cap.read()
                if not ok:
                    break
                i = round_half_up(cap.get(cv2.CAP_PROP_POS_MSEC) * fps / 1000.0)
                decoded.append(i)
                image = mp.Image(
                    image_format=mp.ImageFormat.SRGB, data=cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
                )
                t0 = time.perf_counter()
                res = lm.detect_for_video(image, timestamp_ms(i, fps))
                infer_ms.append((time.perf_counter() - t0) * 1000.0)
                rows[i, cols["decoded"]] = 1
                if not res.pose_landmarks:
                    continue
                rows[i, cols["detected"]] = 1
                for j, p in enumerate(res.pose_landmarks[0]):
                    for f in LANDMARK_FIELDS:
                        rows[i, cols[lm_col(j, f)]] = getattr(p, f)
                for j, p in enumerate(res.pose_world_landmarks[0]):
                    for f in WORLD_FIELDS:
                        rows[i, cols[wlm_col(j, f)]] = getattr(p, f)
    finally:
        cap.release()
    assert_decodes_consistently(decoded, packets)

    df = pd.DataFrame(rows, columns=raw_columns())
    df = df.astype({"frame": "int64", "timestamp_ms": "int64", "decoded": bool, "detected": bool})
    meta = {
        "schema": RAW_SCHEMA_VERSION,
        "mediapipe_version": mp.__version__,
        "model_file": model_path.name,
        "model_sha256": sha256(model_path),
        "delegate": "CPU",
        "running_mode": "VIDEO",
        "fps": fps,
        "width": probe["width"],
        "height": probe["height"],
        "n_frames": n,
        "n_decoded": len(decoded),
        "missing_leading_frames": k,
    }
    return Extraction(df, meta, np.asarray(infer_ms))


# ---------------------------------------------------------------- selection and paths


def select_videos(videos: pd.DataFrame, cameras: pd.DataFrame) -> pd.DataFrame:
    """Frontal + most-lateral camera per trial, from opencap_videos.csv / opencap_cameras.csv.

    Cameras are chosen by the inventory's per-subject columns (best_frontal_cam,
    most_sagittal_cam), never by number: subject 8's rig is mirrored (D-005). Adds
    `role` ("frontal" | "lateral") and `near_side` (the participant side facing the
    lateral camera, from the `side` column; None for frontal).
    """
    cam = cameras.set_index(["subject", "camera"])
    pick = cameras.drop_duplicates("subject").set_index("subject")
    out = []
    for role, col in (("frontal", "best_frontal_cam"), ("lateral", "most_sagittal_cam")):
        sel = videos[videos.camera == videos.subject_id.map(pick[col])].copy()
        sel["role"] = role
        sel["near_side"] = (
            [cam.loc[(s, c), "side"] for s, c in zip(sel.subject_id, sel.camera, strict=True)]
            if role == "lateral"
            else None
        )
        out.append(sel)
    return pd.concat(out).sort_values(["subject_id", "trial_id", "role"]).reset_index(drop=True)


def landmark_path(
    root: Path, subject: str, trial: str, camera: str, filtered: bool, gate: str = "spec"
) -> Path:
    """INTERIM/landmarks/<subject>_<trial>_<cam>[_filtered|_filtered_perview].parquet

    gate "spec": the original single landmark set (T13a files, kept as that record).
    gate "per_view": D-009's per-view set, the primary gate from P3.
    """
    if gate not in ("spec", "per_view"):
        raise ValueError(f"gate must be 'spec' or 'per_view', got {gate!r}")
    suffix = ("_filtered_perview" if gate == "per_view" else "_filtered") if filtered else ""
    return root / "landmarks" / f"{subject}_{trial}_{camera}{suffix}.parquet"


# ---------------------------------------------------------------- parquet I/O


def write_parquet(df: pd.DataFrame, path: Path, meta: dict) -> None:
    """Write df with `meta` (JSON) in the schema metadata. No creation time is stored,
    so the same input gives a byte-comparable file."""
    table = pa.Table.from_pandas(df, preserve_index=False)
    table = table.replace_schema_metadata(
        {**(table.schema.metadata or {}), META_KEY: json.dumps(meta, sort_keys=True).encode()}
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    pq.write_table(table, path)


def read_meta(path: Path) -> dict:
    return json.loads(pq.read_schema(path).metadata[META_KEY])
