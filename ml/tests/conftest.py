"""Tests marked @pytest.mark.data need the real dataset; skip them when it is absent (e.g. CI)."""

import pytest

from aclscreen.paths import data_root_available


def pytest_collection_modifyitems(config, items):
    if data_root_available():
        return
    skip = pytest.mark.skip(reason="ACLSCREEN_DATA_ROOT unset or missing")
    for item in items:
        # Check the marker itself: item.keywords also holds parametrize ids, so a
        # test parametrized with the value "data" would be skipped by mistake.
        if item.get_closest_marker("data") is not None:
            item.add_marker(skip)
