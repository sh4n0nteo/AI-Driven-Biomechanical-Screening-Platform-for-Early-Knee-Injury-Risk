# D-006 Shared pipeline config (Python + Dart)

- **ID:** D-006
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
`shared/pipeline_config.json` is the single home for pipeline constants, as
`shared/less_rules.json` already is for LESS values. The Python pipeline reads it
through `ml/src/aclscreen/config.py` from day one. The Flutter app still has its own
copies in `app/lib/domain/screening_config.dart`; migrating the app to read
`pipeline_config.json` (and resolving the conflicts below) is a later, app-focused
session. No Dart code was changed in this one.

## Why
Without this there would be three sources of truth: CP1, the Dart constants and a
Python copy. The table below shows that the Dart and CP1 values already disagree in
places.

## Constants that exist in both places

| pipeline_config.json | Value | Dart (`screening_config.dart`) | Value | Status |
|---|---|---|---|---|
| `VISIBILITY_GATE` | 0.5 | `landmarkConfidenceGate` | 0.5 | Match |
| `KFMAX_WINDOW_MS` | 400 ms | `kfmaxSearchSeconds` | 0.4 s | Match (units differ; JSON uses ms) |
| `MAX_GAP_FRAMES` | 3 | `gateMinConsecutiveFrames` | 6 | **CONFLICT.** A 4–5-frame low-confidence run is rejected by CP1 (gap > 3 → reject) and accepted by the app (fails only at ≥ 6 consecutive frames). Also, the app has no interpolation step, so gaps of 1–3 frames are passed through, not filled |
| `REQUIRED_LOWER_LIMB_LANDMARKS` | 23–32 | `JointGroup` gated groups (`quality.dart`) | 11, 12, 23–32 | **CONFLICT.** The app also gates the shoulders (11, 12); CP1's list does not. Trunk-flexion LESS items need the shoulders, so the app's set is arguably the right one; changing the CP1 list needs its own decision |
| (gate aggregation) | n/a | `_groupVisibility` = minimum over the group | n/a | **Unspecified in CP1.** The app fails a joint group when its *weakest* landmark is below the gate. pipeline_config.json has no entry for this yet |
| `TARGET_SHORT_EDGE_PX` | 720 | `minShortSidePx` | 480 | Different concepts, not a conflict: 720 = resize target before pose; 480 = acceptance floor for uploads |

The LESS cut-off (5, `>=`) and sensitivity cut-offs (4, 6) are already shared through
`less_rules.json` on both sides.

### Python only (pipeline_config.json)
`GLOBAL_SEED`, `BUTTERWORTH_EFFECTIVE_ORDER`, `BUTTERWORTH_CUTOFF_HZ` (12 Hz
effective, per-pass design cutoff derived in config.py), `RESAMPLE_POINTS`,
`VIEW_FRONTAL_MAX_DEG`, `VIEW_SAGITTAL_MIN_DEG`, `FORCE_CONTACT_THRESHOLD_N`.
The app's mock pipeline does no filtering yet; when the real pipeline runs in the
browser it must use the same filter values.

### Dart only (screening_config.dart)
`acceptedVideoMimeTypes`, `minClipSeconds` 1.5, `maxClipSeconds` 12,
`recommendedFps` 60, `minFps` 30, `groundToleranceFraction` 0.006,
`minDropHeightFraction` 0.04 (both D-004), `decisionThreshold` 0.5 (placeholder until
the trained model ships its own), `highConfidenceMargin` 0.3,
`moderateConfidenceMargin` 0.15, `fullConfidenceQuality` 0.85.

## What it invalidates
Nothing in the thesis yet. When accepted: `screening_config.dart` stops defining the
shared values and reads them from `assets/shared/pipeline_config.json`, and the
two conflicts are resolved one way, with app tests updated.

## Thesis sections to update
Ch3 implementation section on configuration (single source of truth for constants).

## SV sign-off date
