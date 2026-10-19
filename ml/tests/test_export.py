"""The shipped model artefact's export (decisions/D-022): input columns in dictionary order, no
key or target reaching the input, deterministic, naming changes no tree. Synthetic frames with
the stored matrix's 55 columns."""

from __future__ import annotations

import hashlib
import json

import numpy as np
import pandas as pd
import pytest
import xgboost as xgb

from aclscreen.features import matrix as fm
from aclscreen.model import export, ladder
from aclscreen.paths import REPO_ROOT

DICTIONARY = REPO_ROOT / "ml" / "spikes" / "2026-10-15-model-v1" / "feature_dictionary.csv"
TARGETS = [c for c in export.NON_INPUTS if c not in fm.KEYS]


def frame(n=45, seed=0) -> pd.DataFrame:
    """A stored-matrix-shaped frame: KEYS + FEATURES + targets, some NaN, 8 excluded rows."""
    rng = np.random.default_rng(seed)
    x = rng.normal(size=(n, len(fm.FEATURES)))
    x[rng.random(x.shape) < 0.1] = np.nan
    df = pd.DataFrame(x, columns=fm.FEATURES)
    df.insert(0, "subject_id", [f"s{i % 9}" for i in range(n)])
    df.insert(1, "trial_id", [f"t{i}" for i in range(n)])
    df.insert(2, "trial_variant", np.where(np.arange(n) % 2, "bilateral", "asymmetric"))
    df.insert(3, "view", "two_view")
    df.insert(4, "included", np.arange(n) % 6 != 5)
    df["y"] = 3 + 2 * np.nan_to_num(x[:, 4]) + np.nan_to_num(x[:, 0]) * np.nan_to_num(x[:, 1])
    for c in TARGETS[1:]:
        df[c] = df.y >= int(c.removeprefix("y_ge"))
    return df


def fit_bytes(df, tmp_path, name="m.json") -> bytes:
    path = tmp_path / name
    export.save(export.final_fit(df, "synthetic"), path)
    return path.read_bytes()


def test_frame_has_the_stored_columns():
    df = frame()
    assert len(df.columns) == 55
    assert list(df.columns) == [*fm.KEYS, *fm.FEATURES, *TARGETS]


def test_non_inputs_are_disjoint_from_the_inputs():
    assert len(fm.FEATURES) == 46
    assert set(export.NON_INPUTS).isdisjoint(fm.FEATURES)
    assert [*fm.KEYS, "y", "y_ge4", "y_ge5", "y_ge6"] == export.NON_INPUTS


def test_feature_names_are_the_dictionary_order(tmp_path):
    fit_bytes(frame(), tmp_path)
    doc = json.loads((tmp_path / "m.json").read_text())
    assert doc["learner"]["feature_names"] == export.dictionary_names(DICTIONARY) == fm.FEATURES
    assert doc["learner"]["learner_model_param"]["num_feature"] == "46"
    export.check_feature_names(doc, DICTIONARY)
    doc["learner"]["feature_names"] = fm.FEATURES[::-1]
    with pytest.raises(AssertionError, match="feature_dictionary"):
        export.check_feature_names(doc, DICTIONARY)


@pytest.mark.parametrize("column", [c for c in export.NON_INPUTS if c not in ("y", "included")])
def test_leakage_keys_and_flags_change_nothing(column, tmp_path):
    """(a) Any key column or y_ge4/5/6, changed on every row: the JSON is byte-identical."""
    df = frame()
    before = fit_bytes(df, tmp_path, "a.json")
    changed = df.copy()
    changed[column] = ~df[column] if df[column].dtype == bool else df[column] + "_x"
    assert fit_bytes(changed, tmp_path, "b.json") == before


@pytest.mark.parametrize("column", [c for c in frame().columns if c != "included"])
def test_leakage_excluded_rows_change_nothing(column, tmp_path):
    """(b) Any value of an EXCLUDED row (included = false), inputs and y too: byte-identical."""
    df = frame()
    before = fit_bytes(df, tmp_path, "a.json")
    changed = df.copy()
    out = ~df.included
    assert out.sum() > 0
    if df[column].dtype == bool:
        changed.loc[out, column] = ~df.loc[out, column]
    elif pd.api.types.is_numeric_dtype(df[column]):
        changed.loc[out, column] = 1e6
    else:
        changed.loc[out, column] = df.loc[out, column] + "_x"
    assert fit_bytes(changed, tmp_path, "b.json") == before


def test_positive_control_y_on_one_included_row_changes_the_model(tmp_path):
    """(c) Without this, (a) and (b) would also pass for a fit that ignored its inputs."""
    df = frame()
    before = fit_bytes(df, tmp_path, "a.json")
    changed = df.copy()
    row = int(np.flatnonzero(df.included)[0])
    changed.loc[row, "y"] += 5.0
    assert fit_bytes(changed, tmp_path, "b.json") != before


def test_naming_changes_no_tree(tmp_path):
    df = frame()
    plain = ladder.fit_xgb(df[df.included].reset_index(drop=True), export.DEPTH).get_booster()
    plain.save_model(tmp_path / "plain.json")
    fit_bytes(df, tmp_path)
    trees = [
        json.loads((tmp_path / f).read_text())["learner"]["gradient_booster"]
        for f in ("plain.json", "m.json")
    ]
    assert trees[0] == trees[1]


def test_deterministic(tmp_path):
    assert fit_bytes(frame(), tmp_path, "a.json") == fit_bytes(frame(), tmp_path, "b.json")


def test_reference_outputs(tmp_path):
    df = frame()
    booster = export.final_fit(df, "synthetic")
    x = df[fm.FEATURES].to_numpy(float)
    ref = export.reference(booster, x)
    n_trees = ladder.XGB_CONFIG["n_estimators"]
    assert ref["contribs"].shape == (len(df), len(fm.FEATURES) + 1)
    assert ref["leaves"].shape == (len(df), n_trees)
    assert ref["raw"].dtype == np.float32
    np.testing.assert_allclose(ref["contribs"].sum(axis=1), ref["raw"], atol=ladder.ADDITIVITY_TOL)
    sha = export.save(booster, tmp_path / "m.json")
    assert (tmp_path / "m.json.sha256").read_text() == f"{sha}  m.json\n"


def test_shipped_artefact():
    """shared/model_v1c_d.json (D-026 d): hash file, MODELS.md, dictionary order, metadata,
    xgboost."""
    digest = hashlib.sha256(export.MODEL_PATH.read_bytes()).hexdigest()
    assert export.SHA_PATH.read_text() == f"{digest}  {export.MODEL_PATH.name}\n"
    assert digest in (REPO_ROOT / "models" / "MODELS.md").read_text()
    doc = export.load_json()
    export.check_feature_names(doc, DICTIONARY)
    assert doc["version"] == [int(v) for v in xgb.__version__.split(".")[:3]]
    assert doc["learner"]["attributes"] == {
        "model_version": export.VERSION,
        "n_training_rows": "48",
        "training_source": "browser_cpu_aligned",
    }
