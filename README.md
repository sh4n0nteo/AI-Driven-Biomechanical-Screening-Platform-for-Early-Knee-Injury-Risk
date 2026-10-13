# AI-driven biomechanical screening for knee-injury risk in jump-landing mechanics

Capstone project. A fully client-side, browser-based screening tool for
drop-vertical-jump landings: pose estimation, landing events, biomechanical
features, a classifier and SHAP explanations, all on the device. Output is
agreement with the Landing Error Scoring System (LESS): a screening flag, not a
statement about injury.

- `app/`: Flutter Web UI proof of concept, currently on a mock pipeline. See `app/README.md`
  for how to run and verify it, the mock-to-real swap point and the design decisions.
- `shared/less_rules.json`: every LESS threshold, band and tag, read by both the app and the
  Python pipeline.
