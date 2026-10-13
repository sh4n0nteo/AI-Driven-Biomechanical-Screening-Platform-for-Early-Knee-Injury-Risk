# aclscreen: offline ML pipeline

Offline tooling for the capstone: DVJ video → MediaPipe pose → biomechanical
features → XGBoost → TreeSHAP. Results are reported as agreement with
LESS-derived labels. This is never a runtime service: the app runs entirely in
the browser. Rules: [`../CLAUDE.md`](../CLAUDE.md).

## Setup

```bash
cd ml
uv sync                        # Python 3.11, exact versions from uv.lock
cp .env.example .env           # then set ACLSCREEN_DATA_ROOT
uv run pytest                  # data-marked tests run only when the data root exists
uv run pytest -m "not data"    # what CI runs
uv run ruff check . && uv run ruff format --check .
```

`ffprobe` (from ffmpeg) is a system dependency for the video inventory:
`brew install ffmpeg` on macOS.

## Layout

| Path | What |
|---|---|
| `src/aclscreen/config.py` | Every constant, loaded from `shared/pipeline_config.json` and `shared/less_rules.json` into frozen dataclasses. Import `PIPELINE` / `LESS`; never hard-code a value |
| `src/aclscreen/paths.py` | `DATA_ROOT`, `RAW`, `INTERIM`, `PROCESSED`, resolved lazily from `$ACLSCREEN_DATA_ROOT`. Data never lives in the repo |
| `src/aclscreen/{data,pose,kinematics,events,labels,features,model,eval}/` | Pipeline stages (empty for now) |
| `tests/` | Synthetic, analytic tests first; `@pytest.mark.data` for tests on real data |
| `spikes/YYYY-MM-DD-name/` | Throwaway investigations, each with a README (question, method, numbers, verdict) |

## Dependencies

As planned, with one swap: `opencv-contrib-python` instead of `opencv-python`.
mediapipe already depends on the contrib build, and both wheels install the same
`cv2/` package, so having both breaks `cv2` depending on which was installed last.
