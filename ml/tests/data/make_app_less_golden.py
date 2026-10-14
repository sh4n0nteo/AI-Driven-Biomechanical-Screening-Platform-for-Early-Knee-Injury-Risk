"""Regenerate ml/tests/data/app_less_golden.json from the REAL Dart scoreLess.

    cd ml && .venv/bin/python tests/data/make_app_less_golden.py

Copies app/ (without build/) to a scratch folder, drops ml/tests/dart/less_golden_test.dart
and the cases into its test/, runs `flutter test`, and records the outputs with the SHA-256
of every file they depend on. app/ itself is never modified.

Cases are hand-made LandingKinematics fields (per leg "L" / "R"; None = missing).
`port_differs` states, by hand, where the Python port must differ from the app (D-014 §2,
§6): one-leg aggregation and the items 9/10 window. Everything else must match exactly.
"""

from __future__ import annotations

import copy
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ML = Path(__file__).resolve().parents[2]
REPO = ML.parent
OUT = ML / "tests" / "data" / "app_less_golden.json"
HARNESS = ML / "tests" / "dart" / "less_golden_test.dart"
DEPENDS = [
    "app/lib/domain/less.dart",
    "app/lib/domain/less_rules.dart",
    "app/lib/domain/features.dart",
    "shared/less_rules.json",
    "ml/tests/dart/less_golden_test.dart",
]


def both(left, right=None):
    return {"L": left, "R": left if right is None else right}


# A soft, aligned, symmetric landing: every item 0 (joint sum 15 + 40 + 75 = 130 + 5).
CLEAN = {
    "ic_time_s": {"L": 1.000, "R": 1.005},
    "kfmax_time_s": both(1.2),
    "knee_flexion_ic": both(40.0),
    "knee_flexion_kfmax": both(115.0),
    "hip_flexion_ic": both(40.0),
    "hip_flexion_kfmax": both(80.0),
    "trunk_flexion_ic": 20.0,
    "trunk_flexion_kfmax": 40.0,
    "foot_angle_ic": both(15.0),
    "knee_medial_offset_ic": both(-0.1),
    "knee_medial_offset_max": both(0.05),
    "trunk_lateral_ic": 2.0,
    "stance_width_ic": 1.0,
    "foot_progression_ic": both(10.0),
    "foot_progression_max": both(10.0),
    "foot_progression_min": both(10.0),
}


def case(**over):
    c = copy.deepcopy(CLEAN)
    c.update(over)
    return c


def prog(ic, lo=None, hi=None):
    """Foot progression with the window equal to the IC value unless given."""
    return {
        "foot_progression_ic": both(ic),
        "foot_progression_min": both(ic if lo is None else lo),
        "foot_progression_max": both(ic if hi is None else hi),
    }


