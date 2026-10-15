"""Information only (D-020): GPU run-to-run determinism and other browser engines' CPU output.

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1b-browser/engines.py

Runs compared (INTERIM/browser_landmarks/<label>/, app/tool/pose_parity.mjs):
- gpu (P6), gpu_run1, gpu_run2: Chrome GPU delegate, three runs of the same build;
- webkit_cpu (108 clips) and firefox_cpu (18 clips: each subject's first trial, both cameras;
  Firefox runs at about 1.9 s/frame) against cpu (Chrome, the v1b training source), via the
  engine_shim.mjs Playwright shim. Playwright's WebKit is not Safari.
Writes engines.json here. Nothing in it feeds any decision.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np

from aclscreen import paths
from aclscreen.config import PIPELINE

HERE = Path(__file__).resolve().parent
B = paths.INTERIM / "browser_landmarks"
REQ = list(PIPELINE.required_landmarks)


def load(label: str, vid: str):
    p = B / label / f"{vid}.json"
    if not p.exists():
        return None
    js = json.loads(p.read_text())
    if js["state"] != "done":
        return {"failed": js.get("failure")}
    r = js["result"]
    lm = np.array([math.nan if v is None else v for v in r["landmarks"]], float).reshape(-1, 33, 5)
    return {
        "frames": r["frames"],
        "lm": lm,
        "ms": np.median(r["inferMs"]),
        "browser": js["browser"],
    }


def compare(a_label: str, b_label: str) -> dict:
    ids = sorted(p.stem for p in (B / b_label).glob("*.json") if not p.stem.endswith("_rot90"))
    identical, frames_differ, failed, px, ms, browser = 0, 0, [], [], [], None
    for vid in ids:
        a, b = load(a_label, vid), load(b_label, vid)
        if a is None or b is None or "failed" in a or "failed" in b:
            failed.append(vid)
            continue
        browser = b["browser"]
        ms.append(b["ms"])
        if a["frames"] != b["frames"]:
            frames_differ += 1
            continue
        identical += int(np.array_equal(a["lm"], b["lm"], equal_nan=True))
        d = np.hypot(
            (b["lm"][..., 0] - a["lm"][..., 0]) * 720, (b["lm"][..., 1] - a["lm"][..., 1]) * 1280
        )
        px.append(d[:, REQ].ravel())
    px = np.concatenate(px) if px else np.array([np.nan])
    px = px[~np.isnan(px)]
    return {
        "a": a_label, "b": b_label, "clips": len(ids), "failed": failed,
        "frames_differ": frames_differ, "bit_identical_clips": identical,
        "px_median": float(np.median(px)), "px_p95": float(np.percentile(px, 95)),
        "px_max": float(px.max()), "infer_ms_median_of_clips": float(np.median(ms)) if ms else None,
        "browser_string": browser,
    }  # fmt: skip


def main() -> None:
    out = [
        compare("gpu_run1", "gpu_run2"),
        compare("gpu", "gpu_run1"),
        compare("cpu", "gpu_run1"),
        compare("cpu", "webkit_cpu"),
        compare("cpu", "firefox_cpu"),
        compare("webkit_cpu", "firefox_cpu"),
    ]
    (HERE / "engines.json").write_text(json.dumps(out, indent=1))
    for o in out:
        print(o)


if __name__ == "__main__":
    main()
