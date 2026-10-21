"""T13b: Python reference kinematics and events vs force plates and mocap (see README.md).

    cd ml && .venv/bin/python spikes/2026-10-14-kinematics-events/run.py
    ... run.py --synced                       # D-011 pooled offsets -> synced/
    ... run.py --per-camera [--control-pooled] # D-025 -> 2026-10-18-per-camera-offsets/

Writes here: events.csv, event_summary.csv, lr_offset.csv, angles_at_events.csv,
angle_summary.csv, angle_by_subject.csv, window_metrics.csv, obliquity.csv, inclusion.csv,
summary.json, plots/. Writes INTERIM/landmarks/*_filtered_perview.parquet and replaces this
stage's rows in data/manifests/exclusions.csv.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.config import PIPELINE
from aclscreen.data import opencap as oc
from aclscreen.errors import DegenerateGeometryError
from aclscreen.eval import agreement as ag
from aclscreen.events import accuracy as acc
from aclscreen.events import detect as ev
from aclscreen.kinematics import geometry as g
from aclscreen.kinematics import normalise as nm
from aclscreen.kinematics import sources as src
from aclscreen.pose import extraction as ex
from aclscreen.pose import preprocess as pp

HERE = Path(__file__).resolve().parent
OUT = HERE  # output folder; HERE / "synced" with --synced (D-011)
SIDES = ("L", "R")
FLAG = "subject2"  # frontal-camera tracking issue (T13a)
SIDED = ["knee_flexion", "hip_flexion", "fppa", "knee_medial_offset", "foot_rotation"]
TRIAL_LEVEL = ["trunk_flexion", "kasr", "stance_width", "trunk_lean"]
STAGES = ("events", "landing_inclusion_per_view", "landing_inclusion_spec", "kinematics")
PER_CAMERA = HERE.parent / "2026-10-18-per-camera-offsets"  # D-025
SYNC_NO_OVERLAP = "SYNC_NO_OVERLAP"  # D-023 c 6 gap code


# ---------------------------------------------------------------- loading


def trials_table() -> pd.DataFrame:
    sel = ex.select_videos(
        pd.read_csv(paths.MANIFESTS / "opencap_videos.csv"),
        pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv"),
    )
    f = sel[sel.role == "frontal"].set_index(["subject_id", "trial_id"])
    lat = sel[sel.role == "lateral"].set_index(["subject_id", "trial_id"])
    t = f[["camera", "fps", "width", "height"]].rename(columns={"camera": "frontal_cam"})
    t["lateral_cam"] = lat.camera
    t["near_side"] = lat.near_side
    t = t.reset_index()
    contacts = pd.read_csv(paths.MANIFESTS / "opencap_contacts.csv")
    trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv")
    t = t.merge(
        contacts[["subject", "trial", "ic_time_R", "ic_time_L"]],
        left_on=["subject_id", "trial_id"],
        right_on=["subject", "trial"],
    )
    t = t.merge(
        trials[["subject_id", "trial_id", "variant", "trc_path", "ik_path"]],
        on=["subject_id", "trial_id"],
    )
    return t.drop(columns=["subject", "trial"]).sort_values(["subject_id", "trial_id"])


def per_view(subject, trial, cam, role, near_side, fps):
    """Per-view gate -> fill -> filter (D-009); write the _filtered_perview file."""
    raw_path = ex.landmark_path(paths.INTERIM, subject, trial, cam, filtered=False)
    raw = pd.read_parquet(raw_path)
    lms = PIPELINE.gate_landmarks(role, near_side)
    filt, gaps = pp.preprocess_raw(raw, fps, lms)
    _, gaps_spec = pp.preprocess_raw(raw, fps)
    meta = {**ex.read_meta(raw_path), "gate": "per_view (D-009)", "gate_landmarks": list(lms)}
    ex.write_parquet(
        filt, ex.landmark_path(paths.INTERIM, subject, trial, cam, True, gate="per_view"), meta
    )
    return filt, gaps, gaps_spec


def shift_lateral(df: pd.DataFrame, gaps: list, shift: int, frames) -> tuple[pd.DataFrame, list]:
    """D-025 e (as D-023 c 6): move the lateral table onto the frontal axis. Output row i =
    lateral row i - shift (NaN where there is none); gaps move by +shift, clipped to the axis,
    and uncovered head / tail frames become SYNC_NO_OVERLAP gaps."""
    frames = np.asarray(frames)
    out = df.set_index("frame").reindex(frames - shift)
    out.index = frames
    out = out.reset_index(names="frame")[df.columns]
    n, lo, hi = len(frames), shift, len(df) - 1 + shift  # covered output rows [lo, hi]
    moved = [
        pp.Gap(gp.code, max(gp.start + shift, 0), min(gp.end + shift, n - 1))
        for gp in gaps
        if gp.end + shift >= 0 and gp.start + shift <= n - 1
    ]
    if lo > 0:
        moved.append(pp.Gap(SYNC_NO_OVERLAP, 0, min(lo, n) - 1))
    if hi < n - 1:
        moved.append(pp.Gap(SYNC_NO_OVERLAP, max(hi + 1, 0), n - 1))
    return out, sorted(moved, key=lambda gp: gp.start)


def _check_shift_lateral() -> None:
    """Analytic check: known shifts on a 5-frame table."""
    df = pd.DataFrame({"frame": range(5), "v": [10.0, 11, 12, 13, 14]})
    out, gaps = shift_lateral(df, [pp.Gap("X", 3, 4)], 2, range(5))
    assert out.v.tolist()[2:] == [10, 11, 12] and out.v.isna().tolist()[:2] == [True, True]
    assert gaps == [pp.Gap(SYNC_NO_OVERLAP, 0, 1)], gaps  # X moved to 5-6: off the axis
    out, gaps = shift_lateral(df, [pp.Gap("X", 0, 0)], -1, range(5))
    assert out.v.tolist()[:4] == [11, 12, 13, 14] and np.isnan(out.v.iloc[4])
    assert gaps == [pp.Gap(SYNC_NO_OVERLAP, 4, 4)], gaps  # X moved to -1: off the axis
    out, gaps = shift_lateral(df, [pp.Gap("X", 1, 2)], 0, range(5))
    assert out.equals(df) and gaps == [pp.Gap("X", 1, 2)]


# ---------------------------------------------------------------- per trial


def process_trial(t, clock_offset: float = 0.0, lateral_shift: int | None = 0) -> dict:
    """clock_offset (D-011, frames): video frame i shows mocap time (i - offset) / fps.
    0 = the pre-registered, uncorrected analysis.
    lateral_shift (D-025, frames): the lateral camera is moved onto the frontal axis by this
    many frames first (shift_lateral); None = its clock is unusable, so no two_view and no
    lateral events. 0 with the pooled offset is the D-011 run."""
    fps, w, h = t.fps, t.width, t.height
    near = src.SIDE_WORD[t.near_side]
    f_pv, f_gaps, f_gaps_spec = per_view(
        t.subject_id, t.trial_id, t.frontal_cam, "frontal", None, fps
    )
    l_pv, l_gaps, l_gaps_spec = per_view(
        t.subject_id, t.trial_id, t.lateral_cam, "lateral", t.near_side, fps
    )
    frames = f_pv.frame.to_numpy()
    if lateral_shift:  # 0 is the identity (_check_shift_lateral)
        l_raw = l_pv
        l_pv, l_gaps = shift_lateral(l_raw, l_gaps, lateral_shift, frames)
        l_gaps_spec = shift_lateral(l_raw, l_gaps_spec, lateral_shift, frames)[1]
    root = paths.DATA_ROOT
    trc = oc.read_trc(root / t.trc_path)
    ik, _ = oc.read_mot(root / t.ik_path)
    ic_t = {"L": t.ic_time_L, "R": t.ic_time_R}
    facing = oc.facing_direction(trc, min(ic_t.values()))

    rows = []
    for foot in SIDES:
        lat = foot == near and lateral_shift is not None
        inputs = [("bp_frontal", f_pv)] + ([("bp_lateral", l_pv)] if lat else [])
        for source, df in inputs:
            hgt = src.ankle_height_image(df, foot, h)
            heel, toe = src.app_foot_y_px(df, foot, h)
            for cand in ev.CANDIDATES:
                e = ev.detect(
                    cand, fps, height=hgt, heel_y_px=heel, foot_index_y_px=toe, image_height=h,
                    rule="d010",  # D-032: frozen result, pinned to the D-010 descent
                )
                rows.append((source, cand, foot, e))
        hm = src.ankle_height_mocap(trc, foot, frames, fps)
        for cand in ("cp1_velocity", "impact"):
            rows.append(("mocap", cand, foot, ev.detect(cand, fps, height=hm, rule="d010")))  # D-032: frozen result, pinned to the D-010 descent
    events = [
        {
            "subject": t.subject_id,
            "trial": t.trial_id,
            "variant": t.variant,
            "source": s,
            "candidate": c,
            "foot": foot,
            "frame": e.frame,
            "reason": e.reason,
            "ic_time_s": ic_t[foot],
            # mocap events are on the plate clock already; video events need the offset
            "clock_offset": 0.0 if s == "mocap" else clock_offset,
        }
        for s, c, foot, e in rows
    ]

    angles, errors = {}, []
    builds = (
        ("two_view", lambda: src.two_view(f_pv, l_pv, t.near_side, w, h, fps)),
        ("single_view", lambda: src.single_view(f_pv, w, h, fps)),
        (
            "reference",
            lambda: src.reference(trc, ik, facing, frames, fps, (frames - clock_offset) / fps),
        ),
    )
    for name, build in builds[lateral_shift is None :]:  # no two_view without a lateral clock
        try:
            angles[name] = build()
        except DegenerateGeometryError as err:
            errors.append((name, str(err)))

    # Direction of travel off the box in the lateral image vs the assumed forward axis.
    hip_x = (l_pv[ex.lm_col(23, "x")] + l_pv[ex.lm_col(24, "x")]).to_numpy() / 2 * w
    ic_f = ex.frame_of_time(min(ic_t.values()), fps)
    first = int(np.flatnonzero(np.isfinite(hip_x))[0])
    travel = np.sign(np.nanmedian(hip_x[ic_f - 3 : ic_f + 4]) - hip_x[first])
    forward_ok = bool(travel == src.lateral_forward(t.near_side)[0])

    return {
        "events": events,
        "angles": angles,
        "errors": errors,
        "forward_ok": forward_ok,
        "gaps": {
            "per_view": {"frontal": f_gaps, "lateral": l_gaps},
            "spec": {"frontal": f_gaps_spec, "lateral": l_gaps_spec},
        },
        "obliquity": obliquity(t, trc, ik, facing, near, fps),
    }


def obliquity(t, trc, ik, facing, near, fps) -> dict:
    """Knee flexion a PERFECT 2D tracker would report on the lateral camera (markers
    projected orthographically onto the camera's image plane) and on a true sagittal
    camera, against IK, at the force-plate IC of the near foot."""
    sdir = oc.opencap_root() / t.subject_id
    cam = oc.load_camera(oc.session_dir(sdir) / t.lateral_cam / "cameraIntrinsicsExtrinsics.pickle")
    centre = oc.board_to_trc(cam.centre_board(), oc.read_position_m(sdir))
    t_ic = t.ic_time_L if near == "L" else t.ic_time_R
    fr = trc.frame_at(t_ic)
    pelvis = np.mean([trc.marker(m)[fr] for m in oc.PELVIS], axis=0)
    d = centre - pelvis
    d[1] = 0
    d /= np.linalg.norm(d)
    u = np.cross(src.TRC_UP, d)  # horizontal image axis of that camera (orthographic)
    pts = [trc.marker(src.MARKER[k][near])[fr] for k in ("hip", "knee", "ankle")]

    def proj(axis):
        return [np.array([p @ axis, p @ src.TRC_UP]) for p in pts]

    ik_knee = float(np.interp(t_ic, ik.time, ik[f"knee_angle_{'r' if near == 'R' else 'l'}"]))
    return {
        "subject": t.subject_id,
        "trial": t.trial_id,
        "near": near,
        "ik_knee_ic": ik_knee,
        "markers_3d_knee_ic": float(g.knee_flexion(*pts)),
        "oblique_2d_knee_ic": float(g.knee_flexion(*proj(u))),
        # A true sagittal camera looks along the participant's right/left axis, so its
        # horizontal image axis is the facing direction.
        "sagittal_2d_knee_ic": float(g.knee_flexion(*proj(np.asarray(facing, float)))),
    }


# ---------------------------------------------------------------- events analysis


def event_tables(events: pd.DataFrame, fps: float):
    on_clock = events.frame.astype(float) - events.clock_offset  # D-011; 0 when uncorrected
    events["error_ms"] = acc.error_ms(on_clock, events.ic_time_s, fps)
    events["offset_frames"] = np.nan
    for _, grp in events.groupby(["source", "candidate"]):
        events.loc[grp.index, "offset_frames"] = acc.loso_offset_frames(
            grp.error_ms.to_numpy(), grp.subject.to_numpy(), fps
        )
    events["frame_corrected"] = acc.corrected_frames(
        events.frame.astype(float), events.offset_frames
    )
    events["error_corrected_ms"] = acc.error_ms(
        events.frame_corrected - events.clock_offset, events.ic_time_s, fps
    )
    rows = []
    for (s, c), grp in events.groupby(["source", "candidate"]):
        for kind, col in (("raw", "error_ms"), ("loso_corrected", "error_corrected_ms")):
            for variant, sub in [("all", grp), *grp.groupby("variant")]:
                rows.append(
                    {
                        "source": s,
                        "candidate": c,
                        "correction": kind,
                        "variant": variant,
                        "n_failed": int(sub.frame.isna().sum()),
                        **acc.summarise(sub[col], fps),
                    }
                )
    summ = pd.DataFrame(rows)
    front = summ[
        (summ.source == "bp_frontal")
        & (summ.correction == "loso_corrected")
        & (summ.variant == "all")
    ]
    front = front.assign(abs_med=front.median_ms.abs()).sort_values(
        ["pct_within_2", "pct_within_1", "abs_med"], ascending=[False, False, True]
    )
    return events, summ, str(front.iloc[0].candidate)


def lr_offsets(events: pd.DataFrame, fps: float) -> pd.DataFrame:
    e = events[events.source == "bp_frontal"].pivot_table(
        index=["subject", "trial", "variant", "candidate"],
        columns="foot",
        values=["frame", "ic_time_s"],
        aggfunc="first",
    )
    out = pd.DataFrame(index=e.index)
    out["detected_ms"] = (e[("frame", "L")] - e[("frame", "R")]) / fps * 1000
    out["plate_ms"] = (e[("ic_time_s", "L")] - e[("ic_time_s", "R")]) * 1000
    out["error_ms"] = out.detected_ms - out.plate_ms
    return out.reset_index()


# ---------------------------------------------------------------- angles analysis


def at(series, f):
    return float(series[f]) if f is not None and 0 <= f < len(series) else np.nan


def change_rows(
    base, config, s, series_bp, series_ref, measure, point, ic_bp, kf_bp, ic_ref, kf_ref
):
    """Valgus as CHANGE (README addendum 4): value at KFmax - value at IC, and the peak over
    [IC, KFmax] - value at IC. A constant reference bias (lateral knee marker) cancels."""
    out = []

    def change(x, ic, kf):
        if ic is None or kf is None or kf <= ic:
            return np.nan, np.nan
        seg = np.asarray(x, float)[ic : kf + 1]
        if not np.isfinite(seg[[0, -1]]).all():
            return np.nan, np.nan
        return float(seg[-1] - seg[0]), float(np.nanmax(seg) - seg[0])

    b, r = change(series_bp, ic_bp, kf_bp), change(series_ref, ic_ref, kf_ref)
    for i, kind in enumerate(("change_ic_kfmax", "peak_minus_ic")):
        out.append(
            {
                **base,
                "config": config,
                "foot": s,
                "measure": f"{measure}_{kind}",
                "point": point,
                "bp": b[i],
                "ref": r[i],
            }
        )
    return out


def angle_rows(t, res, dep_ic: dict, fps: float, clock_offset: float = 0.0):
    """Long table of BlazePose vs reference values at A / B points, window metrics and
    inclusion, for both configurations. Force-plate IC t sits on video frame
    t * fps + clock_offset (D-011; 0 = uncorrected)."""
    ref = res["angles"].get("reference")
    rows, windows, incl = [], [], []
    if ref is None:
        return rows, windows, incl
    fa = {s: ex.frame_of_time(getattr(t, f"ic_time_{s}") + clock_offset / fps, fps) for s in SIDES}
    ref_kf = {s: ev.kfmax(ref[f"knee_flexion_{s}"], fa[s], fps) for s in SIDES}
    near = src.SIDE_WORD[t.near_side]
    base = {"subject": t.subject_id, "trial": t.trial_id, "variant": t.variant}
    for config in ("two_view", "single_view"):
        a = res["angles"].get(config)
        if a is None:
            continue
        sides = (near,) if config == "two_view" else SIDES
        fb = {s: dep_ic.get((t.subject_id, t.trial_id, s)) for s in SIDES}
        knees = ["knee_flexion"] + (
            ["knee_flexion_foreshortening"] if config == "single_view" else []
        )
        for s in SIDES:
            for m in SIDED + knees[1:]:
                if (m.startswith("knee_flexion") or m == "hip_flexion") and s not in sides:
                    continue
                rm = "knee_flexion" if m.startswith("knee_flexion") else m
                bp_s, ref_s = a[f"{m}_{s}"], ref[f"{rm}_{s}"]
                for point, f in (("A_IC", fa[s]), ("B_IC", fb[s])):
                    rows.append(
                        {
                            **base,
                            "config": config,
                            "foot": s,
                            "measure": m,
                            "point": point,
                            "bp": at(bp_s, f),
                            "ref": at(ref_s, fa[s]),
                        }
                    )
                if m.startswith("knee_flexion"):
                    for point, f in (("A_KFMAX", fa[s]), ("B_KFMAX", fb[s])):
                        k = ev.kfmax(bp_s, f, fps) if f is not None else ev.Event(None, "NO_IC")
                        rows.append(
                            {
                                **base,
                                "config": config,
                                "foot": s,
                                "measure": m,
                                "point": point,
                                "bp": at(bp_s, k.frame),
                                "ref": at(ref_s, ref_kf[s].frame),
                            }
                        )
            # Valgus change (FPPA, medial knee offset), both feet from Cam2. A: plate IC ->
            # reference KFmax on both sides. B: detected IC -> this config's own KFmax.
            kf_b = ev.kfmax(a[f"knee_flexion_{s}"], fb[s], fps).frame if fb[s] is not None else None
            if kf_b is None and fb[s] is not None:  # far side in two_view: no own knee series
                kf_b = ev.kfmax(ref[f"knee_flexion_{s}"], fa[s], fps).frame
            for m in ("fppa", "knee_medial_offset"):
                rows += change_rows(
                    base,
                    config,
                    s,
                    a[f"{m}_{s}"],
                    ref[f"{m}_{s}"],
                    m,
                    "A",
                    fa[s],
                    ref_kf[s].frame,
                    fa[s],
                    ref_kf[s].frame,
                )
                rows += change_rows(
                    base,
                    config,
                    s,
                    a[f"{m}_{s}"],
                    ref[f"{m}_{s}"],
                    m,
                    "B",
                    fb[s],
                    kf_b,
                    fa[s],
                    ref_kf[s].frame,
                )
        fa_t = min(fa.values())
        fb_t = min([f for f in fb.values() if f is not None], default=None)
        for m in TRIAL_LEVEL:
            for point, f in (("A_IC", fa_t), ("B_IC", fb_t)):
                rows.append(
                    {
                        **base,
                        "config": config,
                        "foot": "trial",
                        "measure": m,
                        "point": point,
                        "bp": at(a[m], f),
                        "ref": at(ref[m], fa_t),
                    }
                )
        # Waveforms: force-plate IC -> latest reference KFmax.
        end = max([k.frame for k in ref_kf.values() if k.ok], default=None)
        if end is not None and end > fa_t:
            names = [(f"{m}_{s}", f"{m}_{s}") for m in SIDED for s in SIDES] + [
                (m, m) for m in TRIAL_LEVEL
            ]
            for bp_name, ref_name in names:
                if bp_name.startswith(("knee_flexion", "hip_flexion")) and bp_name[-1] not in sides:
                    continue
                x = nm.resample(a[bp_name], fa_t, end, a.frame)
                y = nm.resample(ref[ref_name], fa_t, end, ref.frame)
                windows.append(
                    {
                        **base,
                        "config": config,
                        "measure": bp_name,
                        "r": ag.pearson_r(x, y),
                        "rmse": ag.rmse(x, y),
                        "n": int(np.sum(np.isfinite(x) & np.isfinite(y))),
                    }
                )
        # Inclusion: deployment phase (primary) and force-plate phase, both gates.
        dep_kf = {
            s: ev.kfmax(a[f"knee_flexion_{s}"], fb[s], fps).frame
            for s in sides
            if fb[s] is not None
        }
        phases = {
            "deployment": nm.landing_window({s: fb[s] for s in sides}, dep_kf),
            "force_plate": nm.landing_window(
                {s: fa[s] for s in SIDES}, {s: k.frame for s, k in ref_kf.items()}
            ),
        }
        for gate in ("per_view", "spec"):
            gaps = res["gaps"][gate]["frontal"] + (
                res["gaps"][gate]["lateral"] if config == "two_view" else []
            )
            for phase, win in phases.items():
                reason = win if isinstance(win, str) else nm.inclusion(gaps, *win)
                incl.append(
                    {
                        **base,
                        "config": config,
                        "gate": gate,
                        "phase": phase,
                        "included": reason is None,
                        "reason": reason,
                        "start": None if isinstance(win, str) else win[0],
                        "end": None if isinstance(win, str) else win[1],
                    }
                )
    return rows, windows, incl


def summarise_angles(df: pd.DataFrame, keys: list[str]) -> pd.DataFrame:
    out = []
    for k, grp in df.groupby(keys):
        out.append(
            {
                **dict(zip(keys, k if isinstance(k, tuple) else (k,), strict=True)),
                **ag.summary(grp.bp, grp.ref),
            }
        )
    return pd.DataFrame(out)


# ---------------------------------------------------------------- main


def main() -> None:
    global OUT
    per_camera = "--per-camera" in sys.argv  # D-025
    control = "--control-pooled" in sys.argv  # D-025 control: must reproduce synced/
    synced = "--synced" in sys.argv or per_camera
    trials = trials_table()
    assert len(trials) == 54, len(trials)
    fps = float(trials.fps.iloc[0])
    assert (trials.fps == fps).all()
    results, all_events, obl, excl = {}, [], [], []
    offsets, status = {}, {}
    lat_shift, lat_status, agrees = {}, {}, set()
    if per_camera:
        _check_shift_lateral()
        OUT = PER_CAMERA / ("control_pooled" if control else "synced_per_camera")
        pc = pd.read_csv(PER_CAMERA / "per_camera_offsets.csv")
        val = json.loads((PER_CAMERA / "per_camera_validation.json").read_text())["validation"]
        lateral_ok = val["lateral_vs_ik (independent)"]["pass"]  # D-025 d: else no two_view
        if control:  # pooled D-011 offset on both cameras, no lateral shift
            pooled = pd.read_csv(HERE / "clock_offsets.csv")
            pc = pc.drop(columns=["status_pooled"]).merge(pooled, on=["subject", "trial"])
            pc["L_f"], pc["d_round"] = pc.offset_frames, 0
            pc["status_f"] = pc["status_l"] = pc.status
            lateral_ok = True
        for r in pc.itertuples():
            k = (r.subject, r.trial)
            for cam, st, iqr in (("frontal", r.status_f, r.iqr_f), ("lateral", r.status_l, r.iqr_l)):
                if st == "OFFSET_UNRESOLVED":
                    excl.append((r.subject, r.trial, cam, "clock_offset_per_camera", st,
                                 f"IQR of the {cam} camera's track lags {iqr:.2f} frames"))  # fmt: skip
            if r.status_f == "OFFSET_UNRESOLVED":
                continue
            offsets[k], status[k] = float(r.L_f), r.status_f
            if lateral_ok and r.status_l != "OFFSET_UNRESOLVED":
                lat_shift[k], lat_status[k] = int(r.d_round), r.status_l
            if not control and r.frontal_check_agrees:
                agrees.add(k)
        trials = trials[
            [(s, t) in offsets for s, t in zip(trials.subject_id, trials.trial_id, strict=True)]
        ]
    elif synced:
        # D-011: apply only if the pre-registered validation gate passed.
        gate = json.loads((HERE / "clock_offset_validation.json").read_text())
        if not gate["gate_pass"]:
            raise SystemExit("D-011 validation gate failed: offsets are not applied (option 3).")
        OUT = HERE / "synced"
        co = pd.read_csv(HERE / "clock_offsets.csv")
        for r in co.itertuples():
            status[(r.subject, r.trial)] = r.status
            if r.status == "OFFSET_UNRESOLVED":
                excl.append(
                    (
                        r.subject,
                        r.trial,
                        "",
                        "clock_offset",
                        r.status,
                        f"IQR of track lags {r.iqr_frames:.2f} frames",
                    )
                )
            else:
                offsets[(r.subject, r.trial)] = float(r.offset_frames)
        trials = trials[
            [(s, t) in offsets for s, t in zip(trials.subject_id, trials.trial_id, strict=True)]
        ]
    (OUT / "plots").mkdir(parents=True, exist_ok=True)
    for t in trials.itertuples():
        key = (t.subject_id, t.trial_id)
        res = process_trial(t, offsets.get(key, 0.0), lat_shift.get(key) if per_camera else 0)
        results[(t.subject_id, t.trial_id)] = res
        all_events += res["events"]
        obl.append(res["obliquity"])
        for config, msg in res["errors"]:
            excl.append(
                (t.subject_id, t.trial_id, config, "kinematics", "DEGENERATE_GEOMETRY", msg)
            )
        print(f"{t.subject_id} {t.trial_id}: forward_ok={res['forward_ok']} errors={res['errors']}")

    events, ev_summary, winner = event_tables(pd.DataFrame(all_events), fps)
    events.to_csv(OUT / "events.csv", index=False)
    ev_summary.round(2).to_csv(OUT / "event_summary.csv", index=False)
    lr = lr_offsets(events, fps)
    lr.round(2).to_csv(OUT / "lr_offset.csv", index=False)

    win = events[(events.source == "bp_frontal") & (events.candidate == winner)]
    dep_ic = {
        (r.subject, r.trial, r.foot): (
            None if np.isnan(r.frame_corrected) else int(r.frame_corrected)
        )
        for r in win.itertuples()
    }
    for r in win[win.frame.isna()].itertuples():
        excl.append((r.subject, r.trial, "Cam2", "events", r.reason, f"foot {r.foot}, {winner}"))

    rows, windows, incl = [], [], []
    for t in trials.itertuples():
        a, b, c = angle_rows(
            t,
            results[(t.subject_id, t.trial_id)],
            dep_ic,
            fps,
            offsets.get((t.subject_id, t.trial_id), 0.0),
        )
        rows += a
        windows += b
        incl += c
    angles = pd.DataFrame(rows)
    incl_df = pd.DataFrame(incl)
    incl_df.to_csv(OUT / "inclusion.csv", index=False)
    inc = (
        incl_df[(incl_df.gate == "per_view") & (incl_df.phase == "deployment")]
        .set_index(["subject", "trial", "config"])
        .included
    )
    angles["included"] = [
        bool(inc.get((r.subject, r.trial, r.config), False)) for r in angles.itertuples()
    ]
    angles["subject_flag"] = np.where(angles.subject == FLAG, "flag: frontal tracking (T13a)", "")
    angles["offset_status"] = [
        status.get((s, t), "") for s, t in zip(angles.subject, angles.trial, strict=True)
    ]
    if per_camera:  # a two_view row is RESOLVED only if both cameras are
        tv = angles.config == "two_view"
        angles.loc[tv, "offset_status"] = [
            st if st != "RESOLVED" else lat_status.get((s, t), "")
            for s, t, st in zip(angles.subject[tv], angles.trial[tv], angles.offset_status[tv], strict=True)
        ]
    angles.round(3).to_csv(OUT / "angles_at_events.csv", index=False)
    for r in incl_df[(incl_df.phase == "deployment") & ~incl_df.included].itertuples():
        excl.append(
            (
                r.subject,
                r.trial,
                r.config,
                f"landing_inclusion_{r.gate}",
                r.reason,
                f"landing phase frames {r.start}-{r.end}",
            )
        )

    summ = pd.concat(
        [
            summarise_angles(angles, ["config", "measure", "point"]).assign(subset="all"),
            summarise_angles(angles[angles.included], ["config", "measure", "point"]).assign(
                subset="included"
            ),
            summarise_angles(angles, ["config", "measure", "point", "variant"]).assign(
                subset="all"
            ),
        ]
        + (
            [
                summarise_angles(
                    angles[angles.offset_status == "RESOLVED"], ["config", "measure", "point"]
                ).assign(subset="resolved_only")
            ]
            if synced
            else []
        )
    )
    summ.round(3).to_csv(OUT / "angle_summary.csv", index=False)
    by_subj = summarise_angles(
        angles[angles.point.isin(["A_IC", "A_KFMAX", "B_IC"])],
        ["config", "measure", "point", "subject"],
    )
    by_subj["flag"] = np.where(by_subj.subject == FLAG, "flag: frontal tracking (T13a)", "")
    by_subj.round(3).to_csv(OUT / "angle_by_subject.csv", index=False)
    wdf = pd.DataFrame(windows)
    wdf.round(3).to_csv(OUT / "window_metrics.csv", index=False)
    obl_df = pd.DataFrame(obl)
    obl_df.round(2).to_csv(OUT / "obliquity.csv", index=False)

    path = paths.MANIFESTS / "exclusions.csv"
    old = pd.read_csv(path, dtype=str).fillna("")
    if per_camera:  # D-025 owns only its own stage; D-011's clock_offset rows stay
        excl = [e for e in excl if e[3] == "clock_offset_per_camera"]
        old = old[old.stage != "clock_offset_per_camera"]
    elif synced:  # the uncorrected run owns the other stages; this run only adds clock_offset
        excl = [e for e in excl if e[3] == "clock_offset"]
        old = old[old.stage != "clock_offset"]
    else:
        old = old[~old.stage.isin(STAGES)]
    if not control:
        pd.concat([old, pd.DataFrame(excl, columns=old.columns)]).to_csv(path, index=False)

    # G0 rows
    def pick(config, measure, point, subset="all"):
        s = summ[
            (summ.config == config)
            & (summ.measure == measure)
            & (summ.point == point)
            & (summ.subset == subset)
            & summ.get("variant", pd.Series(dtype=str)).isna()
        ]
        return s.iloc[0].to_dict() if len(s) else {}

    win_row = ev_summary[
        (ev_summary.source == "bp_frontal")
        & (ev_summary.candidate == winner)
        & (ev_summary.correction == "loso_corrected")
        & (ev_summary.variant == "all")
    ]
    g0 = {
        "winner": winner,
        "row2_pct_within_2": float(win_row.pct_within_2.iloc[0]),
        "row2_pass": bool(win_row.pct_within_2.iloc[0] >= 90),
        "row3": {c: pick(c, "knee_flexion", "A_IC") for c in ("two_view", "single_view")},
        "row3_foreshortening": pick("single_view", "knee_flexion_foreshortening", "A_IC"),
    }
    near_pairs = angles[(angles.measure == "knee_flexion")].pivot_table(
        index=["subject", "trial", "foot", "point"], columns="config", values="bp", aggfunc="first"
    )
    refs = (
        angles[angles.measure == "knee_flexion"]
        .groupby(["subject", "trial", "foot", "point"])
        .ref.first()
    )
    near_pairs = near_pairs.join(refs).dropna(subset=["two_view"])
    penalty = {}
    for point in ("A_IC", "A_KFMAX"):
        p = near_pairs.xs(point, level="point")
        tv, sv = ag.summary(p.two_view, p.ref), ag.summary(p.single_view, p.ref)
        penalty[point] = {
            "two_view": tv,
            "single_view": sv,
            "delta_mae": sv["mae"] - tv["mae"],
            "delta_r": sv["r"] - tv["r"],
            "delta_icc": sv["icc_2_1"] - tv["icc_2_1"],
        }
    g0["row4_single_view_penalty_near_feet"] = penalty
    if synced:
        res_ev = events[events.subject.astype(str).str.len() > 0].copy()
        keep = [
            status.get((s, t)) == "RESOLVED"
            for s, t in zip(res_ev.subject, res_ev.trial, strict=True)
        ]
        _, ev_res, winner_res = event_tables(
            res_ev[keep]
            .drop(columns=["error_ms", "offset_frames", "frame_corrected", "error_corrected_ms"])
            .reset_index(drop=True),
            fps,
        )
        ev_res.round(2).to_csv(OUT / "event_summary_resolved_only.csv", index=False)
        g0["resolved_only"] = {
            "winner": winner_res,
            "row2_pct_within_2": float(
                ev_res[
                    (ev_res.source == "bp_frontal")
                    & (ev_res.candidate == winner)
                    & (ev_res.correction == "loso_corrected")
                    & (ev_res.variant == "all")
                ].pct_within_2.iloc[0]
            ),
            "row3": {
                c: pick(c, "knee_flexion", "A_IC", "resolved_only")
                for c in ("two_view", "single_view")
            },
        }
        if per_camera and not control:
            # D-025 e: row 2 again, only on trials whose frontal offset agrees with
            # lag_vs_ik + sync lag(k = 0). Partly derived from the sync, not independent.
            keep = [(s, t) in agrees for s, t in zip(res_ev.subject, res_ev.trial, strict=True)]
            _, ev_chk, winner_chk = event_tables(
                res_ev[keep]
                .drop(columns=["error_ms", "offset_frames", "frame_corrected", "error_corrected_ms"])
                .reset_index(drop=True),
                fps,
            )
            ev_chk.round(2).to_csv(OUT / "event_summary_frontal_check.csv", index=False)
            sel = ev_chk[(ev_chk.source == "bp_frontal") & (ev_chk.correction == "loso_corrected")
                         & (ev_chk.variant == "all")].set_index("candidate")  # fmt: skip
            g0["row2_with_frontal_check"] = {
                "label": "partly derived from the sync, not independent",
                "n_trials": len(agrees & set(offsets)),
                "winner": winner_chk,
                "pct_within_2": {c: float(sel.pct_within_2[c]) for c in sel.index},
            }
            g0["n_trials_two_view"] = len(lat_shift)
            g0["status_counts_lateral"] = pd.Series(lat_status).value_counts().to_dict()
        g0["n_trials_synced"] = len(trials)
        g0["status_counts"] = pd.Series(status).value_counts().to_dict()
    summary = {
        "g0": g0,
        "forward_axis_ok": int(sum(r["forward_ok"] for r in results.values())),
        "n_trials": len(trials),
        "degenerate": excl and [e for e in excl if e[4] == "DEGENERATE_GEOMETRY"],
        "window_median": wdf.groupby(["config", "measure"])[["r", "rmse"]]
        .median()
        .round(3)
        .reset_index()
        .to_dict(orient="records"),
    }
    (OUT / "summary.json").write_text(json.dumps(summary, indent=1, default=str))
    plots(events, angles, winner, fps)
    print(json.dumps(g0, indent=1, default=str))


def plots(events, angles, winner, fps):
    fig, axes = plt.subplots(1, 2, figsize=(12, 4.5), sharey=True)
    for ax, col, title in (
        (axes[0], "error_ms", "raw"),
        (axes[1], "error_corrected_ms", "LOSO corrected"),
    ):
        data, labels = [], []
        for s in ("bp_frontal", "bp_lateral", "mocap"):
            for c in ev.CANDIDATES:
                d = events[(events.source == s) & (events.candidate == c)][col].dropna()
                if len(d):
                    data.append(d)
                    labels.append(f"{s}\n{c}")
        ax.boxplot(data, tick_labels=labels, showfliers=False)
        ax.axhspan(-2000 / fps, 2000 / fps, color="green", alpha=0.1)
        ax.axhline(0, c="k", lw=0.8)
        ax.set_title(f"IC error vs force plate, {title} (green = +-2 frames)")
        ax.tick_params(axis="x", labelsize=6, rotation=90)
    axes[0].set_ylabel("detected - plate IC [ms]")
    fig.tight_layout()
    fig.savefig(OUT / "plots" / "ic_error.png", dpi=110)
    plt.close(fig)
    fig, axes = plt.subplots(1, 3, figsize=(15, 4.5), sharex=True, sharey=True)
    for ax, (config, m) in zip(
        axes,
        [
            ("two_view", "knee_flexion"),
            ("single_view", "knee_flexion"),
            ("single_view", "knee_flexion_foreshortening"),
        ],
        strict=True,
    ):
        d = angles[(angles.config == config) & (angles.measure == m) & (angles.point == "A_IC")]
        ax.scatter(d.ref, d.bp, s=12, c=np.where(d.subject == FLAG, "tab:red", "tab:blue"))
        lim = [-5, 70]
        ax.plot(lim, lim, "k--", lw=0.8)
        s = ag.summary(d.bp, d.ref)
        ax.set_title(
            f"{config} {m}\nat plate IC: r={s['r']:.2f}, MAE={s['mae']:.1f} deg, n={s['n']}"
        )
        ax.set_xlabel("IK knee flexion [deg]")
    axes[0].set_ylabel("BlazePose [deg] (red = subject 2)")
    fig.tight_layout()
    fig.savefig(OUT / "plots" / "knee_flexion_at_ic.png", dpi=110)
    plt.close(fig)


if __name__ == "__main__":
    main()
