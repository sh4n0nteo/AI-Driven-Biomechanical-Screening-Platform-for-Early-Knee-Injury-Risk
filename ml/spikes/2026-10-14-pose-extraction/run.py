"""T13a: MediaPipe Pose Landmarker (Heavy) on the OpenCap drop jumps, frontal + most-lateral camera.

    cd ml && .venv/bin/python spikes/2026-10-14-pose-extraction/run.py            # extract + QC
    cd ml && .venv/bin/python spikes/2026-10-14-pose-extraction/run.py --qc-only  # QC from files

Extraction writes INTERIM/landmarks/<subject>_<trial>_<cam>{,_filtered}.parquet and
INTERIM/landmarks/_cpu_ms.parquet. QC writes qc.csv, qc_landing.csv,
visibility_by_landmark.csv, summary.json and plots/ here, overlay videos to renders/
(gitignored), and replaces this stage's rows in data/manifests/exclusions.csv.

Diagnostic gates (pre-registered in README.md before any result): lateral camera =
shoulders + near-side leg; frontal camera = spec gate without heels (29, 30). They are
reported next to the spec gate and never replace it.
"""

from __future__ import annotations

import argparse
import json
import platform
import subprocess
from pathlib import Path

import cv2
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.config import PIPELINE
from aclscreen.kinematics.filtering import butterworth_coefficients
from aclscreen.pose import extraction as ex
from aclscreen.pose import preprocess as pp

HERE = Path(__file__).resolve().parent
PLOTS = HERE / "plots"
RENDERS = HERE / "renders"
STAGE = "pose_extraction"
REQ = PIPELINE.required_landmarks
GATE = PIPELINE.visibility_gate
NAMES = {
    11: "L_shoulder",
    12: "R_shoulder",
    23: "L_hip",
    24: "R_hip",
    25: "L_knee",
    26: "R_knee",
    27: "L_ankle",
    28: "R_ankle",
    29: "L_heel",
    30: "R_heel",
    31: "L_foot_index",
    32: "R_foot_index",
}
LEG = {"left": (23, 25, 27, 29, 31), "right": (24, 26, 28, 30, 32)}
FOOT_LANDMARKS = {"L": (25, 27, 29, 31), "R": (26, 28, 30, 32)}  # knee, ankle, heel, foot index
IC_WINDOW = 3  # +-frames around force-plate IC for visibility at landing (prompt)
SURVIVAL_PRE, SURVIVAL_POST = 10, 30  # provisional proxy window (prompt), frames
NO_HEEL = tuple(i for i in REQ if i not in (29, 30))


def diag_landmarks(role: str, near_side: str | None) -> tuple[int, ...]:
    return (11, 12, *LEG[near_side]) if role == "lateral" else NO_HEEL


def lm_side(i: int) -> str:
    return "left" if i % 2 == 1 else "right"  # MediaPipe: odd = participant's left


def machine() -> str:
    chip = subprocess.run(
        ["sysctl", "-n", "machdep.cpu.brand_string"], capture_output=True, text=True
    ).stdout.strip()
    return f"{chip}, {platform.platform()}, Python {platform.python_version()}"


def selection() -> pd.DataFrame:
    sel = ex.select_videos(
        pd.read_csv(paths.MANIFESTS / "opencap_videos.csv"),
        pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv"),
    )
    contacts = pd.read_csv(paths.MANIFESTS / "opencap_contacts.csv")
    trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv")
    sel = sel.merge(
        contacts[["subject", "trial", "ic_time_R", "ic_time_L"]],
        left_on=["subject_id", "trial_id"],
        right_on=["subject", "trial"],
    ).drop(columns=["subject", "trial"])
    return sel.merge(trials[["subject_id", "trial_id", "variant"]], on=["subject_id", "trial_id"])


def raw_path(v) -> Path:
    return ex.landmark_path(paths.INTERIM, v.subject_id, v.trial_id, v.camera, filtered=False)


def filtered_path(v) -> Path:
    return ex.landmark_path(paths.INTERIM, v.subject_id, v.trial_id, v.camera, filtered=True)


