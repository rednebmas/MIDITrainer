"""Names and difficulty buckets for melodic intervals, measured in signed semitones."""

import pandas as pd

INTERVAL_NAMES = ["U", "m2", "M2", "m3", "M3", "P4", "TT", "P5", "m6", "M6", "m7", "M7", "8ve"]


def interval_label(semitones: float) -> str:
    name = INTERVAL_NAMES[abs(int(semitones))]
    arrow = "↑" if semitones > 0 else ("↓" if semitones < 0 else "")
    return f"{arrow}{name}"


def interval_bucket(semitones: pd.Series) -> pd.Series:
    mag = semitones.abs()
    size = pd.cut(mag, [-0.5, 0.5, 2, 4, 12], labels=["same", "step", "skip", "leap"])
    direction = semitones.map(lambda s: "↑" if s > 0 else ("↓" if s < 0 else "")).astype(str)
    return direction.str.cat(size.astype(str))
