"""OpenCap inventory: analytic geometry and safety tests first, then manifest checks on data."""

import io
import os
import pickle

import numpy as np
import pandas as pd
import pytest

from aclscreen import paths
from aclscreen.config import PIPELINE
from aclscreen.data import opencap as oc
from aclscreen.errors import DegenerateGeometryError

# ---------------------------------------------------------------- synthetic geometry


def camera(R=None, t=(0.0, 0.0, 0.0)) -> oc.Camera:
    K = np.array([[900.0, 0, 366.0], [0, 900.0, 639.0], [0, 0, 1]])
    return oc.Camera(
        K, np.zeros(5), np.eye(3) if R is None else R, np.asarray(t, float), (1280, 720)
    )


def test_point_on_optical_axis_projects_to_principal_point():
    # Camera rotated 90 deg about board Y and shifted: a point straight ahead of it,
    # at any depth, must land on (cx, cy).
    a = np.radians(90)
    R = np.array([[np.cos(a), 0, -np.sin(a)], [0, 1, 0], [np.sin(a), 0, np.cos(a)]])
    cam = camera(R, t=(100.0, -50.0, 200.0))
    centre = cam.centre_board()
    ahead = centre + 3000.0 * R[2]  # camera z axis expressed in the board frame
    uv = oc.project(ahead[None], cam)[0]
    np.testing.assert_allclose(uv, [366.0, 639.0], atol=1e-6)


def test_trc_board_round_trip_and_vertical_maps_to_image_down():
    p = np.array([-0.97, 0.39, -0.26])
    x = np.array([[100.0, 900.0, -400.0]])
    np.testing.assert_allclose(oc.board_to_trc(oc.trc_to_board(x, p), p), x)
    # trc +Y (up) must become board -Y, i.e. up in an upright camera's image (y down).
    up = oc.trc_to_board(np.array([[0.0, 1.0, 0.0]]), np.zeros(3)) - oc.trc_to_board(
        np.zeros((1, 3)), np.zeros(3)
    )
    np.testing.assert_allclose(up[0], [0.0, -1.0, 0.0])


@pytest.mark.parametrize(
    ("camera_xyz", "angle", "side"),
    [
        ((3000, 0, 0), 0.0, None),  # straight ahead
        ((0, 0, 3000), 90.0, "right"),  # +Z is the right when facing +X with Y up
        ((0, 0, -3000), 90.0, "left"),
        ((-3000, 0, 0), 180.0, None),  # behind
        ((3000, 500, 3000), 45.0, "right"),  # height is ignored
    ],
)
def test_viewing_angle_analytic(camera_xyz, angle, side):
    got, got_side = oc.viewing_angle(np.array([1.0, 0, 0]), np.zeros(3), np.array(camera_xyz))
    assert got == pytest.approx(angle, abs=1e-9)
    if side is not None:
        assert got_side == side


def test_viewing_angle_degenerate_raises():
    with pytest.raises(DegenerateGeometryError):
        oc.viewing_angle(np.array([0.0, 1.0, 0.0]), np.zeros(3), np.array([1.0, 0, 0]))
    with pytest.raises(DegenerateGeometryError):
        oc.viewing_angle(np.array([1.0, 0, 0]), np.zeros(3), np.array([0.0, 2000.0, 0.0]))


def test_classify_view_uses_config_bounds():
    lo, hi = PIPELINE.view_frontal_max_deg, PIPELINE.view_sagittal_min_deg
    assert oc.classify_view(lo - 1) == "frontal"
    assert oc.classify_view((lo + hi) / 2) == "oblique"
    assert oc.classify_view(hi + 1) == "sagittal"
    assert oc.classify_view(180 - (lo - 1)) == "frontal"  # rear camera folds onto 0..90


# ---------------------------------------------------------------- force / contact


def test_force_ic_first_sample_above_threshold():
    t = np.arange(100) * 0.0005
    fy = np.zeros(100)
    fy[40:] = PIPELINE.force_contact_threshold_n + 1
    fy[30] = PIPELINE.force_contact_threshold_n  # equal is not above
    assert oc.force_ic(t, fy) == pytest.approx(t[40])
    assert oc.force_ic(t, np.zeros(100)) is None


