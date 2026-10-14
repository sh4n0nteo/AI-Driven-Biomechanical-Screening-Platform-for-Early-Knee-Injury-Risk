"""Subject 2, frontal camera: one short check (T13a follow-up). Run after run.py.

    cd ml && .venv/bin/python spikes/2026-10-14-pose-extraction/check_subject2.py

Knee/ankle visibility around force-plate IC per subject (Cam2), plus height, where the feet
and hips sit in the frame, apparent body size per metre of height, and Cam2's viewing angle.
Writes plots/subject2_frontal_check.png and subject2_frontal_check.csv. Fixes nothing.
"""

from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.pose import extraction as ex

HERE = Path(__file__).resolve().parent
REL = np.arange(-40, 61)
LANDMARKS = {25: "L knee", 26: "R knee", 27: "L ankle", 28: "R ankle"}

qc = pd.read_csv(HERE / "qc.csv")
trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv").drop_duplicates("subject_id")
cams = pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv")
height = trials.set_index("subject_id").height_m
cam2 = cams[cams.camera == "Cam2"].set_index("subject").angle_deg

curves: dict[tuple[str, int], list[np.ndarray]] = {}
rows = []
for v in qc[qc.role == "frontal"].itertuples():
    raw = pd.read_parquet(ex.landmark_path(paths.INTERIM, v.subject, v.trial, v.camera, False))
    ic = min(v.ic_frame_R, v.ic_frame_L)
    idx = ic + REL
    ok = (idx >= 0) & (idx < len(raw))
    for i in LANDMARKS:
        y = np.full(len(REL), np.nan)
        y[ok] = raw[ex.lm_col(i, "visibility")].to_numpy()[idx[ok]]
        curves.setdefault((v.subject, i), []).append(y)
    w = raw.iloc[v.window_lo : v.window_hi + 1]

    def col(lms, f, w=w):
        return w[[ex.lm_col(i, f) for i in lms]].to_numpy()

    rows.append(
        {
            "subject": v.subject,
            "foot_y_max": np.nanmax(col((29, 30, 31, 32), "y")),
            "hip_x": np.nanmedian(col((23, 24), "x")),
            "shoulder_to_heel_per_m": np.nanmedian(w[ex.lm_col(29, "y")] - w[ex.lm_col(11, "y")])
            / height[v.subject],
            "knee_ankle_vis_window_median": np.nanmedian(col(tuple(LANDMARKS), "visibility")),
        }
    )

summary = pd.DataFrame(rows).groupby("subject").median()
summary.insert(0, "cam2_angle_deg", cam2)
summary.insert(0, "height_m", height)
summary = summary.sort_values("height_m", ascending=False).round(3)
summary.to_csv(HERE / "subject2_frontal_check.csv")
print(summary.to_string())

fig, axes = plt.subplots(1, 4, figsize=(16, 4), sharey=True)
for ax, (i, name) in zip(axes, LANDMARKS.items(), strict=True):
    for s in summary.index:
        med = np.nanmedian(np.vstack(curves[(s, i)]), axis=0)
        style = {"c": "tab:red", "lw": 2.5} if s == "subject2" else {"c": "grey", "lw": 1}
        ax.plot(REL, med, label=s if s == "subject2" else None, **style)
    ax.axhline(0.5, c="r", ls="--", lw=1)
    ax.axvline(0, c="k", ls=":", lw=1)
    ax.set_title(f"Cam2 {name}: median of 6 trials per subject")
    ax.set_xlabel("frames from earliest force-plate IC")
axes[0].set_ylabel("visibility")
axes[0].legend(["subject2", "other subjects"][:1])
fig.tight_layout()
fig.savefig(HERE / "plots" / "subject2_frontal_check.png", dpi=110)
