"""D-025 a-d: per-camera clock offsets, validation checks, and the P9 shift-test re-score.

    cd ml && .venv/bin/python spikes/2026-10-18-per-camera-offsets/per_camera.py

Reads only committed CSVs: D-011's per-track lags (clock_offset_tracks.csv, sync_lag.csv) and
the P9 shift cases (2026-10-17-two-view-sync/shift_cases.csv). Re-estimates nothing.
Writes per_camera_offsets.csv, per_camera_validation.json, rescore_cases.csv, rescore.json.

Conventions: D-011 offset L_cam means that camera's frame i shows mocap time (i - L_cam) / fps.
d = L_f - L_l is D-023's lag: lateral frame j shows the instant of frontal frame j + d.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen.data import opencap_sync as sy

HERE = Path(__file__).resolve().parent
D011 = HERE.parent / "2026-10-14-kinematics-events"
P9 = HERE.parent / "2026-10-17-two-view-sync"
GATE_R, GATE_MEDIAN_DIFF = 0.90, 1.0  # D-011's gate, unchanged (D-025 d)
USABLE = (sy.RESOLVED, sy.OFFSET_IMPRECISE)


def round_half_up(x: float) -> int:
    """D-011's frame-lookup rounding."""
    return math.floor(x + 0.5)


def per_camera() -> pd.DataFrame:
    tracks = pd.read_csv(D011 / "clock_offset_tracks.csv")
    rows = []
    for (s, t), grp in tracks.groupby(["subject", "trial"], sort=True):
        row = {"subject": s, "trial": t}
        for role, k in (("frontal", "f"), ("lateral", "l")):
            # D-011's rule: edge lags are kept and count toward the IQR; NaN lags are dropped.
            lags = grp[grp.role == role].lag.astype(float).tolist()
            off, iqr, status = sy.combine(lags)
            row |= {f"L_{k}": off, f"iqr_{k}": iqr, f"status_{k}": status,
                    f"n_{k}": int(np.isfinite(lags).sum())}  # fmt: skip
        row["d"] = row["L_f"] - row["L_l"]
        row["d_round"] = round_half_up(row["d"]) if np.isfinite(row["d"]) else np.nan
        rows.append(row)
    out = pd.DataFrame(rows)
    pooled = pd.read_csv(D011 / "clock_offsets.csv")[["subject", "trial", "variant", "status"]]
    return out.merge(pooled.rename(columns={"status": "status_pooled"}), on=["subject", "trial"])


def sync_k0() -> pd.Series:
    """The app sync's lag at shift 0 (P9), per (subject, trial); NaN where unresolved."""
    c = pd.read_csv(P9 / "shift_cases.csv", dtype={"recovered_lag": "Int64"})
    c = c[c["shift"] == 0]
    idx = pd.MultiIndex.from_tuples([tuple(x.split("_", 1)) for x in c.trial])
    return pd.Series(c.recovered_lag.astype(float).to_numpy(), index=idx)


def gate(x: pd.Series, y: pd.Series) -> dict:
    ok = x.notna() & y.notna()
    x, y = x[ok], y[ok]
    diff = x - y
    r = float(np.corrcoef(x, y)[0, 1]) if len(x) > 2 else np.nan
    return {"n": int(len(x)), "r": r, "median_diff_frames": float(diff.median()),
            "diff_q10_q90": [float(diff.quantile(0.1)), float(diff.quantile(0.9))],
            "pass": bool(r >= GATE_R and abs(diff.median()) <= GATE_MEDIAN_DIFF)}  # fmt: skip


def rescore(off: pd.DataFrame) -> tuple[pd.DataFrame, dict]:
    """D-025 c. Truth from the per-camera offsets only; trials picked by their own statuses."""
    both = off[(off.status_f == sy.RESOLVED) & (off.status_l == sy.RESOLVED)]
    truth_d = {f"{r.subject}_{r.trial}": int(r.d_round) for r in both.itertuples()}
    c = pd.read_csv(P9 / "shift_cases.csv", dtype={"recovered_lag": "Int64"})
    assert (c.true_lag == c["shift"]).all()  # P9's truth was OpenCap's axis
    c = c[c.trial.isin(truth_d)].copy()
    c["d_round"] = c.trial.map(truth_d)
    c["truth"] = c["shift"] + c.d_round
    c["resolved"] = c.recovered_lag.notna()
    c["new_error"] = (c.recovered_lag - c.truth).astype("Int64")
    # Control: with d = 0 the new error is P9's own error.
    z = c[(c.d_round == 0) & c.resolved]
    assert (z.new_error == z.error.astype("Int64")).all()
    exact = c.resolved & (c.new_error == 0)
    wrong = c.resolved & (c.new_error.abs() > 1)
    n = len(c)
    per_shift = (
        c.assign(exact=exact, wrong=wrong, off1=c.resolved & (c.new_error.abs() == 1))
        .groupby("shift")[["resolved", "exact", "off1", "wrong"]]
        .sum()
        .assign(n=c.groupby("shift").size())
        .reset_index()
    )
    summary = {
        "label": "independent reference method, not blind: the k = 0 agreement (r 0.996) was "
        "seen before this was pre-registered",
        "n_trials": len(truth_d),
        "n_cases": n,
        "pct_resolved": 100 * c.resolved.mean(),
        "pct_exact": 100 * exact.mean(),
        "pct_off_by_1": 100 * (c.resolved & (c.new_error.abs() == 1)).mean(),
        "n_wrong_gt1": int(wrong.sum()),
        "pct_wrong_gt1": 100 * wrong.mean(),
        "criterion": {"exact_min_pct": 90, "wrong_gt1_max_pct": 1},
        "pass": bool(100 * exact.mean() >= 90 and 100 * wrong.mean() <= 1),
        "per_shift": per_shift.to_dict(orient="records"),
        "unresolved_reasons": c[~c.resolved].reason.value_counts().to_dict(),
        "wrong_gt1_cases": [
            f"{r.trial} k={r.shift:+d}: recovered {r.recovered_lag}, truth {r.truth} "
            f"({int(r.new_error):+d})"
            for r in c[wrong].itertuples()
        ],
        "d_nonzero_trials": int(sum(v != 0 for v in truth_d.values())),
    }
    return c, summary


