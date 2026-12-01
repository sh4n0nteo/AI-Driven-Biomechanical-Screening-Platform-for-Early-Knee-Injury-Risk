"""Research candidate for estimating a reference LESS total from paired checklist items."""

from __future__ import annotations

import numpy as np


def predict_from_items(video_train, reference_train, groups, video_test) -> np.ndarray:
    """Sum expected reference-item points given each observed video item.

    Each participant contributes one unit of training weight. Each observed category
    receives one additional unit at its training marginal. An unmeasured or unseen
    category receives that marginal directly. No reference scores enter at inference.
    """
    video = np.asarray(video_train, dtype=float)
    reference = np.asarray(reference_train, dtype=float)
    observed = np.asarray(video_test, dtype=float)
    groups = np.asarray(groups)
    if video.ndim != 2 or video.shape != reference.shape or not len(video):
        raise ValueError("expected nonempty paired training matrices")
    if groups.shape != (len(video),) or observed.ndim != 2 or observed.shape[1] != video.shape[1]:
        raise ValueError("participant count or number of video items does not match")
    if not np.isfinite(reference).all() or np.isinf(video).any() or np.isinf(observed).any():
        raise ValueError("reference items must be finite and missing video items must be NaN")

    _, group_index, group_size = np.unique(groups, return_inverse=True, return_counts=True)
    weight = 1.0 / group_size[group_index]
    prior = np.average(reference, weights=weight, axis=0)
    expected = np.broadcast_to(prior, observed.shape).copy()
    for item in range(video.shape[1]):
        train_item = video[:, item]
        for category in np.unique(train_item[np.isfinite(train_item)]):
            match = train_item == category
            points = np.dot(weight[match], reference[match, item])
            expected[observed[:, item] == category, item] = (points + prior[item]) / (
                weight[match].sum() + 1
            )
    return expected.sum(axis=1)
