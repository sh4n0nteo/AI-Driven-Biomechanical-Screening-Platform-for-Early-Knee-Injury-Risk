# 2026-10-14 Mocap-rule LESS labels and the rule-based BlazePose baseline (T13b labels)

> **Naming (D-015, after this run):** the labels are **"mocap-rule LESS"**: the LESS rules applied to mocap kinematics, not rater-scored LESS. Every result below is agreement with mocap-rule LESS. The file is `data/manifests/mocap_rule_less.csv`, with columns `mocap_rule_less_*`. Its values are identical to the frozen `f0f7321` labels; only the name and column names changed (regenerated at `8390317`; `run.py` asserts the values).

## Question
Can the 17 LESS items be computed as rules from reference (mocap) kinematics? How do the same
rules on BlazePose kinematics compare with them? What label distribution results? Answers G0
rows 5 and 6. No XGBoost, no training feature matrix, no tuning.

## Method
```
cd ml && .venv/bin/python -m aclscreen.labels.make_labels          # labels (frozen, below)
.venv/bin/python spikes/2026-10-14-labels/run.py                   # everything in this folder
.venv/bin/pytest tests/test_labels.py tests/test_agreement_accuracy.py
.venv/bin/python tests/data/make_app_less_golden.py                # Dart golden vectors (flutter)
```

**Frozen before anything was measured:**

| Commit | Content |
|---|---|
| `b30300c` | D-014: the owner's answers (item 4 source, one-leg aggregation, label limb, single-view primary/secondary, items 5/15 sensitivity, items 9/10 window) |
| **`5aac48c`** | **Frozen rules and adapters:** `aclscreen.labels.{less_rules,kinematics,make_labels,volleyball}`, Dart golden vectors (17 cases from the real `scoreLess`), tests |
| `f0f7321` | `data/manifests/labels_mocap.csv` (renamed to `mocap_rule_less.csv` by D-015), generated from clean `5aac48c` (header `rules=less-rules 0.4; git=5aac48c`). The CSV went in its own commit right after the rules, so the hash in its header is exact; nothing was computed in between. `run.py` re-scores every trial with the frozen rules and asserts the stored labels are unchanged |

**Code:**
- `aclscreen.labels.less_rules` is a port of `app/lib/domain/less.dart` `scoreLess`: one function per item, every value read from `shared/less_rules.json`.
- `aclscreen.labels.kinematics` defines `LandingKinematics` (the only thing the rules see) and its adapters:
  - `from_mocap`: force-plate IC, IK KFmax, markers via `sources.reference` (D-008), item 4 from calcaneus → toe.
  - `from_blazepose`: impact IC on the video's own clock (D-004), two_view / single_view (D-009, D-012, D-013).
- `make_labels` accepts mocap only (D-001).
- Departures from the app are in D-014 and pinned in the golden vectors:
  - one-leg aggregation over the available sides;
  - items 9 and 10 over the IC → KFmax window;
  - logged app bugs: item 1 takes its basis from the left leg only; items 4, 9 and 10 need both feet.

**Agreement set:** the 54 video trials (9 subjects). The primary set is trials passing the CP1 inclusion rule under the per-view gate, with the landing phase timed by the impact IC:
- two_view 50/54 (4 subject-2 trials fail `LANDING_GAP_GT_3`, logged as stage `labels_baseline`);
- single_view 54/54.

All 54 are in the CSVs as well; they change no conclusion.

**Configurations compared with the bilateral mocap-rule LESS labels:**
- two_view;
- two_view against a near-leg-only mocap (diagnostic, D-014 §3);
- single_view primary (items 1–4, 12–14 and 16 MISSING);
- single_view secondary (only items 1–4 MISSING).

**Statistics:**
- κ is unweighted Cohen's κ (`eval.agreement.cohen_kappa`). MISSING items are excluded from κ and counted separately.
- When the labels are constant, κ is 0. When both sides are constant, κ is undefined, so % agreement is always given.

## Numbers

