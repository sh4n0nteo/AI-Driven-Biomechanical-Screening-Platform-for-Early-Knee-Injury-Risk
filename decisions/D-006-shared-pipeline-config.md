# D-006 Shared pipeline config (Python + Dart)

- **ID:** D-006
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
1. `shared/pipeline_config.json` is the single home for pipeline constants, as
   `shared/less_rules.json` already is for LESS values. The Python pipeline reads it
   through `ml/src/aclscreen/config.py` from day one. The Flutter app still has its
   own copies in `app/lib/domain/screening_config.dart`; migrating the app to read
   `pipeline_config.json` (and resolving the conflicts below) is a later, app-focused
   session. No Dart code was changed in this one.
2. **Required landmarks.** CP1's `REQUIRED_LOWER_LIMB_LANDMARKS` (23–32) becomes
   `REQUIRED_LANDMARKS` = 11, 12, 23–32 (source: operational): the shoulders are added.
   Already applied in `pipeline_config.json`.
3. **Gate aggregation.** Proposed: a frame or joint group is judged by its *weakest*
   required landmark everywhere (see the inconsistency below). Not yet a constant; it
   becomes the gate's documented rule when the Python gate is written.

## Why
Without a shared file there would be three sources of truth: CP1, the Dart constants
and a Python copy. The table below shows they already disagree in places.

**Shoulders.** The trunk LESS items 3 (trunk flexion at IC), 6 (lateral trunk flexion
at IC) and 14 (trunk flexion displacement) are computed from the shoulders. So are
hip flexion (items 2 and 13, trunk–thigh angle) and stance width (items 7 and 8,
normalised by shoulder width). A gate that ignores the shoulders would pass trials
where those items are computed from invisible landmarks. The app's gate already
checks them.

**Weakest landmark.** CP1 defines the grouping, but inconsistently:
- Preprocessing step 6 rejects a frame if ANY required landmark is below 0.5, i.e.
  the weakest landmark decides (the same as the app's `_groupVisibility`, which takes
  the minimum over a joint group).
- The inclusion rule uses MEAN lower-limb visibility > 0.5. A mean lets one
  occluded landmark hide behind well-tracked ones: a knee at 0.1 with nine landmarks
  at 0.95 averages 0.87 and passes.

The weakest-landmark rule for both is stricter, matches the app, and is the only one
of the two that guarantees every landmark used by a LESS item was actually seen.

## Constants that exist in both places

| pipeline_config.json | Value | Dart (`screening_config.dart`) | Value | Status |
|---|---|---|---|---|
| `VISIBILITY_GATE` | 0.5 | `landmarkConfidenceGate` | 0.5 | Match |
| `KFMAX_WINDOW_MS` | 400 ms | `kfmaxSearchSeconds` | 0.4 s | Match (units differ; JSON uses ms) |
| `MAX_GAP_FRAMES` | 3 | `gateMinConsecutiveFrames` | 6 | **CONFLICT.** A 4–5-frame low-confidence run is rejected by CP1 (gap > 3 → reject) and accepted by the app (fails only at ≥ 6 consecutive frames). The app also has no gap fill, so 1–3-frame gaps are passed through unfilled (D-007) |
| `REQUIRED_LANDMARKS` | 11, 12, 23–32 | `JointGroup` gated groups (`quality.dart`) | 11, 12, 23–32 | Match after this decision (CP1's list was 23–32) |
| (gate aggregation) | weakest landmark (proposed) | `_groupVisibility` = minimum over the group | weakest landmark | Match with the proposal. **CP1 is internally inconsistent:** preprocessing step 6 uses the weakest landmark, the inclusion rule uses the mean lower-limb visibility |
| `TARGET_SHORT_EDGE_PX` | 720 | `minShortSidePx` | 480 | Different concepts, not a conflict: 720 = resize target before pose; 480 = acceptance floor for uploads |

The LESS cut-off (5, `>=`) and sensitivity cut-offs (4, 6) are already shared through
`less_rules.json` on both sides.

### Python only (pipeline_config.json)
`GLOBAL_SEED`, `BUTTERWORTH_EFFECTIVE_ORDER`, `BUTTERWORTH_CUTOFF_HZ` (12 Hz
effective; the per-pass design cutoff depends on the sample rate and comes only from
`PIPELINE.butterworth_design_cutoff_hz_at(fs)`), `BUTTERWORTH_PADTYPE` (with the
full edge-handling spec), `RESAMPLE_POINTS`,
`VIEW_FRONTAL_MAX_DEG`, `VIEW_SAGITTAL_MIN_DEG`, `FORCE_CONTACT_THRESHOLD_N`.
The app's domain has no gap fill or filter yet: see D-007.

### Dart only (screening_config.dart)
`acceptedVideoMimeTypes`, `minClipSeconds` 1.5, `maxClipSeconds` 12,
`recommendedFps` 60, `minFps` 30, `groundToleranceFraction` 0.006,
`minDropHeightFraction` 0.04 (both D-004; since 2026-10-14 also in `pipeline_config.json` as
`APP_GROUND_TOLERANCE_FRACTION` / `APP_MIN_DROP_HEIGHT_FRACTION` for the Python port, D-010;
same values), `decisionThreshold` 0.5 (placeholder until
the trained model ships its own), `highConfidenceMargin` 0.3,
`moderateConfidenceMargin` 0.15, `fullConfidenceQuality` 0.85.

## What it invalidates
- CP1's required-landmark list (23–32) and the inclusion rule's mean lower-limb
  visibility (replaced by weakest landmark over `REQUIRED_LANDMARKS`).
- When accepted: `screening_config.dart` stops defining the shared values and reads
  them from `assets/shared/pipeline_config.json`, and the `MAX_GAP_FRAMES` conflict is
  resolved one way, with app tests updated.

## Thesis sections to update
Ch3 preprocessing (required landmarks, step 6) and the inclusion criteria (visibility
rule); Ch3 implementation section on configuration (single source of truth).

## SV sign-off date
