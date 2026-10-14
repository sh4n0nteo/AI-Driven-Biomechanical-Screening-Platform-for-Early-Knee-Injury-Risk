"""D-011: estimate the per-trial video <-> mocap clock offset, then run the validation gate.

    cd ml && .venv/bin/python spikes/2026-10-14-kinematics-events/clock_offsets.py

Writes clock_offsets.csv (one row per trial), clock_offset_tracks.csv (32 tracks per trial)
and clock_offset_validation.json. Applies nothing: run.py --synced reads clock_offsets.csv
only if the validation gate passed.
"""

import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.data import opencap as oc
from aclscreen.data import opencap_sync as sy
from aclscreen.pose import extraction as ex

HERE = Path(__file__).resolve().parent
GATE_R, GATE_MEDIAN_DIFF = 0.90, 1.0  # D-011 validation gate (pre-registered)


def main() -> None:
    vids = pd.read_csv(paths.MANIFESTS / "opencap_videos.csv")
    cams = pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv").drop_duplicates("subject")
    cams = cams.set_index("subject")
    trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv")
    tracks, rows = [], []
    for t in trials[trials.has_video].itertuples():
        s, tid = t.subject_id, t.trial_id
        sdir = oc.opencap_root() / s
        kp = oc.read_trc(oc.keypoint_trc_path(sdir, tid))
        position = oc.read_position_m(sdir)
        lags = []
        for role, cam_name in (("frontal", "Cam2"), ("lateral", cams.loc[s, "most_sagittal_cam"])):
            v = vids[
                (vids.subject_id == s) & (vids.trial_id == tid) & (vids.camera == cam_name)
            ].iloc[0]
            cam = oc.load_camera(
                oc.session_dir(sdir) / cam_name / "cameraIntrinsicsExtrinsics.pickle"
            )
            filt = pd.read_parquet(
                ex.landmark_path(paths.INTERIM, s, tid, cam_name, True, gate="per_view")
            )

            def project(xyz, cam=cam, position=position):
                return oc.project_trc(xyz, position, cam)

            for tr in sy.camera_tracks(filt, kp, project, v.width, v.height, v.fps):
                tracks.append({"subject": s, "trial": tid, "camera": cam_name, "role": role, **tr})
                lags.append(tr["lag"])
        offset, iqr, status = sy.combine(lags)
        rows.append({"subject": s, "trial": tid, "variant": t.variant, "offset_frames": offset,
                     "iqr_frames": iqr, "status": status,
                     "n_tracks": int(np.isfinite(lags).sum())})  # fmt: skip
        print(f"{s} {tid}: offset {offset:+.2f} IQR {iqr:.2f} {status}")
    off = pd.DataFrame(rows)
    off.round(3).to_csv(HERE / "clock_offsets.csv", index=False)
    pd.DataFrame(tracks).round(3).to_csv(HERE / "clock_offset_tracks.csv", index=False)

    ik = pd.read_csv(HERE / "sync_lag.csv")[["subject", "trial", "lag_vs_ik"]]
    v = off.merge(ik, on=["subject", "trial"])
    usable = v[v.status != sy.OFFSET_UNRESOLVED]
    r = (
        float(np.corrcoef(usable.offset_frames, usable.lag_vs_ik)[0, 1])
        if len(usable) > 2
        else np.nan
    )
    diff = usable.offset_frames - usable.lag_vs_ik
    result = {
        "status_counts": off.status.value_counts().to_dict(),
        "n_usable": len(usable),
        "r_vs_ik": r,
        "median_diff_frames": float(diff.median()),
        "median_abs_diff_frames": float(diff.abs().median()),
        "diff_q10_q90": [float(diff.quantile(0.1)), float(diff.quantile(0.9))],
        "gate": {"r_min": GATE_R, "abs_median_diff_max": GATE_MEDIAN_DIFF},
        "gate_pass": bool(r >= GATE_R and abs(diff.median()) <= GATE_MEDIAN_DIFF),
    }
    (HERE / "clock_offset_validation.json").write_text(json.dumps(result, indent=1))
    print(json.dumps(result, indent=1))


if __name__ == "__main__":
    main()