CASES = {
    "clean": case(),
    # Exactly at every threshold.
    "at_thresholds": case(
        knee_flexion_ic=both(30.0),  # 1: not < 30 -> 0
        knee_flexion_kfmax=both(75.0),  # 12: displacement 45, not < 45 -> 0
        hip_flexion_ic=both(30.0),  # 2: <= 30 -> 1
        hip_flexion_kfmax=both(30.0),  # 13: increase 0 <= 0 -> 1
        trunk_flexion_ic=10.0,  # 3: <= 10 -> 1
        trunk_flexion_kfmax=10.0,  # 14: increase 0 -> 1; 16: 0 + 0 + 45 < 90 -> 2
        foot_angle_ic=both(5.0),  # 4: not < 5 -> 0
        knee_medial_offset_ic=both(0.1),  # 5: not > 0.1 -> 0
        knee_medial_offset_max=both(0.1),  # 15: not > 0.1 -> 0
        trunk_lateral_ic=7.0,  # 6: not > 7 -> 0
        stance_width_ic=1.2,  # 7: not > 1.2 -> 0
        ic_time_s={"L": 0.0, "R": 0.02},  # 11: exactly 20 ms (exact in binary), not > 20 -> 0
        **prog(30.0),  # 9: not > 30 -> 0
    ),
    "just_past_thresholds": case(
        knee_flexion_ic=both(29.9),
        knee_flexion_kfmax=both(74.8),  # displacement 44.9 -> 12 = 1
        hip_flexion_ic=both(30.1),  # 2: 0
        hip_flexion_kfmax=both(30.2),  # 13: +0.1 -> 0
        trunk_flexion_ic=10.1,  # 3: 0
        trunk_flexion_kfmax=10.2,  # 14: 0; 16: 0.1 + 0.1 + 44.9 < 90 -> 2
        foot_angle_ic=both(4.9),  # 4: 1
        knee_medial_offset_ic=both(0.11),  # 5: 1
        knee_medial_offset_max=both(0.11),  # 15: 1 -> 17 = 2
        trunk_lateral_ic=7.1,  # 6: 1
        stance_width_ic=1.21,  # 7: 1
        ic_time_s={"L": 1.0, "R": 1.021},  # 11: 21 ms -> 1
        **prog(30.1),  # 9: 1
    ),
    "narrow_toe_in": case(stance_width_ic=0.79, **prog(-30.1)),  # 8, 10 -> 1
    "narrow_at_threshold": case(stance_width_ic=0.8, **prog(-30.0)),  # 8, 10 -> 0
    # Item 16 bands and item 17 branches.
    "joint_average": case(knee_flexion_kfmax=both(85.0)),  # 15 + 40 + 45 = 100 -> 16 = 1, 17 = 1
    "joint_stiff_no_frontal": case(
        knee_flexion_kfmax=both(74.0), trunk_flexion_kfmax=20.0, hip_flexion_kfmax=both(40.0)
    ),  # 0 + 0 + 34 -> 16 = 2; 17 = 1 (stiff, no frontal)
    "joint_stiff_with_lean": case(
        knee_flexion_kfmax=both(74.0),
        trunk_flexion_kfmax=20.0,
        hip_flexion_kfmax=both(40.0),
        trunk_lateral_ic=8.0,
    ),  # 16 = 2 and item 6 -> 17 = 2
    "soft_with_lean": case(trunk_lateral_ic=8.0),  # 16 = 0, item 6 -> 17 = 1
    # Item 11: patterns differ (toe-first vs flat), timing fine.
    "contact_pattern_differs": case(foot_angle_ic={"L": 10.0, "R": 2.0}),  # 4 = 1, 11 = 1
    # Item 17 with unknown inputs.
    "frontal_unknown_17_missing": case(
        knee_medial_offset_ic=both(None), knee_medial_offset_max=both(None)
    ),  # 5, 15 MISSING -> 17 could be 0 or 2 -> MISSING
    "joint_unknown_large_motion": case(
        trunk_flexion_kfmax=None, knee_medial_offset_max=both(0.3)
    ),  # 14, 16 MISSING; 15 flagged -> 17 = 2 whatever 16 is
    # Single view (D-013): no sagittal at IC; Dart sees the features absent.
    "no_sagittal_at_ic": case(
        knee_flexion_ic=both(None),
        hip_flexion_ic=both(None),
        trunk_flexion_ic=None,
        foot_angle_ic=both(None),
    ),
    "no_ic_times": case(ic_time_s=both(None)),  # 11 MISSING
    # ---- documented divergences (port_differs) ----
    # D-014 §2: app item 1 reads its basis from the LEFT knee only.
    "left_knee_missing": case(knee_flexion_ic={"L": None, "R": 25.0}),
    # D-014 §2: near leg only (two_view, right near): app needs both legs for 2, 4, 5, 12,
    # 13, 15, 16.
    "near_leg_right_only": case(
        knee_flexion_ic={"L": None, "R": 25.0},
        knee_flexion_kfmax={"L": None, "R": 60.0},
        hip_flexion_ic={"L": None, "R": 40.0},
        hip_flexion_kfmax={"L": None, "R": 80.0},
        foot_angle_ic={"L": None, "R": 2.0},
    ),
    # D-014 §6: progression within limits at IC, beyond 30° later in the window.
    "toe_out_after_ic": case(**prog(10.0, lo=-31.0, hi=35.0)),
}

PORT_DIFFERS = {
    # 1: 25 < 30; 12: right leg 115 - 25 = 90 -> 0; 16: 15 + 40 + 90 -> 0; 17 -> 0. The app
    # also needs both legs for its displacement mean, so 12, 16 (and 17) are MISSING there.
    "left_knee_missing": {"1": 1, "12": 0, "16": 0, "17": 0},
    # 1: 25 < 30; 2: mean 40 -> 0; 4: 2 < 5 -> 1; 12: 35 < 45 -> 1; 13: +40 -> 0;
    # 16: 20 + 40 + 35 = 95 -> 1; 17: 16 = 1 -> 1. Item 11's pattern needs both feet (as app).
    "near_leg_right_only": {"1": 1, "2": 0, "4": 1, "12": 1, "13": 0, "16": 1, "17": 1},
    "toe_out_after_ic": {"9": 1, "10": 1, "17": 1},
}


def sha(rel: str) -> str:
    return hashlib.sha256((REPO / rel).read_bytes()).hexdigest()


def main() -> None:
    tmp = Path(os.environ.get("CLAUDE_JOB_DIR", tempfile.gettempdir())) / "less_golden_app"
    shutil.rmtree(tmp, ignore_errors=True)
    shutil.copytree(REPO / "app", tmp, ignore=shutil.ignore_patterns("build", ".dart_tool"))
    shutil.copy(HARNESS, tmp / "test" / HARNESS.name)
    (tmp / "test" / "less_golden_cases.json").write_text(json.dumps(CASES))
    subprocess.run(["flutter", "test", f"test/{HARNESS.name}"], cwd=tmp, check=True)
    dart = json.loads((tmp / "test" / "less_golden_out.json").read_text())
    version = subprocess.run(["flutter", "--version"], capture_output=True, text=True).stdout
    golden = {
        "$comment": "Golden vectors for aclscreen.labels.less_rules: inputs hand-made "
        "LandingKinematics fields, outputs from the REAL Dart scoreLess (scratch copy of app/, "
        "flutter test, harness ml/tests/dart/less_golden_test.dart). Regenerate with "
        "ml/tests/data/make_app_less_golden.py if any file in 'sha256' changes.",
        "flutter": version.splitlines()[0],
        "sha256": {p: sha(p) for p in DEPENDS},
        "cases": {n: {"input": CASES[n], "dart_output": dart[n]} for n in CASES},
        "port_differs": PORT_DIFFERS,
    }
    OUT.write_text(json.dumps(golden, indent=1) + "\n")
    print(f"{len(CASES)} cases -> {OUT}")


if __name__ == "__main__":
    main()
