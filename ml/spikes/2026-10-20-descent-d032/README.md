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

**Numbers.** _To be filled from the owner's run (`box_height.csv` next to this file):
trial-feet used / flagged, drop in mm (median, min, max) per variant (bilateral,
asymmetric), drop in leg lengths (median, min), the smallest trial-foot._

**Verdict.** _MIN_DESCENT_DROP_LEG_FRACTION = 0.5 × smallest drop_leg = …, recorded in
D-032 and `shared/pipeline_config.json`._

## Step 2: dataset audit, d010 vs d032 (audit.py, after the fix)

_Written after step 1 and the detector change: IC/KFmax and outcome changes per trial,
new exclusions (`data/manifests/exclusions.csv`), labels (expected unchanged, D-001),
feature rows, and the rule-based baseline and the model re-run under d032, old and new
numbers side by side._
