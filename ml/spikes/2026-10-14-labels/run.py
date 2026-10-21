"""T13b labels: LESS rules on mocap ("mocap-rule LESS" labels, D-015) vs BlazePose (rule-based
baseline). See README.md.

    cd ml && .venv/bin/python spikes/2026-10-14-labels/run.py

Rules and adapters are frozen at 5aac48c; labels at f0f7321, renamed by D-015
(data/manifests/mocap_rule_less.csv; same values, asserted below).
Writes here: baseline_scores.csv, item_agreement.csv, total_agreement.csv, binary_agreement.csv,
class_balance.csv, item_prevalence.csv, total_distribution.csv, cop_check.csv,
volleyball_check.csv, summary.json. Exclusions (stage labels_baseline) to
data/manifests/exclusions.csv.
"""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path

import numpy as np
import pandas as pd

from aclscreen import paths
from aclscreen.config import LESS, PIPELINE
from aclscreen.errors import DegenerateGeometryError
from aclscreen.eval import agreement as ag
from aclscreen.kinematics import normalise as nm
from aclscreen.labels import less_rules as lr
from aclscreen.labels import make_labels as mk
from aclscreen.labels import volleyball as vb
from aclscreen.labels.kinematics import SIDES, from_blazepose, near_leg_only
from aclscreen.pose import extraction as ex
from aclscreen.pose import preprocess as pp

HERE = Path(__file__).resolve().parent
ITEMS = list(range(1, 18))
CUTOFFS = sorted({LESS.cutoff, *LESS.sensitivity_cutoffs})
EXCL = mk.SENSITIVITY_EXCLUDE
STAGE = "labels_baseline"
MRL = mk.PREFIX  # mocap-rule LESS columns (D-015)
# Baseline configurations (D-014 §4, §3). "ref" = which mocap scores they are compared with.
# D-032: the labels spike's baseline (checklist and D-014 §7 inclusion) was computed with the
# D-010 descent. Pinned so it reproduces; the D-032 audit sets this to "d032".
DESCENT_RULE = "d010"

CONFIGS = {
    "two_view": {"view": "two_view", "ref": "mocap"},
    "two_view_vs_near_leg_mocap": {"view": "two_view", "ref": "mocap_near_leg"},
    "single_view_primary": {"view": "single_view", "ref": "mocap"},
    "single_view_secondary": {"view": "single_view", "ref": "mocap", "displacement": True},
}


def _t13b():
    p = HERE.parent / "2026-10-14-kinematics-events" / "run.py"
    spec = importlib.util.spec_from_file_location("t13b_run", p)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def per_view(subject, trial, cam, role, near_side, fps, root=None):
    """Per-view gate -> fill -> filter (D-009), exactly as T13b (no file written).

    root: the folder holding landmarks/ (default INTERIM, the Python extraction; D-020 passes
    the browser-CPU landmarks' folder)."""
    root = paths.INTERIM if root is None else root
    raw = pd.read_parquet(ex.landmark_path(root, subject, trial, cam, filtered=False))
    return pp.preprocess_raw(raw, fps, PIPELINE.gate_landmarks(role, near_side))


def score_row(scores: dict, exclude=frozenset()) -> dict:
    return {
        **{f"item{n}": scores[n] for n in ITEMS},
        "n_measured": lr.n_measured(scores),
        "total": lr.total(scores),
        "total_prorated": lr.prorated_total(scores),
        "total_excl_5_15": lr.total(scores, EXCL),
    }


# ---------------------------------------------------------------- scoring


