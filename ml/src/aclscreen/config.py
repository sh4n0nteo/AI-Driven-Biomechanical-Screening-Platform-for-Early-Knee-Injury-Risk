"""Pipeline and LESS constants, loaded from shared/*.json. Nothing else defines them.

shared/pipeline_config.json and shared/less_rules.json are the only home for
thresholds and constants; the Flutter app reads the same files. This module
parses them into frozen dataclasses so a typo fails at import, not mid-run:

    from aclscreen.config import PIPELINE, LESS
    PIPELINE.visibility_gate        # 0.5
    LESS.cutoff                     # 5

Derived values (Butterworth design order, correction factor and the
sample-rate-aware design cutoff) are computed here once so no module re-derives
them differently.
"""

from __future__ import annotations

import json
import math
from collections.abc import Mapping
from dataclasses import dataclass, field
from pathlib import Path
from types import MappingProxyType
from typing import Any

from aclscreen.paths import REPO_ROOT

SHARED_DIR = REPO_ROOT / "shared"
PIPELINE_CONFIG_PATH = SHARED_DIR / "pipeline_config.json"
LESS_RULES_PATH = SHARED_DIR / "less_rules.json"

SOURCES = frozenset({"published", "cp1-proposal", "operational"})

# A zero-lag filter (scipy.signal.filtfilt) runs the same filter forward and
# backward: two passes by definition, not a tunable.
FILTFILT_PASSES = 2
# Edge extensions scipy.signal.filtfilt supports (None = no padding is not allowed).
FILTFILT_PADTYPES = frozenset({"odd", "even", "constant"})

# JSON constant name -> (dataclass field, expected Python type).
_PIPELINE_FIELDS: dict[str, tuple[str, type]] = {
    "GLOBAL_SEED": ("global_seed", int),
    "TARGET_SHORT_EDGE_PX": ("target_short_edge_px", int),
    "VISIBILITY_GATE": ("visibility_gate", float),
    "MAX_GAP_FRAMES": ("max_gap_frames", int),
    "BUTTERWORTH_EFFECTIVE_ORDER": ("butterworth_effective_order", int),
    "BUTTERWORTH_CUTOFF_HZ": ("butterworth_cutoff_hz", float),
    "BUTTERWORTH_PADTYPE": ("butterworth_padtype", str),
    "KFMAX_WINDOW_MS": ("kfmax_window_ms", int),
    "RESAMPLE_POINTS": ("resample_points", int),
    "REQUIRED_LANDMARKS": ("required_landmarks", tuple),
    "VIEW_FRONTAL_MAX_DEG": ("view_frontal_max_deg", float),
    "VIEW_SAGITTAL_MIN_DEG": ("view_sagittal_min_deg", float),
    "FORCE_CONTACT_THRESHOLD_N": ("force_contact_threshold_n", float),
    "GATE_LANDMARKS_FRONTAL": ("gate_landmarks_frontal", tuple),
    "GATE_LANDMARKS_LATERAL_LEFT_NEAR": ("gate_landmarks_lateral_left_near", tuple),
    "GATE_LANDMARKS_LATERAL_RIGHT_NEAR": ("gate_landmarks_lateral_right_near", tuple),
    "IC_VELOCITY_HOLD_FRAMES": ("ic_velocity_hold_frames", int),
    "IC_REFINE_HALF_WINDOW_FRAMES": ("ic_refine_half_window_frames", int),
    "IC_DESCENT_MIDPOINT_FRACTION": ("ic_descent_midpoint_fraction", float),
    "MIN_DESCENT_DROP_LEG_FRACTION": ("min_descent_drop_leg_fraction", float),
    "APP_GROUND_TOLERANCE_FRACTION": ("app_ground_tolerance_fraction", float),
    "APP_MIN_DROP_HEIGHT_FRACTION": ("app_min_drop_height_fraction", float),
    "CLOCK_OFFSET_MAX_LAG_FRAMES": ("clock_offset_max_lag_frames", int),
    "CLOCK_OFFSET_MIN_OVERLAP_FRAMES": ("clock_offset_min_overlap_frames", int),
    "CLOCK_OFFSET_RESOLVED_IQR_FRAMES": ("clock_offset_resolved_iqr_frames", float),
    "CLOCK_OFFSET_UNRESOLVED_IQR_FRAMES": ("clock_offset_unresolved_iqr_frames", float),
    "STRIKE_INDEX_REARFOOT_MAX": ("strike_index_rearfoot_max", float),
}


