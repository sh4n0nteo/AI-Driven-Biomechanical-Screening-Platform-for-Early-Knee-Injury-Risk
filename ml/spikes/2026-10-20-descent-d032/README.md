# D-032: minimum descent drop and no gap bridging

## Step 1: how far does the protocol's drop go? (box_height.py)

**Question.** The OpenCap LabValidation documentation doesn't state a box or drop height
(D-032). How far does the ankle actually fall, in mm and in leg lengths, in the dataset's
drop-jump trials? D-032's `MIN_DESCENT_DROP_LEG_FRACTION` is set to half the smallest drop,
before any detector or model result is looked at.

**Method.** Mocap markers only (measures the protocol, not results). Per trial and foot:
box level = median ankle height over the first 0.2 s (standing still on the box: ankle
height range ≤ 20 mm, else flagged `NOT_STILL`); floor level = median of the lowest 10 % of
ankle heights; drop = box − floor; leg length = median hip joint centre → ankle distance
over the first 0.2 s; drop_leg = drop / leg length. Self-check on synthetic markers
(300 mm drop on a 900 mm leg → 0.333) runs with `--self-check`.

```bash
cd ml && uv run python spikes/2026-10-20-descent-d032/box_height.py --self-check
cd ml && uv run python spikes/2026-10-20-descent-d032/box_height.py
```

**Numbers** (owner's run, 2026-10-20; `box_height.csv`, re-checked from the CSV):
- 120 trial-feet: 119 used, 1 flagged `NOT_STILL` (subject2 DJAsym4 R), excluded from this
  measurement only.
- Drop: median 304 mm (min 287.7, max 312.9); bilateral n = 60 median 304.2 mm, asymmetric
  n = 59 median 304.0 mm.
- In leg lengths: median 0.3752, min 0.2916, max 0.4161.
- Smallest: subject2 DJAsym1 R, 291.0 mm = 0.2916 leg lengths.
- Pre-committed outlier rule (smallest < 50 % of median): 78 %, no outlier.

**Verdict.** The protocol's drop is about 30 cm. `MIN_DESCENT_DROP_LEG_FRACTION` =
0.5 × 0.2916 = **0.1458** leg lengths, recorded in D-032 and `shared/pipeline_config.json`.

## Step 2: dataset audit, d010 vs d032 (audit.py)

**Question.** What does the D-032 descent change on the 54 OpenCap video trials: events,
outcomes (scored vs excluded), labels, feature rows, and the evaluation of the rule-based
baselines and the models?

**Method.** The frozen pipeline (labels spike `baseline_scores`, `build_features.build` and
`attach`, `run_models`'s model dictionaries, folds and permutation test) runs twice, the only
difference being the descent rule (`DESCENT_RULE` = "d010", then "d032"). Baseline (A0, A,
A') and models (B-E) are evaluated together under each rule. Matrices go to
`$ACLSCREEN_DATA_ROOT/processed/d032_audit/<rule>/` (not the repo, not the frozen matrices);
results to `audit/`. The d010 re-run is checked against the committed results.

```bash
cd ml
uv run python spikes/2026-10-20-descent-d032/audit.py --self-check
uv run pytest -m data tests/test_v1b.py tests/test_v1c.py      # frozen reproductions (d010 pin)
uv run python spikes/2026-10-20-descent-d032/audit.py           # everything: events, matrices,
                                                                # v1 + v1c CPU and v1c GPU evaluation
# or, after a run that already wrote events and the CPU evaluation:
uv run python spikes/2026-10-20-descent-d032/audit.py --gpu-only       # GPU matrices + v1c GPU eval
uv run python spikes/2026-10-20-descent-d032/audit.py --summary-only   # summary.json from the outputs
# after review of audit/outcome_changes.csv:
uv run python spikes/2026-10-20-descent-d032/audit.py --summary-only --write-exclusions
```

The v1c GPU evaluation (`run_gpu_v1c.py`'s method: models trained on CPU features, tested on
the same trials' GPU features, the committed D-026 thresholds) gives the GPU limits the app
shows by default, so it is part of the audit: `gpu_results_d010_vs_d032.csv`, and in
`summary.json` the reproduction check and the D-026 rule ("GPU stays default") under both
rules.

Outputs in `audit/`: `events.csv` (per source x trial x config, d010 and d032 side by side,
`changed`), `outcome_changes.csv`, `summary.json` (counts, new exclusion reasons, the
labels check, matrix changes, `reproduces_committed_d010`), `results_d010_vs_d032.csv`
(every metric, both rules, mean ± SD) and `results_key.csv` (MAE, RMSE, ICC, Bland-Altman,
κ ≥ 5 for A0, A, A', D), and per rule and source `results.csv`, `paired.csv`,
`permutation.json`.

**Numbers.** _From the owner's run._

**Verdict.** _After the run: both numbers are reported (rule 8); nothing shipped changes
without a further decision._
