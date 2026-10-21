"""D-032 step 2: the dataset audit, D-010 descent vs D-032 descent. Run by the owner (this
needs the dataset):

    cd ml && uv run python spikes/2026-10-20-descent-d032/audit.py --self-check
    cd ml && uv run python spikes/2026-10-20-descent-d032/audit.py
    cd ml && uv run python spikes/2026-10-20-descent-d032/audit.py --write-exclusions

Nothing frozen is overwritten: matrices go to $ACLSCREEN_DATA_ROOT/processed/d032_audit/<rule>/,
results to audit/ next to this file. The same frozen code runs twice, differing only in the
descent rule (build_features.DESCENT_RULE and the labels spike's DESCENT_RULE).

1. events.csv: per landmark source x trial x view config, per-foot IC / KFmax and the
   detector's reason when there is none, the landing window and the D-014 §7 inclusion,
   under d010 and d032; `changed` marks any difference.
2. outcomes: trials whose inclusion changes (scored -> excluded or the reverse), with reason
   codes; new exclusions are written to data/manifests/exclusions.csv (stage "d032_<tag>")
   only with --write-exclusions.
3. labels: the mocap-rule LESS labels recomputed from mocap (force-plate IC, D-001) and
   compared with data/manifests/mocap_rule_less.csv. Expected: unchanged.
4. matrices: the feature matrices rebuilt under each rule; included rows and changed cells.
5. evaluation: run_models.py (rule-based baselines A0 / A / A' AND the models B-E, same folds,
   same code) under each rule, so baseline vs model is always compared under one detector.
   The d010 re-run is checked against the committed results (it must reproduce). Old and new
   numbers side by side in audit/results_d010_vs_d032.csv. Nothing shipped is changed.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
from pathlib import Path
from types import SimpleNamespace

import numpy as np
import pandas as pd

HERE = Path(__file__).resolve().parent
SPIKES = HERE.parent
OUT = HERE / "audit"
RULES = ("d010", "d032")
# Landmark sources whose model results are re-run (run_models.TAGS keys): v1 (Python
# extraction) and v1c CPU (the shipped model's source).
MODEL_SOURCES = ("python", "browser_cpu_aligned")
KEY_METRICS = ("mae", "rmse", "icc_2_1", "ba_bias", "ba_lo", "ba_hi", "ge5_kappa")
KEY_MODELS = ("A0", "A", "A'", "D")


def _module(path: Path, name: str):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# ---------------------------------------------------------------- pure comparisons


def event_row(k, fps: float) -> dict:
    """Per-foot IC / KFmax frames from a LandingKinematics (None where missing)."""

    def fr(t):
        return None if t is None else round(t * fps)

    return {
        **{f"ic_{s}": fr(k.ic_time_s[s]) for s in ("L", "R")},
        **{f"kf_{s}": fr(k.kfmax_time_s[s]) for s in ("L", "R")},
    }


def compare_events(old: pd.DataFrame, new: pd.DataFrame, keys: list[str]) -> pd.DataFrame:
    """Side by side; `changed` if any event, window or inclusion differs."""
    m = old.merge(new, on=keys, how="outer", suffixes=("_d010", "_d032"), indicator=True)
    cols = [c[: -len("_d010")] for c in m.columns if c.endswith("_d010")]

    def same(a, b):
        return (pd.isna(a) and pd.isna(b)) or a == b

    m["changed"] = [
        r["_merge"] != "both" or not all(same(r[f"{c}_d010"], r[f"{c}_d032"]) for c in cols)
        for _, r in m.iterrows()
    ]
    return m.drop(columns="_merge")


def outcome_changes(events: pd.DataFrame) -> pd.DataFrame:
    inc_old = events["inclusion_d010"].isna()
    inc_new = events["inclusion_d032"].isna()
    out = events[inc_old != inc_new].copy()
    out["change"] = np.where(inc_old[out.index], "scored -> excluded", "excluded -> scored")
    return out


def results_side_by_side(old: pd.DataFrame, new: pd.DataFrame) -> pd.DataFrame:
    keys = ["view", "model", "subset", "metric"]
    m = old.merge(new, on=keys, suffixes=("_d010", "_d032"))
    m["delta_mean"] = m["mean_d032"] - m["mean_d010"]
    return m[keys + ["mean_d010", "sd_d010", "mean_d032", "sd_d032", "delta_mean"]]


def self_check() -> None:
    keys = ["source", "subject", "trial", "config"]
    base = {"source": "s", "subject": "subject2", "trial": "DJ1", "config": "two_view"}
    old = pd.DataFrame(
        [
            {**base, "ic_L": 30, "ic_R": 30, "window": "[30, 44]", "inclusion": None},
            {**base, "trial": "DJ2", "ic_L": 2, "ic_R": 30, "window": "[2, 44]", "inclusion": None},
        ]
    )
    new = pd.DataFrame(
        [
            {**base, "ic_L": 30, "ic_R": 30, "window": "[30, 44]", "inclusion": None},
            {
                **base,
                "trial": "DJ2",
                "ic_L": None,
                "ic_R": 30,
                "window": "[30, 44]",
                "inclusion": None,
            },
        ]
    )
    ev = compare_events(old, new, keys)
    assert ev.set_index("trial").changed.to_dict() == {"DJ1": False, "DJ2": True}
    new2 = new.copy()
    new2.loc[1, "inclusion"] = "NO_EVENTS"
    oc = outcome_changes(compare_events(old, new2, keys))
    assert list(oc.trial) == ["DJ2"] and list(oc.change) == ["scored -> excluded"]
    r = pd.DataFrame(
        [
            {
                "view": "two_view",
                "model": "D",
                "subset": "all",
                "metric": "mae",
                "mean": 1.0,
                "sd": 0.1,
            }
        ]
    )
    # The summary must be JSON: outcome counts are grouped by (source, change).
    two = pd.concat([oc, oc.assign(source="t")])
    counts = outcome_counts(two)
    assert counts == {"s / scored -> excluded": 1, "t / scored -> excluded": 1}, counts
    json.dumps({"outcome_changes": counts})
    s = results_side_by_side(r, r.assign(mean=1.2))
    assert abs(float(s.delta_mean.iloc[0]) - 0.2) < 1e-12
    print("self-check OK: event diff, outcome change, side-by-side results")


# ---------------------------------------------------------------- dataset steps


def load_spikes():
    lab = _module(SPIKES / "2026-10-14-labels" / "run.py", "labels_run_audit")
    bf = _module(SPIKES / "2026-10-15-model-v1" / "build_features.py", "build_features_audit")
    rm = _module(SPIKES / "2026-10-15-model-v1" / "run_models.py", "run_models_audit")
    return lab, bf, rm


def set_rule(rule: str, lab, bf) -> None:
    lab.DESCENT_RULE = rule
    bf.DESCENT_RULE = rule


def events_table(rule: str, sources, lab, bf) -> pd.DataFrame:
    """Per source x trial x config: per-foot events (and the detector's reason), window,
    inclusion: the labels spike's own loop, with the reasons the kinematics doesn't carry."""
    from aclscreen.errors import DegenerateGeometryError
    from aclscreen.events import detect as ev
    from aclscreen.kinematics import normalise as nm
    from aclscreen.kinematics import sources as src
    from aclscreen.labels.kinematics import from_blazepose

    t13b = lab._t13b()
    trials = t13b.trials_table()
    rows = []
    for source in sources:
        root, lags = bf.landmark_root(source), bf.sync_lags(source)
        for t in trials.itertuples():
            f_pv, f_gaps = lab.per_view(
                t.subject_id, t.trial_id, t.frontal_cam, "frontal", None, t.fps, root
            )
            l_pv, l_gaps = lab.per_view(
                t.subject_id, t.trial_id, t.lateral_cam, "lateral", t.near_side, t.fps, root
            )
            lag, sync_reason = (0, None) if lags is None else lags[(t.subject_id, t.trial_id)]
            if lags is not None and lag is not None:
                l_pv, l_gaps = t13b.shift_lateral(l_pv, l_gaps, lag, f_pv.frame.to_numpy())
            reasons = {}
            for s in ("L", "R"):
                h = src.ankle_height_image(f_pv, s, t.height)
                leg = src.leg_length_image(f_pv, s, t.width, t.height)
                reasons[f"ic_reason_{s}"] = ev.impact(h, t.fps, leg, rule).reason
            for name, c in lab.CONFIGS.items():
                base = {
                    "source": source,
                    "subject": t.subject_id,
                    "trial": t.trial_id,
                    "variant": t.variant,
                    "config": name,
                }
                if lag is None and c["view"] == "two_view":
                    rows.append({**base, "window": None, "inclusion": sync_reason})
                    continue
                try:
                    k = from_blazepose(
                        f_pv,
                        l_pv,
                        t.near_side,
                        t.width,
                        t.height,
                        t.fps,
                        c["view"],
                        c.get("displacement", False),
                        descent_rule=rule,
                    )
                except DegenerateGeometryError:
                    rows.append({**base, "window": None, "inclusion": "DEGENERATE_GEOMETRY"})
                    continue
                e = event_row(k, t.fps)
                win = nm.landing_window(
                    {s: e[f"ic_{s}"] for s in ("L", "R")}, {s: e[f"kf_{s}"] for s in ("L", "R")}
                )
                gaps = f_gaps + (l_gaps if c["view"] == "two_view" else [])
                incl = win if isinstance(win, str) else nm.inclusion(gaps, *win)
                rows.append({**base, **e, **reasons, "window": str(win), "inclusion": incl})
    return pd.DataFrame(rows)


def labels_unchanged() -> dict:
    from aclscreen.labels import make_labels as mk

    stored = pd.read_csv(mk.OUT, comment="#")
    fresh = mk.make_labels(mk.load_mocap_trials())
    cols = [c for c in stored.columns if c.startswith(mk.PREFIX)]
    m = stored.merge(fresh, on=["subject", "trial"], suffixes=("_stored", "_fresh"))
    diff = {
        c: int(
            (
                ~(
                    (m[f"{c}_stored"] == m[f"{c}_fresh"])
                    | (m[f"{c}_stored"].isna() & m[f"{c}_fresh"].isna())
                )
            ).sum()
        )
        for c in cols
    }
    return {
        "trials_compared": len(m),
        "trials_stored": len(stored),
        "cells_differing": sum(diff.values()),
        "per_column": diff,
    }


def matrices(rule: str, source: str, lab, bf) -> tuple[dict[str, pd.DataFrame], list]:
    """The frozen build under `rule`, written outside the repo; the checklist and inclusion
    each matrix is asserted against come from the labels spike under the same rule."""
    from aclscreen import paths
    from aclscreen.labels import make_labels as mk

    set_rule(rule, lab, bf)
    labels = pd.read_csv(mk.OUT, comment="#")
    mocap_kin = {(s, t): k for s, t, _, k in mk.load_mocap_trials()}
    base, base_excl = lab.baseline_scores(
        lab._t13b().trials_table(), mocap_kin, bf.landmark_root(source), bf.sync_lags(source)
    )
    mats, excl = bf.build(source)
    out_dir = paths.PROCESSED / "d032_audit" / rule
    out_dir.mkdir(parents=True, exist_ok=True)
    tag = bf.SOURCES[source]["tag"]
    done = {}
    for view, df in mats.items():
        df = bf.attach(df, view, base, labels)
        df.to_parquet(out_dir / f"features_{tag}_{view}.parquet", index=False)
        done[view] = df
    return done, base_excl + excl


def matrix_changes(old: dict, new: dict) -> dict:
    from aclscreen.features import matrix as fm

    out = {}
    for view in old:
        a = old[view].set_index(["subject_id", "trial_id"])
        b = new[view].set_index(["subject_id", "trial_id"])
        common = a.index.intersection(b.index)
        x, y = a.loc[common, fm.FEATURES], b.loc[common, fm.FEATURES]
        cells = int((~((x == y) | (x.isna() & y.isna()))).to_numpy().sum())
        out[view] = {
            "rows_d010": len(a),
            "rows_d032": len(b),
            "included_d010": int(a.included.sum()),
            "included_d032": int(b.included.sum()),
            "inclusion_flips": int((a.loc[common, "included"] != b.loc[common, "included"]).sum()),
            "rows_with_changed_features": int(
                (~((x == y) | (x.isna() & y.isna()))).any(axis=1).sum()
            ),
            "changed_cells": cells,
        }
    return out


def evaluate(rule: str, source: str, rm, permutations: int) -> pd.DataFrame:
    """run_models.py's evaluation on the audit's matrices: the same model dictionaries
    (baselines A0 / A / A' and models B-E), cv.evaluate on the same fixed partitions, the same
    paired comparisons and permutation test. Not run_models.main(), which asserts the frozen
    v1 baseline numbers reproduce (true under d010, false by design under d032), and writes
    SHAP tables, which are not evaluation numbers. Results into audit/<rule>/<source>/."""
    from aclscreen import paths
    from aclscreen.eval import cv
    from aclscreen.labels import make_labels as mk

    out = OUT / rule / source
    out.mkdir(parents=True, exist_ok=True)
    rm.paths = SimpleNamespace(PROCESSED=paths.PROCESSED / "d032_audit" / rule)
    partitions = json.loads((rm.HERE / "partitions.json").read_text())
    labels = pd.read_csv(mk.OUT, comment="#")
    labels = labels[labels.subject != "subject6"]  # as run_models: video subjects only
    results, paired = [], []
    for view, models in (("two_view", rm.TWO_VIEW), ("single_view", rm.SINGLE_VIEW)):
        per_repeat, _ = cv.evaluate(models, rm.load(view, source), partitions)
        results.append(cv.summarise(per_repeat).assign(view=view))
        paired += [
            {**cv.paired(per_repeat, a, b), "view": view}
            for a, b in rm.PAIRS + [("A0", "A'")]
            if a in models and b in models
        ]
    now = pd.concat(results)
    now.to_csv(out / "results.csv", index=False)
    pd.DataFrame(paired).to_csv(out / "paired.csv", index=False)
    perm = rm.permutation_test(rm.load("two_view", source), labels, partitions, permutations)
    (out / "permutation.json").write_text(json.dumps(perm, indent=2, default=str))
    return now


def write_exclusions(new: pd.DataFrame) -> None:
    from aclscreen import paths

    path = paths.MANIFESTS / "exclusions.csv"
    ex_ = pd.read_csv(path, dtype=str)
    stages = {f"d032_{s}" for s in new.source.unique()}
    ex_ = ex_[~ex_.stage.isin(stages)]
    rows = pd.DataFrame(
        {
            "subject": new.subject,
            "trial": new.trial,
            "camera": new.config,
            "stage": "d032_" + new.source,
            "reason_code": new.inclusion_d032,
            "detail": "D-032 audit; foot reasons L="
            + new.ic_reason_L_d032.astype(str)
            + " R="
            + new.ic_reason_R_d032.astype(str),
        }
    )
    pd.concat([ex_, rows]).to_csv(path, index=False)


GPU_SOURCES = ("browser_gpu_aligned", "browser_gpu")  # v1c GPU two_view; v1b GPU single view
GPU_METRICS = ("mae", "icc_2_1", "ba_bias", "ba_lo", "ba_hi")


def outcome_counts(changes: pd.DataFrame) -> dict[str, int]:
    """ "source / change" -> trial-configs (JSON needs string keys, not (source, change))."""
    if not len(changes):
        return {}
    return {
        f"{s} / {c}": int(n) for (s, c), n in changes.groupby(["source", "change"]).size().items()
    }


def reproduces(source: str, rm, d010: pd.DataFrame) -> bool:
    committed = pd.read_csv(rm.OUT[source] / "results.csv")
    chk = committed.merge(d010, on=["view", "model", "subset", "metric"], suffixes=("_c", "_n"))
    return bool(len(chk) == len(committed) and np.allclose(chk.mean_c, chk.mean_n, equal_nan=True))


def matrices_from_disk(rule: str, source: str, bf) -> dict[str, pd.DataFrame]:
    from aclscreen import paths

    tag = bf.SOURCES[source]["tag"]
    d = paths.PROCESSED / "d032_audit" / rule
    return {
        v: pd.read_parquet(d / f"features_{tag}_{v}.parquet")
        for v in bf.VIEWS
        if (d / f"features_{tag}_{v}.parquet").exists()
    }


def gpu_evaluate(rule: str, rm) -> pd.DataFrame:
    """The v1c GPU evaluation (run_gpu_v1c.py: models trained on the CPU features, tested on
    the same trials' GPU features, same partitions, the committed D-026 thresholds) on the
    audit's matrices under `rule`. Not run_gpu_v1c.main(), which writes into the committed
    gpu/ folder. Writes audit/<rule>/gpu/{gpu_results.csv, gpu_paired.csv, rule.json}."""
    from aclscreen import paths
    from aclscreen.eval import cv

    gv = _module(SPIKES / "2026-10-18-model-v1c-aligned" / "run_gpu_v1c.py", "run_gpu_v1c_audit")
    mm = _module(SPIKES / "2026-10-15-model-v1b-browser" / "run_mismatch.py", "run_mismatch_audit")
    rm.paths = SimpleNamespace(PROCESSED=paths.PROCESSED / "d032_audit" / rule)
    out = OUT / rule / "gpu"
    out.mkdir(parents=True, exist_ok=True)
    partitions = json.loads((rm.HERE / "partitions.json").read_text())
    thresholds = json.loads((gv.OUT / "thresholds.json").read_text())
    cpu_all, cpu, _ = gv.row_sets(rm)
    views = {
        "two_view": {k: rm.TWO_VIEW[k] for k in ("A0", "A", "A'", "C", "D", "E")},
        "single_view": {k: rm.SINGLE_VIEW[k] for k in ("A0", "A", "A'", "C", "D")},
    }
    rows, paired = [], []
    for view, models in views.items():
        gpu_all = pd.read_parquet(rm.paths.PROCESSED / f"features_v1c_gpu_{view}.parquet")
        if view == "two_view":
            train, ref = cpu_all, cpu
        else:
            train = ref = rm.load(view, gv.CPU)
        keys = list(zip(ref.subject_id, ref.trial_id, strict=True))
        gpu = gpu_all.set_index(["subject_id", "trial_id"]).loc[keys].reset_index()[ref.columns]
        for name, test in (("cpu", ref), ("gpu", gpu)):
            per_repeat = mm.evaluate_cross(models, train, test, partitions)
            rows.append(cv.summarise(per_repeat).assign(features=name, view=view))
            paired += [
                {**cv.paired(per_repeat, a, b), "features": name, "view": view}
                for a, b in (("D", "A0"), ("D", "A'"))
            ]
    res, pair = pd.concat(rows), pd.DataFrame(paired)
    res.to_csv(out / "gpu_results.csv", index=False)
    pair.to_csv(out / "gpu_paired.csv", index=False)
    tv = pair[(pair.view == "two_view") & (pair.features == "gpu")]
    d_a0 = tv[(tv.a == "D") & (tv.b == "A0")].iloc[0]
    gpu_mae = gv.mean(res, "gpu", "D", "mae")["mean"]
    wins = round(d_a0.a_wins_share * d_a0.n_repeats)
    rule_out = {
        "mae_gpu": gpu_mae,
        "mae_max": thresholds["mae_max"],
        "condition_1_mae": bool(gpu_mae <= thresholds["mae_max"]),
        "d_beats_a0_wins": int(wins),
        "condition_2_wins": bool(wins >= thresholds["min_wins"]),
    }
    rule_out["gpu_stays_default"] = rule_out["condition_1_mae"] and rule_out["condition_2_wins"]
    (out / "rule.json").write_text(json.dumps(rule_out, indent=1))
    return res


def gpu_summary() -> dict | str:
    """d010 vs d032 GPU numbers, reproduction of the committed GPU run, the D-026 rule."""
    files = {r: OUT / r / "gpu" / "gpu_results.csv" for r in RULES}
    if not all(f.exists() for f in files.values()):
        return "not run (audit.py --gpu-only, then --summary-only)"
    committed = pd.read_csv(SPIKES / "2026-10-18-model-v1c-aligned" / "gpu" / "gpu_results.csv")
    res = {r: pd.read_csv(f) for r, f in files.items()}
    keys = ["features", "view", "model", "subset", "metric"]
    chk = committed.merge(res["d010"], on=keys, suffixes=("_c", "_n"))
    side = res["d010"].merge(res["d032"], on=keys, suffixes=("_d010", "_d032"))
    side["delta_mean"] = side.mean_d032 - side.mean_d010
    side.to_csv(OUT / "gpu_results_d010_vs_d032.csv", index=False)
    key = side[
        side.subset.eq("all")
        & side.metric.isin(GPU_METRICS)
        & side.model.isin(KEY_MODELS)
        & side.features.eq("gpu")
    ]
    cols = ["view", "model", "metric", "mean_d010", "sd_d010", "mean_d032", "sd_d032", "delta_mean"]
    return {
        "reproduces_committed_d010": bool(
            len(chk) == len(committed) and np.allclose(chk.mean_c, chk.mean_n, equal_nan=True)
        ),
        "metric_rows_changed": int((side.delta_mean.abs() > 0).sum()),
        "max_abs_delta_mean": float(side.delta_mean.abs().max()),
        "rule_d010": json.loads((OUT / "d010" / "gpu" / "rule.json").read_text()),
        "rule_d032": json.loads((OUT / "d032" / "gpu" / "rule.json").read_text()),
        "key_gpu_metrics": key[cols].round(4).to_dict("records"),
    }


def summarise(events, changes, mats, reproduced, exclusions_written: bool) -> dict:
    newly = changes[changes.change == "scored -> excluded"]
    reasons = newly.inclusion_d032.value_counts()
    return {
        "sources": sorted(events.source.unique()),
        "trial_configs": len(events),
        "events_changed": int(events.changed.sum()),
        "outcome_changes": outcome_counts(changes),
        "new_exclusion_reasons": {str(k): int(v) for k, v in reasons.items()},
        "labels": labels_unchanged(),
        "exclusions_written": exclusions_written,
        "matrices": {s: matrix_changes(m["d010"], m["d032"]) for s, m in mats.items()},
        "reproduces_committed_d010": reproduced,
        "gpu_v1c": gpu_summary(),
    }


def finish(summary: dict, key: pd.DataFrame) -> None:
    (OUT / "summary.json").write_text(json.dumps(summary, indent=2, default=str))
    print(json.dumps(summary, indent=2, default=str))
    with pd.option_context("display.width", 200, "display.max_rows", 200):
        print(key.round(3).to_string(index=False))
    print(f"-> {OUT}")


def gpu_only(args) -> None:
    lab, bf, rm = load_spikes()
    for rule in RULES:
        for source in GPU_SOURCES:
            matrices(rule, source, lab, bf)
        gpu_evaluate(rule, rm)
    set_rule("d010", lab, bf)
    print(f"GPU matrices and evaluation done -> {OUT}/<rule>/gpu; now run --summary-only")


def main(args) -> None:
    lab, bf, rm = load_spikes()
    OUT.mkdir(parents=True, exist_ok=True)
    keys = ["source", "subject", "trial", "variant", "config"]
    sources = [s for s in bf.SOURCES if bf.landmark_root(s) is None or bf.landmark_root(s).exists()]

    tables = {r: events_table(r, sources, lab, bf) for r in RULES}
    events = compare_events(tables["d010"], tables["d032"], keys)
    events.to_csv(OUT / "events.csv", index=False)
    changes = outcome_changes(events)
    changes.to_csv(OUT / "outcome_changes.csv", index=False)
    if args.write_exclusions:
        write_exclusions(changes[changes.change == "scored -> excluded"])

    mats = {s: {r: matrices(r, s, lab, bf)[0] for r in RULES} for s in MODEL_SOURCES}
    comparisons, reproduced = [], {}
    for source in MODEL_SOURCES:
        res = {r: evaluate(r, source, rm, args.permutations) for r in RULES}
        reproduced[source] = reproduces(source, rm, res["d010"])
        comparisons.append(results_side_by_side(res["d010"], res["d032"]).assign(source=source))
    side = pd.concat(comparisons)
    side.to_csv(OUT / "results_d010_vs_d032.csv", index=False)
    key = side[side.subset.eq("all") & side.metric.isin(KEY_METRICS) & side.model.isin(KEY_MODELS)]
    key.to_csv(OUT / "results_key.csv", index=False)

    for rule in RULES:
        for source in GPU_SOURCES:
            matrices(rule, source, lab, bf)
        gpu_evaluate(rule, rm)
    mats.update({s: {r: matrices_from_disk(r, s, bf) for r in RULES} for s in GPU_SOURCES})

    set_rule("d010", lab, bf)
    finish(summarise(events, changes, mats, reproduced, bool(args.write_exclusions)), key)


def summary_only(args) -> None:
    """Rebuild summary.json from a completed run's outputs (audit/*.csv, the audit matrices in
    processed/d032_audit/), without re-running the events or the evaluation."""
    lab, bf, rm = load_spikes()
    events = pd.read_csv(OUT / "events.csv")
    changes = pd.read_csv(OUT / "outcome_changes.csv")
    if args.write_exclusions:
        write_exclusions(changes[changes.change == "scored -> excluded"])
    mats = {s: {r: matrices_from_disk(r, s, bf) for r in RULES} for s in MODEL_SOURCES}
    for source in GPU_SOURCES:
        m = {r: matrices_from_disk(r, source, bf) for r in RULES}
        if all(m.values()):
            mats[source] = m
    reproduced = {
        s: reproduces(s, rm, pd.read_csv(OUT / "d010" / s / "results.csv")) for s in MODEL_SOURCES
    }
    key = pd.read_csv(OUT / "results_key.csv")
    finish(summarise(events, changes, mats, reproduced, bool(args.write_exclusions)), key)


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--self-check", action="store_true")
    p.add_argument("--gpu-only", action="store_true", help="GPU matrices + v1c GPU evaluation")
    p.add_argument("--summary-only", action="store_true", help="rebuild summary.json from a run")
    p.add_argument("--write-exclusions", action="store_true")
    p.add_argument("--permutations", type=int, default=200)
    a = p.parse_args()
    if a.self_check:
        self_check()
    elif a.gpu_only:
        gpu_only(a)
    elif a.summary_only:
        summary_only(a)
    else:
        main(a)