### Mocap-rule LESS labels (60 trials, 10 subjects; `data/manifests/mocap_rule_less.csv`)
No trial was excluded: every trial has force-plate IC on both feet and IK covers KFmax. No item is MISSING.

**Item prevalence** (mean item score; `item_prevalence.csv`):

| Item | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| All | **0.97** | 0.22 | 0.23 | 0.13 | **0** | 0.02 | **0.95** | **0** | **0** | **0** | 0.23 | **0** | **0** | **0** | **0** | 0.13 | 0.15 |
| Bilateral | 0.93 | 0.20 | 0.30 | 0.13 | 0 | 0 | 0.93 | 0 | 0 | 0 | **0.07** | 0 | 0 | 0 | 0 | 0.17 | 0.17 |
| Asymmetric | 1.00 | 0.23 | 0.17 | 0.13 | 0 | 0.03 | 0.97 | 0 | 0 | 0 | **0.40** | 0 | 0 | 0 | 0 | 0.10 | 0.13 |

**Total distribution** (`total_distribution.csv`):
- Totals run 1–6, mean 3.03.
- Bilateral: 1 × 3, 2 × 13, 3 × 4, 4 × 7, 6 × 3.
- Asymmetric: 1 × 1, 2 × 10, 3 × 4, 4 × 13, 5 × 2.
- Items 1 and 7 alone give most trials 2 points.

### Class balance, G0 row 5 (`class_balance.csv`)
| Cut-off | Positive trials | Bilateral / asymmetric | Subjects with any positive trial | Subjects with a majority of positive trials |
|---|---|---|---|---|
| ≥ 4 | 25 / 60 | 10 / **15** | 8 / 10 | 4 / 10 |
| **≥ 5** | **5 / 60 (8 %)** | 3 / 2 | **3 / 10** | **0 / 10** |
| ≥ 6 | 3 / 60 | 3 / 0 | 1 / 10 | 0 / 10 |

- **Who the ≥ 5 positives are:**
  - subject 5 DJ1, DJ2 and DJ3 (bilateral, total 6 each);
  - subject 8 DJAsym3 (total 5);
  - subject 9 DJAsym1 (total 5).
  - **Three of the five come from one subject.** All five have video.
- **Asymmetric share:**
  - At ≥ 5, 2 of 5 positives are asymmetric, but n is too small to read anything into that.
  - At ≥ 4, **15 of 25 (60 %)** are asymmetric.
  - Item 11 is **6× more prevalent in asymmetric trials** (0.40 vs 0.07). Both asymmetric ≥ 5 positives have item 11 = 1 and would be 4 without it.
  - This is the T12 risk: positives near the cut-off are carried by the scripted asymmetry.
- The sensitivity totals without items 5 and 15 (D-014 §5) are identical, because mocap items 5 and 15 are 0 in every trial.

### Agreement per item (`item_agreement.csv`; included set, all variants)
κ (and % agreement) of the BlazePose baseline vs mocap-rule LESS. "—" = item MISSING in that configuration.

