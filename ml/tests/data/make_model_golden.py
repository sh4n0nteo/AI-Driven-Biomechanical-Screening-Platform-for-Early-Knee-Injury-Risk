"""Regenerate ml/tests/data/model_golden/*.json.gz: xgboost's own outputs for the shipped model
(and a synthetic one), for the Dart evaluator + TreeSHAP in app/lib/pipeline/model/ (D-022).

    cd ml && .venv/bin/python tests/data/make_model_golden.py

Direction: xgboost is the oracle; Dart must reproduce it (app/test/pipeline/model/).

Files:
- shipped.json.gz    shared/model_v1c_d.json (read by the Dart test from shared/) on synthetic
                     rows: all NaN; for 8 root splits, the feature exactly ON the threshold,
                     +-1 float32 ulp, and the doubles +-0.25 / +-0.49 ulp away that ROUND ONTO
                     it in float32 (the trap: a double compared with the float32 threshold goes
                     left, xgboost goes right); 20 seeded draws within the threshold ranges with
                     random NaN; extremes (+-1e30, +-1e300 -> float32 inf, float32 max, +-0,
                     subnormals).
- synthetic.json.gz  a depth-4 model fitted here on synthetic NaN-rich data with the same 46
                     column names, embedded in the golden: exercises default_left = 1 (the
                     shipped model has none), deeper paths with repeated features, and raw
                     scores outside [0, 19] (the clip flag; the shipped model never leaves it).

Per row: raw (output_margin, float32), estimate (clipped to cv.CLIP), contribs (pred_contribs,
base value last), leaves (pred_leaf node ids). Ranges come from the model's own thresholds, so
regeneration needs only committed files, not $ACLSCREEN_DATA_ROOT. JSON has no NaN: NaN is the
string "NaN"; inputs are doubles at full precision (repr round-trips).

The `sha256` block lists every file the outputs depend on; tests/test_model_golden.py fails
when one changes.
"""

from __future__ import annotations

import gzip
import hashlib
import json
import math
from pathlib import Path

import numpy as np
import xgboost as xgb

from aclscreen.config import PIPELINE
from aclscreen.eval import cv
from aclscreen.features import matrix as fm
from aclscreen.model import export, ladder

ML = Path(__file__).resolve().parents[2]
REPO = ML.parent
OUT = ML / "tests" / "data" / "model_golden"
DEPENDS = [
    "shared/model_v1c_d.json",
    "shared/pipeline_config.json",
    "shared/less_rules.json",
    "ml/src/aclscreen/config.py",
    "ml/src/aclscreen/eval/cv.py",
    "ml/src/aclscreen/model/ladder.py",
    "ml/src/aclscreen/model/export.py",
    "ml/uv.lock",  # the xgboost version is the oracle
    "ml/tests/data/make_model_golden.py",
]
N_ROOT_SPLITS = 8
N_RANDOM = 20
NAN_SHARE = 0.15
SYNTH_DEPTH = 4
SYNTH_TREES = 50
NO_PARENT = 2147483647  # xgboost's parent id of a root


def sha(rel: str) -> str:
    return hashlib.sha256((REPO / rel).read_bytes()).hexdigest()


def enc(x):
    if isinstance(x, dict):
        return {str(k): enc(v) for k, v in x.items()}
    if isinstance(x, list | tuple):
        return [enc(v) for v in x]
    if isinstance(x, np.ndarray):
        return enc(x.tolist())
    if isinstance(x, np.bool_ | bool):
        return bool(x)
    if isinstance(x, np.integer):
        return int(x)
    if isinstance(x, float | np.floating):
        x = float(x)
        if math.isnan(x):
            return "NaN"
        if math.isinf(x):
            raise ValueError("infinite value in a golden")
        return x
    return x


def write(name: str, body: dict) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    doc = {
        "$comment": f"xgboost model golden ({name}); regenerate with "
        'ml/tests/data/make_model_golden.py. NaN = "NaN".',
        "xgboost": xgb.__version__,
        "numpy": np.__version__,
        **body,
    }
    data = (json.dumps(enc(doc), separators=(",", ":")) + "\n").encode()
    (OUT / f"{name}.json.gz").write_bytes(gzip.compress(data, mtime=0))


def trees(model: dict) -> list[dict]:
    return model["learner"]["gradient_booster"]["model"]["trees"]


