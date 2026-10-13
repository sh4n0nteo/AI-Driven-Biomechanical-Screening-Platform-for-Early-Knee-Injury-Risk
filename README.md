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
- `shared/pipeline_config.json`: pipeline constants (seed, gates, filter, windows), read by the
  Python pipeline; the app migrates to it per `decisions/D-006`.
- `ml/`: offline Python pipeline (pose, features, labels, training, evaluation). Never a
  runtime service. See `ml/README.md`.
- `data/`: README and committed manifests only; the data itself lives outside the repo at
  `$ACLSCREEN_DATA_ROOT` (see `data/README.md`).
- `decisions/`: every deviation from the CP1 proposal, logged before the code changes.
- `logbook/`: weekly log. `CLAUDE.md`: rules for AI-assisted sessions.
