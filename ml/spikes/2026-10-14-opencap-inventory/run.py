"""OpenCap inventory spike: writes data/manifests/opencap_*.csv, renders overlays, prints numbers.

    cd ml && .venv/bin/python spikes/2026-10-14-opencap-inventory/run.py

Renders go to renders/ next to this file (gitignored: frames show participants). They are
visual sanity checks of the APPROXIMATE projection only (good on the box, ~80 px off at landing
in Cam2); sync is checked without projection, from OpenCap's video keypoints (contact_offsets).
"""

from __future__ import annotations

from pathlib import Path

import cv2
import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.data import opencap as oc

HERE = Path(__file__).resolve().parent
RENDERS = HERE / "renders"
SCALE = 0.5
CROP = 160  # half-size (px) of the foot crop at full resolution

CHAINS = {
    "R": ("R_Shoulder", "R_HJC", "r_knee", "r_ankle", "r_toe"),
    "L": ("L_Shoulder", "L_HJC", "L_knee", "L_ankle", "L_toe"),
}
COLOURS = {"calc": (0, 0, 255), "toe": (0, 255, 0), "5meta": (255, 0, 0)}


def read_frame(path: Path, index: int) -> np.ndarray:
    """Decode sequentially (avoids imprecise seeking in mpeg4 .avi) until the frame whose
    pts is `index`. Not the index-th decoded frame: pts 1..k are absent in most videos."""
    cap = cv2.VideoCapture(str(path))
    fps = cap.get(cv2.CAP_PROP_FPS)
    try:
        while True:
            ok, img = cap.read()
            if not ok:
                raise IndexError(f"{path}: no frame with pts {index}")
            pts = round(cap.get(cv2.CAP_PROP_POS_MSEC) * fps / 1000)
            if pts == index:
                return img
            if pts > index:
                raise IndexError(f"{path}: pts {index} is missing from the container")
    finally:
        cap.release()


def draw(img: np.ndarray, uv: np.ndarray, names: tuple[str, ...]) -> np.ndarray:
    out = img.copy()
    for (u, v), n in zip(uv, names, strict=True):
        if not np.isfinite([u, v]).all():
            continue
        colour = next((c for k, c in COLOURS.items() if n.endswith(k)), (0, 255, 255))
        r = 6 if colour != (0, 255, 255) else 3
        cv2.circle(out, (round(u), round(v)), r, colour, -1)
    return out


def checks(uv: np.ndarray, names: tuple[str, ...], hw: tuple[int, int]) -> tuple[float, bool]:
    h, w = hw
    ok = np.isfinite(uv).all(axis=1)
    inside = float(
        np.mean(ok & (uv[:, 0] >= 0) & (uv[:, 0] < w) & (uv[:, 1] >= 0) & (uv[:, 1] < h))
    )
    order = all(
        np.all(np.diff([uv[names.index(m), 1] for m in chain]) > 0) for chain in CHAINS.values()
    )
    return inside, order


def render_event(sdir, tid, t, label, trc, position, cams, angles, foot_crop) -> list[dict]:
    """One montage (5 cams) at time t; optional foot-crop row. Returns per-camera checks."""
    rows, tiles, crops = [], [], []
    fr = trc.frame_at(t)
    for c, cam in cams.items():
        vpath = oc.synced_video(sdir, c, tid)
        fps = oc.ffprobe_video(vpath)["fps"]
        vi = round(t * fps)
        uv = oc.project_trc(trc.xyz[fr], position, cam)
        inside, order = checks(uv, trc.names, cam.image_hw)
        rows.append(
            {
                "subject": sdir.name,
                "trial": tid,
                "event": label,
                "camera": c,
                "t_s": t,
                "video_frame": vi,
                "inside": inside,
                "order_ok": order,
            }
        )
        img = draw(read_frame(vpath, vi), uv, trc.names)
        txt = f"{c} {angles.get(c, float('nan')):.0f}deg  f{vi}"
        cv2.putText(img, txt, (20, 60), cv2.FONT_HERSHEY_SIMPLEX, 1.6, (255, 255, 255), 4)
        tiles.append(cv2.resize(img, None, fx=SCALE, fy=SCALE))
        if foot_crop:
            feet = uv[[trc.names.index(m) for m in oc.FOOT["R"] + oc.FOOT["L"]]]
            cu, cv_ = np.nanmean(feet, axis=0).round().astype(int)
            pad = cv2.copyMakeBorder(img, CROP, CROP, CROP, CROP, cv2.BORDER_CONSTANT)
            crop = pad[cv_ : cv_ + 2 * CROP, cu : cu + 2 * CROP]
            crops.append(cv2.resize(crop, (tiles[-1].shape[1], tiles[-1].shape[1])))
    sheet = np.hstack(tiles)
    if crops:
        sheet = np.vstack([sheet, np.hstack(crops)])
    RENDERS.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(RENDERS / f"{sdir.name}_{tid}_{label}.jpg"), sheet)
    return rows