| Item | two_view (n 50) | two_view vs near-leg mocap | single_view primary (n 54) | single_view secondary | Mocap-rule LESS / two_view prevalence |
|---|---|---|---|---|---|
| 1 knee flexion IC | 0.03 (46 %) | 0.06 (48 %) | — | — | 0.98 / 0.44 |
| 2 hip flexion IC | **0.47** (86 %) | 0.43 (84 %) | — | — | 0.22 / 0.08 |
| 3 trunk flexion IC | **0.70** (88 %) | 0.70 (88 %) | — | — | 0.24 / 0.32 |
| 4 ankle plantar flexion IC | −0.04 (86 %) | −0.04 (86 %) | — | — | 0.12 / 0.02 |
| 5 knee valgus IC | undefined (100 %) | undefined (100 %) | undefined (100 %) | undefined (100 %) | 0 / 0 |
| 6 lateral trunk flexion | **0.66** (98 %) | 0.66 (98 %) | 0.66 (98 %) | 0.66 (98 %) | 0.02 / 0.04 |
| 7 stance wide | 0.02 (18 %) | 0.02 (18 %) | 0.03 (24 %) | 0.03 (24 %) | 0.94 / 0.12 |
| 8 stance narrow | 0.00 (92 %) | 0.00 (92 %) | 0.00 (93 %) | 0.00 (93 %) | 0 / 0.08 |
| 9 toe-out | 0.00 (50 %) | 0.00 (50 %) | 0.00 (50 %) | 0.00 (50 %) | 0 / 0.50 |
| 10 toe-in | 0.00 (0 %) | 0.00 (0 %) | 0.00 (2 %) | 0.00 (2 %) | 0 / **1.00** |
| 11 symmetric contact | 0.37 (82 %) | 0.41 (84 %) | 0.35 (80 %) | 0.35 (80 %) | 0.20 / 0.14 |
| 12 knee flexion displacement | 0.00 (66 %) | 0.00 (66 %) | — | 0.00 (89 %) | 0 / 0.34 |
| 13 hip flexion at KFmax | undefined (100 %) | undefined (100 %) | — | undefined (100 %) | 0 / 0 |
| 14 trunk flexion at KFmax | undefined (100 %) | undefined (100 %) | — | undefined (100 %) | 0 / 0 |
| 15 knee valgus displacement | 0.00 (76 %) | 0.00 (76 %) | 0.00 (76 %) | 0.00 (76 %) | 0 / 0.24 |
| 16 joint displacement (0/1/2) | 0.08 (46 %) | 0.13 (50 %) | — | 0.16 (74 %) | mean 0.16 / 0.84 |
| 17 overall impression (0/1/2) | −0.04 (6 %) | −0.05 (2 %) | 0.00 (0 %, n 13) | −0.06 (7 %) | mean 0.18 / 1.46 |

- **Single view primary:** item 17 is scored in only 13 / 54 trials. In the other 41, the app's enumeration over the MISSING item 16 leaves it undetermined.
- **Missing counts:**
  - two_view: no item is MISSING for any included trial. The near leg covers items 1, 2, 4, 12, 13 and 16 under the D-014 one-leg rule.
  - single_view primary: 8 items MISSING by design.

### Agreement on the total (`total_agreement.csv`, `binary_agreement.csv`; included set)
| Configuration | Total | n | ICC(2,1) | Bland–Altman bias [95 % LoA] | Mocap-rule LESS / baseline mean |
|---|---|---|---|---|---|
| two_view | measurable-only | 50 | **0.12** | **+2.56** [−1.20, +6.32] | 3.06 / 5.62 |
| two_view | without items 5, 15 | 50 | 0.11 | +2.32 [−1.34, +5.98] | |
| single_view primary | measurable-only | 54 | 0.13 | −0.33 [−3.78, +3.11] | 3.00 / 2.67 |
| single_view primary | prorated (× 17 / n) | 54 | 0.05 | +2.40 [−2.90, +7.71] | 3.00 / 5.40 |
| single_view secondary | measurable-only | 54 | 0.29 | +0.87 [−2.41, +4.15] | 3.00 / 3.87 |

two_view prorated = measurable-only, because nothing is MISSING.

**Binary label at ≥ 5** (TP / FP / FN / TN; κ; sensitivity / specificity):

| Configuration | Confusion | κ | Sens / spec |
|---|---|---|---|
| two_view | 4 / 30 / 1 / 15 | **0.04** | 0.80 / 0.33 |
| single_view primary | 1 / 5 / 4 / 44 | 0.09 | 0.20 / 0.90 |
| single_view secondary | 3 / 11 / 2 / 38 | 0.21 | 0.60 / 0.78 |
| two_view, without items 5, 15 | 4 / 29 / 1 / 16 | 0.04 | 0.80 / 0.36 |

At ≥ 4 and ≥ 6, two_view κ is 0.11 and 0.14; all rows are in `binary_agreement.csv`.

