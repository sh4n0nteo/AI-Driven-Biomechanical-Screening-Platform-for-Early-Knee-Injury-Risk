"""Browser pose parity (T20 part 1, D-019): browser landmarks vs the Python training path.

    cd ml && .venv/bin/python spikes/2026-10-15-browser-pose-parity/run.py

Reads the Python raw parquets (INTERIM/landmarks, T13a) and the browser runs written by
app/tool/pose_parity.mjs (INTERIM/browser_landmarks/<label>/<id>.json; labels cpu,
cpu_repeat, gpu). Writes per_clip.csv, per_landmark.csv, inclusion.csv and summary.json here.

Frame indices, timestamps and `detected` must be identical: any difference stops the run
(it is a bug, not a measurement). Inclusion and the video checklist are recomputed on both
landmark sets with the labels spike's own functions (per-view gate -> fill -> filter, D-009;
from_blazepose; landing window; CP1 inclusion rule, D-014 §7). The Python side is checked
against the stored baseline_scores.csv first, so the orchestration here is known to match.
"""

from __future__ import annotations

import importlib.util
import json
import math
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.config import PIPELINE
from aclscreen.errors import DegenerateGeometryError
from aclscreen.kinematics import normalise as nm
from aclscreen.labels import less_rules as lr
from aclscreen.labels.kinematics import SIDES, from_blazepose
from aclscreen.pose import extraction as ex
from aclscreen.pose import preprocess as pp

HERE = Path(__file__).resolve().parent
LABELS = HERE.parent / "2026-10-14-labels"
BROWSER = paths.INTERIM / "browser_landmarks"
REQ = list(PIPELINE.required_landmarks)
GATE = PIPELINE.visibility_gate
N = ex.N_LANDMARKS
CONFIGS = {"two_view": "two_view", "single_view_primary": "single_view"}  # labels spike names
CP1_MS_PER_FRAME = 40.0  # CP1 target for Heavy, ms/frame
NFR3_S = 15.0  # CP1 NFR3, seconds end to end
NFR3_FRAMES = 180  # a 3 s clip at 60 fps


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def py_raw(vid: str) -> pd.DataFrame:
    subject, trial, cam = vid.split("_")[:3]
    return pd.read_parquet(ex.landmark_path(paths.INTERIM, subject, trial, cam, filtered=False))


def browser_json(label: str, vid: str) -> dict | None:
    p = BROWSER / label / f"{vid}.json"
    return json.loads(p.read_text()) if p.exists() else None


def to_raw(js: dict, like: pd.DataFrame) -> pd.DataFrame:
    """Browser output in the Python raw schema (rows 0..n-1, decoded=False rows kept)."""
    r = js["result"]
    n = len(r["frames"])
    lm = np.array([math.nan if v is None else v for v in r["landmarks"]], float).reshape(n, N, 5)
    wl = np.array([math.nan if v is None else v for v in r["world"]], float).reshape(n, N, 3)
    df = like.copy()
    df.loc[:, ex.raw_columns()[4:]] = np.nan
    df["detected"] = False
    rows = df.index[df.frame.isin(r["frames"])]
    df.loc[rows, "detected"] = r["detected"]
    for i in range(N):
        for j, f in enumerate(ex.LANDMARK_FIELDS):
            df.loc[rows, ex.lm_col(i, f)] = lm[:, i, j]
        for j, f in enumerate(ex.WORLD_FIELDS):
            df.loc[rows, ex.wlm_col(i, f)] = wl[:, i, j]
    return df


def identity_check(py: pd.DataFrame, js: dict) -> list[str]:
    """Frame indices and timestamps must be identical (a difference is a bug). `detected` is
    model output, so it is measured (detected_diff), not checked here."""
    d = py[py.decoded]
    r = js["result"]
    if list(d.frame) != r["frames"]:
        return [f"frames differ ({len(d)} python, {len(r['frames'])} browser)"]
    if list(d.timestamp_ms) != r["timestampsMs"]:
        return ["timestamps differ"]
    return []


