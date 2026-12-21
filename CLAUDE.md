# ACL-Screen: rules for Claude Code

BSc Computer Science capstone (Sunway University). Spec of record = CP1 proposal
(Aug 2026) + decisions/. Any deviation from the spec needs a decisions/ file BEFORE the
code changes. If a request would break a rule below, stop and say so.

## Repo map
- app/      Flutter Web app; one pipeline, demos replay synthetic landmarks (D-039). Swap point:
            app/lib/app/providers.dart. Pure-Dart domain logic in app/lib/domain/.
- shared/   less_rules.json and pipeline_config.json: the ONLY home for thresholds and
            constants, read by both app/ and ml/.
            capture_sync.json: the app-only two-view sync constants (D-023) and
            POSE_TARGET_FPS (D-034).
            Also the shipped model artefact model_v1c_d.json (+ .sha256), D-022, D-026.
- ml/       Offline Python tooling: pose extraction, labels, training, evaluation.
            Never a runtime service.
- decisions/, logbook/, data/manifests/  (committed). Raw and derived data live outside
            the repo at $ACLSCREEN_DATA_ROOT.

## Non-negotiables
1. Deployment is fully client-side: no backend, nothing leaves the browser.
2. Output = agreement with mocap-rule LESS (D-015). Never write "predict(s) injury",
   "diagnose", "will get injured", or claim agreement with rater-scored LESS, in code,
   comments, UI strings, plots or reports. Use "flag", "risk-flagging", "agreement with
   mocap-rule LESS".
3. Public data only. Never write code that records, uploads or persists participant
   video.
4. The rule-based LESS baseline and its evaluation code are built and frozen before any
   XGBoost code exists.
5. Splits are by subject, never by trial. Every split function takes a `groups` argument
   and asserts that no subject appears in two partitions.
6. Classifier results are exported only as mean ± SD over repeated resamplings.
7. Pipeline = pose → features → classifier → SHAP. No end-to-end video→label models.
8. Bad results get reported, not fixed. Never tune rules, thresholds or hyperparameters
   on evaluation folds.
9. Labels (reference source: mocap) and classifier inputs (BlazePose) are never computed
   from the same kinematics (decisions/D-001).
10. Don't modify app/ unless the session is explicitly about the app. Its tests must
    stay green.

## Engineering rules
- Constants come only from shared/*.json via aclscreen/config.py (Python) or the app's
  loaders (Dart). Never hard-code a threshold.
- Never copy data into the repo. Paths come from aclscreen/paths.py.
- UI testing (browser checks, screenshots, upload flows) uses generated test-pattern clips
  only, e.g. `ffmpeg -f lavfi -i testsrc2=size=720x1280:rate=60:duration=3 -c:v libx264
  -pix_fmt yuv420p pattern.mp4`, made in a temp folder outside the repo. Never participant
  or dataset clips, public OpenCap ones included, and never copy one anywhere for testing.
- Every excluded subject/trial/frame is logged with a reason code to
  data/manifests/exclusions.csv. Attrition is a reported result.
- Degenerate geometry raises DegenerateGeometryError, never returns NaN.
- Laterality = participant's anatomical left/right, documented per module. Mirroring
  swaps L/R.
- Image y increases downward; document every sign flip. Angles in degrees at module
  boundaries.
- Deterministic: seed everything from GLOBAL_SEED.
- Tests: analytic ground truth first (synthetic inputs with known answers), then data.
- Spikes go in ml/spikes/YYYY-MM-DD-name/README.md (question, method, numbers,
  verdict). Anything reused moves into src/ with tests.
- Before implementing, state the plan and why it beats the obvious alternative. The
  owner is learning; explain decisions briefly in the final summary.
- No new dependency without saying why.
