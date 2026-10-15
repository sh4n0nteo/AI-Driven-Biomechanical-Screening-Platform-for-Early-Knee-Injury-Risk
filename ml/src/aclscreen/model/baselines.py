"""Baselines of the D-017 ladder, frozen before any learned model exists (CLAUDE.md rule 4).

Each is fit_predict(train, test) -> predicted mocap-rule LESS total for the test rows.
- A0: training-fold mean of y (null model).
- A:  the video checklist total (frozen rules on BlazePose); nothing is fitted.
- A': checklist total + training-fold mean of (y - checklist total): one constant, the kind
      of bias correction D-004 allows, estimated on the training fold only.
"""

from __future__ import annotations

import numpy as np
import pandas as pd


def null_mean(train: pd.DataFrame, test: pd.DataFrame) -> np.ndarray:
    return np.full(len(test), train.y.mean())


def checklist(train: pd.DataFrame, test: pd.DataFrame) -> np.ndarray:
    return test.checklist_total.to_numpy(float)


def checklist_bias_corrected(train: pd.DataFrame, test: pd.DataFrame) -> np.ndarray:
    return test.checklist_total.to_numpy(float) + (train.y - train.checklist_total).mean()


BASELINES = {"A0": null_mean, "A": checklist, "A'": checklist_bias_corrected}
