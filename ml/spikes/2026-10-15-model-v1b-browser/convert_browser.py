"""Browser-CPU landmarks (D-019 default delegate) -> raw landmark parquets for model v1b (D-020).

    cd ml && .venv/bin/python spikes/2026-10-15-model-v1b-browser/convert_browser.py

Reads INTERIM/browser_landmarks/cpu/<subject>_<trial>_<cam>.json (app/tool/pose_parity.mjs,
P6) for the 108 videos Python extracted (extraction.select_videos) and writes
INTERIM/browser_cpu/landmarks/<subject>_<trial>_<cam>.parquet in extraction.raw_columns(),
with n_frames from data/manifests/opencap_videos.csv. Stops if any clip's decoded frame
indices differ from the Python extraction's (frame identity, D-019).
"""

from __future__ import annotations

import argparse
import json

import pandas as pd

from aclscreen import paths
from aclscreen.pose import browser as br
from aclscreen.pose import extraction as ex


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--label", default="cpu", help="browser run under INTERIM/browser_landmarks")
    ap.add_argument("--root", default="browser_cpu", help="output folder under INTERIM")
    args = ap.parse_args()
    source = paths.INTERIM / "browser_landmarks" / args.label
    root = paths.INTERIM / args.root
    videos = pd.read_csv(paths.MANIFESTS / "opencap_videos.csv")
    sel = ex.select_videos(videos, pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv"))
    sha = ex.sha256(ex.MODEL_PATH)
    for v in sel.itertuples():
        js = json.loads((source / f"{v.subject_id}_{v.trial_id}_{v.camera}.json").read_text())
        df = br.raw_from_browser(js, int(v.n_frames))
        py = pd.read_parquet(
            ex.landmark_path(paths.INTERIM, v.subject_id, v.trial_id, v.camera, False)
        )
        if df[df.decoded].frame.tolist() != py[py.decoded].frame.tolist():
            raise SystemExit(f"{v.subject_id} {v.trial_id} {v.camera}: decoded frames differ")
        out = ex.landmark_path(root, v.subject_id, v.trial_id, v.camera, filtered=False)
        ex.write_parquet(df, out, br.browser_meta(js, int(v.n_frames), sha))
    print(f"{len(sel)} browser ({args.label}) raw parquets in {root / 'landmarks'}")


if __name__ == "__main__":
    main()
