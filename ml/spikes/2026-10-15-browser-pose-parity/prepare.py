"""Browser pose parity (T20 part 1, D-019): job list and lossless browser copies of the clips.

    cd ml && .venv/bin/python spikes/2026-10-15-browser-pose-parity/prepare.py

Browsers can't decode the OpenCap videos (MPEG-4 Part 2 in .avi), so each video Python
extracted (aclscreen.pose.extraction.select_videos: frontal + most-lateral camera per trial)
is copied to lossless VP9 (yuv420p) in MP4, time base 1/60, pts passed through. Every copy is
checked with ffmpeg framemd5: each frame's pts and MD5 must equal the original's, including
the missing pts 1..k. So the browser decodes the same YUV planes OpenCV did.

Also writes one rotation fixture (D-019 d): subject2 DJ1 Cam2 with its pixels turned 90°
counter-clockwise and a 90° clockwise display-rotation tag that undoes it.

Outputs (outside the repo): INTERIM/browser_clips/<subject>_<trial>_<cam>.mp4 and
INTERIM/browser_clips/jobs.json, the job list for app/tool/pose_parity.mjs.
"""

from __future__ import annotations

import json
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pandas as pd

from aclscreen import paths
from aclscreen.pose import extraction as ex

CLIPS = paths.INTERIM / "browser_clips"
OUT = paths.INTERIM / "browser_landmarks"
ROTATED_FROM = "subject2_DJ1_Cam2"
ROTATED = f"{ROTATED_FROM}_rot90"
LOSSLESS = [
    "-map", "0:v", "-c:v", "libvpx-vp9", "-lossless", "1", "-pix_fmt", "yuv420p",
    "-row-mt", "1", "-deadline", "good", "-cpu-used", "4",
    "-fps_mode", "passthrough", "-video_track_timescale", "60",
    # Tags what swscale assumes for untagged video (BT.601, limited range), so the
    # browser's YUV -> RGB uses the same matrix as OpenCV's.
    "-colorspace", "smpte170m", "-color_range", "tv",
]  # fmt: skip


def framemd5(path: Path, *extra: str) -> list[tuple[int, str]]:
    """(pts, md5) of every decoded frame as yuv420p."""
    out = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), *extra, "-map", "0:v", "-pix_fmt", "yuv420p",
         "-f", "framemd5", "-"],
        check=True, capture_output=True, text=True,
    ).stdout  # fmt: skip
    rows = [line.split(",") for line in out.splitlines() if line and not line.startswith("#")]
    return [(int(r[2]), r[5].strip()) for r in rows]


def transcode(src: Path, dst: Path) -> None:
    if not dst.exists():
        tmp = dst.with_suffix(".part.mp4")
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-i", str(src), *LOSSLESS, str(tmp)], check=True
        )
        tmp.rename(dst)
    a, b = framemd5(src), framemd5(dst)
    if a != b:
        raise RuntimeError(f"{dst.name}: not identical to {src.name} ({len(a)} vs {len(b)} frames)")


def rotation_fixture(src: Path, dst: Path) -> None:
    """Pixels turned 90° counter-clockwise, display tag 90° clockwise: displays upright."""
    if dst.exists():
        return
    tmp = dst.with_suffix(".part.mp4")
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-i", str(src), "-vf", "transpose=2", *LOSSLESS, str(tmp)],
        check=True,
    )
    # ffmpeg's display_rotation is counter-clockwise; -90 = 90° clockwise.
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-display_rotation", "-90", "-i", str(tmp), "-c", "copy",
         str(dst)],
        check=True,
    )  # fmt: skip
    tmp.unlink()


def main() -> None:
    sel = ex.select_videos(
        pd.read_csv(paths.MANIFESTS / "opencap_videos.csv"),
        pd.read_csv(paths.MANIFESTS / "opencap_cameras.csv"),
    )
    CLIPS.mkdir(parents=True, exist_ok=True)
    jobs = []
    for v in sel.itertuples():
        vid = f"{v.subject_id}_{v.trial_id}_{v.camera}"
        jobs.append(
            {
                "id": vid,
                "clip": str(CLIPS / f"{vid}.mp4"),
                "src": str(paths.DATA_ROOT / v.video_path),
            }
        )
    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(lambda j: transcode(Path(j["src"]), Path(j["clip"])), jobs))
    print(f"{len(jobs)} clips: pts and per-frame MD5 identical to the originals")

    src = Path(next(j["src"] for j in jobs if j["id"] == ROTATED_FROM))
    rotation_fixture(src, CLIPS / f"{ROTATED}.mp4")
    jobs.append({"id": ROTATED, "clip": str(CLIPS / f"{ROTATED}.mp4"), "src": str(src)})

    (CLIPS / "jobs.json").write_text(
        json.dumps(
            {"out_dir": str(OUT), "jobs": [{"id": j["id"], "clip": j["clip"]} for j in jobs]},
            indent=1,
        )
    )
    print(f"job list: {CLIPS / 'jobs.json'} ({len(jobs)} jobs incl. the rotation fixture)")


if __name__ == "__main__":
    main()
