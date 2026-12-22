"""OpenCap LabValidation inventory: file discovery, readers, camera geometry, force-plate IC.

Layout (verified 2026-10-14, see ml/spikes/2026-10-14-opencap-inventory/README.md):
    RAW/opencap/LabValidation_withVideos/subject{2..11}/
        sessionMetadata.yaml, MarkerData/Mocap/<trial>.trc, ForceData/<trial>_forces.mot,
        OpenSimData/Mocap/IK/<trial>.mot,
        VideoData/Session0/{mocapToVideoTransform.yaml, Cam{0..4}/cameraIntrinsicsExtrinsics.pickle,
                            Cam{0..4}/<trial>/<trial>_syncdWithMocap.avi}
Drop-jump trials are discovered by the "DJ" prefix on the .trc files, never listed.

Frames and conventions
- .trc: millimetres, OpenSim orientation: X anterior (lab), Y up, Z = X x Y. Laterality is
  the participant's anatomical side, from the marker prefix (r_ / L_ / R_ / r. / L.).
- Force .mot: vertical force is `<plate>_ground_force_vy` (N); the centre of pressure
  `_p{x,y,z}` is in METRES in the same frame as the .trc.
- Video board frame (checkerboard on the back wall, OpenCV camera extrinsics, mm):
      X_board = M @ (X_trc - 1000 * position_fromMocapOrigin_toVideoOrigin)
  M is the inverse of the rotation OpenCap applies for a back-wall board
  (opencap-core main.py: rotationAngles {'y': 90, 'z': 180}, applied in
  utilsDataman.TRCFile.rotate), so M = (Rz(180) Ry(90))^T, which is symmetric.
  `R_fromMocap_toVideo` in the same yaml is NOT used: the .trc files are already in
  OpenCap's OpenSim-oriented video frame and only offset by `position`. Applying that R
  (hypothesis H1) maps trc Y-up onto the camera depth axis and collapses the body
  onto one image row (spike README, B4). An upside-down board (rotation[1, 1] < 0,
  opencap-core utilsChecker.isCheckerboardUpsideDown) would need Ry(-90); none occurs in
  this dataset, and project_trc raises rather than guessing.
  This projection is APPROXIMATE: right on the box, ~80 px off at the landing spot in Cam2
  (default intrinsics; spike README). Use it only for viewing angles and sanity renders, never
  as a reference for 2D angles or for sync (decisions/D-008).
- Camera: x_cam = R @ X_board + t (OpenCV world->camera), pixels via cv2.projectPoints.
  Image y increases DOWNWARD. Frames are portrait 720 x 1280 with no rotation metadata;
  the pickle's imageSize is [h, w] = [1280, 720].
- Video time: frame i <-> t = i / fps, same t = 0 as the .trc (synced videos only), where i is
  the frame's container pts in frames, NEVER the sequential decode counter. Most synced videos
  have no packets at pts 1..k (`missing_leading_frames` in opencap_videos.csv), so the n-th
  decoded frame is pts n + k from the second frame on.
"""

from __future__ import annotations

import json
import logging
import pickle
import subprocess
from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np
import pandas as pd
import yaml
from numpy.typing import NDArray

from aclscreen import paths
from aclscreen.config import PIPELINE
from aclscreen.errors import DegenerateGeometryError
from aclscreen.kinematics.filtering import lowpass_filtfilt

log = logging.getLogger(__name__)

N_CAMERAS_EXPECTED = 5
UP = np.array([0.0, 1.0, 0.0])  # .trc vertical (Y up)
M_TRC_TO_BOARD = np.array([[0.0, 0.0, -1.0], [0.0, -1.0, 0.0], [-1.0, 0.0, 0.0]])
PELVIS = ("r.ASIS", "L.ASIS", "r.PSIS", "L.PSIS")
FOOT = {"R": ("r_calc", "r_toe", "r_5meta"), "L": ("L_calc", "L_toe", "L_5meta")}
PLATES = ("R", "L", "3")


def opencap_root() -> Path:
    return paths.RAW / "opencap" / "LabValidation_withVideos"


# ---------------------------------------------------------------- discovery


