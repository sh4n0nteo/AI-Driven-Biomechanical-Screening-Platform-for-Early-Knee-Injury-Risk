# AI-driven biomechanical screening for knee-injury risk in jump-landing mechanics

Capstone project. A fully client-side, browser-based screening tool for
drop-vertical-jump landings: pose estimation, landing events, biomechanical
features, a classifier and SHAP explanations, all on the device. Output is
agreement with the Landing Error Scoring System (LESS): a screening flag, not a
statement about injury.

## Quick start

Needs Flutter 3.47.7 (stable) and Chrome. The demo trials need no dataset and no video.

```bash
git clone -c core.symlinks=true https://github.com/sh4n0nteo/AI-Driven-Biomechanical-Screening-Platform-for-Early-Knee-Injury-Risk.git
cd AI-Driven-Biomechanical-Screening-Platform-for-Early-Knee-Injury-Risk/app
flutter pub get
flutter run -d chrome      # New screening → demo trial A
```

Uploading your own clips also needs the pose runtime and pose model, which are downloaded, not
committed: see [Release build](app/README.md#release-build).

Tests:

```bash
flutter test                                      # in app/
cd ../ml && uv sync && uv run pytest -m "not data"  # needs uv; it installs Python 3.11
```

Recorded results: 726 passed, 7 skipped (app); 383 passed, 1 skipped, 14 deselected (Python). The
skipped and deselected tests need the dataset or the pose model.

The final report cites the submitted commit. Later commits on this branch change documentation only.

## Layout

- `app/`: Flutter Web app. Two-view recordings run on the bundled pose and
  scoring models. See `app/README.md` for launch instructions and demo trials.
- `shared/less_rules.json`: every LESS threshold, band and tag, read by both the app and the
  Python pipeline.
- `shared/pipeline_config.json`: pipeline constants (seed, gates, filter, windows), read by the
  Python pipeline; the app migrates to it per `decisions/D-006`.
- `ml/`: offline Python pipeline (pose, features, labels, training, evaluation). Never a
  runtime service. See `ml/README.md`.
- `data/`: README and committed manifests only; the data itself lives outside the repo at
  `$ACLSCREEN_DATA_ROOT` (see `data/README.md`).
- `decisions/`: every deviation from the CP1 proposal, logged before the code changes.
  `COMMIT-MAP.md` there maps older commit numbers to the current ones.
- `logbook/`: weekly log. `RULES.md`: rules for AI-assisted sessions.