def main() -> None:
    assert round_half_up(0.5) == 1 and round_half_up(-0.5) == 0 and round_half_up(-1.51) == -2
    off = per_camera()
    assert len(off) == 54, len(off)
    k0 = sync_k0()
    key = pd.MultiIndex.from_frame(off[["subject", "trial"]])
    off["sync_k0"] = k0.reindex(key).to_numpy()
    ik = pd.read_csv(D011 / "sync_lag.csv").set_index(["subject", "trial"]).lag_vs_ik
    off["lag_vs_ik"] = ik.reindex(key).to_numpy()

    # D-025 d. Lateral: independent (IK). Frontal: partly derived from the sync, not independent.
    lat_ok = off.status_l != sy.OFFSET_UNRESOLVED
    fro_ok = off.status_f != sy.OFFSET_UNRESOLVED
    expected_f = off.lag_vs_ik + off.sync_k0
    off["frontal_check_agrees"] = np.where(
        expected_f.notna() & fro_ok, (off.L_f - expected_f).abs() <= 1, False
    )
    validation = {
        "lateral_vs_ik (independent)": gate(off.L_l[lat_ok], off.lag_vs_ik[lat_ok]),
        "frontal_vs_ik_plus_sync_k0 (partly derived from the sync, not independent)": gate(
            off.L_f[fro_ok], expected_f[fro_ok]
        ),
        "frontal_check_agrees_n": int(off.frontal_check_agrees.sum()),
    }

    # Step 1.
    both_usable = fro_ok & lat_ok
    both_res = (off.status_f == sy.RESOLVED) & (off.status_l == sy.RESOLVED)
    dd = off.d[both_usable]
    agree = off[both_usable & off.sync_k0.notna()]
    agree_res = off[both_res & off.sync_k0.notna()]

    def agreement(a):
        diff = a.sync_k0 - a.d
        return {"n": len(a), "r": float(np.corrcoef(a.sync_k0, a.d)[0, 1]),
                "median_diff": float(diff.median()),
                "pct_within_1": float(100 * (diff.abs() <= 1).mean())}  # fmt: skip

    unres = off[off.status_pooled == sy.OFFSET_UNRESOLVED]
    step1 = {
        "status_frontal": off.status_f.value_counts().to_dict(),
        "status_lateral": off.status_l.value_counts().to_dict(),
        "both_resolved": int(both_res.sum()),
        "both_usable": int(both_usable.sum()),
        "frontal_usable": int(fro_ok.sum()),
        "pooled_status": off.status_pooled.value_counts().to_dict(),
        "pooled_unresolved_now": {
            "both_resolved": int(both_res[unres.index].sum()),
            "both_usable": int(both_usable[unres.index].sum()),
            "frontal_usable": int(fro_ok[unres.index].sum()),
            "of": len(unres),
        },
        "d_both_usable": {
            "n": int(len(dd)), "median": float(dd.median()),
            "q25_q75": [float(dd.quantile(0.25)), float(dd.quantile(0.75))],
            "min_max": [float(dd.min()), float(dd.max())],
            "n_abs_round_ge2": int((off.d_round[both_usable].abs() >= 2).sum()),
        },  # fmt: skip
        "agreement_with_sync_k0 (diagnostic only; never selects the re-score truth)": {
            "both_usable": agreement(agree),
            "both_resolved": agreement(agree_res),
        },
        "subjects_both_usable": off[both_usable].subject.value_counts().to_dict(),
    }

    cases, rs = rescore(off)
    off.round(3).to_csv(HERE / "per_camera_offsets.csv", index=False)
    cases.to_csv(HERE / "rescore_cases.csv", index=False)
    (HERE / "per_camera_validation.json").write_text(
        json.dumps({"validation": validation, "step1": step1}, indent=1, default=str)
    )
    (HERE / "rescore.json").write_text(json.dumps(rs, indent=1, default=str))
    print(json.dumps({"validation": validation, "step1": step1, "rescore": rs}, indent=1,
                     default=str))  # fmt: skip


if __name__ == "__main__":
    main()
