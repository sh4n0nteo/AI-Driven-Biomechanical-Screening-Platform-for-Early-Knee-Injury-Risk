# Data

**Nothing in this folder is data.** Raw and derived data live outside the repo,
in the folder named by `ACLSCREEN_DATA_ROOT`. Only this README and the small CSV
manifests in `manifests/` are committed. The manifests are thesis evidence:
counts, exclusions and attrition are reported results.

## Where the data lives

```
$ACLSCREEN_DATA_ROOT/
  raw/
    opencap/LabValidation_withVideos/   OpenCap lab-validation dataset
    limroongreungrat/                   see below
  interim/                              intermediate outputs (pose, filtered kinematics)
  processed/                            features, labels, model inputs
```

The path may contain spaces. Code only ever handles it as a `pathlib.Path` from `aclscreen.paths`. In a
shell, quote it.

### Setting the environment variable

```bash
cd ml
cp .env.example .env
# edit .env:
# ACLSCREEN_DATA_ROOT=/absolute/path/to/data
```

`ml/.env` is gitignored. An exported `ACLSCREEN_DATA_ROOT` takes precedence over the file.

Why outside the repo: about 42 GB would be indexed by every search tool and
editor, and one careless `git add` would commit participant video. Nothing is
symlinked into the repo either.

## Sources

| Dataset | Citation | Access / licence |
|---|---|---|
| OpenCap LabValidation (`LabValidation_withVideos`) | Uhlrich SD, Falisse A, Kidziński Ł, et al. (2023). OpenCap: Human movement dynamics from smartphone videos. *PLoS Comput Biol* 19(10): e1011462 | [SimTK, OpenCap project](https://simtk.org/projects/opencap). Copyright (c) 2022 Stanford University, [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0) (read from the project page 2026-12-22). `manifests/` and the CSVs in `ml/spikes/` are derived from it |
| Limroongreungrat | Limroongreungrat W, Mawhinney C, Kongthongsung S, Pitaksathienkul C (2022). Landing Error Scoring System: Data from youth volleyball players. *Data in Brief* 41: 107916 | Mendeley Data, [doi:10.17632/vff594767s.1](https://doi.org/10.17632/vff594767s.1), CC BY 4.0 |

Public data only (CLAUDE.md non-negotiable 3). One OpenCap participant (subject 6)
chose not to share video; that is logged in `manifests/exclusions.csv`, not worked around.

## Manifests

| File | Grain | Written by |
|---|---|---|
| `manifests/exclusions.csv` | one excluded subject / trial / camera / frame range | every pipeline stage (`subject,trial,camera,stage,reason_code,detail`) |
| `manifests/opencap_trials.csv` | subject × drop-jump trial | P1 inventory (`ml/spikes/2026-10-14-opencap-inventory/run.py`) |
| `manifests/opencap_videos.csv` | subject × trial × camera | P1 inventory (`ml/spikes/2026-10-14-opencap-inventory/run.py`) |
| `manifests/opencap_cameras.csv` | subject × camera viewing angle | P1 inventory (`ml/spikes/2026-10-14-opencap-inventory/run.py`) |
| `manifests/opencap_contacts.csv` | subject × trial: force-plate IC per foot, plate mapping, sync. Per foot (`_R`/`_L`, ms, + = later than the plate): `video_contact_lag` = video-keypoint contact − force-plate IC; `marker_control_lag` = same detector on mocap markers − force-plate IC (the detector's floor); `sync_residual` = video − control; `sync_ok` = \|`sync_residual`\| ≤ 16.7 ms (one 60 fps frame) for both feet | P1 inventory (`ml/spikes/2026-10-14-opencap-inventory/run.py`) |
