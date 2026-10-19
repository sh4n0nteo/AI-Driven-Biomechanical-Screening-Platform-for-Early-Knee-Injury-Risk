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

## Step 2: dataset audit, d010 vs d032 (audit.py, after the fix)

_Written after step 1 and the detector change: IC/KFmax and outcome changes per trial,
new exclusions (`data/manifests/exclusions.csv`), labels (expected unchanged, D-001),
feature rows, and the rule-based baseline and the model re-run under d032, old and new
numbers side by side._
