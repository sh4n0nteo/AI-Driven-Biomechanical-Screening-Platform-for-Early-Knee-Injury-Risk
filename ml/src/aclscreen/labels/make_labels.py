"""Mocap-rule LESS labels from mocap kinematics: data/manifests/mocap_rule_less.csv.

Naming (D-015): these labels are the LESS rules applied to mocap kinematics, called
"mocap-rule LESS" everywhere. They are not rater-scored LESS; results are worded as agreement
with mocap-rule LESS.

    cd ml && .venv/bin/python -m aclscreen.labels.make_labels

D-001: the labels are the LESS rules applied to REFERENCE (mocap + force plate) kinematics.
The rule-based baseline is the same rules applied to BlazePose kinematics. The label
generator must never be the same function of the same inputs as the baseline (CP1 did that
and got kappa = 1 by construction), so this module accepts source == "mocap" only.

Covers all 60 mocap trials (10 subjects, subject 6 included: it has mocap and force plates,
no public video). Events: force-plate IC per foot (opencap_contacts.csv) and peak IK knee
flexion per leg (opencap_trials.csv), both on the mocap clock; no video involved. Excluded
trials are logged to data/manifests/exclusions.csv (stage "mocap_rule_less").

The CSV's first line is a version tag: the rules version from less_rules.json and the git
hash of the code that wrote it.
"""

from __future__ import annotations

import subprocess
from collections.abc import Iterable

import pandas as pd

from aclscreen import paths
from aclscreen.config import LESS
from aclscreen.errors import DegenerateGeometryError
from aclscreen.labels import less_rules as lr
from aclscreen.labels.kinematics import SIDES, LandingKinematics, from_mocap

OUT = paths.MANIFESTS / "mocap_rule_less.csv"
STAGE = "mocap_rule_less"
PREFIX = "mocap_rule_less_"  # D-015: every label column says what it is
SENSITIVITY_EXCLUDE = frozenset({5, 15})  # D-014 §5: lateral knee marker bias


def label_row(k: LandingKinematics) -> dict:
    """Item scores, mocap-rule LESS totals and binary labels for one trial. Mocap only (D-001)."""
    assert k.source == "mocap", f"labels come from mocap only (D-001), got {k.source!r}"
    scores = lr.score(k)
    tot = lr.total(scores)
    row = {f"item{n}": scores[n] for n in sorted(scores)}
    row |= {
        "n_measured": lr.n_measured(scores),
        f"{PREFIX}total": tot,
        f"{PREFIX}total_prorated": lr.prorated_total(scores),
        f"{PREFIX}total_excl_5_15": lr.total(scores, SENSITIVITY_EXCLUDE),
    }
    for c in sorted({LESS.cutoff, *LESS.sensitivity_cutoffs}):
        row[f"{PREFIX}ge{c}"] = int(tot >= c)
    for s in SIDES:
        row[f"strike_index_{s}"] = k.strike_index.get(s)
        row[f"foot_angle_ic_{s}"] = k.foot_angle_ic.get(s)
    return row


def make_labels(trials: Iterable[tuple[str, str, str, LandingKinematics]]) -> pd.DataFrame:
    """(subject, trial, variant, kinematics) -> one label row per trial. Rejects anything
    that is not mocap (D-001)."""
    rows = []
    for subject, trial, variant, k in trials:
        if k.source != "mocap":
            raise ValueError(f"{subject} {trial}: labels come from mocap only (D-001)")
        rows.append({"subject": subject, "trial": trial, "variant": variant, **label_row(k)})
    return pd.DataFrame(rows)


def _git_hash() -> str:
    out = subprocess.run(
        ["git", "rev-parse", "--short", "HEAD"], cwd=paths.REPO_ROOT, capture_output=True, text=True
    )
    dirty = subprocess.run(
        ["git", "status", "--porcelain", "--", "ml/src", "shared"],
        cwd=paths.REPO_ROOT,
        capture_output=True,
        text=True,
    ).stdout.strip()
    return out.stdout.strip() + ("-dirty" if dirty else "")


def load_mocap_trials():
    """Yield (subject, trial, variant, LandingKinematics) for every mocap trial; log the
    ones that can't be built."""
    from aclscreen.data import opencap as oc

    trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv")
    contacts = pd.read_csv(paths.MANIFESTS / "opencap_contacts.csv").set_index(["subject", "trial"])
    excluded = []
    root = paths.DATA_ROOT
    for t in trials.itertuples():
        c = contacts.loc[(t.subject_id, t.trial_id)]
        ic = {"L": c.ic_time_L, "R": c.ic_time_R}
        kf = {"L": t.kfmax_time_L, "R": t.kfmax_time_R}
        if any(pd.isna(v) for v in [*ic.values(), *kf.values()]):
            excluded.append((t.subject_id, t.trial_id, "NO_EVENTS", f"IC {ic}, KFmax {kf}"))
            continue
        try:
            k = from_mocap(
                oc.read_trc(root / t.trc_path),
                oc.read_mot(root / t.ik_path)[0],
                oc.read_mot(root / t.forces_path)[0],
                ic,
                kf,
            )
        except DegenerateGeometryError as e:
            excluded.append((t.subject_id, t.trial_id, "DEGENERATE_GEOMETRY", str(e)))
            continue
        yield t.subject_id, t.trial_id, t.variant, k
    _log_exclusions(excluded)


def _log_exclusions(excluded: list[tuple[str, str, str, str]]) -> None:
    path = paths.MANIFESTS / "exclusions.csv"
    ex = pd.read_csv(path, dtype=str)
    ex = ex[ex.stage != STAGE]
    new = pd.DataFrame(
        [(s, t, "", STAGE, code, d) for s, t, code, d in excluded], columns=ex.columns
    )
    pd.concat([ex, new]).to_csv(path, index=False)


def main() -> None:
    df = make_labels(load_mocap_trials())
    with OUT.open("w") as f:
        tag = "labels=mocap-rule LESS (D-001, D-014, D-015)"
        f.write(f"# rules={LESS.version}; git={_git_hash()}; {tag}\n")
        df.to_csv(f, index=False)
    print(f"{len(df)} trials -> {OUT}")


if __name__ == "__main__":
    main()
