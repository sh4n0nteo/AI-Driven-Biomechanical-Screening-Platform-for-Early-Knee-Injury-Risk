"""D-032 step 1: measure the drop-jump protocol's drop height from MOCAP markers, in mm and
in leg lengths, before the minimum-drop threshold is chosen. Measures the protocol, not any
detector or model result.

    cd ml && uv run python spikes/2026-10-20-descent-d032/box_height.py --self-check
    cd ml && uv run python spikes/2026-10-20-descent-d032/box_height.py

Per drop-jump trial (data/manifests/opencap_trials.csv) and foot, from the .trc (mm, Y up):
- box level   = median ankle-marker height over the first START_S seconds (standing on the box;
                flagged NOT_STILL if the ankle height there spans more than STILL_RANGE_MM),
- floor level = median of the lowest FLOOR_FRACTION of ankle heights over the trial,
- drop        = box level - floor level,
- leg length  = median 3D distance hip joint centre (*_HJC_reg) -> ankle marker over the same
                first START_S seconds,
- drop_leg    = drop / leg length.
Writes box_height.csv next to this file and prints the per-dataset summary and the value
D-032 asks for: 0.5 x the smallest drop_leg. Nothing is excluded or chosen here; flagged
trials are listed for the owner to look at.
"""

from __future__ import annotations

import argparse
import csv
import sys
from pathlib import Path

import numpy as np
from numpy.typing import NDArray

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
MANIFEST = REPO / "data" / "manifests" / "opencap_trials.csv"
OUT = HERE / "box_height.csv"

# Measurement method (D-032 step 1); not thresholds of the pipeline.
START_S = 0.2  # standing-on-box window at the start of the .trc
STILL_RANGE_MM = 20.0  # max ankle-height range in that window to count as standing still
# (a range, not a frame-to-frame speed: 0.5 mm marker noise at 100 Hz already reads ~70 mm/s)
FLOOR_FRACTION = 0.10  # lowest share of ankle heights taken as standing on the floor
MARKERS = {"L": ("L_ankle", "L_HJC_reg"), "R": ("r_ankle", "R_HJC_reg")}


def measure(ankle: NDArray, hjc: NDArray, rate_hz: float) -> dict:
    """ankle, hjc: (frames, 3) in mm, Y (index 1) up. Returns the foot's drop measurement."""
    ankle, hjc = np.asarray(ankle, float), np.asarray(hjc, float)
    n0 = max(2, round(START_S * rate_hz))
    y = ankle[:, 1]
    start = y[:n0]
    finite_start = start[np.isfinite(start)]
    still = finite_start.size >= 2 and float(np.ptp(finite_start)) <= STILL_RANGE_MM
    box = float(np.nanmedian(start))
    finite = np.sort(y[np.isfinite(y)])
    floor = float(np.median(finite[: max(1, int(len(finite) * FLOOR_FRACTION))]))
    leg = float(np.nanmedian(np.linalg.norm(hjc[:n0] - ankle[:n0], axis=1)))
    drop = box - floor
    return {
        "box_mm": round(box, 1),
        "floor_mm": round(floor, 1),
        "drop_mm": round(drop, 1),
        "leg_mm": round(leg, 1),
        "drop_leg": round(drop / leg, 4),
        "flag": "" if still else "NOT_STILL",
    }


def self_check() -> None:
    """Analytic ground truth: a 300 mm drop on a 900 mm leg, with 0.5 mm noise."""
    rate = 100.0
    t = np.arange(250) / rate
    rng = np.random.default_rng(0)
    y = np.where(t < 0.5, 400.0, np.where(t < 0.8, 400.0 - 300.0 * (t - 0.5) / 0.3, 100.0))
    y = y + rng.normal(0, 0.5, t.size)
    ankle = np.column_stack([np.zeros_like(t), y, np.zeros_like(t)])
    hjc = ankle + np.array([0.0, 900.0, 0.0])
    m = measure(ankle, hjc, rate)
    assert abs(m["drop_mm"] - 300.0) < 2.0, m
    assert abs(m["leg_mm"] - 900.0) < 1.0, m
    assert abs(m["drop_leg"] - 1 / 3) < 0.003, m
    assert m["flag"] == "", m
    # Moving at the start (no standing on the box): flagged, not silently used.
    moving = ankle.copy()
    moving[:, 1] = 400.0 - 1000.0 * t  # 1 m/s downward from the first frame
    assert measure(moving, hjc, rate)["flag"] == "NOT_STILL"
    print("self-check OK: 300 mm drop on a 900 mm leg -> 0.333 leg lengths; moving start flagged")


def main() -> None:
    sys.path.insert(0, str(REPO / "ml" / "src"))
    from aclscreen.data.opencap import read_trc
    from aclscreen.paths import data_root

    root = data_root()
    rows = []
    with MANIFEST.open() as f:
        for tr in csv.DictReader(f):
            trc = read_trc(root / tr["trc_path"])
            for foot, (ank, hip) in MARKERS.items():
                m = measure(trc.marker(ank), trc.marker(hip), trc.rate_hz)
                rows.append(
                    {
                        "subject": tr["subject_id"],
                        "trial": tr["trial_id"],
                        "variant": tr["variant"],
                        "foot": foot,
                        **m,
                    }
                )
    with OUT.open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

    ok = [r for r in rows if not r["flag"]]
    drops = np.array([r["drop_mm"] for r in ok])
    legs = np.array([r["drop_leg"] for r in ok])
    smallest = min(ok, key=lambda r: r["drop_leg"])
    print(f"{len(rows)} trial-feet, {len(rows) - len(ok)} flagged (listed below), {len(ok)} used")
    print(f"drop (mm): median {np.median(drops):.0f}, min {drops.min():.0f}, max {drops.max():.0f}")
    print(
        f"drop (leg lengths): median {np.median(legs):.3f}, min {legs.min():.3f}, "
        f"max {legs.max():.3f}"
    )
    for variant in sorted({r["variant"] for r in ok}):
        v = [r for r in ok if r["variant"] == variant]
        print(
            f"  {variant}: n={len(v)}, median drop {np.median([r['drop_mm'] for r in v]):.0f} mm, "
            f"min {min(r['drop_leg'] for r in v):.3f} legs"
        )
    print(
        f"smallest: {smallest['subject']} {smallest['trial']} {smallest['foot']} "
        f"{smallest['drop_mm']} mm = {smallest['drop_leg']} legs"
    )
    print(f"D-032 value = 0.5 x smallest = {0.5 * smallest['drop_leg']:.3f} leg lengths")
    for r in rows:
        if r["flag"]:
            print(f"  flagged {r['flag']}: {r['subject']} {r['trial']} {r['foot']}")
    print(f"-> {OUT}")


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--self-check", action="store_true")
    if p.parse_args().self_check:
        self_check()
    else:
        main()