def baseline_scores(
    trials: pd.DataFrame, mocap_kin: dict, root=None, lags: dict | None = None
) -> tuple[pd.DataFrame, list]:
    """root: landmark folder for per_view (default INTERIM, D-020).
    lags (D-026, default None = unchanged): (subject, trial) -> (lag, reason). The lateral
    table and its gaps are moved onto the frontal axis by the app sync's lag (shift_lateral,
    D-023 c 6) before scoring; lag None = sync unresolved, so the two_view configs are skipped
    and logged with the sync's reason (the app refuses the trial). Single view is unaffected."""
    shift = None if lags is None else _t13b().shift_lateral
    rows, excluded = [], []
    for t in trials.itertuples():
        fps, w, h = t.fps, t.width, t.height
        f_pv, f_gaps = per_view(t.subject_id, t.trial_id, t.frontal_cam, "frontal", None, fps, root)
        l_pv, l_gaps = per_view(
            t.subject_id, t.trial_id, t.lateral_cam, "lateral", t.near_side, fps, root
        )
        lag, sync_reason = (0, None) if lags is None else lags[(t.subject_id, t.trial_id)]
        if shift is not None and lag is not None:
            l_pv, l_gaps = shift(l_pv, l_gaps, lag, f_pv.frame.to_numpy())
        near = {"left": "L", "right": "R"}[t.near_side]
        base = {"subject": t.subject_id, "trial": t.trial_id, "variant": t.variant}
        mk_ = mocap_kin[(t.subject_id, t.trial_id)]
        refs = {"mocap": lr.score(mk_), "mocap_near_leg": lr.score(near_leg_only(mk_, near))}
        for name, c in CONFIGS.items():
            if lag is None and c["view"] == "two_view":
                excluded.append((t.subject_id, t.trial_id, name, sync_reason, "sync k = 0"))
                continue
            try:
                k = from_blazepose(
                    f_pv, l_pv, t.near_side, w, h, fps, c["view"], c.get("displacement", False),
                    descent_rule=DESCENT_RULE,
                )
            except DegenerateGeometryError as e:
                excluded.append((t.subject_id, t.trial_id, name, "DEGENERATE_GEOMETRY", str(e)))
                continue
            ic = {s: None if k.ic_time_s[s] is None else round(k.ic_time_s[s] * fps) for s in SIDES}
            kf = {
                s: None if k.kfmax_time_s[s] is None else round(k.kfmax_time_s[s] * fps)
                for s in SIDES
            }
            win = nm.landing_window(ic, kf)
            gaps = f_gaps + (l_gaps if c["view"] == "two_view" else [])
            reason = win if isinstance(win, str) else nm.inclusion(gaps, *win)
            if reason:
                excluded.append((t.subject_id, t.trial_id, name, reason, f"window {win}"))
            rows.append(
                {
                    **base,
                    "config": name,
                    "included": reason is None,
                    "inclusion_reason": reason,
                    "near_side": near,
                    **score_row(lr.score(k)),
                    **{f"{MRL}{k_}": v for k_, v in score_row(refs[c["ref"]]).items()},
                }
            )
    return pd.DataFrame(rows), excluded


# ---------------------------------------------------------------- agreement


def _num(s: pd.Series) -> np.ndarray:
    return pd.to_numeric(s, errors="coerce").to_numpy(float)


def item_agreement(df: pd.DataFrame) -> pd.DataFrame:
    out = []
    for keys, g in _groups(df):
        for n in ITEMS:
            b, r = _num(g[f"item{n}"]), _num(g[f"{MRL}item{n}"])
            kappa, pct, npair = ag.cohen_kappa(b, r)
            out.append(
                {
                    **keys,
                    "item": n,
                    "n_pairs": npair,
                    "n_missing_baseline": int(np.isnan(b).sum()),
                    "n_missing_label": int(np.isnan(r).sum()),
                    "kappa": kappa,
                    "pct_agree": pct,
                    f"{MRL}mean": np.nanmean(r) if np.isfinite(r).any() else np.nan,
                    "baseline_mean": np.nanmean(b) if np.isfinite(b).any() else np.nan,
                }
            )
    return pd.DataFrame(out)


def total_agreement(df: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame]:
    tot, binary = [], []
    for keys, g in _groups(df, per_subject=True):
        for kind in ("total", "total_prorated", "total_excl_5_15"):
            b, r = _num(g[kind]), _num(g[f"{MRL}{kind}"])
            bias, lo, hi = ag.bland_altman(b, r)
            tot.append(
                {
                    **keys,
                    "total": kind,
                    "n": int(np.sum(np.isfinite(b) & np.isfinite(r))),
                    "icc_2_1": ag.icc_2_1(np.column_stack([b, r])),
                    "ba_bias": bias,
                    "ba_lo": lo,
                    "ba_hi": hi,
                    f"{MRL}mean": np.nanmean(r),
                    "baseline_mean": np.nanmean(b),
                }
            )
            if kind == "total_prorated":
                continue  # binary labels use the measurable-only totals (and the sensitivity set)
            for c in CUTOFFS:
                yb, yr = (b >= c).astype(float), (r >= c).astype(float)
                tp, fp = int(np.sum((yb == 1) & (yr == 1))), int(np.sum((yb == 1) & (yr == 0)))
                fn, tn = int(np.sum((yb == 0) & (yr == 1))), int(np.sum((yb == 0) & (yr == 0)))
                kappa, pct, _ = ag.cohen_kappa(yb, yr)
                binary.append(
                    {
                        **keys,
                        "total": kind,
                        "cutoff": c,
                        "tp": tp,
                        "fp": fp,
                        "fn": fn,
                        "tn": tn,
                        "kappa": kappa,
                        "pct_agree": pct,
                        "sensitivity": tp / (tp + fn) if tp + fn else np.nan,
                        "specificity": tn / (tn + fp) if tn + fp else np.nan,
                    }
                )
    return pd.DataFrame(tot), pd.DataFrame(binary)


