# D-014 LESS labels and rule-based baseline: operationalisation (T13b labels)

- **ID:** D-014
- **Date:** 2026-10-14
- **Status:** PROPOSED (decided by the project owner on 2026-10-14; SV sign-off pending)

Recorded **before** the rules, adapters and labels were written or run. Nothing here was chosen
after seeing a label or an agreement number.

## What changed
The 17 LESS items (numbering = `shared/less_rules.json`, Padua et al. 2015 Table 1) are scored by
one Python module (`aclscreen.labels.less_rules`), a port of the app's `scoreLess`
(`app/lib/domain/less.dart`). The rules only ever see a `LandingKinematics` object, built from
mocap (labels, D-001) or from BlazePose (rule-based baseline). Where the port departs from the
Dart code, it is listed here; every departure is pinned in Dart golden vectors.

### 1. Item 4 (ankle plantar flexion at IC): foot angle, not centre of pressure
- The rule is the app's: foot angle (rear-foot → toe below horizontal, sagittal plane) of the
  worse foot < `toeFirstMinDeg`. Mocap: calcaneus → toe markers on the anatomical sagittal plane
  (pelvis facing, D-008), at each foot's force-plate IC. BlazePose two_view: heel → foot index
  in the lateral image, near foot only (D-009).
- The force-plate centre of pressure (CoP) is **only a check of the 5° rule**, never the label.
  Strike index = CoP at the plate's IC sample projected on the horizontal calcaneus → toe axis,
  as a fraction of that distance (0 = calcaneus marker, 1 = toe marker). CoP is a "toe-first"
  contact if strike index > `STRIKE_INDEX_REARFOOT_MAX` (1/3, the rearfoot band of Cavanagh &
  Lafortune 1980; added to `shared/pipeline_config.json`). Reported: 2×2 of the two
  classifications per foot, and the rank correlation of foot angle vs strike index.

### 2. One-leg input: "worst / mean over the available sides"
The app's aggregation assumes both legs are measured. Under D-009, two_view sees only the
lateral camera's near leg in the sagittal plane. The port therefore aggregates over the sides
that are available; it is identical to the app when both sides are present.
- Worst-of (min/max) items: 1, 4, 5, 9, 10, 15. Mean-of items: 2, 12, 13 (as in
  `features.dart`). An item is MISSING only when no side is available.
- Item 11's toe-first part needs both feet (app semantics, kept); without it, item 11 is timing
  only.
- **App bugs logged (fixed later with the D-012 / D-013 app session, not here):**
  - Item 1 takes its measurement basis from the LEFT knee only (`less.dart` l.130, `worst(...,
    FeatureId.kneeFlexionIcLeft)`), so it is MISSING whenever the left knee is missing, even if
    the right one was measured.
  - Items 4, 9 and 10 (`pick`) need both feet.
- Golden vectors include one-leg cases; the test asserts the Dart output and the port's
  documented output separately.

### 3. Labels are bilateral; near-leg diagnostic
- Labels (`data/manifests/labels_mocap.csv`, renamed `mocap_rule_less.csv` by D-015) use both legs (the LESS construct). This settles
  D-009's open issue "the label side must score the same limb" in favour of the construct.
- Diagnostic row (agreement only, never written as labels): mocap rules with the sagittal per-leg
  inputs (knee and hip flexion, foot angle) restricted to the lateral camera's near leg, against
  BlazePose two_view. It separates limb coverage from measurement error.

### 4. Single view (D-013), pre-registered
- **Primary:** items 1–4 (sagittal at IC, D-013) **and** 12, 13, 14, 16 (displacements) are
  MISSING. Reason: single-view sagittal is unreliable at IC (r ≈ 0) and at KFmax (r 0.23,
  P3 corrected run). Item 17 is scored by the app's enumeration over its unknown inputs.
- **Secondary:** items 1–4 MISSING; 12, 13, 14, 16 computed from world-landmark displacements.
- Both are reported; the primary is fixed by this decision.

