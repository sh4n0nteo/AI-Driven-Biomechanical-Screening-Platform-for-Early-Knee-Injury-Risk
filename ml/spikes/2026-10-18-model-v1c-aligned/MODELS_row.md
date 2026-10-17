Row for `models/MODELS.md`, to add in the app session that copies model_v1c_d.json to `shared/` (check_hashes resolves `shared/` rows, so it can't be added before):

| `shared/model_v1c_d.json` | app/lib/pipeline/model/ (Dart evaluator + TreeSHAP, D-022) | fitted: `ml/spikes/2026-10-18-model-v1c-aligned/export_v1c.py`, xgboost 3.2.0, model D (D-017 config) on all 48 `browser_cpu_aligned` two_view included rows (`features_v1c_two_view.parquet`, D-026) | `992cd0996d9526a90f1cb550080c3c3954b06f82291b075f4d81adaa3c4d9cad` | 139,576 B | 2026-10-18 (fitted) |
