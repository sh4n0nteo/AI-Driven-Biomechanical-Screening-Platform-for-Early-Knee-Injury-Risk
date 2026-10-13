# D-003 Stack updates

- **ID:** D-003
- **Date:** 2026-10-14
- **Status:** PROPOSED

## What changed
- Flutter removed the HTML renderer (CanvasKit primary, skwasm optional).
- Pose = @mediapipe/tasks-vision PoseLandmarker in the browser and the same .task
  file via the MediaPipe Tasks Python API (train/serve parity), not TF.js.
- The ONNX TreeEnsembleClassifier doesn't output leaf indices, so M5 returns a
  probability and M6 computes TreeSHAP from trees.json.

## Why
The CP1 stack no longer matches what the tools support (HTML renderer removed; TF.js
pose would break parity with the Python training path; ONNX tree ensembles expose
no leaf indices for TreeSHAP).

## What it invalidates
Ch3 §3.4.1, §3.5.1, Table 3.5, Table 3.13.

## Thesis sections to update
Ch3 §3.4.1, §3.5.1 (Tables 3.5, 3.13).

## SV sign-off date