def thresholds(model: dict) -> dict[int, list[float]]:
    """feature index -> sorted distinct split conditions."""
    out: dict[int, set] = {}
    for t in trees(model):
        for i, left in enumerate(t["left_children"]):
            if left != -1:
                out.setdefault(t["split_indices"][i], set()).add(t["split_conditions"][i])
    return {f: sorted(v) for f, v in out.items()}


def ulp_neighbours(thr: float) -> dict[str, float]:
    """thr is float32-exact. +-1 ulp are float32 values; +-0.25 / +-0.49 ulp are doubles that
    round to thr in float32 (round-to-nearest), i.e. the inputs where a double comparison and
    xgboost's float32 comparison disagree."""
    t = np.float32(thr)
    up, down = np.nextafter(t, np.float32(np.inf)), np.nextafter(t, np.float32(-np.inf))
    out = {"on": float(t), "plus_1ulp": float(up), "minus_1ulp": float(down)}
    for k in (0.25, 0.49):
        hi = float(t) + k * (float(up) - float(t))
        lo = float(t) - k * (float(t) - float(down))
        assert np.float32(hi) == t and np.float32(lo) == t and hi != float(t) != lo
        out[f"plus_{k}ulp"], out[f"minus_{k}ulp"] = hi, lo
    return out


def ranges(model: dict, p: int) -> list[tuple[float, float]]:
    """Per feature: the threshold range widened by 20 % each side ([-1, 1] if never split)."""
    th = thresholds(model)
    out = []
    for f in range(p):
        if f not in th:
            out.append((-1.0, 1.0))
            continue
        lo, hi = th[f][0], th[f][-1]
        pad = 0.2 * (hi - lo) if hi > lo else max(1.0, abs(lo))
        out.append((lo - pad, hi + pad))
    return out


def random_rows(model: dict, n: int, rng) -> list[tuple[str, np.ndarray]]:
    p = len(fm.FEATURES)
    r = ranges(model, p)
    rows = []
    for k in range(n):
        x = np.array([rng.uniform(lo, hi) for lo, hi in r])
        x[rng.random(p) < NAN_SHARE] = np.nan
        rows.append((f"random_{k}", x))
    return rows


def threshold_rows(model: dict, base: np.ndarray) -> list[tuple[str, np.ndarray]]:
    """The first N_ROOT_SPLITS root splits on distinct features (root: reached by every row),
    plus every integer-valued threshold (items, totals, counts), each at all ulp offsets."""
    picked, seen = [], set()
    for t in trees(model):
        f, c = t["split_indices"][0], t["split_conditions"][0]
        if t["left_children"][0] != -1 and f not in seen and len(picked) < N_ROOT_SPLITS:
            picked.append((f, c))
            seen.add(f)
    for f, vals in thresholds(model).items():
        picked += [(f, c) for c in vals if float(c).is_integer() and (f, c) not in picked]
    rows = []
    for f, c in picked:
        for label, v in ulp_neighbours(c).items():
            x = base.copy()
            x[f] = v
            rows.append((f"{fm.FEATURES[f]}_{c!r}_{label}", x))
    return rows


def extreme_rows() -> list[tuple[str, np.ndarray]]:
    p = len(fm.FEATURES)
    f32max = float(np.finfo(np.float32).max)
    tiny = float(np.finfo(np.float32).smallest_subnormal)
    values = {
        "all_nan": np.nan,
        "all_plus_1e30": 1e30,
        "all_minus_1e30": -1e30,
        "all_plus_1e300": 1e300,  # float32 -> +inf
        "all_minus_1e300": -1e300,
        "all_f32max": f32max,
        "all_zero": 0.0,
        "all_minus_zero": -0.0,
        "all_subnormal": tiny,
        "all_minus_subnormal": -tiny,
    }
    rows = [(k, np.full(p, v)) for k, v in values.items()]
    alt = np.where(np.arange(p) % 2 == 0, 1e300, -1e300)
    alt[::5] = np.nan
    rows.append(("alternating_1e300_nan", alt))
    return rows


def overflows(row: np.ndarray) -> bool:
    with np.errstate(over="ignore"):
        return bool(np.isinf(row.astype(np.float32)).any())


def rejected(booster: xgb.Booster, row: np.ndarray) -> bool:
    """xgboost refuses a row with a value that is inf in float32 ("Input data contains `inf`
    or a value too large"); checked here, not assumed."""
    try:
        export.reference(booster, row[None, :])
    except xgb.core.XGBoostError as e:
        return "inf" in str(e)
    return False