**Bilateral vs asymmetric** (two_view, total ICC):
- bilateral 0.30 (n 26), bias +2.23;
- asymmetric −0.06 (n 24), bias +2.92.

**Per subject** (included set; mean label total / mean two_view total; `total_agreement.csv`, per-subject rows):

| Subject | 2 | 3 | 4 | 5 | 7 | 8 | 9 | 10 | 11 |
|---|---|---|---|---|---|---|---|---|---|
| Mean totals | 2.0 / 4.0 | 3.3 / 6.2 | 2.7 / 6.3 | 5.0 / 8.2 | 2.0 / 5.0 | 2.7 / 6.3 | 3.8 / 4.5 | 3.2 / 3.8 | 2.2 / 5.2 |

two_view over-scores in every subject.

### Why the items with poor κ disagree (explained from P3 evidence, not fixed)
- **1 (knee flexion IC):**
  - The label is positive in 98 % of trials because reference knee flexion at force-plate IC spans about 9–37° (T13b), mostly below 30°. With a near-constant label, κ ≈ 0.
  - BlazePose two_view reads knee flexion about +6° high at IC (T13b corrected bias +6.1°), so it flags only 44 %.
- **2 (hip flexion IC), κ 0.47:** two_view hip flexion at IC is +6.6° biased with wide limits (T13b), across a 30° provisional threshold.
- **4 (ankle plantar flexion):**
  - Never validated in P3.
  - The BlazePose foot angle (heel → foot index) comes from a 60–67° oblique camera, which foreshortens the foot. The reference foot is calcaneus → toe marker. These are different segments.
- **5 and 13/14:** both sides are constant at 0, so κ is undefined.
  - Item 5: the lateral knee marker puts the reference knee lateral of the joint centre (+0.38 hip widths, T13b). BlazePose's absolute offset at IC is also below the 0.1 tolerance in every trial.
  - Items 13/14: hip and trunk always flex more at KFmax than at IC on both sides, so the 0° published threshold never fires.
- **7/8 (stance width):**
  - Reference stance width is the lateral malleoli over the shoulder markers. The shoulder markers are only 292 mm apart (median, at IC) against 409 mm between the malleoli, so the label says "wide" in 95 % of trials.
  - BlazePose (joint-centre ankles, BlazePose shoulders) reads 0.62 shoulder widths lower (T13b) and flags 12 %.
- **9/10 (foot rotation):**
  - BlazePose foot rotation from world landmarks was already unusable in P3 (r 0.29, bias −19.6°, LoA about ±52°).
  - Taking the extreme over the IC → KFmax window (D-014 §6) picks up that noise: the baseline says toe-in in 100 % and toe-out in 50 % of trials. The reference says neither in any trial.
- **11 (symmetric contact), κ 0.37:**
  - Plates resolve 0.5 ms; the video detector works in 16.7 ms frames, so the 20 ms threshold means ≥ 2 frames on video.
  - L/R offset from the impact detector is within one frame in 83 % of trials (T13b).
- **12 (knee flexion displacement):**
  - The reference displacement is ≥ 45° in every trial.
  - BlazePose reads about +6° at IC and −8° at KFmax (T13b corrected, two_view), so its displacement is about 14° short and it flags 34 %.
- **15 (knee valgus displacement):**
  - The rule is absolute (knee position at maximum medial excursion). The lateral knee marker keeps the reference at 0 %; BlazePose flags 24 %.
  - Only the IC → KFmax change validated in P3 (r 0.86). The item does not use it.
