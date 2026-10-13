import importlib

import pytest

SUBPACKAGES = ["data", "pose", "kinematics", "events", "labels", "features", "model", "eval"]


@pytest.mark.parametrize("name", SUBPACKAGES)
def test_subpackage_imports_without_data(name):
    importlib.import_module(f"aclscreen.{name}")
