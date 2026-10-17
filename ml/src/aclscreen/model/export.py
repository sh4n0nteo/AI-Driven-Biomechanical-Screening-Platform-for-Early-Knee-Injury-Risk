"""The shipped model artefact (decisions/D-022): model D's fixed D-017 configuration fitted once
on all included rows, saved as the booster's own JSON, which the app evaluates and explains in
Dart (app/lib/pipeline/model/).

- final_fit: the D-017 procedure (ladder.fit_xgb, depth 2) applied to every included row. Its
  performance is the cross-validated estimate already reported (v1b README, GPU limits);
  nothing here computes a metric against y (the fit has seen those rows).
- The input is exactly fm.FEATURES, in feature_dictionary.csv order, which is the order Dart's
  featureRow emits. Keys and targets (NON_INPUTS) never reach it; the booster's feature_names
  record the order so the Dart loader can refuse a mismatch.
- reference: xgboost's own outputs for rows (raw score, TreeSHAP with the base value last, the
  leaf reached in every tree), for the golden vectors and the real-data parity check.
"""

from __future__ import annotations

import csv
import hashlib
import json
from pathlib import Path

import numpy as np
import pandas as pd
import xgboost as xgb

from aclscreen.eval import cv
from aclscreen.features import matrix as fm
from aclscreen.model import ladder
from aclscreen.paths import REPO_ROOT

NAME = "model_v1b_d"
VERSION = "model-v1b-d"
MODEL_PATH = REPO_ROOT / "shared" / f"{NAME}.json"
SHA_PATH = REPO_ROOT / "shared" / f"{NAME}.json.sha256"
DEPTH = 2  # model D (D-017, primary)
TARGET = "y"
# Every stored matrix column that is not an input: the keys, the target and its binary flags.
NON_INPUTS = [*fm.KEYS, TARGET, *(f"y_ge{c}" for c in cv.CUTOFFS)]


def final_fit(df: pd.DataFrame, source: str, version: str = VERSION) -> xgb.Booster:
    """Model D fitted once on df's included rows (seed from GLOBAL_SEED via XGB_CONFIG).
    version: the model_version attribute (default the shipped v1b; "model-v1c-d", D-026)."""
    fm.check_sources(fm.FEATURES)
    train = df[df.included].reset_index(drop=True)
    booster = ladder.fit_xgb(train, DEPTH).get_booster()
    # Naming the columns changes no tree (tested); it lets the Dart loader check the order.
    booster.feature_names = list(fm.FEATURES)
    booster.set_attr(model_version=version, training_source=source, n_training_rows=str(len(train)))
    return booster


def save(booster: xgb.Booster, path: Path = MODEL_PATH) -> str:
    """Writes the JSON and its `shasum -a 256` line next to it; returns the SHA-256."""
    booster.save_model(path)
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    path.with_name(path.name + ".sha256").write_text(f"{digest}  {path.name}\n")
    return digest


def dictionary_names(dictionary_csv: Path) -> list[str]:
    with dictionary_csv.open(newline="") as f:
        return [row["name"] for row in csv.DictReader(f)]


def check_feature_names(model_json: dict, dictionary_csv: Path) -> None:
    """The booster's inputs are the dictionary's columns, in its order, and nothing else."""
    names = model_json["learner"]["feature_names"]
    expected = dictionary_names(dictionary_csv)
    if names != expected or names != fm.FEATURES:
        raise AssertionError(f"booster feature_names != feature_dictionary.csv: {names}")
    leaked = sorted(set(names) & set(NON_INPUTS))
    if leaked:
        raise AssertionError(f"key or target columns in the model input: {leaked}")


def reference(booster: xgb.Booster, x: np.ndarray) -> dict[str, np.ndarray]:
    """xgboost's outputs for rows x (columns in FEATURES order, NaN = MISSING):
    raw score (unclipped), contribs (n x (p + 1), base value last), leaves (n x trees), and the
    estimate clipped to the LESS range like the evaluation (cv.CLIP)."""
    d = xgb.DMatrix(x, missing=np.nan, feature_names=list(fm.FEATURES))
    raw = booster.predict(d, output_margin=True)
    contribs = booster.predict(d, pred_contribs=True)
    leaves = booster.predict(d, pred_leaf=True).astype(np.int64)
    err = np.abs(contribs.astype(float).sum(axis=1) - raw.astype(float)).max(initial=0.0)
    if err > ladder.ADDITIVITY_TOL:
        raise AssertionError(f"SHAP additivity off by {err:.2e} > {ladder.ADDITIVITY_TOL}")
    return {
        "raw": raw,
        "contribs": contribs,
        "leaves": leaves,
        "estimate": np.clip(raw, *cv.CLIP),
    }


def load_json(path: Path = MODEL_PATH) -> dict:
    return json.loads(path.read_text())