- **16 / 17:**
  - The short BlazePose displacements (item 12's cause, plus hip and trunk) push item 16 to stiff: 84 % vs 13 %.
  - Item 15 and the frontal items then push item 17 to 2. The baseline's mean item 17 is 1.46 vs 0.18.

### Item 4's 5° rule vs the plate centre of pressure (D-014 §1; `cop_check.csv`)
120 feet:
- both say toe-first: 107;
- both say heel or flat: 6;
- CoP says toe-first but the angle says < 5°: 7;
- the reverse: 0.

So the 5° rule agrees with the CoP classification on 113 / 120 feet (94 %). All 7 disagreements are flat feet (angle < 5°) on which the CoP was already beyond the rearfoot third. The rank correlation of foot angle with strike index is 0.05: the angle classifies the contact, but it does not track where the CoP lands. 108 / 120 strike indices exceed 1 (median 1.25): at the 20 N contact the CoP is ahead of the toe marker, i.e. under the toes, consistent with toe-first landings and with the toe marker sitting on the forefoot rather than the toe tip.

### Sanity check against Limroongreungrat et al. 2022 (`volleyball_check.csv`)
- **Their file:**
  - 233 players.
  - One L16 is `#DIV/0!` (subject 41): dropped and logged, leaving 232.
  - Their Score differs from the item sum in **74** players (by 0.1–4.0), so the item sum is used.
- **Item key:** their article lists L9 = toe-in, L10 = toe-out, the reverse of ours. Items 9 and 10 are therefore "mapping uncertain" and not compared.
- **Populations differ:** youth volleyball players rated from video vs adult lab participants measured from mocap.

| Item | Theirs | Ours | Flag |
|---|---|---|---|
| 1 | 0.04 | **0.97** | > 2× off; **looks broken (≈ 100 %)** |
| 2 | 0.07 | 0.22 | > 2× off |
| 3 | 0.12 | 0.23 | |
| 4 | 0.28 | 0.13 | > 2× off |
| 5 | 0.15 | **0** | > 2× off; **≈ 0 %** |
| 6 | 0.10 | 0.02 | > 2× off; ≈ 0 % |
| 7 | 0.01 | **0.95** | > 2× off; **looks broken (≈ 100 %)** |
| 8 | 0.77 | **0** | > 2× off; ≈ 0 % (the mirror of item 7) |
| 9 / 10 | 0.02 / 0.69 | 0 / 0 | mapping uncertain |
| 11 | 0.15 | 0.23 | |
| 12 | 0.41 | **0** | > 2× off; **≈ 0 %** |
| 13 | 0.28 | **0** | > 2× off; **≈ 0 %** |
| 14 | 0.39 | **0** | > 2× off; **≈ 0 %** |
| 15 | 0.58 | **0** | > 2× off; **≈ 0 %** |
| 16 | 0.83 | 0.13 | > 2× off |
| 17 | 1.04 | 0.15 | > 2× off |

**Prevalence of a total ≥ 5** (theirs: rater-scored LESS; ours: mocap-rule LESS):
- Theirs is **58.8 %** on their Score column (the "about 59 %") and **63.8 %** on the item sum.
- Ours is **10 %** of subjects (subject-mean total ≥ 5, comparable with their per-player means) and 8.3 % of trials.
- Mean total: theirs 5.93, ours 3.03.

## Verdict
**Labels can be computed:** all 17 items, all 60 trials, no MISSING, no exclusion. **But mocap-rule LESS is not a stand-in for rater-scored LESS as it stands:**
- **Dominated by two near-constant items:** items 1 and 7 (≈ 96 %) supply most of every total.
- **Eight items never fire:** items 5, 8, 9, 10, 12, 13, 14 and 15 are 0 in all 60 trials.
- **Why:** the causes are reference definitions, not landing quality:
  - knee flexion is read at true (force-plate) contact, which a video rater can't see and probably judges later, when the knee is more flexed (item 1; a hypothesis, not tested here);
  - shoulder vs malleolus marker placement (items 7/8);
  - the lateral knee marker (items 5/15);
  - 0° and 45° thresholds that measured kinematics always clear (items 12–14).

  Against the volleyball raters, items 1, 5, 7, 8 and 12–15 look broken (≈ 0 % or ≈ 100 %), and 13 of 15 comparable items are more than 2× off.
- **Not fixed:** the rules are frozen and this is reported (CLAUDE.md rule 8). Any change to them now is informed by these results and must be presented as post hoc.

**Baseline agreement is poor:**
- Only items 3 (κ 0.70), 6 (0.66), 2 (0.47) and 11 (0.37) agree beyond chance.
- two_view over-scores the total by +2.6 points (ICC 0.12), and binary agreement at ≥ 5 is κ 0.04.
- The near-leg diagnostic barely changes any of this, so limb coverage is not the problem; the measurement and reference definitions are.
- Single view agrees no better (ICC 0.13 primary, 0.29 secondary).

| G0 row | Criterion | Result | Verdict |
|---|---|---|---|
| 5 | Positives at mocap-rule LESS ≥ 5, ≥ 3 positive subjects | 5 / 60 trials; 3 subjects with any positive trial (3 of 5 positives from subject 5); 0 subjects with a majority of positive trials | **PASS only by "any trial positive" (exactly 3). FAIL by majority (0)** |
| 6 | Item-level κ, mocap vs BlazePose, reported for every computable item | Reported for all 17 items (two_view) and the 9 measurable ones (single_view primary); κ undefined for items 5, 13, 14 (both raters constant) | **PASS (reported)**. Agreement beyond chance in 4 items only |

**Asymmetric-trial share of positives:**
- At ≥ 5: 2 of 5 positives.
- At ≥ 4: 15 of 25 (60 %).
- Item 11 is 6× more prevalent in asymmetric trials. Near the cut-off the labels partly encode "asymmetric task".

**What this means for RQ3:**
- **The question needs a positive class, and it barely has one.** RQ3 asks whether a BlazePose classifier agrees with LESS-derived labels better than the rule-based baseline does. At the published cut-off there are 5 positive trials from 3 subjects, 3 of them from subject 5. Under subject-wise splits (rule 5), most test folds have no positive at all, so sensitivity, κ and mean ± SD over resamplings will be undefined or dominated by one subject.
- **The labels themselves are suspect.** They are driven by reference-definition artefacts (items 1, 7) and blind to the knee items (5, 12–15). Beating the baseline on them would show agreement with those artefacts, not with LESS.
- **The baseline is not a usable comparator either:** κ 0.04 at ≥ 5, with a systematic +2.6-point bias.
- **What the owner has to decide before P4 (nothing changes without a D-file):**
  - whether to revisit the reference operationalisations of items 1, 5, 7, 12–15 (post hoc, labelled as such);
  - whether to move the primary target to ≥ 4 (25 positives, 8 subjects, but 60 % asymmetric) or to the continuous total;
  - whether to stop calling the mocap rules a LESS reference and report RQ3 as agreement with "mocap-rule LESS".

  As it stands, RQ3 cannot be answered at the ≥ 5 cut-off on this dataset.

## Response (D-015, owner decision, before any modelling)
G0 row 5 **fails on the majority reading** (0 subjects positive by majority; 5 / 60 trials). It
is a **borderline pass** only on "any trial positive", with exactly 3 subjects. The recovery
plan's pre-written response is applied in [D-015](../../../decisions/D-015-target-and-label-name.md):
- **Primary target:** the continuous mocap-rule LESS total (0–19, measurable-only), modelled as
  regression. Primary metrics: ICC(2,1), MAE and Bland–Altman. The predicted total's flag at ≥ 5
  is reported descriptively.
- **Secondary:** binary at ≥ 4, descriptive only.
- **Sensitivity:** the items 5 and 15 exclusion also applies to the continuous target.
- **Naming:** the labels are "mocap-rule LESS" everywhere. Results are "agreement with mocap-rule
  LESS", never "LESS".
- **No item definition is revised.** The mismatch of items 1, 5, 7 and 12–15 with rater scoring
  is a **finding**: exact-timing kinematic operationalisations of visual LESS items
  systematically differ from rater scoring (CP1 limitation 2, now measured). The evidence:
  - force-plate IC vs visual IC (item 1);
  - shoulder vs ankle marker spacing, 292 vs 409 mm (items 7/8);
  - the lateral knee marker (items 5/15);
  - displacement thresholds that measured kinematics always clear (items 12–14).

The questions raised above under "What this means for RQ3" are settled by D-015.
