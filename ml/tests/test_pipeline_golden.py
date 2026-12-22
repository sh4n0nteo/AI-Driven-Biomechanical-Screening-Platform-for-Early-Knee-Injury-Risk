"""The Dart port's golden vectors (ml/tests/data/pipeline_golden/, D-007, D-021) must be
regenerated whenever a file they depend on changes. The Dart side compares against them in
app/test/pipeline/golden_test.dart."""

from __future__ import annotations

import gzip
import hashlib
import json
import math

import pytest

from aclscreen.paths import REPO_ROOT

GOLDEN = REPO_ROOT / "ml" / "tests" / "data" / "pipeline_golden"
FILES = sorted(GOLDEN.glob("*.json.gz"))


def test_goldens_exist():
    cases = json.loads((GOLDEN / "cases.json").read_text())
    names = {p.name.removesuffix(".json.gz") for p in FILES}
    assert {"filter", "spline", "geometry", *cases} == names


@pytest.mark.parametrize("path", FILES, ids=lambda p: p.name)
def test_golden_is_not_stale(path):
    hashes = json.loads(gzip.decompress(path.read_bytes()))["sha256"]
    for rel, digest in hashes.items():
        assert hashlib.sha256((REPO_ROOT / rel).read_bytes()).hexdigest() == digest, (
            f"{rel} changed: regenerate with ml/tests/data/make_pipeline_golden.py"
        )


def _load_generator(name="make_pipeline_golden"):
    import importlib.util
    import sys

    data = REPO_ROOT / "ml" / "tests" / "data"
    if str(data) not in sys.path:
        sys.path.insert(0, str(data))
    spec = importlib.util.spec_from_file_location(name, data / f"{name}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _decode(x):
    if x == "NaN":
        return float("nan")
    if isinstance(x, dict):
        return {k: _decode(v) for k, v in x.items()}
    if isinstance(x, list):
        return [_decode(v) for v in x]
    return x


def _assert_matches(got, want, path="stages"):
    # Floats to 1e-7 relative: regenerating on another CPU moves the last few ULPs (2e-8
    # measured on x86_64 against the committed goldens). Everything else must be identical.
    if isinstance(want, float) and isinstance(got, float):
        assert math.isclose(got, want, rel_tol=1e-7, abs_tol=1e-9), f"{path}: {got} != {want}"
        return
    assert type(got) is type(want), f"{path}: {type(got).__name__} != {type(want).__name__}"
    if isinstance(want, dict):
        assert got.keys() == want.keys(), f"{path}: keys differ"
        for k in want:
            _assert_matches(got[k], want[k], f"{path}/{k}")
    elif isinstance(want, list):
        assert len(got) == len(want), f"{path}: length {len(got)} != {len(want)}"
        for i, (a, b) in enumerate(zip(got, want, strict=True)):
            _assert_matches(a, b, f"{path}[{i}]")
    else:
        assert got == want, f"{path}: {got!r} != {want!r}"


@pytest.mark.parametrize("case", json.loads((GOLDEN / "cases.json").read_text()), ids=lambda c: c)
def test_python_oracle_reproduces_its_golden(case):
    """The hash check proves the files are unchanged; this proves they still compute the
    committed stages from the committed input (e.g. after a numpy/scipy upgrade)."""
    gen = _load_generator()
    doc = json.loads(gzip.decompress((GOLDEN / f"{case}.json.gz").read_bytes()))
    got = json.loads(json.dumps(gen.enc(gen.dump_trial(_decode(doc["input"])))))
    _assert_matches(got, doc["stages"])


@pytest.mark.parametrize("trial", ["A", "B", "C", "D", "E"])
def test_demo_trial_files_are_the_generator_output(trial):
    """app/assets/demo/<trial>.json is exactly what make_demo_trials.py writes (D-039)."""
    gen = _load_generator("make_demo_trials")
    stored = json.loads((REPO_ROOT / "app" / "assets" / "demo" / f"{trial}.json").read_text())
    _assert_matches(_decode(json.loads(json.dumps(gen.document(trial)))), _decode(stored))
