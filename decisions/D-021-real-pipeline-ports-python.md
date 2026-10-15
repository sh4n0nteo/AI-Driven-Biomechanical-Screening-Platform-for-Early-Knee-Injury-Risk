# D-021 The real pipeline ports the Python training path; app/lib/domain stays mock-only until the swap

- **ID:** D-021
- **Date:** 2026-10-16
- **Status:** PROPOSED

Recorded before any of the port's code exists (T20 part 2).

## What changed
- The app's real (non-mock) pipeline from stored landmarks to the model's input row is a
  new pure-Dart module, `app/lib/pipeline/`. It sits beside the existing `pose/`. It ports the
  Python path that produced model v1/v1b's features, one Dart file per Python module, with the
  same function names in lowerCamelCase:
  - `pose/browser.py`;
  - `pose/preprocess.py`;
  - `kinematics/{filtering, geometry, sources, normalise}.py`;
  - `events/detect.py`;
  - `labels/kinematics.py` (`from_blazepose`);
  - `labels/less_rules.py`;
  - `features/matrix.py` (`feature_row`).
- The Python in `ml/src` is the oracle and stays frozen. Model v1 and v1b were trained on its
  exact output. If the port finds a Python bug, it is reported and not fixed (CLAUDE.md
  rule 8).
- **Where `app/lib/domain` and Python differ, Python wins**, because the model learned
  Python's numbers. `app/lib/domain` is not changed. It keeps serving the mock pipeline until a
  later app session swaps the real pipeline in at `app/lib/app/providers.dart`.
- The new modules read `shared/pipeline_config.json` and `shared/less_rules.json`, parsed into
  objects that are passed in. This is the D-006 migration, for these modules only:
  `screening_config.dart` is untouched and still feeds the mock.
- The parity evidence (D-007) is golden vectors and a real-data comparison. Its results are
  in `ml/spikes/2026-10-16-dart-parity/README.md`:
  - **golden vectors:** synthetic, Python output after every stage, committed in
    `ml/tests/data/pipeline_golden/` with a stale-hash test;
  - **real data:** all 54 OpenCap trials, on the browser-GPU, browser-CPU and Python landmark
    sources, against the stored feature matrices. Local only.

