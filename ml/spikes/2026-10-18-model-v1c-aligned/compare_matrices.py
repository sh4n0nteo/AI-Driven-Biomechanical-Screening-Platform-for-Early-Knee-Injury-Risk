"""D-026: v1c matrices vs v1b (same landmarks, unaligned). Report only.

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/compare_matrices.py [--source cpu|gpu|python]

Asserts single_view equals v1b's byte for byte (it reads the frontal camera only). For
two_view: rows and inclusion that changed (with the reason from baseline_scores), included
positives at >= 5, and per-column deltas on rows included in both (median / P90 / max |delta|,
|delta| / SD, rows changed, NaN pattern changed). Writes matrix_changes[_<source>].json and
column_deltas[_<source>].csv.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.features import matrix as fm

HERE = Path(__file__).resolve().parent
V1B = HERE.parent / "2026-10-15-model-v1b-browser"
PAIRS = {  # v1c tag, v1b tag, v1c baseline csv, v1b baseline csv
    "cpu": ("v1c", "v1b", HERE / "baseline_scores_browser_cpu_aligned.csv",
            V1B / "baseline_scores_browser_cpu.csv"),
    "gpu": ("v1c_gpu", "v1b_gpu", HERE / "gpu" / "baseline_scores_browser_gpu_aligned.csv",
            V1B / "gpu" / "baseline_scores_browser_gpu.csv"),
    "python": ("v1c_python", "v1", HERE / "python" / "baseline_scores_python_aligned.csv",
               HERE.parent / "2026-10-14-labels" / "baseline_scores.csv"),
}  # fmt: skip


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", choices=sorted(PAIRS), default="cpu")
    src = ap.parse_args().source
    new_tag, old_tag, new_base, old_base = PAIRS[src]
    sv_new = paths.PROCESSED / f"features_{new_tag}_single_view.parquet"
    sv_old = paths.PROCESSED / f"features_{old_tag}_single_view.parquet"
    assert sv_new.read_bytes() == sv_old.read_bytes(), "single_view differs from the unaligned one"

    new = pd.read_parquet(paths.PROCESSED / f"features_{new_tag}_two_view.parquet")
    old = pd.read_parquet(paths.PROCESSED / f"features_{old_tag}_two_view.parquet")
    k = ["subject_id", "trial_id"]
    m = old.merge(new, on=k, how="outer", suffixes=("_old", "_new"), indicator="side")
    reasons = {}
    for f, tag in ((new_base, "new"), (old_base, "old")):
        b = pd.read_csv(f)
        b = b[b.config == "two_view"]
        reasons[tag] = {(r.subject, r.trial): r.inclusion_reason for r in b.itertuples()}
    ex = pd.read_csv(paths.MANIFESTS / "exclusions.csv", dtype=str)
    stage = {"cpu": "features_v1c", "gpu": "features_v1c_gpu", "python": "features_v1c_python"}[src]
    ex = ex[(ex.stage == stage) & (ex.camera == "two_view")]
    sync = {
        (r.subject, r.trial): r.reason_code
        for r in ex.itertuples()
        if r.reason_code.startswith("SYNC")
    }

    changed = []
    for r in m.itertuples():
        key = (r.subject_id, r.trial_id)
        was = bool(r.included_old) if r.side != "right_only" else None
        now = bool(r.included_new) if r.side != "left_only" else None
        if was != now:
            changed.append({"trial": "_".join(key), "v1b_included": was,
                            "v1b_reason": reasons["old"].get(key), "v1c_included": now,
                            "v1c_reason": sync.get(key) or reasons["new"].get(key)})  # fmt: skip
    inc_old, inc_new = old[old.included], new[new.included]
    pos = lambda d: sorted((d[d.y >= 5].subject_id + "_" + d[d.y >= 5].trial_id).tolist())  # noqa: E731
    report = {
        "rows_included_v1b": len(inc_old), "rows_included_v1c": len(inc_new),
        "rows_per_subject_v1c": inc_new.groupby("subject_id").size().to_dict(),
        "subjects_v1c": int(inc_new.subject_id.nunique()),
        "inclusion_changes": changed,
        "positives_ge5_v1b": pos(inc_old), "positives_ge5_v1c": pos(inc_new),
    }  # fmt: skip
    both = m[(m.side == "both") & m.included_old.astype(bool) & m.included_new.astype(bool)]
    rows = []
    for c in fm.FEATURES:
        a, b = both[f"{c}_old"].to_numpy(float), both[f"{c}_new"].to_numpy(float)
        fin = np.isfinite(a) & np.isfinite(b)
        d = np.abs(b[fin] - a[fin])
        sd = float(np.nanstd(a, ddof=1))
        rows.append({"feature": c, "n_rows": len(both),
                     "n_changed": int((d > 1e-9).sum() + (np.isfinite(a) != np.isfinite(b)).sum()),
                     "n_nan_changed": int((np.isfinite(a) != np.isfinite(b)).sum()),
                     "median_abs_delta": float(np.median(d)) if d.size else np.nan,
                     "p90_abs_delta": float(np.quantile(d, 0.9)) if d.size else np.nan,
                     "max_abs_delta": float(d.max()) if d.size else np.nan, "sd_v1b": sd,
                     "median_abs_delta_over_sd": float(np.median(d) / sd) if d.size and sd > 0 else np.nan})  # fmt: skip
    cols = pd.DataFrame(rows).sort_values(
        ["median_abs_delta_over_sd", "n_changed"], ascending=False
    )
    suffix = "" if src == "cpu" else f"_{src}"
    cols.round(4).to_csv(HERE / f"column_deltas{suffix}.csv", index=False)
    report["rows_compared"] = len(both)
    report["columns_changed"] = int((cols.n_changed > 0).sum())
    (HERE / f"matrix_changes{suffix}.json").write_text(json.dumps(report, indent=1, default=str))
    print(json.dumps(report, indent=1, default=str))
    print(cols[cols.n_changed > 0].round(3).to_string(index=False))


if __name__ == "__main__":
    main()