def test_velocity_contact_on_synthetic_drop():
    # Smooth descent that comes to rest at t = 1.0 s (velocity zero there, not before).
    t = np.arange(0, 2.0, 0.01)
    y = np.where(t < 1.0, 60 + 300 * (1.0 - t) ** 2, 60.0)
    got = oc.velocity_contact(t, y, t_end=2.0)
    # The 12 Hz low-pass smears the kink; within a few samples of the true rest time.
    assert got == pytest.approx(1.0, abs=0.03)


def test_velocity_contact_is_none_when_the_foot_never_descends():
    # Rising only: no downward velocity, so no contact. Index j - 1 must not wrap to the end.
    t = np.arange(0, 1.0, 0.01)
    assert oc.velocity_contact(t, 60 + 100 * t, t_end=1.0) is None


# ---------------------------------------------------------------- video frame indices


def test_missing_leading_frames_counts_the_leading_gap():
    assert oc.missing_leading_frames(np.arange(10), 10) == 0
    assert oc.missing_leading_frames(np.array([0, 5, 6, 7, 8, 9]), 10) == 4


@pytest.mark.parametrize(
    "frames",
    [
        np.arange(1, 10),  # frame 0 missing
        np.array([0, 1, 2, 4, 5, 6, 7, 8, 9]),  # gap not at the start
        np.arange(9),  # last frame missing
        np.array([0, 3, 3, 4, 5, 6, 7, 8, 9]),  # duplicate
    ],
)
def test_missing_leading_frames_rejects_other_patterns(frames):
    with pytest.raises(ValueError):
        oc.missing_leading_frames(frames, 10)


# ---------------------------------------------------------------- pickle safety


class _Evil:
    def __reduce__(self):
        return (os.system, ("echo pwned",))


def test_unpickler_rejects_os_system():
    payload = pickle.dumps({"rotation": _Evil()})
    with pytest.raises(pickle.UnpicklingError, match="system"):
        oc.SafeUnpickler(io.BytesIO(payload)).load()


# ---------------------------------------------------------------- data (manifests)

MANIFEST_KEYS = {
    "opencap_trials.csv": ["subject_id", "trial_id"],
    "opencap_videos.csv": ["subject_id", "trial_id", "camera"],
    "opencap_cameras.csv": ["subject", "camera"],
    "opencap_contacts.csv": ["subject", "trial"],
}


@pytest.mark.data
@pytest.mark.parametrize(("name", "keys"), MANIFEST_KEYS.items())
def test_manifest_keys_unique(name, keys):
    df = pd.read_csv(paths.MANIFESTS / name)
    assert len(df) > 0
    assert not df.duplicated(keys).any()


@pytest.mark.data
def test_every_referenced_file_exists():
    root = paths.data_root()
    trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv")
    videos = pd.read_csv(paths.MANIFESTS / "opencap_videos.csv")
    refs = [*trials.trc_path, *trials.ik_path, *trials.forces_path, *videos.video_path]
    missing = [r for r in refs if not (root / r).is_file()]
    assert not missing, missing[:5]


@pytest.mark.data
def test_subject6_excluded_but_kept():
    excl = pd.read_csv(paths.MANIFESTS / "exclusions.csv", dtype=str).fillna("")
    row = excl[(excl.subject == "subject6") & (excl.reason_code == "NO_VIDEO_PUBLIC")]
    assert len(row) == 1
    trials = pd.read_csv(paths.MANIFESTS / "opencap_trials.csv")
    s6 = trials[trials.subject_id == "subject6"]
    assert len(s6) > 0 and not s6.has_video.any()
    videos = pd.read_csv(paths.MANIFESTS / "opencap_videos.csv")
    assert "subject6" not in set(videos.subject_id)


@pytest.mark.data
def test_missing_leading_frames_matches_the_files():
    videos = pd.read_csv(paths.MANIFESTS / "opencap_videos.csv").sample(
        10, random_state=PIPELINE.global_seed
    )
    for v in videos.itertuples():
        frames = oc.packet_frame_indices(paths.data_root() / v.video_path, v.fps)
        assert oc.missing_leading_frames(frames, v.n_frames) == v.missing_leading_frames


@pytest.mark.data
def test_every_camera_pickle_loads_safely():
    pickles = list(oc.opencap_root().glob("subject*/VideoData/Session0/Cam*/*.pickle"))
    assert len(pickles) == 45
    for p in pickles:
        cam = oc.load_camera(p)
        assert cam.image_hw == (1280, 720)
        assert cam.R[1, 1] > 0  # board not upside down (project_trc relies on it)