def subject_dirs(root: Path | None = None) -> list[Path]:
    root = root or opencap_root()
    dirs = [p for p in root.glob("subject*") if p.is_dir()]
    return sorted(dirs, key=lambda p: int(p.name.removeprefix("subject")))


def dj_trials(subject_dir: Path) -> list[str]:
    return sorted(p.stem for p in (subject_dir / "MarkerData" / "Mocap").glob("DJ*.trc"))


def variant(trial_id: str) -> str:
    return "asymmetric" if trial_id.startswith("DJAsym") else "bilateral"


def session_dir(subject_dir: Path) -> Path:
    return subject_dir / "VideoData" / "Session0"


def camera_names(subject_dir: Path) -> list[str]:
    return sorted(p.name for p in session_dir(subject_dir).glob("Cam*") if p.is_dir())


def synced_video(subject_dir: Path, cam: str, trial_id: str) -> Path:
    return session_dir(subject_dir) / cam / trial_id / f"{trial_id}_syncdWithMocap.avi"


def read_metadata(subject_dir: Path) -> dict:
    return yaml.safe_load((subject_dir / "sessionMetadata.yaml").read_text())


def read_position_m(subject_dir: Path) -> NDArray[np.float64]:
    t = yaml.safe_load((session_dir(subject_dir) / "mocapToVideoTransform.yaml").read_text())
    return np.asarray(t["position_fromMocapOrigin_toVideoOrigin"], dtype=float)


# ---------------------------------------------------------------- readers


@dataclass(frozen=True)
class Trc:
    names: tuple[str, ...]
    time: NDArray[np.float64]  # s
    xyz: NDArray[np.float64]  # (frames, markers, 3), mm
    rate_hz: float

    def marker(self, name: str) -> NDArray[np.float64]:
        return self.xyz[:, self.names.index(name)]

    def frame_at(self, t: float) -> int:
        return int(np.argmin(np.abs(self.time - t)))


def read_trc(path: Path) -> Trc:
    lines = path.read_text().splitlines()
    rate = float(lines[2].split("\t")[0])
    units = lines[2].split("\t")[4]
    if units != "mm":
        raise ValueError(f"{path}: expected mm, got {units!r}")
    names = tuple(n for n in lines[3].split("\t")[2:] if n.strip())
    body = [ln for ln in lines[5:] if ln.strip()]
    rows = [ln.split("\t") for ln in body]
    width = 2 + 3 * len(names)
    arr = np.array(
        [[float(v) if v.strip() else np.nan for v in (r + [""] * width)[:width]] for r in rows]
    )
    return Trc(names, arr[:, 1], arr[:, 2:].reshape(len(arr), len(names), 3), rate)


def read_mot(path: Path) -> tuple[pd.DataFrame, int]:
    """Read an OpenSim .mot/.sto. Returns (table, number of duplicate time rows dropped)."""
    lines = path.read_text().splitlines()
    end = next(i for i, ln in enumerate(lines) if ln.strip().lower() == "endheader")
    cols = lines[end + 1].split()
    data = np.array([[float(v) for v in ln.split()] for ln in lines[end + 2 :] if ln.strip()])
    df = pd.DataFrame(data, columns=cols)
    n0 = len(df)
    df = df.drop_duplicates("time").reset_index(drop=True)
    return df, n0 - len(df)


def rate_hz(time: NDArray[np.float64]) -> float:
    return float(1.0 / np.median(np.diff(time)))


