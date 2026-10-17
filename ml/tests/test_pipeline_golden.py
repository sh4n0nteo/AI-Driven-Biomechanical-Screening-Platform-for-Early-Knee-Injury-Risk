"""The Dart port's golden vectors (ml/tests/data/pipeline_golden/, D-007, D-021) must be
regenerated whenever a file they depend on changes. The Dart side compares against them in
app/test/pipeline/golden_test.dart."""

from __future__ import annotations

import gzip
import hashlib
import json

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
