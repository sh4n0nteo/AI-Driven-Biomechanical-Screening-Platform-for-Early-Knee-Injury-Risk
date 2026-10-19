"""subject11_DJ1, Chrome vs Playwright WebKit: why initial contact moves 11 frames (D-030 NFR10).

Diagnose only, nothing changes. Each browser's RAW frontal landmarks (the e2e hook's
poseFrontal, dumped by `tool/e2e_parity.mjs --only subject11_DJ1 --dump DIR`) go through the
Python training path, which the Dart port reproduces (D-021, D-027): per-view gate (frontal) ->
gap fill -> low-pass filter -> ankle height (UP positive: -image y) -> central velocity and
acceleration -> the D-010 descent window -> impact = argmax acceleration in [peak_down, end]
(D-004 iii). Trial IC = the earlier foot.

Force-plate IC on the frontal video's frame axis (D-025): frame = ic_time_s * fps + L_f, with
ic_time_s per foot from the kinematics-events spike's events.csv and L_f from the per-camera
offsets (this trial's L_f is OFFSET_IMPRECISE).

    ml/.venv/bin/python ml/spikes/2026-10-18-local-serving-offline-browsers/ic_subject11.py DUMP_DIR
"""

import csv
import json
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
sys.path.insert(0, str(REPO / "ml/src"))
from aclscreen.config import PIPELINE  # noqa: E402
from aclscreen.events.detect import central_velocity, descent_window, impact  # noqa: E402
from aclscreen.pose.preprocess import preprocess  # noqa: E402

FPS = 60.0
ANKLE = {"L": 27, "R": 28}
SUBJECT, TRIAL = "subject11", "DJ1"
dump = Path(sys.argv[1])


def rows(path):
    with open(path) as f:
        return list(csv.DictReader(f))


plate = {
    r["foot"]: float(r["ic_time_s"])
    for r in rows(REPO / "ml/spikes/2026-10-14-kinematics-events/events.csv")
    if r["subject"] == SUBJECT and r["trial"] == TRIAL and r["source"] == "mocap" and r["candidate"] == "impact"
}
off = next(r for r in rows(REPO / "ml/spikes/2026-10-18-per-camera-offsets/per_camera_offsets.csv") if r["subject"] == SUBJECT and r["trial"] == TRIAL)
L_f = float(off["L_f"])
plate_frame = {s: t * FPS + L_f for s, t in plate.items()}


def signals(browser):
    d = json.loads((dump / f"{browser}_{SUBJECT}_{TRIAL}.json").read_text())
    lm = np.array([np.nan if v is None else v for v in d["poseFrontal"]], dtype=np.float64).reshape(-1, 33, 4)
    coords = lm[:, :, :3].reshape(len(lm), 99)  # x, y, z per landmark: coordinate_columns() order
    p = preprocess(coords, lm[:, :, 3], FPS, PIPELINE.gate_landmarks("frontal"))
    out = {"browser": d["browser"], "app_events": d["events"], "feet": {}}
    for s, i in ANKLE.items():
        h = -p.coords[:, i * 3 + 1]  # image heights, UP positive
        v = central_velocity(h, FPS)
        a = central_velocity(v, FPS)
        w = descent_window(h, FPS, rule="d010")  # D-032: frozen result, pinned to the D-010 descent
        ic = impact(h, FPS, rule="d010").frame  # D-032: frozen result, pinned to the D-010 descent
        peaks = []
        if not isinstance(w, str):
            for k in range(max(w.peak_down, 1), min(w.end, len(a) - 2) + 1):
                if np.isfinite(a[k]) and a[k] >= np.nan_to_num(a[k - 1], nan=-np.inf) and a[k] > np.nan_to_num(a[k + 1], nan=-np.inf):
                    peaks.append((k, float(a[k])))
            peaks.sort(key=lambda x: -x[1])
        out["feet"][s] = {
            "h": h, "v": v, "a": a, "ic": ic,
            "window": None if isinstance(w, str) else [w.peak_down, w.end],
            "peaks": peaks[:3],
            "second_to_first": peaks[1][1] / peaks[0][1] if len(peaks) > 1 and peaks[0][1] > 0 else None,
        }
    return out


res = {b: signals(b) for b in ("chrome", "webkit")}

fig, axes = plt.subplots(2, 2, figsize=(13, 7), sharex=True)
lo, hi = 50, 105
colour = {"chrome": "#1f6feb", "webkit": "#d1242f"}
for col, s in enumerate(("L", "R")):
    for row, key, label in ((0, "v", "ankle vertical velocity (image heights / s, up +)"), (1, "a", "ankle vertical acceleration (image heights / s², up +)")):
        ax = axes[row, col]
        for b, r in res.items():
            f = r["feet"][s]
            x = np.arange(len(f[key]))
            ax.plot(x, f[key], color=colour[b], lw=1.6, label=f"{b}: impact frame {f['ic']}")
            if f["window"]:
                ax.axvspan(*f["window"], color=colour[b], alpha=0.07)
            if f["ic"] is not None:
                ax.axvline(f["ic"], color=colour[b], ls="--", lw=1.2)
            if row == 1:
                for k, val in f["peaks"][1:2]:
                    ax.plot([k], [val], "o", mfc="none", color=colour[b], ms=9)
        ax.axvline(plate_frame[s], color="black", lw=1.4, label=f"force plate {plate_frame[s]:.1f} (L_f {L_f:.2f}, imprecise)")
        ax.axhline(0, color="grey", lw=0.6)
        ax.set_xlim(lo, hi)
        ax.set_title(f"{s} foot: {label.split(' (')[0]}", fontsize=10)
        ax.set_ylabel(label.split(" (")[1].rstrip(")"), fontsize=8)
        if row == 1:
            ax.set_xlabel("frontal video frame (60 fps)")
        ax.legend(fontsize=7, loc="lower left")
fig.suptitle(
    f"subject11_DJ1: trial IC Chrome {res['chrome']['app_events']['ic']} vs WebKit {res['webkit']['app_events']['ic']} "
    "(dashed: impact = peak upward acceleration in the shaded descent window; circle: second acceleration peak)",
    fontsize=10,
)
fig.tight_layout()
fig.savefig(HERE / "ic_subject11_DJ1.png", dpi=130)

summary = {
    "force_plate_frame": plate_frame, "L_f": L_f, "L_f_status": off["status_f"],
    "browsers": {
        b: {
            "browser": r["browser"], "app_events": r["app_events"],
            "feet": {s: {k: f[k] for k in ("ic", "window", "peaks", "second_to_first")} for s, f in r["feet"].items()},
        }
        for b, r in res.items()
    },
}
(HERE / "ic_subject11_DJ1.json").write_text(json.dumps(summary, indent=1))
print(json.dumps(summary, indent=1))
