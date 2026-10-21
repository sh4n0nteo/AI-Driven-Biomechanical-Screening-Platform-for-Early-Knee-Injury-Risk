"""D-025 f: how much each features_v1b two_view column would move if the lateral camera were
read at the aligned instant. Report only: nothing is retrained, no v1c decision.

    cd ml && .venv/bin/python spikes/2026-10-18-per-camera-offsets/feature_shift.py

Per two-view trial the lateral table is moved onto the frontal axis (run.py shift_lateral, as
the app's alignLateral) by
  - "sync": the app sync's lag at shift 0 (P9 shift_cases.csv, GPU landmarks), primary: what
    the app does at run time;
  - "d011": round_half_up(L_f - L_l) from per_camera_offsets.csv (both cameras usable).
Rows rebuilt with build_features' path (from_blazepose + feature_row) on the browser-CPU
landmarks model D was fit on (D-022) and on the GPU landmarks. Controls: shift 0 reproduces the
stored parquet rows exactly; a non-zero shift changes some row.
Writes feature_shift_rows.csv (long: trial, source, lag kind, feature, stored, aligned, delta)
and feature_shift_rank.csv.
"""

from __future__ import annotations

import importlib.util
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.features import matrix as fm
from aclscreen.kinematics import sources as src
from aclscreen.labels.kinematics import from_blazepose

HERE = Path(__file__).resolve().parent
SPIKES = HERE.parent
SAGITTAL = [
    "knee_flex_ic", "knee_flex_kfmax", "knee_flex_disp", "hip_flex_ic", "hip_flex_kfmax",
    "hip_flex_disp", "trunk_flex_ic", "trunk_flex_kfmax", "trunk_flex_disp",
    "sagittal_disp_total", "foot_angle_ic", "time_to_kfmax_ms",
]  # fmt: skip
TOP_SHAP = 10


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def row(t, f_pv, l_pv) -> dict:
    k = from_blazepose(
        f_pv, l_pv, t.near_side, t.width, t.height, t.fps, "two_view", descent_rule="d010"
    )  # D-032: frozen result, pinned to the D-010 descent
    a = src.two_view(f_pv, l_pv, t.near_side, t.width, t.height, t.fps)
    return fm.feature_row(k, a)


def main() -> None:
    bf = _module(SPIKES / "2026-10-15-model-v1" / "build_features.py", "build_features")
    t13b = _module(SPIKES / "2026-10-14-kinematics-events" / "run.py", "t13b_run")
    lab = _module(bf.LABELS_SPIKE / "run.py", "labels_run")
    trials = lab._t13b().trials_table()

    cases = pd.read_csv(SPIKES / "2026-10-17-two-view-sync" / "shift_cases.csv",
                        dtype={"recovered_lag": "Int64"})  # fmt: skip
    k0 = cases[cases["shift"] == 0].set_index("trial")
    pc = pd.read_csv(HERE / "per_camera_offsets.csv")
    usable = pc[(pc.status_f != "OFFSET_UNRESOLVED") & (pc.status_l != "OFFSET_UNRESOLVED")]
    d011 = {f"{r.subject}_{r.trial}": int(r.d_round) for r in usable.itertuples()}

    long, changed_any = [], False
    for source in ("browser_cpu", "browser_gpu"):
        stored = pd.read_parquet(bf.output_path("two_view", source)).set_index(
            ["subject_id", "trial_id"]
        )
        root = bf.landmark_root(source)
        for t in trials.itertuples():
            name = f"{t.subject_id}_{t.trial_id}"
            if (t.subject_id, t.trial_id) not in stored.index:  # excluded when v1b was built
                continue
            f_pv, _ = lab.per_view(t.subject_id, t.trial_id, t.frontal_cam, "frontal", None, t.fps, root)
            l_pv, _ = lab.per_view(
                t.subject_id, t.trial_id, t.lateral_cam, "lateral", t.near_side, t.fps, root
            )
            base = stored.loc[(t.subject_id, t.trial_id)]
            # Control: no shift reproduces the stored row exactly (NaN where it is NaN).
            r0 = row(t, f_pv, l_pv)
            np.testing.assert_array_equal(
                np.array([r0[c] for c in fm.FEATURES], float), base[fm.FEATURES].to_numpy(float),
                err_msg=f"{source} {name}: shift 0 does not reproduce the stored row",
            )  # fmt: skip
            sync_lag = k0.recovered_lag.get(name)
            lags = {"sync": None if pd.isna(sync_lag) else int(sync_lag), "d011": d011.get(name)}
            for kind, lag in lags.items():
                if lag is None:
                    continue
                frames = f_pv.frame.to_numpy()
                l_al, _ = t13b.shift_lateral(l_pv, [], lag, frames)
                r = row(t, f_pv, l_al)
                for c in fm.FEATURES:
                    a, b = float(base[c]), float(r[c])
                    delta = b - a if np.isfinite(a) and np.isfinite(b) else np.nan
                    nan_changed = np.isfinite(a) != np.isfinite(b)
                    changed_any |= bool(lag != 0 and (nan_changed or (np.isfinite(delta) and delta != 0)))
                    long.append({"trial": name, "source": source, "lag_kind": kind, "lag_frames": lag,
                                 "lag_ms": 1000 * lag / t.fps, "included": bool(base.included),
                                 "feature": c, "stored": a, "aligned": b, "delta": delta,
                                 "nan_changed": nan_changed})  # fmt: skip
            print(source, name, lags)
    assert changed_any, "positive control: a non-zero shift changed nothing"
    df = pd.DataFrame(long)
    df.to_csv(HERE / "feature_shift_rows.csv", index=False)

    shap = pd.read_csv(SPIKES / "2026-10-15-model-v1b-browser" / "shap_main.csv")
    shap_rank = {f: i + 1 for i, f in enumerate(shap.sort_values("mean_abs_shap", ascending=False).feature)}
    rank = []
    for (source, kind, c), g in df.groupby(["source", "lag_kind", "feature"]):
        inc = g[g.included]
        sd = float(g.stored[g.included].std())
        ad = inc.delta.abs()
        rank.append({"source": source, "lag_kind": kind, "feature": c,
                     "sagittal": c in SAGITTAL, "n_rows": len(inc),
                     "n_changed": int(((ad > 1e-9) | inc.nan_changed).sum()),
                     "n_nan_changed": int(inc.nan_changed.sum()),
                     "median_abs_delta": float(ad.median()), "p90_abs_delta": float(ad.quantile(0.9)),
                     "max_abs_delta": float(ad.max()), "sd_stored": sd,
                     "median_abs_delta_over_sd": float(ad.median() / sd) if sd > 0 else np.nan,
                     "shap_rank": shap_rank.get(c), "top_shap": shap_rank.get(c, 99) <= TOP_SHAP})  # fmt: skip
    rk = pd.DataFrame(rank).sort_values(
        ["source", "lag_kind", "median_abs_delta_over_sd"], ascending=[True, True, False]
    )
    rk.round(4).to_csv(HERE / "feature_shift_rank.csv", index=False)
    show = rk[(rk.source == "browser_cpu") & (rk.lag_kind == "sync") & rk.sagittal]
    print(show.round(3).to_string(index=False))


if __name__ == "__main__":
    main()
