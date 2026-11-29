"""Accuracy comparisons that hold the difficulty of the material fixed.

Difficulty cells are interval bucket × novel/same-session repeat/cross-session
repeat, so a period that asks harder intervals or more review melodies is
compared apples-to-apples.
"""

import pandas as pd

from intervals import interval_bucket


def with_interval(firsts: pd.DataFrame) -> pd.DataFrame:
    return firsts.dropna(subset=["expectedInterval"]).copy()


def difficulty_cells(firsts: pd.DataFrame) -> pd.Series:
    return interval_bucket(firsts["expectedInterval"]) + "|" + firsts["repeat_kind"]


def adjusted_accuracy(firsts: pd.DataFrame, group_key: str | pd.Grouper) -> pd.DataFrame:
    """Accuracy per group, standardized to the global difficulty mix.

    Needs at least 10 notes per cell in a group, so it suits months, not weeks.
    """
    f = with_interval(firsts)
    f["cell"] = difficulty_cells(f)
    mix = f["cell"].value_counts(normalize=True)
    rows = []
    for key, sub in f.groupby(group_key):
        cells = sub.groupby("cell")["isCorrect"].agg(["mean", "count"])
        cells = cells[cells["count"] >= 10]
        w = mix[cells.index]
        rows.append({"key": key, "raw": sub["isCorrect"].mean(),
                     "adjusted": (cells["mean"] * w).sum() / w.sum(),
                     "n": len(sub)})
    return pd.DataFrame(rows)


def accuracy_vs_expected(firsts: pd.DataFrame, group_key: str) -> pd.DataFrame:
    """Accuracy per group, shifted by how hard that group's material was.

    expected = the accuracy the group's own mix of cells earns at the whole
    frame's per-cell rates; adjusted = overall accuracy + (raw − expected).
    Every note counts, so it holds up for groups too small for adjusted_accuracy.
    """
    f = with_interval(firsts)
    f["expected"] = f.groupby(difficulty_cells(f))["isCorrect"].transform("mean")
    out = f.groupby(group_key).agg(
        raw=("isCorrect", "mean"), expected=("expected", "mean"), n=("isCorrect", "size"))
    out["adjusted"] = f["isCorrect"].mean() + out["raw"] - out["expected"]
    return out.rename_axis("key").reset_index()