def _groups(df: pd.DataFrame, per_subject: bool = True):
    """(keys, rows): config x set (included / all) x variant (all / bilateral / asymmetric),
    plus per subject (set = included, variant = all)."""
    for config, g in df.groupby("config"):
        for set_, gs in (("included", g[g.included]), ("all", g)):
            for variant, gv in (
                ("all", gs),
                ("bilateral", gs[gs.variant == "bilateral"]),
                ("asymmetric", gs[gs.variant == "asymmetric"]),
            ):
                yield {"config": config, "set": set_, "variant": variant, "subject": "all"}, gv
            if per_subject and set_ == "included":
                for subject, gsub in gs.groupby("subject"):
                    yield (
                        {
                            "config": config,
                            "set": set_,
                            "variant": "all",
                            "subject": subject,
                        },
                        gsub,
                    )


# ---------------------------------------------------------------- class balance (G0 row 5)


def class_balance(labels: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    rows = []
    for kind in (f"{MRL}total", f"{MRL}total_excl_5_15"):
        for c in CUTOFFS:
            for variant, g in (
                ("all", labels),
                ("bilateral", labels[labels.variant == "bilateral"]),
                ("asymmetric", labels[labels.variant == "asymmetric"]),
            ):
                pos = g[kind] >= c
                by_subj = pos.groupby(g.subject)
                rows.append(
                    {
                        "total": kind,
                        "cutoff": c,
                        "variant": variant,
                        "trials": len(g),
                        "positive_trials": int(pos.sum()),
                        "subjects": g.subject.nunique(),
                        "subjects_any_positive": int(by_subj.any().sum()),
                        "subjects_majority_positive": int((by_subj.mean() > 0.5).sum()),
                    }
                )
    prev = pd.DataFrame(
        [
            {
                "item": n,
                "mean_score": labels[f"item{n}"].mean(),
                "prevalence_any": (labels[f"item{n}"] > 0).mean(),
                "bilateral": labels.loc[labels.variant == "bilateral", f"item{n}"].mean(),
                "asymmetric": labels.loc[labels.variant == "asymmetric", f"item{n}"].mean(),
                "n_missing": int(labels[f"item{n}"].isna().sum()),
            }
            for n in ITEMS
        ]
    )
    dist = labels.groupby(["variant", f"{MRL}total"]).size().unstack(0, fill_value=0)
    return pd.DataFrame(rows), prev, dist


# ---------------------------------------------------------------- checks


def cop_check(labels: pd.DataFrame) -> pd.DataFrame:
    """Item 4's 5 deg foot-angle rule vs the plate CoP strike index (D-014 §1), per foot."""
    toe_first_deg = LESS.threshold(4, "toeFirstMinDeg")
    rows = []
    for s in SIDES:
        a, si = labels[f"foot_angle_ic_{s}"], labels[f"strike_index_{s}"]
        rows.append(
            pd.DataFrame(
                {
                    "subject": labels.subject,
                    "trial": labels.trial,
                    "variant": labels.variant,
                    "foot": s,
                    "foot_angle_deg": a,
                    "strike_index": si,
                    "angle_toe_first": a >= toe_first_deg,
                    "cop_toe_first": si > PIPELINE.strike_index_rearfoot_max,
                }
            )
        )
    return pd.concat(rows)


def volleyball_check(labels: pd.DataFrame) -> tuple[pd.DataFrame, dict]:
    items, log = vb.read(paths.RAW / "limroongreungrat" / vb.FILE_NAME)
    ours = labels[[f"item{n}" for n in ITEMS]].mean()
    by_name = {n: f"L{n}" for n in ITEMS}
    rows = []
    for n in ITEMS:
        theirs, mine = float(items[n].mean()), float(ours[f"item{n}"])
        uncertain = by_name[n] in vb.MAPPING_UNCERTAIN
        ratio = mine / theirs if theirs else (np.inf if mine else np.nan)
        rows.append(
            {
                "item": n,
                "their_column": by_name[n],
                "their_mean": theirs,
                "our_mean": mine,
                "ratio_ours_over_theirs": ratio,
                "mapping_uncertain": vb.MAPPING_UNCERTAIN.get(by_name[n], ""),
                "off_more_than_2x": (not uncertain) and (ratio > 2 or ratio < 0.5),
                "ours_near_0_or_max": mine <= 0.05 or mine >= 0.95 * LESS.items[n].max_points,
            }
        )
    subj_mean_total = labels.groupby("subject")[f"{MRL}total"].mean()
    summary = {
        **log,
        "their_players": len(items),
        "their_ge5_pct": float((items["total"] >= LESS.cutoff).mean() * 100),
        "their_mean_total": float(items["total"].mean()),
        "ours_subject_mean_ge5_pct": float((subj_mean_total >= LESS.cutoff).mean() * 100),
        "ours_trial_ge5_pct": float((labels[f"{MRL}total"] >= LESS.cutoff).mean() * 100),
        "ours_mean_total": float(labels[f"{MRL}total"].mean()),
    }
    return pd.DataFrame(rows), summary


def _log_exclusions(excluded) -> None:
    path = paths.MANIFESTS / "exclusions.csv"
    ex_ = pd.read_csv(path, dtype=str)
    ex_ = ex_[ex_.stage != STAGE]
    new = pd.DataFrame(
        [(s, t, cfg, STAGE, code, d) for s, t, cfg, code, d in excluded], columns=ex_.columns
    )
    pd.concat([ex_, new]).to_csv(path, index=False)


def main() -> None:
    labels = pd.read_csv(mk.OUT, comment="#")
    header = mk.OUT.read_text().splitlines()[0]
    mocap_kin = {(s, t): k for s, t, _, k in mk.load_mocap_trials()}
    trials = _t13b().trials_table()
    df, excluded = baseline_scores(trials, mocap_kin)
    # The stored labels must be what the frozen rules give now (no drift between f0f7321 and here).
    for r in labels.itertuples():
        stored = [
            None if pd.isna(getattr(r, f"item{n}")) else int(getattr(r, f"item{n}")) for n in ITEMS
        ]
        assert stored == [lr.score(mocap_kin[(r.subject, r.trial)])[n] for n in ITEMS], r
    _log_exclusions(excluded)
    df.to_csv(HERE / "baseline_scores.csv", index=False)

    items = item_agreement(df)
    items.to_csv(HERE / "item_agreement.csv", index=False)
    tot, binary = total_agreement(df)
    tot.to_csv(HERE / "total_agreement.csv", index=False)
    binary.to_csv(HERE / "binary_agreement.csv", index=False)

    balance, prev, dist = class_balance(labels)
    balance.to_csv(HERE / "class_balance.csv", index=False)
    prev.to_csv(HERE / "item_prevalence.csv", index=False)
    dist.to_csv(HERE / "total_distribution.csv")
    video = labels[labels.subject.isin(trials.subject_id)]
    balance_video, prev_video, _ = class_balance(video)
    balance_video.to_csv(HERE / "class_balance_video_trials.csv", index=False)

    cop = cop_check(labels)
    cop.to_csv(HERE / "cop_check.csv", index=False)
    ok = cop.dropna(subset=["foot_angle_deg", "strike_index"])
    vb_rows, vb_summary = volleyball_check(labels)
    vb_rows.to_csv(HERE / "volleyball_check.csv", index=False)

    summary = {
        "labels_header": header,
        "baseline_rows": len(df),
        "included": df.groupby("config").included.sum().astype(int).to_dict(),
        "cop_vs_angle": {
            "feet": len(ok),
            "both_toe_first": int((ok.angle_toe_first & ok.cop_toe_first).sum()),
            "both_heel_or_flat": int((~ok.angle_toe_first & ~ok.cop_toe_first).sum()),
            "angle_only_toe_first": int((ok.angle_toe_first & ~ok.cop_toe_first).sum()),
            "cop_only_toe_first": int((~ok.angle_toe_first & ok.cop_toe_first).sum()),
            "spearman": float(ok.foot_angle_deg.rank().corr(ok.strike_index.rank())),
        },
        "volleyball": vb_summary,
        "video_trials_class_balance": balance_video.to_dict("records"),
        "video_trials_item_prevalence": prev_video.to_dict("records"),
    }
    (HERE / "summary.json").write_text(json.dumps(summary, indent=1, default=str) + "\n")
    print(json.dumps({k: summary[k] for k in ("included", "cop_vs_angle")}, indent=1))


if __name__ == "__main__":
    main()
