"""Real-data parity inputs for the Dart port (T20 part 2, D-021): Python's stage-by-stage output
for every OpenCap trial's STORED landmarks, plus the trial's rows of the stored feature matrices
that model v1 / v1b were trained and evaluated on.

    cd ml && .venv/bin/python spikes/2026-10-16-dart-parity/make_parity.py --source browser_gpu
    (and --source browser_cpu, --source python)

Writes $ACLSCREEN_DATA_ROOT/processed/pipeline_parity/<source>/<subject>_<trial>.json.gz
(never committed) and index.json. app/test/pipeline/parity_test.dart reads them.

Per trial:
1. The stored raw landmarks (INTERIM/<root>/landmarks, build_features.landmark_root) become the
   browser's pose JSON (decoded frames only, NaN -> null), the Dart PoseRun's input. Gate:
   browser.raw_from_browser of that JSON must give back the stored parquet exactly.
2. make_pipeline_golden.dump_trial: the same stage dump as the synthetic goldens.
3. Gate: the dump's feature_row and `included` must equal the stored matrix row
   (features_<tag>_<view>.parquet) bit for bit, otherwise the stored matrices are stale and the
   run stops.
"""

from __future__ import annotations

import argparse
import gzip
import importlib.util
import json
import math
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.pose import browser as br
from aclscreen.pose import extraction as ex

HERE = Path(__file__).resolve().parent
ML = HERE.parents[1]
SPIKES = HERE.parent
VIEWS = ("two_view", "single_view")


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


GOLDEN = _module(ML / "tests" / "data" / "make_pipeline_golden.py", "make_pipeline_golden")
BUILD = _module(SPIKES / "2026-10-15-model-v1" / "build_features.py", "build_features")
LABELS = _module(SPIKES / "2026-10-14-labels" / "run.py", "labels_run")


def _none(v: float):
    return None if math.isnan(v) else float(v)


def browser_json_from_raw(raw: pd.DataFrame, fps: float, width: int, height: int) -> dict:
    """Stored raw landmarks -> the browser's pose JSON (pose_parity.mjs format)."""
    dec = raw[raw.decoded]
    lm_cols = [ex.lm_col(i, f) for i in range(ex.N_LANDMARKS) for f in ex.LANDMARK_FIELDS]
    w_cols = [ex.wlm_col(i, f) for i in range(ex.N_LANDMARKS) for f in ex.WORLD_FIELDS]
    return {
        "state": "done",
        "result": {
            "frames": dec.frame.tolist(),
            "timestampsMs": [ex.timestamp_ms(int(f), fps) for f in dec.frame],
            "detected": dec.detected.tolist(),
            "landmarks": [_none(v) for v in dec[lm_cols].to_numpy().ravel()],
            "world": [_none(v) for v in dec[w_cols].to_numpy().ravel()],
            "fps": fps,
            "width": width,
            "height": height,
            "delegate": "stored",
        },
    }


def _same(a: np.ndarray, b: np.ndarray) -> bool:
    return np.array_equal(np.asarray(a, float), np.asarray(b, float), equal_nan=True)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", choices=sorted(BUILD.SOURCES), required=True)
    source = ap.parse_args().source
    root = BUILD.landmark_root(source) or paths.INTERIM
    out_dir = paths.PROCESSED / "pipeline_parity" / source
    out_dir.mkdir(parents=True, exist_ok=True)
    stored = {
        v: pd.read_parquet(BUILD.output_path(v, source)).set_index(["subject_id", "trial_id"])
        for v in VIEWS
    }
    trials = LABELS._t13b().trials_table()
    index = []
    for t in trials.itertuples():
        fps, w, h = float(t.fps), int(t.width), int(t.height)
        cams = {}
        for role, cam in (("frontal", t.frontal_cam), ("lateral", t.lateral_cam)):
            raw = pd.read_parquet(ex.landmark_path(root, t.subject_id, t.trial_id, cam, False))
            js = browser_json_from_raw(raw, fps, w, h)
            back = br.raw_from_browser(js, len(raw))
            cols = ex.coordinate_columns() + ex.visibility_columns()
            if not _same(back[cols].to_numpy(), raw[cols].to_numpy()):
                raise SystemExit(f"{t.subject_id} {t.trial_id} {cam}: JSON round trip differs")
            cams[role] = (js, len(raw))
        if cams["frontal"][1] != cams["lateral"][1]:
            raise SystemExit(f"{t.subject_id} {t.trial_id}: cameras have different frame counts")
        trial = {
            "n_frames": cams["frontal"][1],
            "near_side": t.near_side,
            "width": w,
            "height": h,
            "fps": fps,
            "frontal": cams["frontal"][0],
            "lateral": cams["lateral"][0],
        }
        stages = GOLDEN.dump_trial(trial)
        rows = {}
        for v in VIEWS:
            s = stored[v].loc[(t.subject_id, t.trial_id)]
            want = s[BUILD.fm.FEATURES].to_numpy(float)
            got = stages["views"][v]
            if got["error"] is not None:
                raise SystemExit(f"{t.subject_id} {t.trial_id} {v}: {got['error']} but stored row")
            mine = np.array([x for _, x in got["feature_row"]], float)
            if not _same(mine, want) or (got["inclusion"] is None) != bool(s.included):
                raise SystemExit(f"{t.subject_id} {t.trial_id} {v}: stored matrix is stale")
            rows[v] = {
                "feature_row": [
                    [c, float(x)] for c, x in zip(BUILD.fm.FEATURES, want, strict=True)
                ],
                "included": bool(s.included),
            }
        name = f"{t.subject_id}_{t.trial_id}"
        doc = {"source": source, "input": trial, "stages": stages, "stored": rows}
        data = (json.dumps(GOLDEN.enc(doc), separators=(",", ":")) + "\n").encode()
        (out_dir / f"{name}.json.gz").write_bytes(gzip.compress(data, mtime=0))
        index.append(name)
    (out_dir / "index.json").write_text(json.dumps(index) + "\n")
    print(f"{source}: {len(index)} trials -> {out_dir}")


if __name__ == "__main__":
    main()
