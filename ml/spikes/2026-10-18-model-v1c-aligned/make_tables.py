"""Markdown tables for this spike's READMEs, printed from its own CSV / JSON outputs, so every
number in the READMEs traces to a file here (and v1b's, for the side-by-side columns).

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/make_tables.py > /tmp/tables.md
"""

from __future__ import annotations

import json
from pathlib import Path

import pandas as pd

HERE = Path(__file__).resolve().parent
V1B = HERE.parent / "2026-10-15-model-v1b-browser"
NAMES = {"A0": "A0 training mean", "A": "A checklist", "A'": "A′ checklist + bias", "B": "B ridge",
         "C": "C XGB depth 1", "D": "D XGB depth 2 (primary)", "E": "E XGB depth 3"}  # fmt: skip


def s(v: float, sign: bool = False) -> str:
    t = f"{v:+.2f}" if sign else f"{v:.2f}"
    return t.replace("-", "−")


def ms(r, m) -> str:
    return f"{s(r.loc[m, 'mean'])} ± {s(r.loc[m, 'sd'])}"


def ba(r) -> str:
    return f"{s(r.loc['ba_bias', 'mean'], True)} [{s(r.loc['ba_lo', 'mean'], True)}, {s(r.loc['ba_hi', 'mean'], True)}]"


def n(v: float) -> str:
    return f"{v:.2f}".rstrip("0").rstrip(".")


def get(res: pd.DataFrame, model: str, view: str = "two_view", subset: str = "all"):
    return res[(res.model == model) & (res.view == view) & (res.subset == subset)].set_index(
        "metric"
    )


def ladder(res, models, view="two_view") -> str:
    out = ["| Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] |", "|---|---|---|---|---|"]
    for m in models:
        r = get(res, m, view)
        out.append(
            f"| {NAMES[m]} | {ms(r, 'mae')} | {ms(r, 'rmse')} | {ms(r, 'icc_2_1')} | {ba(r)} |"
        )
    return "\n".join(out)


def baselines(res) -> str:
    out = ["| View | Model | MAE | RMSE | ICC(2,1) | BA bias [95 % LoA] | ≥ 5: TP / FP, κ |",
           "|---|---|---|---|---|---|---|"]  # fmt: skip
    for view in ("two_view", "single_view"):
        for m in ("A0", "A", "A'"):
            r = get(res, m, view)
            k = f"{n(r.loc['ge5_tp', 'mean'])} / {n(r.loc['ge5_fp', 'mean'])}, {n(r.loc['ge5_kappa', 'mean'])}"
            out.append(
                f"| {view} | {NAMES[m]} | {ms(r, 'mae')} | {ms(r, 'rmse')} | {ms(r, 'icc_2_1')} | {ba(r)} | {k} |"
            )
    return "\n".join(out)


def binary(res) -> str:
    out = ["| Model | TP / FP / FN | Sensitivity | Specificity | κ |", "|---|---|---|---|---|"]
    for m in ("A", "A'", "B", "C", "D", "E"):
        if get(res, m).empty:
            continue
        r = get(res, m)
        out.append(f"| {NAMES[m].split(' ')[0]} | {n(r.loc['ge5_tp', 'mean'])} / {n(r.loc['ge5_fp', 'mean'])} / "
                   f"{n(r.loc['ge5_fn', 'mean'])} | {ms(r, 'ge5_sensitivity')} | {ms(r, 'ge5_specificity')} | "
                   f"{ms(r, 'ge5_kappa')} |")  # fmt: skip
    return "\n".join(out)


def single(res, models=("A0", "A", "A'", "C", "D")) -> str:
    out = ["| Model | MAE | ICC(2,1) |", "|---|---|---|"]
    for m in models:
        r = get(res, m, "single_view")
        out.append(f"| {NAMES[m].split(' ')[0]} | {ms(r, 'mae')} | {ms(r, 'icc_2_1')} |")
    return "\n".join(out)


def paired(p, view="two_view") -> str:
    out = ["| Comparison | MAE diff (first − second) | first model wins |", "|---|---|---|"]
    for r in p[p.view == view].itertuples():
        out.append(
            f"| {r.a} vs {r.b} | {s(r.diff_mean, True)} ± {s(r.diff_sd)} | {round(r.a_wins_share * r.n_repeats)} / {r.n_repeats} |"
        )
    return "\n".join(out)