def filter_meta(fps: float) -> dict:
    b, a = butterworth_coefficients(fps)
    return {
        "schema": pp.FILTERED_SCHEMA_VERSION,
        "pipeline_config": PIPELINE.version,
        "required_landmarks": list(REQ),
        "visibility_gate": GATE,
        "max_gap_frames": PIPELINE.max_gap_frames,
        "spline": "scipy CubicSpline not-a-knot through all gate-passing frames",
        "butterworth_design_order": PIPELINE.butterworth_design_order,
        "butterworth_design_cutoff_hz": PIPELINE.butterworth_design_cutoff_hz_at(fps),
        "butterworth_padtype": PIPELINE.butterworth_padtype,
        "butterworth_padlen": PIPELINE.butterworth_padlen,
        "b": b.tolist(),
        "a": a.tolist(),
    }


# ---------------------------------------------------------------- extraction


def extract_all(sel: pd.DataFrame) -> None:
    times = []
    for n, v in enumerate(sel.itertuples(), 1):
        e = ex.extract_video(paths.DATA_ROOT / v.video_path)
        meta = {**e.meta, "video_path": v.video_path}
        ex.write_parquet(e.landmarks, raw_path(v), meta)
        filt, _ = pp.preprocess_raw(e.landmarks, e.meta["fps"])
        ex.write_parquet(filt, filtered_path(v), {**meta, **filter_meta(e.meta["fps"])})
        times.append(
            pd.DataFrame(
                {"subject": v.subject_id, "trial": v.trial_id, "camera": v.camera, "ms": e.infer_ms}
            )
        )
        print(
            f"[{n}/{len(sel)}] {v.subject_id} {v.trial_id} {v.camera}: "
            f"{np.median(e.infer_ms):.1f} ms/frame, k={e.meta['missing_leading_frames']}"
        )
    pd.concat(times).to_parquet(paths.INTERIM / "landmarks" / "_cpu_ms.parquet", index=False)


def determinism_check(sel: pd.DataFrame) -> dict:
    """Re-extract one seeded video and compare with the stored raw file, NaN-aware."""
    v = sel.iloc[int(np.random.default_rng(PIPELINE.global_seed).integers(len(sel)))]
    again = ex.extract_video(paths.DATA_ROOT / v.video_path).landmarks
    stored = pd.read_parquet(raw_path(v))
    same = again.equals(stored)
    diff = np.nanmax(
        np.abs(
            again[ex.coordinate_columns()].to_numpy() - stored[ex.coordinate_columns()].to_numpy()
        )
    )
    return {
        "video": f"{v.subject_id} {v.trial_id} {v.camera}",
        "identical": bool(same),
        "max_abs_diff": float(diff),
    }


# ---------------------------------------------------------------- QC


def window_overlap(gaps: list[tuple[int, int]], lo: int, hi: int) -> bool:
    return any(s <= hi and e >= lo for s, e in gaps)


def argmin_counts(vis: np.ndarray, landmarks: tuple[int, ...], rows: np.ndarray) -> str:
    v = vis[np.ix_(rows, list(landmarks))]
    v = v[np.isfinite(v).all(axis=1)]
    if not len(v):
        return ""
    idx, cnt = np.unique(np.array(landmarks)[v.argmin(axis=1)], return_counts=True)
    order = np.argsort(-cnt)
    return ";".join(f"{idx[i]}:{cnt[i]}" for i in order)


def long_gaps(ok: np.ndarray) -> list[tuple[int, int]]:
    return [(s, e) for s, e in pp.false_runs(ok) if e - s + 1 > PIPELINE.max_gap_frames]