def arrays(df: pd.DataFrame) -> tuple[np.ndarray, np.ndarray]:
    d = df[df.decoded]
    lm = np.stack(
        [d[[ex.lm_col(i, f) for f in ex.LANDMARK_FIELDS]].to_numpy(float) for i in range(N)], 1
    )
    wl = np.stack(
        [d[[ex.wlm_col(i, f) for f in ex.WORLD_FIELDS]].to_numpy(float) for i in range(N)], 1
    )
    return lm, wl


def weakest_passes(lm: np.ndarray, landmarks) -> np.ndarray:
    v = lm[:, list(landmarks), 3]
    return np.where(np.isnan(v).any(1), False, np.nan_to_num(v).min(1) >= GATE)


def compare(a: pd.DataFrame, b: pd.DataFrame, width: int, height: int, gate_set) -> dict:
    """b relative to a, decoded frames where both detected a pose."""
    la, wa = arrays(a)
    lb, wb = arrays(b)
    px = np.hypot((lb[..., 0] - la[..., 0]) * width, (lb[..., 1] - la[..., 1]) * height)[:, REQ]
    vis = (lb[..., 3] - la[..., 3])[:, REQ]
    mm = np.linalg.norm(wb - wa, axis=2)[:, REQ] * 1000.0
    ga, gb = weakest_passes(la, gate_set), weakest_passes(lb, gate_set)
    sa, sb = weakest_passes(la, REQ), weakest_passes(lb, REQ)
    return {"px": px, "vis": vis, "mm": mm, "gate_flips": int((ga != gb).sum()),
            "gate_flips_spec": int((sa != sb).sum()), "frames": len(la)}  # fmt: skip


def stats(x: np.ndarray, prefix: str) -> dict:
    x = x[~np.isnan(x)]
    return {
        f"{prefix}_median": float(np.median(x)),
        f"{prefix}_p95": float(np.percentile(x, 95)),
        f"{prefix}_max": float(np.max(x)),
    }


def trial_outcome(f_raw, l_raw, t, view: str) -> tuple[str | None, dict]:
    """(inclusion reason or None, checklist items) exactly as the labels spike's baseline_scores."""
    f_pv, f_gaps = pp.preprocess_raw(f_raw, t.fps, PIPELINE.gate_landmarks("frontal", None))
    l_pv, l_gaps = pp.preprocess_raw(l_raw, t.fps, PIPELINE.gate_landmarks("lateral", t.near_side))
    try:
        k = from_blazepose(
            f_pv, l_pv, t.near_side, t.width, t.height, t.fps, view, descent_rule="d010"
        )  # D-032: frozen result, pinned to the D-010 descent
    except DegenerateGeometryError:
        return "DEGENERATE_GEOMETRY", {}
    ic = {s: None if k.ic_time_s[s] is None else round(k.ic_time_s[s] * t.fps) for s in SIDES}
    kf = {s: None if k.kfmax_time_s[s] is None else round(k.kfmax_time_s[s] * t.fps) for s in SIDES}
    win = nm.landing_window(ic, kf)
    gaps = f_gaps + (l_gaps if view == "two_view" else [])
    reason = win if isinstance(win, str) else nm.inclusion(gaps, *win)
    return reason, lr.score(k)