def cases(booster: xgb.Booster, rows: list[tuple[str, np.ndarray]]) -> list[dict]:
    out = []
    for name, row in rows:
        if overflows(row):
            assert rejected(booster, row), name
            out.append({"name": name, "row": row, "rejected": True})
    ok = [(n, r) for n, r in rows if not overflows(r)]
    ref = export.reference(booster, np.vstack([r for _, r in ok]))
    out += [
        {
            "name": name,
            "row": row,
            "rejected": False,
            "raw": float(ref["raw"][i]),
            "estimate": float(ref["estimate"][i]),
            "contribs": ref["contribs"][i].astype(float),
            "leaves": ref["leaves"][i],
        }
        for i, (name, row) in enumerate(ok)
    ]
    return out


def synthetic_model(rng) -> xgb.Booster:
    """Depth 4, NaN-rich training data so some splits learn default_left = 1, and a target
    that goes below 0 (the clip flag). Kept small (about [-3, 8]): at |raw| ~ 19 xgboost's
    own float32 additivity error reaches 1e-5 (ulp 1.9e-6), so the high clip is tested with
    a hand-written booster in Dart instead (app/test/pipeline/model/booster_test.dart)."""
    n, p = 400, len(fm.FEATURES)
    x = rng.normal(size=(n, p))
    x[rng.random(x.shape) < 0.3] = np.nan
    a, b, c = (np.nan_to_num(x[:, k], nan=2.0) for k in (0, 4, 13))
    y = 2.5 + 4.5 * np.tanh(a) + np.clip(b * c, -1, 1) + rng.normal(0, 0.3, n)
    # Fewer, larger steps than D-017 keep the golden small; the model is a test device.
    config = {**ladder.XGB_CONFIG, "n_estimators": SYNTH_TREES, "learning_rate": 0.3}
    m = xgb.XGBRegressor(max_depth=SYNTH_DEPTH, base_score=float(y.mean()), **config)
    booster = m.fit(x, y).get_booster()
    booster.feature_names = list(fm.FEATURES)
    booster.set_attr(model_version="synthetic-golden")
    return booster


def coverage(model: dict) -> dict:
    dl = sum(
        sum(t["default_left"][i] for i, c in enumerate(t["left_children"]) if c != -1)
        for t in trees(model)
    )
    depth = max(len(t["left_children"]) for t in trees(model))
    return {"default_left_splits": dl, "max_nodes": depth}


def main() -> None:
    hashes = {rel: sha(rel) for rel in DEPENDS}
    rng = np.random.default_rng(PIPELINE.global_seed)
    shipped = xgb.Booster(model_file=str(export.MODEL_PATH))
    model = export.load_json()
    rand = random_rows(model, N_RANDOM, rng)
    rows = extreme_rows() + threshold_rows(model, rand[0][1]) + rand
    write(
        "shipped",
        {
            "sha256": hashes,
            "model": "shared/model_v1c_d.json",
            "clip": list(cv.CLIP),
            "cases": cases(shipped, rows),
        },
    )

    synth = synthetic_model(rng)
    smodel = json.loads(synth.save_raw("json"))
    cov = coverage(smodel)
    assert cov["default_left_splits"] > 0, cov
    srows = extreme_rows() + threshold_rows(smodel, random_rows(smodel, 1, rng)[0][1])
    srows += random_rows(smodel, N_RANDOM, rng)
    # A row that pushes raw below 0 (clip flag): tanh saturated low, product at -1.
    x = np.full(len(fm.FEATURES), np.nan)
    x[0], x[4], x[13] = -3.0, 2.0, -2.0
    srows.append(("clip_low", x))
    sc = cases(synth, srows)
    raws = [c["raw"] for c in sc if not c["rejected"]]
    assert min(raws) < cv.CLIP[0], min(raws)
    write(
        "synthetic",
        {
            "sha256": hashes,
            "model_json": smodel,
            "coverage": cov,
            "clip": list(cv.CLIP),
            "cases": sc,
        },
    )
    print(
        f"shipped {len(rows)} rows; synthetic {len(srows)} rows, {cov}, raw "
        f"[{min(raws):.2f}, {max(raws):.2f}]"
    )


if __name__ == "__main__":
    main()