def qc_video(v, raw: pd.DataFrame, filt: pd.DataFrame, gaps: list[pp.Gap]) -> tuple[dict, list]:
    fps = v.fps
    vis = raw[ex.visibility_columns()].to_numpy()
    dec = raw.decoded.to_numpy()
    det = raw.detected.to_numpy()
    ok = filt.gate_pass.to_numpy()
    diag = pp.gate(vis, diag_landmarks(v.role, v.near_side))
    n = len(raw)
    ic = {"R": ex.frame_of_time(v.ic_time_R, fps), "L": ex.frame_of_time(v.ic_time_L, fps)}
    lo = max(min(ic.values()) - SURVIVAL_PRE, 0)
    hi = min(max(ic.values()) + SURVIVAL_POST, n - 1)
    win = np.arange(lo, hi + 1)
    fail_rows_win = win[~ok[win] & det[win]]
    diag_lms = diag_landmarks(v.role, v.near_side)
    row = {
        "subject": v.subject_id,
        "trial": v.trial_id,
        "variant": v.variant,
        "camera": v.camera,
        "role": v.role,
        "near_side": v.near_side,
        "n_frames": n,
        "missing_leading_frames": int((~dec).sum()),
        "pct_detected": 100 * det[dec].mean(),
        "pct_gate_pass": 100 * ok[dec].mean(),
        "pct_diag_gate_pass": 100 * diag[dec].mean(),
        "longest_gap": max((e - s + 1 for s, e in pp.false_runs(ok)), default=0),
        "longest_gap_diag": max((e - s + 1 for s, e in pp.false_runs(diag)), default=0),
        "n_gap_gt_max": sum(g.code == pp.GAP_TOO_LONG for g in gaps),
        "n_gap_gt_max_diag": len(long_gaps(diag)),
        "n_gap_at_edge": sum(g.code == pp.GAP_AT_EDGE for g in gaps),
        "n_run_le_padlen": sum(g.code == pp.RUN_LE_PADLEN for g in gaps),
        "pct_valid_filtered": 100 * filt.valid.mean(),
        "argmin_spec": argmin_counts(vis, REQ, np.flatnonzero(det)),
        "argmin_diag": argmin_counts(vis, diag_lms, np.flatnonzero(det)),
        "argmin_spec_fail_in_window": argmin_counts(vis, REQ, fail_rows_win),
        "ic_frame_R": ic["R"],
        "ic_frame_L": ic["L"],
        "window_lo": lo,
        "window_hi": hi,
        "survives": not window_overlap(
            [(g.start, g.end) for g in gaps if g.code == pp.GAP_TOO_LONG], lo, hi
        ),
        "survives_diag": not window_overlap(long_gaps(diag), lo, hi),
        "window_all_valid": bool(filt.valid.to_numpy()[lo : hi + 1].all()),
        "pct_gate_pass_window": 100 * ok[win].mean(),
        "pct_diag_pass_window": 100 * diag[win].mean(),
    }
    if v.role == "frontal":
        # Participant faces the camera: their left hip appears on the image RIGHT (larger x).
        lx, rx = raw[ex.lm_col(23, "x")].to_numpy(), raw[ex.lm_col(24, "x")].to_numpy()
        row["lr_swap_pct"] = 100 * np.mean(lx[det] < rx[det])
    landing = []
    for foot, f in ic.items():
        rows = np.arange(max(f - IC_WINDOW, 0), min(f + IC_WINDOW, n - 1) + 1)
        for i in FOOT_LANDMARKS[foot]:
            w = vis[rows, i]
            landing.append(
                {
                    "subject": v.subject_id,
                    "trial": v.trial_id,
                    "variant": v.variant,
                    "camera": v.camera,
                    "role": v.role,
                    "foot": foot,
                    "landmark": i,
                    "name": NAMES[i],
                    "relative_side": (
                        ("near" if lm_side(i) == v.near_side else "far")
                        if v.role == "lateral"
                        else ""
                    ),
                    "vis_min": np.nanmin(w) if np.isfinite(w).any() else np.nan,
                    "vis_mean": np.nanmean(w) if np.isfinite(w).any() else np.nan,
                    "n_nan": int(np.isnan(w).sum()),
                }
            )
    return row, landing


def exclusion_rows(v, raw: pd.DataFrame, gaps: list[pp.Gap]) -> list[tuple]:
    out = []
    k = int((~raw.decoded).sum())
    if k:
        out.append(
            (
                v.subject_id,
                v.trial_id,
                v.camera,
                STAGE,
                "MISSING_PTS",
                f"frames 1-{k}: no packet in the container (decoded=False rows)",
            )
        )
    for g in gaps:
        out.append(
            (
                v.subject_id,
                v.trial_id,
                v.camera,
                STAGE,
                g.code,
                f"frames {g.start}-{g.end} ({g.length} frames)",
            )
        )
    return out


def write_exclusions(rows: list[tuple]) -> None:
    path = paths.MANIFESTS / "exclusions.csv"
    old = pd.read_csv(path, dtype=str).fillna("")
    old = old[old.stage != STAGE]
    new = pd.DataFrame(rows, columns=old.columns)
    pd.concat([old, new]).to_csv(path, index=False)


