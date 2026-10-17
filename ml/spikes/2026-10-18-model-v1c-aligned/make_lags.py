"""D-026 a: the app sync's k = 0 lag per trial and landmark source, and its cross-checks.

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/make_lags.py

Input: shift_cases_<source>.csv, written by the unmodified app harness
app/test/pipeline/sync_shift_test.dart run once per source (browser_gpu on the data root;
browser_cpu and python through a temporary root whose pipeline_parity/browser_gpu is a symlink
to that source's parity folder; commands in README.md). Only the k = 0 rows are the alignment.
Asserts the browser_gpu run equals P9's committed shift_cases.csv byte for byte.
Writes sync_lags.csv (trial, source, lag, resolved, reason) and lag_checks.json.
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
SPIKES = HERE.parent
SOURCES = ("browser_cpu", "browser_gpu", "python")


def main() -> None:
    p9 = SPIKES / "2026-10-17-two-view-sync" / "shift_cases.csv"
    assert (HERE / "shift_cases_browser_gpu.csv").read_bytes() == p9.read_bytes(), "GPU != P9"
    rows = []
    for s in SOURCES:
        c = pd.read_csv(HERE / f"shift_cases_{s}.csv", dtype={"recovered_lag": "Int64"})
        k0 = c[c["shift"] == 0]
        assert len(k0) == 54 and k0.trial.is_unique
        for r in k0.itertuples():
            res = str(r.resolved).lower() == "true"
            rows.append({"trial": r.trial, "source": s,
                         "lag": int(r.recovered_lag) if res else None, "resolved": res,
                         "reason": "" if res else r.reason})  # fmt: skip
    lags = pd.DataFrame(rows).astype({"lag": "Int64"})
    lags.to_csv(HERE / "sync_lags.csv", index=False)

    w = lags.pivot(index="trial", columns="source", values="lag")
    res = lags.pivot(index="trial", columns="source", values="resolved")
    checks = {}
    for a, b in (
        ("browser_cpu", "browser_gpu"),
        ("python", "browser_gpu"),
        ("python", "browser_cpu"),
    ):
        both = res[a] & res[b]
        d = (w[a][both] - w[b][both]).astype(int)
        checks[f"{a}_vs_{b}"] = {
            "both_resolved": int(both.sum()),
            "exact": int((d == 0).sum()),
            "within_1": int((d.abs() <= 1).sum()),
            "max_abs_diff": int(d.abs().max()),
            "differ_by_more_than_1": {t: int(v) for t, v in d[d.abs() > 1].items()},
            f"resolved_{a}_only": sorted(res.index[res[a] & ~res[b]]),
            f"resolved_{b}_only": sorted(res.index[~res[a] & res[b]]),
        }  # fmt: skip
    for s in SOURCES:
        checks[f"{s}_unresolved"] = {
            t: r for t, r in lags[(lags.source == s) & ~lags.resolved][["trial", "reason"]].values
        }
    # Cross-check against D-025's per-camera D-011 offsets (both cameras usable).
    pc = pd.read_csv(SPIKES / "2026-10-18-per-camera-offsets" / "per_camera_offsets.csv")
    pc = pc[(pc.status_f != "OFFSET_UNRESOLVED") & (pc.status_l != "OFFSET_UNRESOLVED")]
    dr = pd.Series(pc.d_round.to_numpy(int), index=pc.subject + "_" + pc.trial)
    for s in SOURCES:
        ok = res[s].reindex(dr.index).fillna(False).astype(bool)
        d = (w[s].reindex(dr.index)[ok] - dr[ok]).astype(int)
        checks[f"{s}_vs_round_d"] = {
            "n": int(ok.sum()),
            "exact": int((d == 0).sum()),
            "within_1": int((d.abs() <= 1).sum()),
            "pearson_r": float(np.corrcoef(w[s].reindex(dr.index)[ok].astype(float), dr[ok])[0, 1]),
        }
    (HERE / "lag_checks.json").write_text(json.dumps(checks, indent=1))
    print(json.dumps(checks, indent=1))


if __name__ == "__main__":
    main()