### Every difference found between app/lib/domain and the Python oracle
| # | Topic | app/lib/domain | Python (ml/src) | Wins |
|---|---|---|---|---|
| 1 | Gate landmark set | `JointGroup`s with heels, the same in every view (`quality.dart`) | per-view sets (D-009): frontal without heels; lateral = shoulders + near leg | Python |
| 2 | Gate rule | a group fails when below 0.5 for ≥ `gateMinConsecutiveFrames` = 6 consecutive frames anywhere, and the trial fails | per frame: the weakest landmark in the set ≥ `VISIBILITY_GATE`; NaN fails (D-006) | Python |
| 3 | Gap handling | no fill; runs shorter than 6 frames pass unfilled | runs of ≤ `MAX_GAP_FRAMES` = 3 interior frames are filled by a cubic spline (scipy `CubicSpline`, not-a-knot, knots = every gate-passing frame). Longer gaps → `GAP_GT_3`, gaps at the edge → `GAP_AT_EDGE`; both stay NaN (D-006, D-007) | Python |
| 4 | Filter | none | zero-lag Butterworth: 2nd order per pass, design cutoff from the clip's fps, odd padding with padlen 9, steady-state zi, each NaN-free run on its own. Runs of ≤ 9 frames → NaN, `RUN_LE_PADLEN` (D-007) | Python |
| 5 | Frame axis | the decoded frames as one contiguous list | the container's pts axis: missing pts 1..k are NaN rows (T12) | Python |
| 6 | Inclusion | any ≥ 6-frame low span anywhere in the clip fails the trial | CP1 rule over the landing phase [IC, KFmax] only: the first overlapping gap gives `LANDING_<code>` (D-014 §7) | Python |
| 7 | IC | ground tolerance on the lowest foot point, with ground = the lowest point over the whole clip (can land on the rebound, D-010) | the impact detector: peak upward ankle acceleration within the D-010 descent window, on the frontal ankle (D-004 verdict) | Python |
| 8 | One foot without IC | `detectLandingEvents` returns null and the whole trial is unassessable | IC is None for that leg only. The trial continues; a leg without KFmax uses the trial KFmax for its frontal window (D-014 §7) | Python |
| 9 | KFmax | a `>` loop, NaN-blind | first `nanargmax` over [IC, IC + round(KFMAX_WINDOW_MS · fps)], skipping NaN | Python |
| 10 | Two-view knee and hip flexion | both legs from the side camera | near leg only; the far leg is NaN (D-009) | Python |
| 11 | Single-view knee flexion | `FrontalKneeFlexionEstimator` (foreshortening, −46° bias) | 3D angle from world landmarks (D-012) | Python |
| 12 | Single-view sagittal | sagittal features left out, knee estimated | computed from world landmarks. Items 1–4 and 12–14, 16 are masked, and the features behind them are NaN (D-013, D-014 §4) | Python |
| 13 | Trunk flexion forward axis | always image +x | `lateral_forward(near_side)`: +x for a right-side camera, −x for a left-side camera | Python |
| 14 | FPPA medial sign | from which side of the hip midline the hip is on; hip and ankle at the same height → 0 | from the anatomical side; same height raises `DegenerateGeometryError` | Python |
| 15 | Medial knee offset (items 5, 15) | foot = mid(heel, foot index), clipped at 0 inside the geometry, 0 when degenerate | foot = mid(ankle, foot index), because the frontal heel is not gated (D-009). Signed, with the clip in the rule; raises when degenerate | Python |
| 16 | Foot progression (items 9, 10) | image x plus MediaPipe z, heel → toe, at IC only | world landmarks ankle → foot index; max / min over each foot's [IC, KFmax] (D-014 §6) | Python |
| 17 | Foot angle (item 4) | both feet from the side camera | two_view near foot only; none in single view | Python |
| 18 | Degenerate geometry | `angleBetween`, `fppa`, `kneeMedialOffset`, `stanceWidthRatio` return 0 | `DegenerateGeometryError` for the whole series when any finite frame is degenerate. Caught per trial × view, which is excluded with `DEGENERATE_GEOMETRY` | Python |
| 19 | Checklist one-leg aggregation | item 1's basis is the left knee only; items 4, 9, 10 (`pick`) need both feet; the mean items need both legs | worst / mean over the sides available (D-014 §2), as pinned by `port_differs` in `ml/tests/data/app_less_golden.json` | Python |
| 20 | Items 9 / 10 window | progression at IC | [IC, KFmax] window (D-014 §6; golden case `toe_out_after_ic`) | Python |
| 21 | Contact offset (item 11) | `(icR − icL) / fps · 1000`, absolute value | `round(abs(t_R − t_L) · 1000, 3)` from each foot's IC time | Python |
| 22 | Feature encoding | `FeatureVector` with per-leg L/R ids; a missing feature is an absent key | the 55 columns of `ml/spikes/2026-10-15-model-v1/feature_dictionary.csv`, in that order (the model's input order). Frontal per-leg values = worse leg + \|L − R\|; sagittal values use the D-014 §2 aggregation; MISSING = NaN, never 0 (D-016) | Python |
| 23 | Constants | copies in `screening_config.dart` (6 frames, 0.4 s, 0.006, 0.04) | `shared/pipeline_config.json` (`MAX_GAP_FRAMES` 3, `KFMAX_WINDOW_MS` 400, …) | the new modules read the JSON; `screening_config.dart` is unchanged |

## Why
- **Train/serve skew (D-007).** The model maps Python's feature rows to a score. If the
  browser computed those rows with the domain logic, the gaps, IC, angles and the feature
  encoding would all differ from training. Model v1b's measured agreement with mocap-rule LESS
  would then not hold in the app.
- **A 1:1 port is checkable.** A reviewer can read each Dart file next to its Python file, and
  the golden vectors locate a divergence at its first stage.
- **Domain logic stays as it is, for now.** Fixing it in place would change what the mock
  shows, plus its tests and screens, before the real pipeline is ready to replace it. The swap
  is one change, made later.

## What it invalidates
Nothing yet. At the swap (a later app session), `app/lib/domain`'s kinematics, events, gate
and feature code stop driving results. D-012 and D-013's app changes and D-014's app fixes are
then made through this port, not in `app/lib/domain`.

## Thesis sections to update
Ch4 implementation (the browser pipeline, a port of the Python reference) and verification
(parity per stage, on synthetic and real data).

## SV sign-off date
