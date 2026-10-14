"""Limroongreungrat et al. (2022) youth volleyball LESS scores: a sanity check for the rules.

File: $ACLSCREEN_DATA_ROOT/raw/limroongreungrat/LESS scores youth volleyball.csv (Data in
Brief 41:107916, Mendeley doi 10.17632/vff594767s.1). One row per player; each L-column is
the mean item score over 3 trials (fractions); "Score" their total.

Columns are mapped BY NAME, never by position (their order is L1-L4, L10, L5-L9, L11, L12,
L14, L13, L15-L17). Their item key (article text) numbers the items like
shared/less_rules.json except foot position: their L9 = toe-in and L10 = toe-out, the
reverse of ours (9 = toe-out, 10 = toe-in). Those two are reported as "mapping uncertain"
and not compared (owner instruction, T13b labels).
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
import pandas as pd

ITEM_COLUMNS = {f"L{n}": n for n in range(1, 18)}
MAPPING_UNCERTAIN = {
    "L9": "their key: foot position toe-in (our item 10)",
    "L10": "their key: foot position toe-out (our item 9)",
}
FILE_NAME = "LESS scores youth volleyball.csv"
# Entries are rounded to 2 decimals, so a correct Score can differ from the item sum by a
# rounding residue (<= 0.05 observed); a real mismatch is >= 0.1. A parsing guard, not a rule.
ROUNDING_TOLERANCE = 0.05


def read(path: Path) -> tuple[pd.DataFrame, dict]:
    """(items, log). items: one row per player, columns = item numbers 1..17 (our numbering,
    by column NAME), plus "total" = the item sum. Rows with a non-numeric item value are
    dropped and logged; rows whose "Score" differs from the item sum are counted (the item
    sum is used)."""
    raw = pd.read_csv(path, encoding="utf-8-sig", dtype=str)
    missing = set(ITEM_COLUMNS) - set(raw.columns)
    if missing:
        raise ValueError(f"{path.name}: missing item columns {sorted(missing)}")
    num = raw[list(ITEM_COLUMNS)].apply(pd.to_numeric, errors="coerce")
    bad = num.isna().any(axis=1)
    dropped = [
        {
            "row": int(i),
            "subject": raw.loc[i, raw.columns[0]],
            "values": raw.loc[i, num.columns[num.loc[i].isna()]].to_dict(),
        }
        for i in raw.index[bad]
    ]
    num = num[~bad].rename(columns=ITEM_COLUMNS)
    items = num[sorted(num.columns)]
    items["total"] = items.sum(axis=1)
    score = pd.to_numeric(raw.loc[~bad, "Score"], errors="coerce")
    mismatch = ~np.isclose(score.to_numpy(), items["total"].to_numpy(), atol=ROUNDING_TOLERANCE)
    log = {
        "rows": len(raw),
        "dropped": dropped,
        "score_mismatch": int(mismatch.sum()),
        "score_mismatch_max_abs": float(np.abs(score - items["total"]).max()),
    }
    return items, log
