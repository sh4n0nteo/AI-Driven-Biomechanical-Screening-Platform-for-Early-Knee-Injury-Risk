"""Diagnostic, not pre-registered: is the sync's k = 0 lag a camera offset in OpenCap or a bias of the
method? Compares, per trial, the lag recovered at k = 0 (shift_cases.csv) with an independent estimate
of the lateral-vs-frontal offset: D-011's per-camera clock offsets (clock_offset_tracks.csv), each
camera aligned to OpenCap's HRNet keypoints on the mocap clock.

D-011 convention: camera frame i shows mocap time (i - L_cam) / fps. So lateral frame j and frontal
frame j + (L_frontal - L_lateral) show the same instant: the D-023 lag is L_frontal - L_lateral.

    python3 ml/spikes/2026-10-17-two-view-sync/diagnose_k0.py      (stdlib only)
"""

import csv
import math
import statistics as st
from pathlib import Path

HERE = Path(__file__).resolve().parent
D011 = HERE.parent / "2026-10-14-kinematics-events"


def main() -> None:
    status = {(r["subject"], r["trial"]): r["status"] for r in csv.DictReader(open(D011 / "clock_offsets.csv"))}
    lags: dict[tuple[str, str, str], list[float]] = {}
    for r in csv.DictReader(open(D011 / "clock_offset_tracks.csv")):
        if r["lag"] in ("", "nan") or r["on_edge"] == "True":
            continue
        lags.setdefault((r["subject"], r["trial"], r["role"]), []).append(float(r["lag"]))
    ours = {
        tuple(x["trial"].split("_", 1)): x["recovered_lag"]
        for x in csv.DictReader(open(HERE / "shift_cases.csv"))
        if x["shift"] == "0"
    }
    rows = []
    for (s, t), v in sorted(ours.items()):
        f, lat = lags.get((s, t, "frontal")), lags.get((s, t, "lateral"))
        if v and f and lat:
            rows.append((s, t, status[(s, t)], int(v), st.median(f) - st.median(lat)))
    print("subject trial D-011-status sync_lag_k0 d011_lag")
    for r in rows:
        print(*r[:4], f"{r[4]:+.2f}")
    for label, keep in (("D-011 usable (RESOLVED/IMPRECISE)", lambda r: r[2] != "OFFSET_UNRESOLVED"), ("all", lambda r: True)):
        rr = [r for r in rows if keep(r)]
        x, y = [r[3] for r in rr], [r[4] for r in rr]
        mx, my = st.mean(x), st.mean(y)
        cov = sum((a - mx) * (b - my) for a, b in zip(x, y))
        pr = cov / math.sqrt(sum((a - mx) ** 2 for a in x) * sum((b - my) ** 2 for b in y))
        diff = [a - b for a, b in zip(x, y)]
        within1 = sum(abs(d) <= 1 for d in diff)
        print(
            f"{label}: n={len(rr)}, Pearson r={pr:.3f}, median(sync - D011)={st.median(diff):+.2f}, "
            f"|sync - D011| <= 1 frame in {within1}/{len(rr)}"
        )


def consistency() -> None:
    """The pre-declared diagnostic (D-023 e), broken down: recovered(k) - recovered(0) = k on the
    trials resolved at k = 0; and the resolved-but-wrong cases grouped by trial."""
    rows = list(csv.DictReader(open(HERE / "shift_cases.csv")))
    rec0 = {r["trial"]: r["recovered_lag"] for r in rows if r["shift"] == "0"}
    print("\nshift | trials resolved at k=0 | of those resolved at k | consistent | |rel err| = 1 | |rel err| > 1")
    for k in sorted({int(r["shift"]) for r in rows}):
        base = [r for r in rows if int(r["shift"]) == k and rec0[r["trial"]]]
        res = [r for r in base if r["recovered_lag"]]
        rel = [int(r["recovered_lag"]) - int(rec0[r["trial"]]) - k for r in res]
        print(k, len(base), len(res), sum(e == 0 for e in rel), sum(abs(e) == 1 for e in rel), sum(abs(e) > 1 for e in rel))
    print("\nresolved but wrong by > 1 frame (vs the OpenCap axis), by trial: shifts and recovered - true")
    wrong: dict[str, list[str]] = {}
    for r in rows:
        if r["recovered_lag"] and abs(int(r["error"])) > 1:
            wrong.setdefault(r["trial"], []).append(f"{r['shift']}:{int(r['error']):+d}")
    for t, v in sorted(wrong.items()):
        print(f"{t} | {len(v)} | {' '.join(v)}")
    print(f"total {sum(len(v) for v in wrong.values())} cases in {len(wrong)} trials")


if __name__ == "__main__":
    main()
    consistency()
