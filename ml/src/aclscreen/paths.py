"""Where the data lives. Every module gets data paths from here, never from a literal.

Raw and derived data live OUTSIDE the repo, under the folder named by the
ACLSCREEN_DATA_ROOT environment variable (set in ml/.env, which is gitignored;
see ml/.env.example). The real path contains spaces, so it is only ever handled
as a Path object, never pasted into a shell string.

DATA_ROOT, RAW, INTERIM and PROCESSED are resolved on first access, not at
import time: CI has no data, and an import-time check would make every
`import aclscreen...` fail there. Accessing any of them without a valid data
root raises DataRootError with instructions.
"""

from __future__ import annotations

import os
from pathlib import Path

from dotenv import load_dotenv

ENV_VAR = "ACLSCREEN_DATA_ROOT"

# ml/src/aclscreen/paths.py -> ml/
ML_DIR = Path(__file__).resolve().parents[2]
REPO_ROOT = ML_DIR.parent
ENV_FILE = ML_DIR / ".env"
MANIFESTS = REPO_ROOT / "data" / "manifests"


class DataRootError(RuntimeError):
    """ACLSCREEN_DATA_ROOT is unset or does not point at an existing folder."""


def data_root() -> Path:
    """Return the data root, loading ml/.env first. Raises DataRootError if unusable."""
    # A real environment variable wins over ml/.env (override=False), so CI and
    # one-off runs can point elsewhere without editing the file.
    load_dotenv(ENV_FILE, override=False)
    raw = os.environ.get(ENV_VAR, "").strip()
    if not raw:
        raise DataRootError(
            f"{ENV_VAR} is not set. Copy ml/.env.example to ml/.env and set it to the "
            "folder that contains raw/ (quote nothing in .env; spaces are fine)."
        )
    root = Path(raw).expanduser()
    if not root.is_dir():
        raise DataRootError(f"{ENV_VAR} points at {root}, which is not an existing folder.")
    return root


def data_root_available() -> bool:
    """True when data_root() would succeed. Used to skip @pytest.mark.data tests."""
    try:
        data_root()
    except DataRootError:
        return False
    return True


_SUBDIRS = {"RAW": "raw", "INTERIM": "interim", "PROCESSED": "processed"}


def __getattr__(name: str) -> Path:
    # Module-level lazy attributes (PEP 562): `from aclscreen.paths import RAW`
    # resolves the data root at that moment and fails loudly if it is missing.
    if name == "DATA_ROOT":
        return data_root()
    if name in _SUBDIRS:
        return data_root() / _SUBDIRS[name]
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")
