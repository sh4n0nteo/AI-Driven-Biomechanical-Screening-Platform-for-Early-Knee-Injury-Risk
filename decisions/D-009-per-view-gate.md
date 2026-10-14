# D-009 Per-view quality gate

- **ID:** D-009
- **Date:** 2026-10-14
- **Status:** ACCEPTED (decided and accepted by the project owner on 2026-10-14, without SV sign-off)

## What changed
The visibility gate's landmark set depends on the camera view. Each view's set is derived
from the LESS items scored from that view, not from survival numbers. The rule is unchanged:
the weakest landmark in the set (min) must be ≥ `VISIBILITY_GATE` (D-006). So are
`MAX_GAP_FRAMES`, the gap fill and the filter (D-007).

| View | Landmarks gated | LESS items scored from it |
|---|---|---|
| Frontal (Cam2, D-005) | 11, 12, 23–28, 31, 32 (shoulders, hips, knees, ankles, foot index; **no heels**) | 5 medial knee position IC, 6 lateral trunk flexion IC, 7/8 stance width, 9/10 foot rotation, 11 symmetric foot contact, 15 medial knee displacement |
| Lateral (most-lateral oblique, D-005) | 11, 12 + **near-side** hip, knee, ankle, heel, foot index | 1 knee flexion IC, 2 hip flexion IC, 3 trunk flexion IC, **4 ankle plantar flexion IC (toe-to-heel)**, 12–14 flexion displacements, 16 joint displacement |

- Heels are left out of the frontal set because from the front the heel is behind the foot.
  Item 4 needs the heel, so it is scored from the lateral camera's near foot.
- Near side = the participant's side facing the lateral camera, from the `side` column of
  `data/manifests/opencap_cameras.csv`. Never from the camera number (subject 8's rig is
  mirrored). It is right for 8 of 9 subjects and left for subject 7.
- Item 17 is derived from the other items. The item-to-view split is the standard LESS
  sagittal / frontal-plane grouping. `shared/less_rules.json` has no view field yet; it gets
  one when this is implemented.
- **Primary gate from P3 onward.** No code changed with this decision. At the start of P3:
  - per-view constants in `shared/pipeline_config.json` replace the single
    `REQUIRED_LANDMARKS`, read through `aclscreen/config.py`;
  - `aclscreen.pose.preprocess.gate` is called with the view's set;
  - the T13a filtered parquets and the `pose_extraction` rows in `exclusions.csv` are
    regenerated;
  - the Dart gate follows under D-007 parity.

### Open issues (to settle in P3, before any labels or features)
- **Near limb only.** Sagittal items are scored on the limb facing the lateral camera; the far
  limb is not gated and not used. The near limb is the right one in 8 of 9 subjects, so limb
  and subject are confounded. In asymmetric trials the near limb may not be the limb that
  lands first. The label side (mocap, D-001) must score the same limb.
- **Item 11's toe-first part** needs heel-vs-toe contact on both feet. The frontal set has no
  heels and the lateral set has only the near foot, so neither covers it. P3 either defines
  item 11 from gated landmarks only (contact timing from frontal ankles and foot index) or
  reports the toe-first part as not measurable.
- **Items 9/10 (foot rotation)** in the frontal view must use ankle → foot index, not the
  heel.
- **Single-view configuration** (frontal + BlazePose depth, D-005) has no gated heel, so
  item 4 is not measurable there unless decided separately.

## Why
D-006 introduced the gate to guarantee that every landmark a LESS item uses was actually
seen. A landmark that no item scores from a view shouldn't reject the trial in that view.
T13a (`ml/spikes/2026-10-14-pose-extraction/README.md`) showed that the single 12-landmark
set does exactly that:
- **Frontal camera:** inside the survival window, every failing frame fails on a heel
  (100 %). Knees, ankles and foot index stay at visibility ≈ 0.9.
- **Lateral camera:** every failing frame in the window fails on a far-side landmark
  (831 / 831 frames, 94 % the far knee). Every near-side landmark is ≥ 0.5 at force-plate IC
  in 100 % of trials.
- **Not motion blur:** there is no visibility dip at IC in any median curve.

**Pre-registration.** The two diagnostic gates in T13a are exactly these sets.
- They were committed in `b3fe762` (2026-10-14 09:47) before the 108-video run
  (`bc222b9`, 10:07).
- Disclosure: the hypothesis came from a two-video probe before pre-registration (subject 2
  DJ1, Cam2 and Cam0, per-landmark visibility). Both videos are part of the 108.
- No threshold changed: `VISIBILITY_GATE` = 0.5, the min rule and `MAX_GAP_FRAMES` = 3 are
  as before (CLAUDE.md rule 8).

### Survival: original vs per-view gate
T13a provisional proxy: no gate gap > 3 frames in [IC − 10, IC + 30] frames. This is not the
CP1 inclusion rule, which is applied in P3 over the landing phase.

| | Frontal | Lateral | Both cameras |
|---|---|---|---|
| Original gate (CP1 + D-006: 11, 12, 23–32 in every view) | 27/54 | 14/54 | **7/54** |
| Subjects with ≥ 2 surviving trials (G0 row 1 needs ≥ 8) | 6/9 | 6/9 | 2/9 |
| **Per-view gate (this decision)** | 49/54 | 51/54 | **46/54** |
| Subjects with ≥ 2 surviving trials | 8/9 | 9/9 | 8/9 |

The remaining per-view failures are subject 2 frontal (5 trials; knee and ankle visibility
drops after landing; see the T13a README) and 3 lateral trials (subject 4 DJAsym3, subject 9
DJ1 and DJ3) on the near heel.

### Reporting requirement
The thesis reports results under **both** gates: the original (CP1 + D-006) one and the
per-view one. At minimum that covers attrition and survival (the table above and the P3
inclusion-rule counts). The per-view gate is primary; the original gate's numbers stay
visible so the reader can see what this decision changed.

## What it invalidates
- D-006's single `REQUIRED_LANDMARKS` list applied to every view. D-006's shoulder addition
  stands in both per-view sets, and so does its weakest-landmark rule.
- CP1 preprocessing step 6 and the inclusion criteria's landmark set.
- The T13a filtered parquets and the `pose_extraction` exclusion rows as inputs for P3. They
  stay as the original-gate record and are regenerated with the per-view gate.

## Thesis sections to update
Ch3 preprocessing step 6; Ch3 inclusion criteria. On the T14 thesis-revision list
(`decisions/README.md`).

## SV sign-off date
None. Accepted by the project owner without supervisor sign-off: a deliberate exception to
the process in `decisions/README.md`.
