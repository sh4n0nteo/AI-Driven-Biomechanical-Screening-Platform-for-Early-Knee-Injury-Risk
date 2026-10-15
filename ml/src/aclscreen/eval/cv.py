"""Outer validation for the mocap-rule LESS regression (decisions/D-017, D-002).

Subject-wise, stratified 3-fold x 20 repeats, no inner loop, no fixed test set:
- subjects are sorted by their mean target (ties by subject id) and cut into blocks of
  n_folds; each fold gets one subject from every block. y is used only to assign subjects;
- n_repeats DISTINCT partitions are drawn from a generator seeded with GLOBAL_SEED;
- every model predicts every row exactly once per repeat (pooled out-of-fold), metrics are
  computed per repeat on those pooled predictions, and results are exported only as
  mean +- SD over the repeats (CLAUDE.md rule 6). Never one split.
"""

from __future__ import annotations

from collections.abc import Callable, Sequence

import numpy as np
import pandas as pd

from aclscreen.config import LESS, PIPELINE
from aclscreen.eval import agreement as ag

N_FOLDS = 3
N_REPEATS = 20
CLIP = (0.0, float(LESS.max_score))  # predictions clipped to the LESS range [0, 19]
CUTOFFS = sorted({LESS.cutoff, *LESS.sensitivity_cutoffs})

Split = tuple[np.ndarray, np.ndarray]  # (train row indices, test row indices)
# fit_predict(train frame, test frame) -> predictions for the test rows
Model = Callable[[pd.DataFrame, pd.DataFrame], np.ndarray]


def assert_disjoint(groups: Sequence, train: np.ndarray, test: np.ndarray) -> None:
    """CLAUDE.md rule 5: no subject in both partitions."""
    g = np.asarray(groups)
    both = set(g[train]) & set(g[test])
    if both:
        raise AssertionError(f"subjects in train and test: {sorted(both)}")


def stratified_partition(
    groups: Sequence, y: Sequence[float], n_folds: int, rng: np.random.Generator
) -> dict[str, int]:
    """subject -> fold: subjects sorted by mean y (ties by id), cut into blocks of n_folds,
    one subject of every block per fold."""
    g, y = np.asarray(groups), np.asarray(y, float)
    subjects = sorted(set(g), key=lambda s: (y[g == s].mean(), s))
    if len(subjects) % n_folds:
        raise ValueError(f"{len(subjects)} subjects do not split into {n_folds} equal folds")
    fold_of = {}
    for b in range(0, len(subjects), n_folds):
        for f, s in zip(rng.permutation(n_folds), subjects[b : b + n_folds], strict=True):
            fold_of[s] = int(f)
    return fold_of


def splits_from(partition: dict[str, int], groups: Sequence) -> list[Split]:
    """Row splits of any matrix (two_view, single_view) for one subject partition."""
    g = np.asarray(groups)
    fold = np.array([partition[s] for s in g])
    splits = [(np.flatnonzero(fold != f), np.flatnonzero(fold == f)) for f in sorted(set(fold))]
    for tr, te in splits:
        assert_disjoint(g, tr, te)
    return splits


def repeated_partitions(
    groups: Sequence,
    y: Sequence[float],
    n_folds: int = N_FOLDS,
    n_repeats: int = N_REPEATS,
    seed: int = PIPELINE.global_seed,
) -> list[dict[str, int]]:
    """n_repeats DISTINCT stratified subject partitions."""
    rng = np.random.default_rng(seed)
    seen, out = set(), []
    for _ in range(10_000):
        p = stratified_partition(groups, y, n_folds, rng)
        key = frozenset(frozenset(s for s in p if p[s] == f) for f in range(n_folds))
        if key not in seen:
            seen.add(key)
            out.append(p)
            if len(out) == n_repeats:
                return out
    raise ValueError(f"only {len(out)} distinct partitions exist, {n_repeats} requested")


def out_of_fold(model: Model, df: pd.DataFrame, splits: list[Split]) -> np.ndarray:
    """Pooled out-of-fold predictions of one repeat, clipped to CLIP."""
    pred = np.full(len(df), np.nan)
    for tr, te in splits:
        assert_disjoint(df.subject_id.to_numpy(), tr, te)
        pred[te] = model(df.iloc[tr], df.iloc[te])
    if np.isnan(pred).any():
        raise AssertionError("a row was not predicted exactly once")
    return np.clip(pred, *CLIP)