def visibility_table(sel: pd.DataFrame) -> pd.DataFrame:
    rows = []
    for role, g in sel.groupby("role"):
        frames = []
        for v in g.itertuples():
            raw = pd.read_parquet(raw_path(v))
            vis = raw.loc[raw.detected, [ex.lm_col(i, "visibility") for i in REQ]]
            vis.columns = list(REQ)
            vis = vis.melt(var_name="landmark", value_name="vis")
            vis["relative_side"] = (
                vis.landmark.map(lambda i, s=v.near_side: "near" if lm_side(i) == s else "far")
                if role == "lateral"
                else ""
            )
            frames.append(vis)
        d = pd.concat(frames)
        for (i, side), h in d.groupby(["landmark", "relative_side"]):
            q = np.percentile(h.vis, [10, 25, 50, 75, 90])
            rows.append(
                {
                    "role": role,
                    "landmark": i,
                    "name": NAMES[i],
                    "relative_side": side,
                    "n": len(h),
                    "p10": q[0],
                    "p25": q[1],
                    "median": q[2],
                    "p75": q[3],
                    "p90": q[4],
                    "pct_ge_gate": 100 * (h.vis >= GATE).mean(),
                }
            )
    return pd.DataFrame(rows)


# ---------------------------------------------------------------- plots


def knee_flexion_2d(df: pd.DataFrame, side: str, w: int, h: int) -> np.ndarray:
    """180 - angle(hip-knee-ankle) in PIXELS (normalised x, y have different scales)."""
    hip, knee, ankle = (23, 25, 27) if side == "L" else (24, 26, 28)

    def px(i):
        return np.column_stack([df[ex.lm_col(i, "x")] * w, df[ex.lm_col(i, "y")] * h])

    a, b = px(hip) - px(knee), px(ankle) - px(knee)
    cos = np.sum(a * b, axis=1) / (np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1))
    return 180.0 - np.degrees(np.arccos(np.clip(cos, -1, 1)))


def trace_plots(sel: pd.DataFrame, trials: list[tuple[str, str]]) -> None:
    PLOTS.mkdir(exist_ok=True)
    for s, t in trials:
        g = sel[(sel.subject_id == s) & (sel.trial_id == t)].sort_values("role")
        fig, axes = plt.subplots(2, 2, figsize=(12, 7), sharex=True)
        for r, v in enumerate(g.itertuples()):
            raw, filt = pd.read_parquet(raw_path(v)), pd.read_parquet(filtered_path(v))
            for side, colour, ank in (("L", "tab:blue", 27), ("R", "tab:red", 28)):
                ax = axes[r, 0]
                ax.plot(
                    raw.frame,
                    raw[ex.lm_col(ank, "y")] * v.height,
                    ".",
                    ms=3,
                    c=colour,
                    alpha=0.4,
                    label=f"{side} ankle raw",
                )
                ax.plot(
                    filt.frame,
                    filt[ex.lm_col(ank, "y")] * v.height,
                    "-",
                    c=colour,
                    label=f"{side} ankle filtered",
                )
                ax = axes[r, 1]
                ax.plot(
                    raw.frame,
                    knee_flexion_2d(raw, side, v.width, v.height),
                    ".",
                    ms=3,
                    c=colour,
                    alpha=0.4,
                    label=f"{side} raw",
                )
                ax.plot(
                    filt.frame,
                    knee_flexion_2d(filt, side, v.width, v.height),
                    "-",
                    c=colour,
                    label=f"{side} filtered",
                )
            for ax in axes[r]:
                for foot, ls in (("R", "--"), ("L", ":")):
                    ic = ex.frame_of_time(getattr(v, f"ic_time_{foot}"), v.fps)
                    ax.axvline(ic, c="k", ls=ls, lw=1, label=f"plate IC {foot}")
                bad = filt.frame[~filt.gate_pass]
                ax.plot(bad, np.full(len(bad), ax.get_ylim()[0]), "|", c="grey", ms=8)
            axes[r, 0].set_ylabel(f"{v.camera} ({v.role})\nankle y [px, down]")
            axes[r, 0].invert_yaxis()
            axes[r, 1].set_ylabel("2D knee flexion [deg]")
        axes[0, 0].legend(fontsize=7, ncol=2)
        axes[0, 1].legend(fontsize=7, ncol=2)
        for ax in axes[1]:
            ax.set_xlabel("frame (pts, 60 fps); grey ticks = gate-failing frames")
        fig.suptitle(f"{s} {t}: raw vs filtered, force-plate IC marked")
        fig.tight_layout()
        fig.savefig(PLOTS / f"trace_{s}_{t}.png", dpi=110)
        plt.close(fig)


