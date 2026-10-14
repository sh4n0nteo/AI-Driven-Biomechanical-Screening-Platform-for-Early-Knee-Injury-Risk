"""Video <-> mocap clock check per trial (found during T13b, after the pre-registered run).

    cd ml && .venv/bin/python spikes/2026-10-14-kinematics-events/sync_check.py

Diagnostic only: nothing here is applied to any result. For each trial, the lag L (frames)
that best aligns a BlazePose trace (pts axis, frame i <-> i / 60 s) with a reference on
the mocap clock, searched over -30..+30 frames (reference sampled at (i - L) / fps):
- lag_vs_ik: BlazePose lateral near-knee flexion (pixels) vs IK knee_angle (mocap clock).
- lag_vs_keypoints: BlazePose frontal ankle height (-image y) vs OpenCap's own HRNet
  ankle keypoint height (videoAndMocap.trc, mocap clock; T12 showed its contact timing
  agrees with the plates, median residual +7 ms). Uses no mocap marker and no plate.
Also kp_t0 (first time of the keypoint .trc) and k (missing leading frames).
Writes sync_lag.csv.
"""

from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.data import opencap as oc
from aclscreen.kinematics import geometry as g
from aclscreen.kinematics import sources as src
from aclscreen.pose import extraction as ex

HERE = Path(__file__).resolve().parent
LAGS = range(-30, 31)


def best_lag(bp: np.ndarray, t_ref: np.ndarray, ref: np.ndarray, fps: float) -> tuple[int, float]:
    frames = np.arange(len(bp))
    best = (0, -np.inf)
    for lag in LAGS:
        r = np.interp((frames - lag) / fps, t_ref, ref, left=np.nan, right=np.nan)
        ok = np.isfinite(r) & np.isfinite(bp)
        if ok.sum() >= 30:
            rr = np.corrcoef(bp[ok], r[ok])[0, 1]
            if rr > best[1]:
                best = (lag, rr)
    return best


def main() -> None:
    vids = pd.read_csv(paths.MANIFESTS / "opencap_videos.csv")
    cams = pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv").drop_duplicates("subject")
    cams = cams.set_index("subject")
    trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv")
    rows = []
    for t in trials[trials.has_video].itertuples():
        s, tid = t.subject_id, t.trial_id
        v = vids[(vids.subject_id == s) & (vids.trial_id == tid) & (vids.camera == "Cam2")].iloc[0]
        fps, w, h = v.fps, v.width, v.height
        near = src.SIDE_WORD[cams.loc[s, "side"]]
        lat = pd.read_parquet(
            ex.landmark_path(
                paths.INTERIM, s, tid, cams.loc[s, "most_sagittal_cam"], True, gate="per_view"
            )
        )
        front = pd.read_parquet(
            ex.landmark_path(paths.INTERIM, s, tid, "Cam2", True, gate="per_view")
        )
        knee = g.knee_flexion(
            *(src.px(lat, src.BP[k][near], w, h) for k in ("hip", "knee", "ankle"))
        )
        ik, _ = oc.read_mot(paths.DATA_ROOT / t.ik_path)
        lag_ik, r_ik = best_lag(
            knee, ik.time.to_numpy(), ik[f"knee_angle_{near.lower()}"].to_numpy(), fps
        )
        kp = oc.read_trc(oc.keypoint_trc_path(oc.opencap_root() / s, tid))
        kp_best = max(
            (
                best_lag(-front[ex.lm_col(i, "y")].to_numpy(), kp.time, kp.marker(n)[:, 1], fps)
                for i, n in ((27, "LAnkle"), (28, "RAnkle"))
            ),
            key=lambda x: x[1],
        )
        rows.append(
            {
                "subject": s,
                "trial": tid,
                "variant": t.variant,
                "k": int(v.missing_leading_frames),
                "kp_t0_s": float(kp.time[0]),
                "lag_vs_ik": lag_ik,
                "r_ik": round(r_ik, 3),
                "lag_vs_keypoints": kp_best[0],
                "r_kp": round(kp_best[1], 3),
            }
        )
    d = pd.DataFrame(rows)
    d.to_csv(HERE / "sync_lag.csv", index=False)
    print(d.describe().round(2))
    print(
        "corr(lag_vs_ik, lag_vs_keypoints):",
        round(np.corrcoef(d.lag_vs_ik, d.lag_vs_keypoints)[0, 1], 3),
    )
    print("corr(lag_vs_ik, k):", round(np.corrcoef(d.lag_vs_ik, d.k)[0, 1], 3))
    print("corr(lag_vs_ik, kp_t0):", round(np.corrcoef(d.lag_vs_ik, d.kp_t0_s)[0, 1], 3))
    print(
        "difference of the two lags:",
        (d.lag_vs_ik - d.lag_vs_keypoints).describe().round(2).to_dict(),
    )


if __name__ == "__main__":
    main()