def ffprobe_video(path: Path) -> dict:
    out = subprocess.run(
        [
            "ffprobe",
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-count_packets",
            "-show_entries",
            "stream=codec_name,width,height,r_frame_rate,nb_frames,nb_read_packets,duration"
            ":stream_side_data=rotation:stream_tags=rotate",
            "-of",
            "json",
            str(path),
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    s = json.loads(out.stdout)["streams"][0]
    num, den = (int(x) for x in s["r_frame_rate"].split("/"))
    rotation = next((sd.get("rotation") for sd in s.get("side_data_list", [])), None)
    rotation = rotation if rotation is not None else s.get("tags", {}).get("rotate", 0)
    return {
        "codec": s["codec_name"],
        "width": int(s["width"]),
        "height": int(s["height"]),
        "fps": num / den,
        "n_frames": int(s.get("nb_frames") or s["nb_read_packets"]),
        "duration_s": float(s["duration"]),
        "rotation": int(rotation),
    }


def packet_frame_indices(path: Path, fps: float) -> NDArray[np.int64]:
    """Frame index (pts converted to frames at `fps`) of every video packet, sorted.

    Frame-to-time mapping must use these, not a decode counter: the synced .avi files
    skip pts 1..k at the start (module docstring).
    """
    out = subprocess.run(
        [
            "ffprobe",
            "-v",
            "error",
            "-select_streams",
            "v:0",
            "-show_entries",
            "stream=time_base:packet=pts",
            "-of",
            "json",
            str(path),
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    d = json.loads(out.stdout)
    num, den = (int(x) for x in d["streams"][0]["time_base"].split("/"))
    pts = np.array([int(p["pts"]) for p in d["packets"]], dtype=np.int64)
    return np.sort(np.rint(pts * num / den * fps).astype(np.int64))


def missing_leading_frames(frames: NDArray[np.int64], n_frames: int) -> int:
    """k such that exactly frames 1..k are absent from 0..n_frames - 1.

    Raises ValueError for any other pattern (frame 0 missing, gaps later in the clip,
    duplicates, out-of-range indices): only the leading gap has been seen and checked.
    """
    frames = np.asarray(frames)
    if len(np.unique(frames)) != len(frames):
        raise ValueError("duplicate frame indices")
    if frames.min() < 0 or frames.max() >= n_frames:
        raise ValueError(f"frame indices outside 0..{n_frames - 1}")
    missing = sorted(set(range(n_frames)) - {int(f) for f in frames})
    if missing != list(range(1, len(missing) + 1)):
        raise ValueError(f"unexpected missing-frame pattern: {missing[:20]}")
    return len(missing)


# ---------------------------------------------------------------- cameras


class SafeUnpickler(pickle.Unpickler):
    """Allows only the numpy reconstructors a plain dict of arrays needs.

    Dicts, lists, strings and numbers are pickle opcodes, not globals, so no builtins
    are allowed. numpy 2 moved numpy.core to numpy._core; both spellings are accepted
    and resolved to the real module. Anything else (os.system, eval, ...) raises.
    """

    _ALLOWED = {
        ("numpy.core.multiarray", "_reconstruct"): ("numpy._core.multiarray", "_reconstruct"),
        ("numpy._core.multiarray", "_reconstruct"): ("numpy._core.multiarray", "_reconstruct"),
        ("numpy", "ndarray"): ("numpy", "ndarray"),
        ("numpy", "dtype"): ("numpy", "dtype"),
    }

    def find_class(self, module: str, name: str):
        target = self._ALLOWED.get((module, name))
        if target is None:
            raise pickle.UnpicklingError(f"Refusing to load global {module}.{name}")
        mod, attr = target
        return getattr(__import__(mod, fromlist=[attr]), attr)


@dataclass(frozen=True)
class Camera:
    K: NDArray[np.float64]
    dist: NDArray[np.float64]
    R: NDArray[np.float64]  # board -> camera
    t: NDArray[np.float64]  # mm, shape (3,)
    image_hw: tuple[int, int]

    def centre_board(self) -> NDArray[np.float64]:
        return -self.R.T @ self.t


def load_camera(path: Path) -> Camera:
    with path.open("rb") as f:
        d = SafeUnpickler(f).load()
    log.info("%s: %s", path, {k: np.shape(v) for k, v in d.items()})
    h, w = (int(v) for v in np.ravel(d["imageSize"]))
    return Camera(
        K=np.asarray(d["intrinsicMat"], float),
        dist=np.asarray(d["distortion"], float).ravel(),
        R=np.asarray(d["rotation"], float),
        t=np.asarray(d["translation"], float).ravel(),
        image_hw=(h, w),
    )


def trc_to_board(x_mm: NDArray, position_m: NDArray) -> NDArray[np.float64]:
    return (np.asarray(x_mm, float) - 1000.0 * position_m) @ M_TRC_TO_BOARD.T


def board_to_trc(x_mm: NDArray, position_m: NDArray) -> NDArray[np.float64]:
    # M is symmetric and orthogonal, so it is its own inverse.
    return np.asarray(x_mm, float) @ M_TRC_TO_BOARD.T + 1000.0 * position_m


def project(x_board_mm: NDArray, cam: Camera) -> NDArray[np.float64]:
    """Board-frame points (n, 3) mm -> pixels (n, 2), y down."""
    pts = np.asarray(x_board_mm, float).reshape(-1, 3)
    rvec, _ = cv2.Rodrigues(cam.R)
    uv, _ = cv2.projectPoints(pts, rvec, cam.t, cam.K, cam.dist)
    return uv.reshape(-1, 2)


def project_trc(x_mm: NDArray, position_m: NDArray, cam: Camera) -> NDArray[np.float64]:
    if cam.R[1, 1] < 0:
        raise NotImplementedError("Upside-down checkerboard (rotation[1,1] < 0): not in this data")
    return project(trc_to_board(x_mm, position_m), cam)


# ---------------------------------------------------------------- viewing angle


def _horizontal_unit(v: NDArray, what: str) -> NDArray[np.float64]:
    h = np.asarray(v, float) - np.dot(v, UP) * UP
    n = np.linalg.norm(h)
    if not n > 1e-9 * max(1.0, np.linalg.norm(v)):
        raise DegenerateGeometryError(f"{what} has no horizontal component")
    return h / n


def facing_direction(trc: Trc, t_end: float) -> NDArray[np.float64]:
    """Horizontal unit vector, mean ASIS minus mean PSIS over frames with time < t_end.

    Also checks laterality: r.ASIS must lie on the participant's right (facing x up).
    """
    sel = trc.time < t_end
    asis = (trc.marker("r.ASIS")[sel] + trc.marker("L.ASIS")[sel]) / 2
    psis = (trc.marker("r.PSIS")[sel] + trc.marker("L.PSIS")[sel]) / 2
    f = _horizontal_unit(np.nanmean(asis - psis, axis=0), "ASIS - PSIS")
    lr = np.nanmean(trc.marker("r.ASIS")[sel] - trc.marker("L.ASIS")[sel], axis=0)
    if np.dot(lr, np.cross(f, UP)) <= 0:
        raise ValueError("r.ASIS is not on the right of the facing direction: laterality broken")
    return f


def facing_yaw_sd_deg(trc: Trc, t_end: float) -> float:
    """SD of per-frame pelvis yaw (deg) over the same window: shows whether averaging holds."""
    sel = np.flatnonzero(trc.time < t_end)
    asis = (trc.marker("r.ASIS") + trc.marker("L.ASIS")) / 2
    psis = (trc.marker("r.PSIS") + trc.marker("L.PSIS")) / 2
    v = (asis - psis)[sel]
    yaw = np.degrees(np.unwrap(np.arctan2(v[:, 2], v[:, 0])))
    return float(np.nanstd(yaw))


def viewing_angle(facing: NDArray, participant: NDArray, camera: NDArray) -> tuple[float, str]:
    """Unfolded angle 0..180 deg between facing and participant->camera (horizontal),
    and the participant's side the camera is on ("left" / "right")."""
    f = _horizontal_unit(facing, "facing")
    v = _horizontal_unit(np.asarray(camera, float) - participant, "participant -> camera")
    angle = float(np.degrees(np.arccos(np.clip(np.dot(f, v), -1.0, 1.0))))
    side = "right" if np.dot(v, np.cross(f, UP)) > 0 else "left"
    return angle, side


def classify_view(angle_deg: float) -> str:
    """frontal / oblique / sagittal on the folded angle (0 = front or back, 90 = side).

    Bounds come from pipeline_config.json. A rear camera (angle > 90) gets the class of
    its folded angle; callers flag it separately because it mirrors L/R.
    """
    folded = min(angle_deg, 180.0 - angle_deg)
    if folded < PIPELINE.view_frontal_max_deg:
        return "frontal"
    if folded > PIPELINE.view_sagittal_min_deg:
        return "sagittal"
    return "oblique"


# ---------------------------------------------------------------- force plates


def force_ic(time: NDArray, fy: NDArray, threshold_n: float | None = None) -> float | None:
    """Time of the first sample with vertical force above the contact threshold."""
    thr = PIPELINE.force_contact_threshold_n if threshold_n is None else threshold_n
    above = np.flatnonzero(np.asarray(fy) > thr)
    return float(time[above[0]]) if above.size else None


def cop_at_peak_mm(forces: pd.DataFrame, plate: str) -> NDArray[np.float64]:
    """Centre of pressure (mm, trc frame) at the plate's peak vertical force."""
    i = int(np.argmax(forces[f"{plate}_ground_force_vy"].to_numpy()))
    return 1000.0 * forces.loc[i, [f"{plate}_ground_force_p{a}" for a in "xyz"]].to_numpy(float)


def foot_centre(trc: Trc, side: str, frame: int) -> NDArray[np.float64]:
    return np.mean([trc.marker(m)[frame] for m in FOOT[side]], axis=0)


def horizontal_distance(a: NDArray, b: NDArray) -> float:
    d = np.asarray(a, float) - b
    return float(np.linalg.norm(d - np.dot(d, UP) * UP))


def kfmax_time(ik: pd.DataFrame, side: str, t_ic: float | None) -> float | None:
    """Time of peak IK knee flexion within KFMAX_WINDOW_MS after IC (None if IK misses it)."""
    if t_ic is None:
        return None
    col = "knee_angle_r" if side == "R" else "knee_angle_l"
    win = (ik.time >= t_ic) & (ik.time <= t_ic + PIPELINE.kfmax_window_ms / 1000.0)
    if not win.any() or ik.time.iloc[0] > t_ic:
        return None
    return float(ik.time[win].iloc[int(np.argmax(ik[col][win].to_numpy()))])


# ---------------------------------------------------------------- sync (projection-free)

# OpenCap's own triangulated video keypoints, stored next to the mocap markers in the
# mocap time base and frame (MarkerData/Video/<source>/<trial>_videoAndMocap.trc).
KEYPOINT_SOURCE = "HRNet/5-cameras"
VIDEO_FPS = 60.0  # verified for all 270 synced videos (spike README); the sync tolerance is 1 frame
KEYPOINT_FOOT = {"R": ("RHeel", "RBigToe"), "L": ("LHeel", "LBigToe")}
MOCAP_FOOT = {"R": ("r_calc", "r_toe"), "L": ("L_calc", "L_toe")}


def keypoint_trc_path(subject_dir: Path, trial_id: str, source: str = KEYPOINT_SOURCE) -> Path:
    return subject_dir / "MarkerData" / "Video" / source / f"{trial_id}_videoAndMocap.trc"


def stance_end(time: NDArray, fy: NDArray, t_ic: float) -> float:
    """End of the first stance on a plate: first sample after IC at or below the contact
    threshold (take-off for the rebound jump), or the end of the record."""
    after = np.flatnonzero((time > t_ic) & (np.asarray(fy) <= PIPELINE.force_contact_threshold_n))
    return float(time[after[0]]) if after.size else float(time[-1])


def velocity_contact(time: NDArray, y_mm: NDArray, t_end: float) -> float | None:
    """Foot contact from vertical position alone: within [start, t_end], the first time
    after peak downward velocity at which vertical velocity reaches zero (linear
    interpolation between samples). Position is low-passed with the pipeline filter first.
    """
    sel = time <= t_end
    t = np.asarray(time)[sel]
    y = lowpass_filtfilt(np.asarray(y_mm)[sel], rate_hz(t))
    v = np.gradient(y, t)
    i_min = int(np.argmin(v))
    up = np.flatnonzero(v[i_min:] >= 0)
    if not up.size or up[0] == 0:
        return None
    j = i_min + int(up[0])
    return float(t[j - 1] + (0 - v[j - 1]) * (t[j] - t[j - 1]) / (v[j] - v[j - 1]))


def foot_contact(trc: Trc, names: tuple[str, ...], t_end: float) -> float | None:
    """Earliest velocity contact over a foot's points (heel or toe, whichever lands first)."""
    times = [velocity_contact(trc.time, trc.marker(n)[:, 1], t_end) for n in names]
    times = [x for x in times if x is not None]
    return min(times) if times else None


def contact_offsets(
    subject_dir: Path, trial_id: str, forces: pd.DataFrame, source: str = KEYPOINT_SOURCE
) -> dict:
    """Per foot (suffix _R / _L), all lags in ms, positive = later than the force plate:

    video_contact_lag    keypoint contact (heel / big toe from video) - force-plate IC
    marker_control_lag   same detector on mocap calc / toe markers - force-plate IC.
                         Markers share the plate's clock, so this is the detector's own lag.
    sync_residual        video_contact_lag - marker_control_lag: the part due to video vs
                         mocap timing (same trial, foot and detector).
    sync_ok (per trial)  |sync_residual| <= one video frame for both feet.
    Nothing is corrected with these numbers.
    """
    kp = read_trc(keypoint_trc_path(subject_dir, trial_id, source))
    ft = forces.time.to_numpy()
    out = {}
    for side in ("R", "L"):
        fy = forces[f"{side}_ground_force_vy"].to_numpy()
        t_ic = force_ic(ft, fy)
        t_kp = t_mk = None
        if t_ic is not None:
            t_end = stance_end(ft, fy, t_ic)
            t_kp = foot_contact(kp, KEYPOINT_FOOT[side], t_end)
            t_mk = foot_contact(kp, MOCAP_FOOT[side], t_end)
        video = None if t_kp is None else (t_kp - t_ic) * 1000
        control = None if t_mk is None else (t_mk - t_ic) * 1000
        out[f"video_contact_time_{side}"] = t_kp
        out[f"video_contact_lag_{side}_ms"] = video
        out[f"marker_control_lag_{side}_ms"] = control
        out[f"sync_residual_{side}_ms"] = (
            None if video is None or control is None else video - control
        )
    frame_ms = 1000.0 / VIDEO_FPS
    residuals = [out[f"sync_residual_{s}_ms"] for s in ("R", "L")]
    out["sync_ok"] = all(r is not None and abs(r) <= frame_ms for r in residuals)
    return out


# ---------------------------------------------------------------- inventory

STAGE = "opencap_inventory"


def _rel(p: Path) -> str:
    """Path relative to the data root, so manifests carry no machine-specific prefix."""
    return p.relative_to(paths.data_root()).as_posix()


def markerless_results(subject_dir: Path, trial_id: str, kind: str) -> list[str]:
    """OpenCap's own markerless outputs for a trial: 'algo/n-cameras' entries.

    kind = "ik" (OpenSimData/Video/<algo>/<n>-cameras/IK/<trial>.mot) or
    "trc" (MarkerData/Video/<algo>/<n>-cameras/<trial>_videoAndMocap.trc).
    """
    if kind == "ik":
        hits = (subject_dir / "OpenSimData" / "Video").glob(f"*/*-cameras/IK/{trial_id}.mot")
        return sorted(f"{h.parents[2].name}/{h.parents[1].name}" for h in hits)
    hits = (subject_dir / "MarkerData" / "Video").glob(f"*/*-cameras/{trial_id}_videoAndMocap.trc")
    return sorted(f"{h.parents[1].name}/{h.parent.name}" for h in hits)


def build_inventory(root: Path | None = None) -> dict[str, pd.DataFrame]:
    """Walk the dataset and return the trials, videos, cameras, contacts and exclusions tables."""
    trials, videos, contacts, excl = [], [], [], []
    win_s = PIPELINE.kfmax_window_ms / 1000.0
    for sdir in subject_dirs(root):
        sid = sdir.name
        meta = read_metadata(sdir)
        cams = camera_names(sdir) if session_dir(sdir).is_dir() else []
        has_video = bool(cams)
        if not has_video:
            readme = sdir / "VideoData" / "README.txt"
            detail = readme.read_text().strip() if readme.exists() else "no VideoData/Session0"
            excl.append((sid, "", "", STAGE, "NO_VIDEO_PUBLIC", detail))
        elif len(cams) != N_CAMERAS_EXPECTED:
            raise ValueError(f"{sid}: expected {N_CAMERAS_EXPECTED} cameras, found {cams}")
        position = read_position_m(sdir) if has_video else None
        cam_params = {
            c: load_camera(session_dir(sdir) / c / "cameraIntrinsicsExtrinsics.pickle")
            for c in cams
        }
        for tid in dj_trials(sdir):
            trc_path = sdir / "MarkerData" / "Mocap" / f"{tid}.trc"
            ik_path = sdir / "OpenSimData" / "Mocap" / "IK" / f"{tid}.mot"
            f_path = sdir / "ForceData" / f"{tid}_forces.mot"
            trc = read_trc(trc_path)
            ik, ik_dups = read_mot(ik_path)
            forces, _ = read_mot(f_path)
            ft = forces.time.to_numpy()
            ic = {p: force_ic(ft, forces[f"{p}_ground_force_vy"].to_numpy()) for p in PLATES}
            landed = [ic[p] for p in ("R", "L") if ic[p] is not None]
            if len(landed) < 2:
                excl.append(
                    (
                        sid,
                        tid,
                        "",
                        STAGE,
                        "NO_FORCE_CONTACT",
                        f"IC R={ic['R']} L={ic['L']} (plate 3 IC={ic['3']})",
                    )
                )
            t_ic = min(landed) if landed else None
            pre = {p: np.nan for p in ("R", "L")}
            if t_ic is not None:
                for p in pre:
                    fy_pre = forces[f"{p}_ground_force_vy"].to_numpy()[ft < t_ic]
                    pre[p] = float(np.abs(fy_pre).max(initial=0.0))
            # Plate mapping: each plate's CoP at its peak force must be nearer the same foot.
            dist = {}
            for p in ("R", "L"):
                if ic[p] is None:
                    continue
                fr = trc.frame_at(float(ft[np.argmax(forces[f"{p}_ground_force_vy"].to_numpy())]))
                cop = cop_at_peak_mm(forces, p)
                dist[p] = {s: horizontal_distance(foot_centre(trc, s, fr), cop) for s in ("R", "L")}
            mapping_ok = len(dist) == 2 and all(
                dist[p][p] < dist[p][o] for p, o in (("R", "L"), ("L", "R"))
            )
            kf = {s: kfmax_time(ik, s, ic[s]) for s in ("R", "L")}
            ik_start, ik_end = float(ik.time.iloc[0]), float(ik.time.iloc[-1])
            covers_ic = t_ic is not None and ik_start <= t_ic <= ik_end
            covers_kf = covers_ic and ik_end >= t_ic + win_s
            if t_ic is not None and not covers_ic:
                excl.append(
                    (
                        sid,
                        tid,
                        "",
                        STAGE,
                        "IK_WINDOW_MISSES_IC",
                        f"IK {ik_start:.2f}-{ik_end:.2f} s, IC {t_ic:.4f} s",
                    )
                )
            elif t_ic is not None and not covers_kf:
                excl.append(
                    (
                        sid,
                        tid,
                        "",
                        STAGE,
                        "IK_WINDOW_MISSES_KFMAX_WINDOW",
                        f"IK ends {ik_end:.2f} s < IC + {win_s:.1f} s = {t_ic + win_s:.2f} s",
                    )
                )
            trials.append(
                {
                    "subject_id": sid,
                    "sex": meta["sex"],
                    "height_m": meta["height_m"],
                    "mass_kg": meta["mass_kg"],
                    "iphone_models": ";".join(sorted(set(meta["iphoneModel"].values()))),
                    "opensim_model": meta["openSimModel"],
                    "trial_id": tid,
                    "variant": variant(tid),
                    "has_video": has_video,
                    "trc_path": _rel(trc_path),
                    "trc_rate_hz": trc.rate_hz,
                    "trc_frames": len(trc.time),
                    "trc_duration_s": round(float(trc.time[-1]), 4),
                    "ik_path": _rel(ik_path),
                    "ik_start_s": ik_start,
                    "ik_end_s": ik_end,
                    "ik_duplicate_rows": ik_dups,
                    "ik_covers_ic": covers_ic,
                    "ik_covers_kfmax_window": covers_kf,
                    "forces_path": _rel(f_path),
                    "forces_rate_hz": round(rate_hz(ft), 3),
                    "kfmax_time_R": kf["R"],
                    "kfmax_time_L": kf["L"],
                    "markerless_ik": ";".join(markerless_results(sdir, tid, "ik")),
                    "markerless_trc": ";".join(markerless_results(sdir, tid, "trc")),
                }
            )
            contacts.append(
                {
                    "subject": sid,
                    "trial": tid,
                    "ic_time_R": ic["R"],
                    "ic_time_L": ic["L"],
                    "ic_time_plate3": ic["3"],
                    "ic_offset_ms": (ic["L"] - ic["R"]) * 1000 if len(landed) == 2 else None,
                    "prelanding_max_fy_R_N": pre["R"],
                    "prelanding_max_fy_L_N": pre["L"],
                    "cop_to_rfoot_on_R_mm": dist.get("R", {}).get("R"),
                    "cop_to_lfoot_on_R_mm": dist.get("R", {}).get("L"),
                    "cop_to_lfoot_on_L_mm": dist.get("L", {}).get("L"),
                    "cop_to_rfoot_on_L_mm": dist.get("L", {}).get("R"),
                    "plate_mapping_ok": mapping_ok,
                    **contact_offsets(sdir, tid, forces),
                }
            )
            if not has_video:
                continue
            facing = facing_direction(trc, t_ic)
            yaw_sd = facing_yaw_sd_deg(trc, t_ic)
            pelvis = np.mean([trc.marker(m)[trc.frame_at(t_ic)] for m in PELVIS], axis=0)
            for c in cams:
                vpath = synced_video(sdir, c, tid)
                if not vpath.exists():
                    excl.append((sid, tid, c, STAGE, "NO_SYNCED_VIDEO", _rel(vpath.parent)))
                    continue
                centre = board_to_trc(cam_params[c].centre_board(), position)
                angle, side = viewing_angle(facing, pelvis, centre)
                videos.append(
                    {
                        "subject_id": sid,
                        "trial_id": tid,
                        "camera": c,
                        "video_path": _rel(vpath),
                        **(probe := ffprobe_video(vpath)),
                        "missing_leading_frames": missing_leading_frames(
                            packet_frame_indices(vpath, probe["fps"]), probe["n_frames"]
                        ),
                        "angle_deg": round(angle, 2),
                        "side": side,
                        "rear": angle > 90,
                        "view_class": classify_view(angle),
                        "facing_yaw_sd_deg": round(yaw_sd, 2),
                    }
                )
    vids = pd.DataFrame(videos)
    cam_rows = []
    for (sid, c), g in vids.groupby(["subject_id", "camera"], sort=False):
        med = float(g.angle_deg.median())
        cam_rows.append(
            {
                "subject": sid,
                "camera": c,
                "angle_deg": round(med, 1),
                "angle_min": g.angle_deg.min(),
                "angle_max": g.angle_deg.max(),
                "side": g.side.mode().iat[0],
                "side_consistent": g.side.nunique() == 1,
                "rear": med > 90,
                "class": classify_view(med),
            }
        )
    cameras = pd.DataFrame(cam_rows)
    cameras["folded_deg"] = np.minimum(cameras.angle_deg, 180 - cameras.angle_deg)
    # A camera on the participant's right sees the right knee; the left knee is the far,
    # occluded one (and vice versa).
    cameras["occluded_knee"] = cameras.side.map({"right": "L", "left": "R"})
    for _, g in cameras.groupby("subject", sort=False):
        cameras.loc[g.index, "best_frontal_cam"] = g.loc[g.angle_deg.idxmin(), "camera"]
        cameras.loc[g.index, "most_sagittal_cam"] = g.loc[g.folded_deg.idxmax(), "camera"]
    return {
        "trials": pd.DataFrame(trials),
        "videos": vids,
        "cameras": cameras,
        "contacts": pd.DataFrame(contacts),
        "exclusions": pd.DataFrame(
            excl, columns=["subject", "trial", "camera", "stage", "reason_code", "detail"]
        ),
    }