def aligned_visibility_plot(sel: pd.DataFrame) -> pd.DataFrame:
    """Weakest-landmark visibility vs frames from the earliest plate IC, per gate."""
    rel = np.arange(-40, 61)
    curves = {}
    for v in sel.itertuples():
        raw = pd.read_parquet(raw_path(v))
        vis = raw[ex.visibility_columns()].to_numpy()
        ic = min(ex.frame_of_time(v.ic_time_R, v.fps), ex.frame_of_time(v.ic_time_L, v.fps))
        idx = ic + rel
        okidx = (idx >= 0) & (idx < len(raw))
        series = {
            "spec": vis[:, list(REQ)].min(axis=1),
            "diag": vis[:, list(diag_landmarks(v.role, v.near_side))].min(axis=1),
        }
        for i in (29, 30, 31, 32, 27, 28, 25, 26):
            key = (
                f"{lm_side(i)}_{NAMES[i][2:]}"
                if v.role == "frontal"
                else (f"{'near' if lm_side(i) == v.near_side else 'far'}_{NAMES[i][2:]}")
            )
            series[key] = vis[:, i]
        for name, s in series.items():
            y = np.full(len(rel), np.nan)
            y[okidx] = s[idx[okidx]]
            curves.setdefault((v.role, name), []).append(y)
    med = pd.DataFrame(
        {f"{r}:{n}": np.nanmedian(np.vstack(c), axis=0) for (r, n), c in curves.items()},
        index=rel,
    )
    fig, axes = plt.subplots(1, 2, figsize=(13, 4.5), sharey=True)
    for ax, role in zip(axes, ("frontal", "lateral"), strict=True):
        for col in med.columns:
            r, n = col.split(":")
            if r != role:
                continue
            style = (
                {"lw": 2.5, "c": "k"}
                if n == "spec"
                else {"lw": 2.5, "c": "grey"}
                if (n == "diag")
                else {"lw": 1}
            )
            ax.plot(med.index, med[col], label=n, **style)
        ax.axhline(GATE, c="r", ls="--", lw=1)
        ax.axvline(0, c="k", ls=":", lw=1)
        ax.set_title(f"{role}: median over 54 trials")
        ax.set_xlabel("frames from earliest force-plate IC (60 fps)")
        ax.legend(fontsize=7, ncol=2)
    axes[0].set_ylabel("visibility (spec/diag = weakest landmark)")
    fig.tight_layout()
    fig.savefig(PLOTS / "visibility_aligned_to_ic.png", dpi=110)
    plt.close(fig)
    return med


def overlay_video(v) -> None:
    """Raw landmarks drawn on the video (renders/, gitignored: shows a participant)."""
    raw = pd.read_parquet(raw_path(v)).set_index("frame")
    filt = pd.read_parquet(filtered_path(v)).set_index("frame")
    RENDERS.mkdir(exist_ok=True)
    out = cv2.VideoWriter(
        str(RENDERS / f"{v.subject_id}_{v.trial_id}_{v.camera}_overlay.mp4"),
        cv2.VideoWriter_fourcc(*"mp4v"),
        v.fps,
        (v.width, v.height),
    )
    ics = {
        ex.frame_of_time(v.ic_time_R, v.fps): "IC R",
        ex.frame_of_time(v.ic_time_L, v.fps): "IC L",
    }
    cap = cv2.VideoCapture(str(paths.DATA_ROOT / v.video_path))
    while True:
        ok, img = cap.read()
        if not ok:
            break
        i = ex.round_half_up(cap.get(cv2.CAP_PROP_POS_MSEC) * v.fps / 1000)
        r = raw.loc[i]
        if r.detected:
            for j in REQ:
                x, y, vis = (r[ex.lm_col(j, f)] for f in ("x", "y", "visibility"))
                c = (0, 200, 0) if vis >= GATE else (0, 0, 255)
                cv2.circle(img, (int(x * v.width), int(y * v.height)), 7, c, -1)
                fx, fy = filt.loc[i, ex.lm_col(j, "x")], filt.loc[i, ex.lm_col(j, "y")]
                if np.isfinite(fx):
                    cv2.circle(img, (int(fx * v.width), int(fy * v.height)), 11, (255, 255, 0), 2)
        label = f"pts {i}  gate {'pass' if filt.loc[i, 'gate_pass'] else 'FAIL'}"
        label += "  " + " ".join(t for f, t in ics.items() if abs(f - i) <= 1)
        cv2.putText(img, label, (20, 60), cv2.FONT_HERSHEY_SIMPLEX, 1.3, (255, 255, 255), 3)
        out.write(img)
    cap.release()
    out.release()