def main() -> None:
    inv = oc.build_inventory()
    trials, videos, cameras, contacts = (
        inv[k] for k in ("trials", "videos", "cameras", "contacts")
    )

    check_rows = []
    for sdir in oc.subject_dirs():
        if not oc.session_dir(sdir).is_dir():
            continue
        position = oc.read_position_m(sdir)
        cams = {
            c: oc.load_camera(oc.session_dir(sdir) / c / "cameraIntrinsicsExtrinsics.pickle")
            for c in oc.camera_names(sdir)
        }
        tids = oc.dj_trials(sdir)
        # B6: subject 2 all trials, every other subject its first trial.
        for i, tid in enumerate(tids if sdir.name == "subject2" else tids[:1]):
            trc = oc.read_trc(sdir / "MarkerData" / "Mocap" / f"{tid}.trc")
            con = contacts[(contacts.subject == sdir.name) & (contacts.trial == tid)].iloc[0]
            t_ic = float(np.nanmin([con.ic_time_R, con.ic_time_L]))
            v = videos[(videos.subject_id == sdir.name) & (videos.trial_id == tid)]
            angles = dict(zip(v.camera, v.angle_deg, strict=True))
            events = [("IC", t_ic, True)]
            if i == 0:  # B4: frame 0 for every subject
                events.insert(0, ("frame0", 0.0, False))
            if sdir.name == "subject2" and tid == tids[0]:  # B4: KFmax for subject 2 / first DJ
                tr = trials[(trials.subject_id == sdir.name) & (trials.trial_id == tid)].iloc[0]
                events.append(
                    ("KFmax", float(np.nanmax([tr.kfmax_time_R, tr.kfmax_time_L])), False)
                )
            for label, t, crop in events:
                check_rows += render_event(sdir, tid, t, label, trc, position, cams, angles, crop)
    checks_df = pd.DataFrame(check_rows)

    m = paths.MANIFESTS
    trials.to_csv(m / "opencap_trials.csv", index=False)
    videos.to_csv(m / "opencap_videos.csv", index=False)
    cameras.to_csv(m / "opencap_cameras.csv", index=False)
    contacts.to_csv(m / "opencap_contacts.csv", index=False)
    excl_path = m / "exclusions.csv"
    old = pd.read_csv(excl_path, dtype=str).fillna("")
    old = old[old.stage != oc.STAGE]
    pd.concat([old, inv["exclusions"]]).to_csv(excl_path, index=False)
    checks_df.to_csv(HERE / "projection_checks.csv", index=False)

    pd.set_option("display.width", 200)
    pd.set_option("display.max_rows", 500)
    print("== projection checks (failures only)")
    print(checks_df[(checks_df.inside < 1) | ~checks_df.order_ok].to_string() or "none")
    print("== counts")
    print(trials.groupby(["has_video", "variant"]).size())
    print(trials.drop_duplicates("subject_id").groupby(["has_video", "sex"]).size())
    print(videos[["fps", "width", "height", "codec", "rotation"]].value_counts())
    print(videos.n_frames.describe(), videos.duration_s.describe())
    print("== |IC offset| ms by variant")
    contacts["variant"] = contacts.trial.map(oc.variant)
    print(contacts.assign(a=contacts.ic_offset_ms.abs()).groupby("variant").a.describe())
    print("== camera angle summary across subjects")
    print(cameras.groupby("camera").angle_deg.describe())
    print(
        trials[
            ["subject_id", "trial_id", "ik_start_s", "ik_end_s", "ik_duplicate_rows"]
        ].to_string()
    )

    print("== sync per subject (ms, both feet; lags are relative to force-plate IC)")
    names = ("video_contact_lag", "marker_control_lag", "sync_residual")
    per = pd.concat(
        contacts[["subject", *(f"{n}_{s}_ms" for n in names)]].set_axis(["subject", *names], axis=1)
        for s in ("R", "L")
    )
    print(per.groupby("subject", sort=False).agg(["median", "min", "max"]).round(1).to_string())
    print("all:", per.drop(columns="subject").describe().round(1).to_string())
    print("sync_ok trials:", int(contacts.sync_ok.sum()), "of", len(contacts))

    print("== detector error vs force-plate IC (ms, both feet, HRNet keypoints)")
    frame = 1000.0 / oc.VIDEO_FPS
    for name in names[:2]:
        e = per[name].astype(float).dropna()
        print(
            f"{name}: n {len(e)}  median {e.median():.1f}  mean {e.mean():.1f}"
            f"  IQR [{e.quantile(0.25):.1f}, {e.quantile(0.75):.1f}]"
            f"  within 1 frame {100 * (e.abs() <= frame).mean():.0f}%"
            f"  within 2 frames {100 * (e.abs() <= 2 * frame).mean():.0f}%"
        )

    print("== other keypoint sources (median [IQR] ms)")
    for src in ("HRNet/5-cameras", "OpenPose_default/5-cameras", "OpenPose_highAccuracy/5-cameras"):
        rows = []
        for sdir in oc.subject_dirs():
            for tid in oc.dj_trials(sdir):
                forces, _ = oc.read_mot(sdir / "ForceData" / f"{tid}_forces.mot")
                rows.append(oc.contact_offsets(sdir, tid, forces, src))
        d = pd.DataFrame(rows)
        lag = pd.concat([d.video_contact_lag_R_ms, d.video_contact_lag_L_ms]).astype(float)
        res = pd.concat([d.sync_residual_R_ms, d.sync_residual_L_ms]).astype(float)
        print(
            f"{src}: video lag {lag.median():.1f} [{lag.quantile(0.25):.1f}, "
            f"{lag.quantile(0.75):.1f}]  residual {res.median():.1f} "
            f"[{res.quantile(0.25):.1f}, {res.quantile(0.75):.1f}]"
            f"  sync_ok {int(d.sync_ok.sum())}/{len(d)}"
        )


if __name__ == "__main__":
    main()