### 5. Items 5 and 15: freeze and report, plus a sensitivity analysis
- The rules are frozen unchanged. The lateral knee marker places the reference knee lateral of
  the joint centre (+0.38 hip widths vs BlazePose at IC, T13b), so mocap items 5 and 15 are
  expected to be rarely flagged. This is reported as a known label bias, not corrected.
- **Exploratory sensitivity analysis (pre-registered):** totals with items 5 and 15 removed
  from BOTH the label and the baseline totals, binary at the same cut-offs (4 / 5 / 6), reported
  alongside the primary. Item 17 is kept as scored (its rule uses item 15; this is stated as a
  limitation of the sensitivity analysis, not changed).

### 6. Items 9 and 10: the IC → KFmax window (definitional fix)
- Published definition (Padua et al. 2015 Table 1): foot externally / internally rotated more
  than 30° **between initial contact and maximum knee flexion**.
- The app evaluates foot progression at IC only (`features.dart` l.128–131,
  `footProgression(frontal, ev.icFrame, side)`).
- The port uses each foot's window [IC, KFmax]: toe-out = maximum progression in the window,
  toe-in = minimum, worse foot. Same for labels and baseline. Golden vectors pin the divergence
  (a window whose extreme differs from the IC value). The app fix comes later.

### 7. Totals, cut-offs and the agreement set
- **Total (primary, "measurable-only")** = sum of points over measured items; MISSING counts 0
  (no evidence of an error). This is the app's `LessResult.score`. **Secondary:** prorated total
  = measurable-only × 17 / n_measured.
- Binary label: total ≥ `cutoff` (5), and at the sensitivity cut-offs (4, 6).
- **Agreement set:** the 54 video trials. Primary = trials passing the CP1 inclusion rule under
  the per-view gate (D-009) with the landing phase timed by the impact IC (D-004 verdict; LOSO
  bias correction 0 frames, so none applied), per configuration. All 54 reported alongside.
- BlazePose events: per-foot IC = impact detector on the frontal ankle (D-004, D-010), on the
  video's own clock; never force plates and never the D-011 offsets. KFmax per leg = peak knee
  flexion in `KFMAX_WINDOW_MS` after that leg's IC, from the configuration's knee series. A leg
  without a knee series (two_view far leg) uses the trial KFmax for its frontal-plane window.
- Mocap events: per-foot IC = force-plate IC (`opencap_contacts.csv`); KFmax per leg = peak IK
  knee flexion in `KFMAX_WINDOW_MS` (`opencap_trials.csv`). Trial IC = earlier foot, trial
  KFmax = later leg (app `LandingEvents`).
- κ is reported as undefined when either rater is constant; % agreement is always reported.

## Why
- Q1: a CoP-based item 4 would make the label a different rule from the baseline's, and CoP at a
  20 N threshold is unstable; the foot angle keeps the port faithful, and the CoP shows whether
  the 5° rule tracks how the foot actually meets the plate.
- Q2: a literal port would make items 1 and 4 almost never measurable in two_view (near leg =
  right in 8 / 9 subjects). That measures a bookkeeping bug, not BlazePose.
- Q4: an estimated item with no agreement with the reference adds noise while looking like a
  measurement (the D-013 argument), and it applies to KFmax as much as to IC in single view.
- Q5 / §6: the published definition is the target; the knee-marker bias can't be fixed without a
  knee-centre model, and choosing one after the fact would be tuning (CLAUDE.md rule 8).

## What it invalidates
- D-009 open issues "near limb only" (settled: labels bilateral, near-leg diagnostic) and
  "item 11's toe-first part" (settled: needs both feet, otherwise timing only).
- The app's item 9/10 timing (IC only), item 1 basis and `pick` aggregation, for the app session.

## Thesis sections to update
Ch3 label derivation (item definitions as operationalised, totals, MISSING handling); Ch3
evaluation (agreement set, single-view primary/secondary, sensitivity analysis); Ch4 label
distribution and baseline agreement; Ch5 limitations (knee marker, near leg).

## SV sign-off date
(pending)