class ConfigError(ValueError):
    """A shared/*.json file is malformed or inconsistent."""


@dataclass(frozen=True)
class PipelineConfig:
    version: str
    global_seed: int
    target_short_edge_px: int
    visibility_gate: float
    max_gap_frames: int
    butterworth_effective_order: int
    butterworth_cutoff_hz: float
    butterworth_padtype: str
    kfmax_window_ms: int
    resample_points: int
    required_landmarks: tuple[int, ...]
    view_frontal_max_deg: float
    view_sagittal_min_deg: float
    force_contact_threshold_n: float
    gate_landmarks_frontal: tuple[int, ...]
    gate_landmarks_lateral_left_near: tuple[int, ...]
    gate_landmarks_lateral_right_near: tuple[int, ...]
    ic_velocity_hold_frames: int
    ic_refine_half_window_frames: int
    ic_descent_midpoint_fraction: float
    min_descent_drop_leg_fraction: float
    app_ground_tolerance_fraction: float
    app_min_drop_height_fraction: float
    clock_offset_max_lag_frames: int
    clock_offset_min_overlap_frames: int
    clock_offset_resolved_iqr_frames: float
    clock_offset_unresolved_iqr_frames: float
    strike_index_rearfoot_max: float
    # JSON name -> source tag ("published" | "cp1-proposal" | "operational").
    sources: Mapping[str, str] = field(compare=False, hash=False, repr=False)

    @property
    def butterworth_design_order(self) -> int:
        """Order of each pass: the effective order is split across the filtfilt passes."""
        return self.butterworth_effective_order // FILTFILT_PASSES

    @property
    def butterworth_padlen(self) -> int:
        """Samples of padding added at EACH end before filtfilt: 3 * (per-pass order + 1).

        A Butterworth low-pass of order N has N + 1 coefficients in both b and a,
        so this is 3 * max(len(a), len(b)), scipy's default (not MATLAB's
        3 * (nfilt - 1)). Passed explicitly so a scipy default change cannot
        silently change the output, and so the Dart port copies a stated rule.
        """
        return 3 * (self.butterworth_design_order + 1)

    @property
    def butterworth_correction_factor(self) -> float:
        """Winter (2009) correction factor, ~0.802 for two passes of a 2nd-order filter.

        C = (2^(1/passes) - 1)^(1 / (2 * per-pass order)).

        Each pass has |H|^2 = 1 / (1 + (f/fd)^(2N)). After `passes` passes the
        power gain is 1/2 where (f/fd)^(2N) = 2^(1/passes) - 1, so the effective
        cutoff is C * fd.
        """
        n = self.butterworth_design_order
        return (2 ** (1 / FILTFILT_PASSES) - 1) ** (1 / (2 * n))

    def butterworth_design_cutoff_hz_at(self, fs_hz: float) -> float:
        """Per-pass design cutoff that puts the dual-pass -3 dB point exactly at the
        effective cutoff for a digital filter sampled at fs_hz.

        scipy.signal.butter pre-warps, so its response is
        |H|^2 = 1 / (1 + (tan(pi f / fs) / tan(pi fd / fs))^(2N)). Solving the
        dual-pass -3 dB condition at f = cutoff gives
        fd = fs / pi * atan(tan(pi * cutoff / fs) / C).

        This is the only design cutoff the pipeline exposes. Winter's analogue form
        (cutoff / C, ~14.96 Hz) ignores the warping and puts the -3 dB point above
        the effective cutoff at video frame rates: at 60 fps the right value is
        ~14.05 Hz. The two agree only far below Nyquist.
        """
        if fs_hz <= 2 * self.butterworth_cutoff_hz:
            raise ValueError(
                f"fs = {fs_hz} Hz cannot carry a {self.butterworth_cutoff_hz} Hz cutoff "
                "(must be below Nyquist)."
            )
        warped = math.tan(math.pi * self.butterworth_cutoff_hz / fs_hz)
        return fs_hz / math.pi * math.atan(warped / self.butterworth_correction_factor)

    def source(self, name: str) -> str:
        """Source tag of a constant, by its JSON name (e.g. "VISIBILITY_GATE")."""
        return self.sources[name]

    def gate_landmarks(self, role: str, near_side: str | None = None) -> tuple[int, ...]:
        """Per-view gate landmark set (decisions/D-009), the primary gate from P3.

        role "frontal" or "lateral"; near_side "left" | "right" is the participant's side
        facing the lateral camera (opencap_cameras.csv `side`). role "spec" returns the
        original single set (REQUIRED_LANDMARKS), reported alongside.
        """
        if role == "spec":
            return self.required_landmarks
        if role == "frontal":
            return self.gate_landmarks_frontal
        if role == "lateral" and near_side == "left":
            return self.gate_landmarks_lateral_left_near
        if role == "lateral" and near_side == "right":
            return self.gate_landmarks_lateral_right_near
        raise ValueError(f"No gate landmark set for role={role!r}, near_side={near_side!r}")


