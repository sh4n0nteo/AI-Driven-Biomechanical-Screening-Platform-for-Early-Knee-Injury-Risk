# Models

Binaries are gitignored; this file records exactly which file each one is. Verify with
`shasum -a 256 models/<file>`. The shipped classifier is the exception: it is text, committed
in `shared/` (D-022), with its hash also in `shared/model_v1b_d.json.sha256`.

| File | Used by | Source URL | SHA-256 | Size | Downloaded |
|---|---|---|---|---|---|
| `pose_landmarker_heavy.task` | `ml/src/aclscreen/pose/extraction.py` (MediaPipe Tasks Python, CPU delegate); the browser app loads the same file through `@mediapipe/tasks-vision` (D-003) | https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_heavy/float16/1/pose_landmarker_heavy.task | `64437af838a65d18e5ba7a0d39b465540069bc8aae8308de3e318aad31fcbc7b` | 30,664,242 B | 2026-10-14 |
| `shared/model_v1b_d.json` | `app/lib/pipeline/model/` (Dart evaluator + TreeSHAP, D-022); not yet in `pubspec.yaml` (added at the provider swap) | not downloaded, fitted: `ml/spikes/2026-10-17-model-export/export.py`, xgboost 3.2.0, model D (D-017 config) on all 51 `browser_cpu` two_view included rows (`features_v1b_two_view.parquet`) | `bcda58e4eb718ef853509847d90cb3fbb3a0233135a72c1ccbdaa8a0ecf6009d` | 143,091 B | 2026-10-17 (fitted) |

The versioned URL (`/float16/1/`) is recorded, not `/latest/`: on 2026-10-14 both served the
same bytes, but `latest` can change. The same file gives slightly different raw landmarks on
different inference backends (CPU vs GPU/WASM), so parity is guaranteed from stored landmarks
onward (D-007).