# ---------------------------------------------------------------- summary


def survival_summary(qc: pd.DataFrame, col: str) -> dict:
    per = qc.pivot_table(index=["subject", "trial"], columns="role", values=col, aggfunc="first")
    per["both"] = per.frontal & per.lateral
    out = {}
    for c in ("frontal", "lateral", "both"):
        by_subject = per[c].groupby(level="subject").sum()
        out[c] = {
            "trials": int(per[c].sum()),
            "of": len(per),
            "per_subject": {s: int(n) for s, n in by_subject.items()},
            "subjects_with_ge2": int((by_subject >= 2).sum()),
            "g0_row1_met": bool((by_subject >= 2).sum() >= 8),
        }
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--qc-only", action="store_true")
    args = ap.parse_args()
    sel = selection()
    assert len(sel) == 108, len(sel)
    if not args.qc_only:
        extract_all(sel)

    qc_rows, landing, excl = [], [], []
    for v in sel.itertuples():
        raw, filt = pd.read_parquet(raw_path(v)), pd.read_parquet(filtered_path(v))
        _, gaps = pp.preprocess_raw(raw, v.fps)  # recompute the gap list (deterministic)
        row, land = qc_video(v, raw, filt, gaps)
        qc_rows.append(row)
        landing += land
        excl += exclusion_rows(v, raw, gaps)
    qc = pd.DataFrame(qc_rows)
    qc.round(2).to_csv(HERE / "qc.csv", index=False)
    land = pd.DataFrame(landing)
    land.round(3).to_csv(HERE / "qc_landing.csv", index=False)
    write_exclusions(excl)
    vt = visibility_table(sel)
    vt.round(3).to_csv(HERE / "visibility_by_landmark.csv", index=False)

    rng = np.random.default_rng(PIPELINE.global_seed)
    keys = sorted(set(zip(sel.subject_id, sel.trial_id, strict=True)))
    picks = [keys[i] for i in rng.choice(len(keys), 3, replace=False)]
    trace_plots(sel, picks)
    med = aligned_visibility_plot(sel)
    med.round(3).to_csv(HERE / "visibility_aligned_to_ic.csv")
    for s, t in picks[:2]:
        for v in sel[(sel.subject_id == s) & (sel.trial_id == t)].itertuples():
            overlay_video(v)

    cpu = pd.read_parquet(paths.INTERIM / "landmarks" / "_cpu_ms.parquet").ms
    meta = ex.read_meta(raw_path(sel.iloc[0]))
    summary = {
        "machine": machine(),
        "mediapipe_version": meta["mediapipe_version"],
        "model_sha256": meta["model_sha256"],
        "cpu_ms_per_frame": {
            "median": cpu.median(),
            "p25": cpu.quantile(0.25),
            "p75": cpu.quantile(0.75),
            "n_frames": len(cpu),
            "total_s": cpu.sum() / 1000,
        },
        "plot_trials": picks,
        "overlay_trials": picks[:2],
        "survival_spec": survival_summary(qc, "survives"),
        "survival_diag": survival_summary(qc, "survives_diag"),
        "survival_window_all_valid": survival_summary(qc, "window_all_valid"),
        "determinism": determinism_check(sel),
    }
    (HERE / "summary.json").write_text(json.dumps(summary, indent=2, default=str))
    print(json.dumps(summary, indent=2, default=str))


if __name__ == "__main__":
    main()