@dataclass(frozen=True)
class LessThreshold:
    value: float
    source: str  # "published" | "provisional", as less_rules.json states it
    citation: str | None


@dataclass(frozen=True)
class LessItemSpec:
    number: int
    key: str
    tag: str  # "published" | "provisional" | "operationalised"
    basis: str
    max_points: int
    thresholds: Mapping[str, LessThreshold]
    rule: Mapping[str, Any] | None  # item 17 only


@dataclass(frozen=True)
class LessConfig:
    version: str
    cutoff: int
    sensitivity_cutoffs: tuple[int, ...]
    item_count: int
    max_score: int
    items: Mapping[int, LessItemSpec] = field(default_factory=dict, compare=False, repr=False)

    def is_flagged(self, score: int) -> bool:
        """The one comparison for the LESS flag: score >= cutoff (Padua et al., 2015)."""
        return score >= self.cutoff

    def threshold(self, item: int, key: str) -> float:
        """Threshold `key` of LESS item `item` (numbering = less_rules.json)."""
        return self.items[item].thresholds[key].value


def _read_json(path: Path) -> dict[str, Any]:
    try:
        with path.open(encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError as e:
        raise ConfigError(f"Missing shared config file: {path}") from e


def _coerce(name: str, value: Any, expected: type) -> Any:
    if expected is str:
        if not isinstance(value, str):
            raise ConfigError(f"{name}: expected a string, got {value!r}")
        return value
    if expected is tuple:
        if not isinstance(value, list) or not all(isinstance(v, int) for v in value):
            raise ConfigError(f"{name}: expected a list of integers, got {value!r}")
        return tuple(value)
    if expected is int:
        # bool is an int subclass; reject it explicitly.
        if isinstance(value, bool) or not isinstance(value, int):
            raise ConfigError(f"{name}: expected an integer, got {value!r}")
        return value
    if isinstance(value, bool) or not isinstance(value, int | float):
        raise ConfigError(f"{name}: expected a number, got {value!r}")
    return float(value)


def load_pipeline_config(path: Path = PIPELINE_CONFIG_PATH) -> PipelineConfig:
    data = _read_json(path)
    constants = data.get("constants")
    if not isinstance(constants, dict):
        raise ConfigError(f"{path}: missing 'constants' object")

    unknown = constants.keys() - _PIPELINE_FIELDS.keys()
    missing = _PIPELINE_FIELDS.keys() - constants.keys()
    if unknown:
        raise ConfigError(f"{path}: unknown constants {sorted(unknown)} (add them to config.py)")
    if missing:
        raise ConfigError(f"{path}: missing constants {sorted(missing)}")

    values: dict[str, Any] = {}
    sources: dict[str, str] = {}
    for name, (attr, expected) in _PIPELINE_FIELDS.items():
        entry = constants[name]
        if "value" not in entry:
            raise ConfigError(f"{name}: no 'value'")
        src = entry.get("source")
        if src not in SOURCES:
            raise ConfigError(f"{name}: 'source' must be one of {sorted(SOURCES)}, got {src!r}")
        if src == "published" and not entry.get("citation"):
            raise ConfigError(f"{name}: a published value needs a 'citation'")
        values[attr] = _coerce(name, entry["value"], expected)
        sources[name] = src

    cfg = PipelineConfig(
        version=str(data.get("version", "")),
        sources=MappingProxyType(sources),
        **values,
    )
    if cfg.butterworth_effective_order % FILTFILT_PASSES:
        raise ConfigError("BUTTERWORTH_EFFECTIVE_ORDER must be even (split across filtfilt passes)")
    if cfg.butterworth_padtype not in FILTFILT_PADTYPES:
        raise ConfigError(f"BUTTERWORTH_PADTYPE must be one of {sorted(FILTFILT_PADTYPES)}")
    if not cfg.view_frontal_max_deg < cfg.view_sagittal_min_deg:
        raise ConfigError("VIEW_FRONTAL_MAX_DEG must be below VIEW_SAGITTAL_MIN_DEG")
    for name in ("IC_DESCENT_MIDPOINT_FRACTION", "APP_GROUND_TOLERANCE_FRACTION",
                 "APP_MIN_DROP_HEIGHT_FRACTION"):  # fmt: skip
        if not 0 < values[_PIPELINE_FIELDS[name][0]] < 1:
            raise ConfigError(f"{name} must be a fraction in (0, 1)")
    for name in ("IC_VELOCITY_HOLD_FRAMES", "IC_REFINE_HALF_WINDOW_FRAMES"):
        if values[_PIPELINE_FIELDS[name][0]] < 1:
            raise ConfigError(f"{name} must be >= 1 frame")
    if not 0 < cfg.clock_offset_resolved_iqr_frames <= cfg.clock_offset_unresolved_iqr_frames:
        raise ConfigError(
            "CLOCK_OFFSET_RESOLVED_IQR_FRAMES must be > 0 and <= CLOCK_OFFSET_UNRESOLVED_IQR_FRAMES"
        )
    return cfg


def load_less_config(path: Path = LESS_RULES_PATH) -> LessConfig:
    data = _read_json(path)
    cutoff = data["cutoff"]
    if cutoff.get("comparison") != ">=":
        raise ConfigError("LESS cut-off comparison must be '>=' (Padua et al., 2015)")
    items = data["items"]
    specs = {}
    for i in items:
        n = _coerce("items.number", i["number"], int)
        specs[n] = LessItemSpec(
            number=n,
            key=_coerce(f"item {n} key", i["key"], str),
            tag=_coerce(f"item {n} tag", i["tag"], str),
            basis=_coerce(f"item {n} basis", i["basis"], str),
            max_points=_coerce(f"item {n} maxPoints", i["maxPoints"], int),
            thresholds=MappingProxyType(
                {
                    k: LessThreshold(
                        _coerce(f"item {n} {k}", t["value"], float), t["source"], t.get("citation")
                    )
                    for k, t in i["thresholds"].items()
                }
            ),
            rule=MappingProxyType(i["rule"]) if "rule" in i else None,
        )
    if sorted(specs) != list(range(1, len(items) + 1)):
        raise ConfigError("less_rules.json items must be numbered 1..n")
    return LessConfig(
        version=str(data["version"]),
        cutoff=_coerce("cutoff", cutoff["value"], int),
        sensitivity_cutoffs=tuple(_coerce("sensitivityCutoffs", data["sensitivityCutoffs"], tuple)),
        item_count=len(items),
        max_score=sum(int(i["maxPoints"]) for i in items),
        items=MappingProxyType(specs),
    )


PIPELINE: PipelineConfig = load_pipeline_config()
LESS: LessConfig = load_less_config()