def main() -> None:
    lab = _module(LABELS / "run.py", "labels_run")
    trials = lab._t13b().trials_table()
    jobs = json.loads((paths.INTERIM / "browser_clips" / "jobs.json").read_text())["jobs"]
    ids = [j["id"] for j in jobs if not j["id"].endswith("_rot90")]
    labels = [p.name for p in sorted(BROWSER.iterdir()) if p.is_dir()]
    roles = {}
    for t in trials.itertuples():
        roles[f"{t.subject_id}_{t.trial_id}_{t.frontal_cam}"] = ("frontal", None)
        roles[f"{t.subject_id}_{t.trial_id}_{t.lateral_cam}"] = ("lateral", t.near_side)

    # 1. Identity (frames, timestamps, detected) and per-clip deltas.
    clip_rows, lm_rows, raws, problems = [], [], {}, []
    for label in labels:
        for vid in ids:
            js = browser_json(label, vid)
            if js is None or js["state"] != "done":
                problems.append(f"{label}/{vid}: {'missing' if js is None else js.get('failure')}")
                continue
            py = py_raw(vid)
            bad = identity_check(py, js)
            problems += [f"{label}/{vid}: {b}" for b in bad]
            if bad:
                continue
            meta = ex.read_meta(ex.landmark_path(paths.INTERIM, *vid.split("_"), filtered=False))
            br = to_raw(js, py)
            raws[(label, vid)] = br
            role, near = roles[vid]
            c = compare(py, br, meta["width"], meta["height"], PIPELINE.gate_landmarks(role, near))
            r = js["result"]
            n = len(r["frames"])
            pdet, bdet = py[py.decoded].detected.to_numpy(), np.array(r["detected"])
            load, ms = r["modelLoadMs"], js["elapsedMs"]
            clip_rows.append({
                "label": label, "id": vid, "role": role, "frames": n,
                "detected_only_python": int((pdet & ~bdet).sum()),
                "detected_only_browser": int((~pdet & bdet).sum()),
                **stats(c["px"], "px"), **stats(np.abs(c["vis"]), "abs_dvis"),
                "dvis_mean": float(np.nanmean(c["vis"])), **stats(c["mm"], "world_mm"),
                "gate_flips_per_view": c["gate_flips"], "gate_flips_spec": c["gate_flips_spec"],
                "infer_ms_median": float(np.median(r["inferMs"])),
                "model_load_ms": r["modelLoadMs"], "elapsed_s": js["elapsedMs"] / 1000,
                "elapsed_s_180_frames": (load + (ms - load) * NFR3_FRAMES / n) / 1000,
                "browser": js["browser"],
            })  # fmt: skip
            for j, i in enumerate(REQ):
                lm_rows.append({"label": label, "id": vid, "landmark": i, "px": c["px"][:, j],
                                "vis": np.abs(c["vis"][:, j])})  # fmt: skip
    if any("differ" in p for p in problems):
        raise SystemExit(
            "Frame identity broken (a bug to fix, not a result):\n" + "\n".join(problems)
        )

    per_clip = pd.DataFrame(clip_rows)
    per_clip.to_csv(HERE / "per_clip.csv", index=False, float_format="%.4f")
    per_landmark = []
    for (label, i), g in pd.DataFrame(lm_rows).groupby(["label", "landmark"]):
        px, vis = np.concatenate(list(g.px)), np.concatenate(list(g.vis))
        per_landmark.append(
            {"label": label, "landmark": i, **stats(px, "px"), **stats(vis, "abs_dvis")}
        )
    pd.DataFrame(per_landmark).to_csv(HERE / "per_landmark.csv", index=False, float_format="%.4f")

    # 2. Inclusion and checklist items, Python vs each browser run.
    stored = pd.read_csv(LABELS / "baseline_scores.csv").set_index(["subject", "trial", "config"])
    inc_rows = []
    for t in trials.itertuples():
        fv, lv = (
            f"{t.subject_id}_{t.trial_id}_{t.frontal_cam}",
            f"{t.subject_id}_{t.trial_id}_{t.lateral_cam}",
        )
        py_f, py_l = py_raw(fv), py_raw(lv)
        for config, view in CONFIGS.items():
            ref_reason, ref_items = trial_outcome(py_f, py_l, t, view)
            want = stored.loc[(t.subject_id, t.trial_id, config)]
            if bool(want.included) != (ref_reason is None):
                raise SystemExit(
                    f"{fv} {config}: recomputed Python inclusion differs from baseline_scores.csv"
                )
            for label in labels:
                if (label, fv) not in raws or (label, lv) not in raws:
                    continue
                reason, items = trial_outcome(raws[(label, fv)], raws[(label, lv)], t, view)
                flips = [n for n in ref_items if ref_items[n] != items.get(n)]
                inc_rows.append({
                    "label": label, "subject": t.subject_id, "trial": t.trial_id, "config": config,
                    "python_included": ref_reason is None, "browser_included": reason is None,
                    "python_reason": ref_reason, "browser_reason": reason,
                    "items_flipped": " ".join(map(str, flips)),
                    "python_total": lr.total(ref_items) if ref_items else None,
                    "browser_total": lr.total(items) if items else None,
                })  # fmt: skip
    inclusion = pd.DataFrame(inc_rows)
    inclusion.to_csv(HERE / "inclusion.csv", index=False)

    # 3. Determinism floor and the rotation fixture.
    floor = {}
    if "cpu_repeat" in labels:
        diffs = [np.nanmax(np.abs(arrays(raws[("cpu", v)])[0] - arrays(raws[("cpu_repeat", v)])[0]))
                 for v in ids if ("cpu", v) in raws and ("cpu_repeat", v) in raws]  # fmt: skip
        floor = {"clips": len(diffs), "max_abs_diff": float(np.max(diffs))}
    rot = {}
    rjs = browser_json("cpu", "subject2_DJ1_Cam2_rot90")
    if rjs is not None and ("cpu", "subject2_DJ1_Cam2") in raws:
        if rjs["state"] != "done":
            rot = {"state": rjs["state"], "failure": rjs.get("failure")}
        else:
            base = raws[("cpu", "subject2_DJ1_Cam2")]
            c = compare(base, to_raw(rjs, base), 720, 1280, REQ)
            rot = {
                "width_height": [rjs["result"]["width"], rjs["result"]["height"]],
                **stats(c["px"], "px_vs_upright"),
            }

    summary = {
        "problems": problems,
        "determinism_cpu_vs_cpu_repeat": floor,
        "rotation_fixture": rot,
    }
    py_ms = pd.read_parquet(paths.INTERIM / "landmarks" / "_cpu_ms.parquet").ms
    summary["python_cpu_ms_per_frame"] = {
        "median": float(py_ms.median()),
        "q1": float(py_ms.quantile(0.25)),
        "q3": float(py_ms.quantile(0.75)),
    }
    for label, g in per_clip.groupby("label"):
        ms = np.concatenate([browser_json(label, v)["result"]["inferMs"] for v in g.id])
        inc = inclusion[inclusion.label == label]
        pooled = pd.DataFrame(lm_rows)
        pooled = pooled[pooled.label == label]
        px = np.concatenate(list(pooled.px))
        vis = np.concatenate(list(pooled.vis))
        summary[label] = {
            "clips": len(g),
            "browser": g.browser.iloc[0],
            **stats(px, "px"),
            **stats(vis, "abs_dvis"),
            "world_mm_median_of_clip_medians": float(g.world_mm_median.median()),
            "world_mm_max": float(g.world_mm_max.max()),
            "gate_flips_per_view": int(g.gate_flips_per_view.sum()),
            "gate_flips_spec": int(g.gate_flips_spec.sum()),
            "frames": int(g.frames.sum()),
            "detected_only_python": int(g.detected_only_python.sum()),
            "detected_only_browser": int(g.detected_only_browser.sum()),
            "clips_with_detection_diff": int(
                ((g.detected_only_python + g.detected_only_browser) > 0).sum()
            ),
            "infer_ms": {
                "median": float(np.median(ms)),
                "q1": float(np.percentile(ms, 25)),
                "q3": float(np.percentile(ms, 75)),
                "target": CP1_MS_PER_FRAME,
            },  # fmt: skip
            "model_load_ms_median": float(g.model_load_ms.median()),
            "elapsed_s": {"median": float(g.elapsed_s.median()), "max": float(g.elapsed_s.max())},
            "elapsed_s_180_frames": {
                "median": float(g.elapsed_s_180_frames.median()),
                "max": float(g.elapsed_s_180_frames.max()),
                "target": NFR3_S,
            },  # fmt: skip
            "inclusion_changed": {
                c: int((s.python_included != s.browser_included).sum())
                for c, s in inc.groupby("config")
            },
            "included": {
                c: [int(s.python_included.sum()), int(s.browser_included.sum())]
                for c, s in inc.groupby("config")
            },
            "trials_with_item_flips": {
                c: int((s.items_flipped != "").sum()) for c, s in inc.groupby("config")
            },
            "total_changed": {
                c: int((s.python_total != s.browser_total).sum()) for c, s in inc.groupby("config")
            },
        }
    (HERE / "summary.json").write_text(json.dumps(summary, indent=1, default=str))
    print(json.dumps(summary, indent=1, default=str))


if __name__ == "__main__":
    main()