def _binary(pred, y, c: int) -> dict:
    p, t = pred >= c, y >= c
    tp, fp = int(np.sum(p & t)), int(np.sum(p & ~t))
    fn, tn = int(np.sum(~p & t)), int(np.sum(~p & ~t))
    kappa, _, _ = ag.cohen_kappa(p.astype(float), t.astype(float))
    return {
        f"ge{c}_tp": tp, f"ge{c}_fp": fp, f"ge{c}_fn": fn, f"ge{c}_tn": tn,
        f"ge{c}_sensitivity": tp / (tp + fn) if tp + fn else np.nan,
        f"ge{c}_specificity": tn / (tn + fp) if tn + fp else np.nan,
        f"ge{c}_kappa": kappa,
    }  # fmt: skip


def metrics(pred: np.ndarray, y: np.ndarray) -> dict:
    with np.errstate(invalid="ignore", divide="ignore"):  # constant subset -> ICC NaN
        s = ag.summary(pred, y)  # error = predicted - mocap-rule LESS
    out = {k: s[k] for k in ("n", "mae", "rmse", "icc_2_1", "ba_bias", "ba_lo", "ba_hi")}
    for c in CUTOFFS:
        out.update(_binary(pred, y, c))
    return out


def subsets(df: pd.DataFrame) -> dict[str, np.ndarray]:
    out = {"all": np.ones(len(df), bool)}
    for v in sorted(df.trial_variant.unique()):
        out[v] = (df.trial_variant == v).to_numpy()
    for s in sorted(df.subject_id.unique()):
        out[s] = (df.subject_id == s).to_numpy()
    return out


def evaluate(
    models: dict[str, Model], df: pd.DataFrame, partitions: list[dict[str, int]]
) -> tuple[pd.DataFrame, dict[str, np.ndarray]]:
    """Per-repeat metrics (long: model, repeat, subset, metric, value) and the out-of-fold
    predictions (model -> repeats x rows). Internal; export with `summarise` only."""
    y = df.y.to_numpy(float)
    sub = subsets(df)
    rows, preds = [], {}
    for name, model in models.items():
        repeats = [splits_from(p, df.subject_id) for p in partitions]
        preds[name] = np.vstack([out_of_fold(model, df, s) for s in repeats])
        for r, p in enumerate(preds[name]):
            for sname, m in sub.items():
                ms = metrics(p[m], y[m])
                rows += [(name, r, sname, k, v) for k, v in ms.items()]
    return pd.DataFrame(rows, columns=["model", "repeat", "subset", "metric", "value"]), preds


def summarise(per_repeat: pd.DataFrame) -> pd.DataFrame:
    """The ONLY export (rule 6): mean +- SD over repeats, never a single split."""
    g = per_repeat.groupby(["model", "subset", "metric"], sort=False).value
    out = pd.DataFrame({"mean": g.mean(), "sd": g.std(ddof=1), "n_repeats": g.size()})
    return out.reset_index()


def paired(per_repeat: pd.DataFrame, a: str, b: str, metric: str = "mae") -> dict:
    """a vs b on the same folds: mean +- SD over repeats of (a - b), and the share of repeats
    in which a is better (lower)."""
    m = per_repeat[(per_repeat.subset == "all") & (per_repeat.metric == metric)]
    va = m[m.model == a].set_index("repeat").value
    vb = m[m.model == b].set_index("repeat").value
    d = (va - vb).to_numpy()
    return {
        "a": a, "b": b, "metric": metric, "diff_mean": float(d.mean()),
        "diff_sd": float(d.std(ddof=1)), "a_wins_share": float(np.mean(d < 0)),
        "n_repeats": int(d.size),
    }  # fmt: skip


def subject_permuted_targets(
    df: pd.DataFrame, labels: pd.DataFrame, perm: dict[str, str], target: str
) -> np.ndarray:
    """Permutation null at SUBJECT level (D-017): row (s, variant, trial rank) gets the target
    of (perm[s], variant, same rank) from the full label file, where every subject has all its
    trials. Ranks are by trial id within (subject, variant), counted over the label file, so a
    subject with excluded trials still maps onto the donor's matching trials."""
    lab = labels.assign(rank=labels.groupby(["subject", "variant"]).trial.rank(method="first"))
    rank = lab.set_index(["subject", "trial"])["rank"]
    donor = lab.set_index(["subject", "variant", "rank"])[target]
    key = [
        (perm[s], v, rank[(s, t)])
        for s, t, v in zip(df.subject_id, df.trial_id, df.trial_variant, strict=True)
    ]
    return donor.loc[key].to_numpy(float)
