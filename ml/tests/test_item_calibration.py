"""Analytic tests for the participant-weighted item-score candidate (D-037)."""

import numpy as np
import pytest

from aclscreen.model.item_calibration import predict_from_items


def test_shrinkage_missing_and_unseen_category():
    video = [[0], [1], [1], [1]]
    reference = [[0], [1], [1], [1]]
    participants = ["a", "b", "b", "b"]
    # Each participant has total weight one. Prior = 0.5, even with three jumps from b.
    scores = predict_from_items(video, reference, participants, [[0], [1], [2], [np.nan]])
    np.testing.assert_allclose(scores, [0.25, 0.75, 0.5, 0.5])


def test_completely_unseen_item_and_multiple_point_scales():
    video = [[np.nan, 0], [np.nan, 1]]
    reference = [[0, 0], [2, 1]]
    scores = predict_from_items(video, reference, ["a", "b"], [[np.nan, 0], [1, 1]])
    np.testing.assert_allclose(scores, [1.25, 1.75])


def test_requires_independent_complete_reference_and_consistent_width():
    with pytest.raises(ValueError, match="reference items must be finite"):
        predict_from_items([[1]], [[np.nan]], ["a"], [[1]])
    with pytest.raises(ValueError, match="does not match"):
        predict_from_items([[1]], [[1]], ["a"], [[1, 1]])
