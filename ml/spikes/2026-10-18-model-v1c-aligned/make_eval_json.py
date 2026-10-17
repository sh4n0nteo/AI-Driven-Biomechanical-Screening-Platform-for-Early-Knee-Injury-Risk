"""The ready-made eval JSON for the app session (D-026 d), in the shape of
shared/model_v1_eval.json: model_v1c_eval.json here, never shared/.

    cd ml && .venv/bin/python spikes/2026-10-18-model-v1c-aligned/make_eval_json.py [--commit SHA]

Numbers are taken from this spike's outputs (results.csv for CPU, gpu/gpu_results.csv for GPU,
permutation.json), rounded to 2 decimals as the READMEs print them; each block names the README
that states them and that README's SHA-256. Then the READMEs are parsed the way
app/test/policy/model_eval_parity_test.dart does (first table under a heading, "−" -> "-",
"**" removed) and every number is checked against them. GPU stays the default delegate
(gpu/gpu.json rule), so the cohort, model ladder and single-view blocks come from gpu/README.md;
each delegate's limits and checklist bias from its own README; significance from the CPU README.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path

import pandas as pd

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
CPU_README, GPU_README = HERE / "README.md", HERE / "gpu" / "README.md"


def ref(p: Path) -> dict:
    return {
        "path": str(p.relative_to(REPO)),
        "readme_sha256": hashlib.sha256(p.read_bytes()).hexdigest(),
    }


def r2(v: float) -> float:
    return float(f"{v:.2f}") + 0.0  # -0.00 -> 0.0


def pick(res, model, metric, view="two_view"):
    r = res[
        (res.model == model) & (res.view == view) & (res.subset == "all") & (res.metric == metric)
    ]
    assert len(r) == 1, (model, metric, view)
    return r.iloc[0]


def build(commit: str) -> dict:
    cpu = pd.read_csv(HERE / "results.csv")
    gres = pd.read_csv(HERE / "gpu" / "gpu_results.csv")
    gpu = gres[gres.features == "gpu"]
    rule = json.loads((HERE / "gpu" / "gpu.json").read_text())["rule"]
    assert rule["gpu_stays_default"], "the rule chose CPU: rebuild this JSON with CPU as default"
    perm = json.loads((HERE / "permutation.json").read_text())
    g, c = ref(GPU_README), ref(CPU_README)

    def model(res, m):
        mae, icc = pick(res, m, "mae"), pick(res, m, "icc_2_1")
        return {
            "maeMean": r2(mae["mean"]),
            "maeSd": r2(mae["sd"]),
            "iccMean": r2(icc["mean"]),
            "iccSd": r2(icc["sd"]),
        }

    def delegate(res, src):
        return {
            "source": src,
            "limitsOfAgreement": {"model": "D", "difference": "estimate - reference",
                                  "bias": r2(pick(res, "D", "ba_bias")["mean"]),
                                  "lower": r2(pick(res, "D", "ba_lo")["mean"]),
                                  "upper": r2(pick(res, "D", "ba_hi")["mean"])},
            "checklistBias": {"$comment": "Model A (video checklist on this delegate's landmarks), checklist - reference. Positive = over-count.",
                              "twoView": r2(pick(res, "A", "ba_bias")["mean"]),
                              "singleView": r2(pick(res, "A", "ba_bias", "single_view")["mean"])},
        }  # fmt: skip

    d_ge5 = pick(gpu, "D", "ge5_tp")["mean"] + pick(gpu, "D", "ge5_fp")["mean"]
    return {
        "$comment": "Model v1c evaluation numbers for the app (D-018, D-026). v1c = v1b's frozen protocol on two-view rows whose lateral camera is aligned by the app's own sync (D-023), per delegate; trained on aligned browser-CPU landmarks. GPU stays the default delegate by the re-applied D-020 addendum rule (D-026 c), so the ladder, cohort and single-view numbers come from the GPU-feature evaluation (two_view: the CPU-included rows whose GPU sync resolves, 46), and each delegate's range and checklist bias from its own evaluation (CPU: the 48 CPU-included rows). Significance was measured on CPU features only. Agreement is with mocap-rule LESS (D-015). Mean +- SD over 20 stratified subject-wise resamplings (D-017), two_view unless stated. Ready for the app session to install as shared/model_v1_eval.json; not installed here.",
        "version": "model-v1c",
        "source_commit": commit,
        "cutoff": 5,
        "default": "gpu",
        "cohort": {"source": g, "subjects": 9, "resamplings": 20, "trialsLabelled": 60,
                   "trialsAtOrAboveCutoff": 5, "modelTrialsAtOrAboveCutoff": round(d_ge5)},
        "models": {"source": g, **{k: model(gpu, m) for k, m in (("A0", "A0"), ("A", "A"), ("Aprime", "A'"), ("D", "D"))}},
        "delegates": {"gpu": delegate(gpu, g), "cpu": delegate(cpu, c)},
        "singleView": {"source": g, "estimateShown": False,
                       "maeD": r2(pick(gpu, "D", "mae", "single_view")["mean"]),
                       "maeA0": r2(pick(gpu, "A0", "mae", "single_view")["mean"])},
        "significance": {"source": c,
                         "$comment": "Subject-level permutation test of D vs a null of swapped subjects (D-017), on CPU features. Not run on GPU features (not pre-registered, D-026 c).",
                         "pValue": round(perm["p_value"], 3), "permutations": perm["n_permutations"],
                         "measuredOn": "cpu"},
    }  # fmt: skip


# ---------------------------------------------------------------- the app test's checks


def readme(p: Path) -> str:
    return p.read_text().replace("−", "-").replace("**", "")


def table(text: str, heading: str) -> list[list[str]]:
    start = text.index(heading)
    rows, inside = [], False
    for line in text[start:].splitlines()[1:]:
        if line.startswith("|"):
            inside = True
            rows.append([c.strip() for c in line.split("|")][1:-1])
        elif inside:
            break
    return rows[2:]


MEAN_SD = re.compile(r"^([+-]?\d+(?:\.\d+)?) ± (\d+(?:\.\d+)?)")
BA = re.compile(r"^([+-]?\d+\.\d+) \[([+-]?\d+\.\d+), ([+-]?\d+\.\d+)\]$")


def check(doc: dict) -> None:
    path = lambda s: REPO / s["path"]  # noqa: E731
    for s in (doc["cohort"]["source"], doc["delegates"]["cpu"]["source"]):
        assert hashlib.sha256(path(s).read_bytes()).hexdigest() == s["readme_sha256"]
    ladder = {
        r[0].split(" ")[0]: r
        for r in table(readme(path(doc["models"]["source"])), "### Ladder, two_view")
    }
    for key, name in (("A0", "A0"), ("A", "A"), ("Aprime", "A′"), ("D", "D")):
        m = doc["models"][key]
        mae, icc = MEAN_SD.match(ladder[name][1]), MEAN_SD.match(ladder[name][3])
        assert (m["maeMean"], m["maeSd"]) == (float(mae[1]), float(mae[2])), name
        assert (m["iccMean"], m["iccSd"]) == (float(icc[1]), float(icc[2])), name
    for d in doc["delegates"].values():
        text = readme(path(d["source"]))
        lad = {r[0].split(" ")[0]: r for r in table(text, "### Ladder, two_view")}
        b = BA.match(lad["D"][4])
        lim = d["limitsOfAgreement"]
        assert (lim["bias"], lim["lower"], lim["upper"]) == tuple(float(b[i]) for i in (1, 2, 3))
        a = {r[0]: r for r in table(text, "### Baselines") if r[1] in ("A checklist", "A")}
        assert d["checklistBias"]["twoView"] == float(BA.match(a["two_view"][5])[1])
        assert d["checklistBias"]["singleView"] == float(BA.match(a["single_view"][5])[1])
    sv = {r[0]: r for r in table(readme(path(doc["singleView"]["source"])), "### Single view")}
    assert doc["singleView"]["maeD"] == float(MEAN_SD.match(sv["D"][1])[1])
    assert doc["singleView"]["maeA0"] == float(MEAN_SD.match(sv["A0"][1])[1])
    co = doc["cohort"]
    text = readme(path(co["source"]))
    for want in (f"{co['subjects']} subjects", f"mean ± SD over {co['resamplings']} repeats",
                 f"{co['trialsAtOrAboveCutoff']} trials are positive at ≥ {doc['cutoff']}"):  # fmt: skip
        assert want in text, want
    assert (
        "| C, D, E | 0 / 0 / 4 in every repeat |" in text and co["modelTrialsAtOrAboveCutoff"] == 0
    )
    d015 = re.sub(r"\s+", " ", (REPO / "decisions" / "D-015-target-and-label-name.md").read_text())
    assert (
        f"{co['trialsAtOrAboveCutoff']} / {co['trialsLabelled']} mocap trials are positive at LESS ≥ 5"
        in d015
    )
    sig = doc["significance"]
    text = readme(path(sig["source"]))
    assert (
        f"p = {sig['pValue']:.3f}" in text
        and f"{sig['permutations']} subject-level permutations" in text
    )


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--commit", default="")
    doc = build(ap.parse_args().commit)
    check(doc)
    (HERE / "model_v1c_eval.json").write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps(doc, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    main()