def subsets(res, label) -> str:
    out = [
        f"| {label} | " + " | ".join(f"{m} MAE / bias" for m in ("A0", "A′", "D")) + " |",
        "|---|---|---|---|",
    ]
    subs = [x for x in res.subset.unique() if x not in ("all",)]
    for sub in subs:
        cells = []
        for m in ("A0", "A'", "D"):
            r = get(res, m, subset=sub)
            cells.append(f"{s(r.loc['mae', 'mean'])} / {s(r.loc['ba_bias', 'mean'], True)}")
        out.append(f"| {sub} | " + " | ".join(cells) + " |")
    return "\n".join(out)


def shap(path, k=10) -> str:
    d = pd.read_csv(path).head(k)
    out = ["| Rank | Feature | mean \\|SHAP\\| ± SD |", "|---|---|---|"]
    for i, r in enumerate(d.itertuples(), 1):
        out.append(f"| {i} | {r.feature} | {r.mean_abs_shap:.3f} ± {r.sd:.3f} |")
    return "\n".join(out)


def pairs(path) -> str:
    d = pd.read_csv(path)
    out = ["| Pair | mean \\|int\\| | top-5 share | Stable? |", "|---|---|---|---|"]
    for r in d.itertuples():
        out.append(
            f"| {r.pair} | {r.mean_abs_interaction:.4f} | {round(100 * r.top5_share)} % | {'stable' if r.stable else 'unstable'} |"
        )
    return "\n".join(out)


def main() -> None:
    res = pd.read_csv(HERE / "results.csv")
    gres = pd.read_csv(HERE / "gpu" / "gpu_results.csv")
    g = {f: gres[gres.features == f].drop(columns="features") for f in ("cpu", "gpu")}
    lfl = pd.read_csv(HERE / "like_for_like_results.csv")
    print("## CPU README\n### Baselines\n" + baselines(res))
    print("\n### Ladder, two_view\n" + ladder(res, ["A0", "A", "A'", "B", "C", "D", "E"]))
    print("\n### Binary\n" + binary(res))
    print("\n### Paired\n" + paired(pd.read_csv(HERE / "paired.csv")))
    print("\n### Paired single\n" + paired(pd.read_csv(HERE / "paired.csv"), "single_view"))
    print("\n### Variant + per subject\n" + subsets(res[res.view == "two_view"], "Subset"))
    print(
        "\n### v1b variant + per subject\n"
        + subsets(pd.read_csv(V1B / "results.csv").query("view == 'two_view'"), "Subset")
    )
    print("\n### Single view\n" + single(res))
    print(
        "\n### SHAP v1c\n" + shap(HERE / "shap_main.csv") + "\n\n" + pairs(HERE / "shap_pairs.csv")
    )
    print("\n### SHAP v1b\n" + shap(V1B / "shap_main.csv"))
    print("\n### like for like (48 trials)")
    for arm in ("v1b_unaligned", "v1c_aligned"):
        print(
            arm + "\n" + ladder(lfl[lfl.arm == arm].assign(view="two_view"), ["A0", "A'", "C", "D"])
        )
    print(paired(pd.read_csv(HERE / "like_for_like_paired.csv").assign(view="two_view")))
    print("\n## GPU README\n### Baselines\n" + baselines(g["gpu"]))
    print("\n### Ladder, two_view (GPU)\n" + ladder(g["gpu"], ["A0", "A", "A'", "C", "D", "E"]))
    print(
        "\n### Ladder, two_view (CPU, intersection)\n"
        + ladder(g["cpu"], ["A0", "A", "A'", "C", "D", "E"])
    )
    print("\n### Binary GPU\n" + binary(g["gpu"]))
    print("\n### Single view GPU\n" + single(g["gpu"]))
    print(
        "\n### Paired GPU\n"
        + paired(pd.read_csv(HERE / "gpu" / "gpu_paired.csv").query("features == 'gpu'"))
    )
    print(
        "\n### Paired CPU-intersection\n"
        + paired(pd.read_csv(HERE / "gpu" / "gpu_paired.csv").query("features == 'cpu'"))
    )
    for f in (
        "lag_checks.json",
        "matrix_changes.json",
        "gpu/thresholds.json",
        "app_range.json",
        "permutation.json",
        "like_for_like.json",
    ):
        print(f"\n### {f}\n" + json.dumps(json.loads((HERE / f).read_text()), indent=None)[:3000])


if __name__ == "__main__":
    main()
