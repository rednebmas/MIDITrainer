"""The Practice-tab section of the summary: a weekly table, its caveats and the weak spots."""

from collections.abc import Callable

import pandas as pd

from intervals import interval_label
from practice_activity import PracticeHistory
from practice_progress import (MIN_NOTES, last_new_melody, last_practiced_weeks,
                               octave_forgiven_share, settings_used, weak_spots, week_of,
                               weekly_progress)

COLUMNS = """\
                    ---- melodies ----   never heard   -- interval drills --
  week of     days  notes   raw   adj    notes   raw    notes   raw   adj    speed"""
ADJ_NOTE = ("  adj = accuracy corrected for that week's mix of interval sizes and new or repeated "
            "melodies, against these weeks pooled. raw also moves with what the queue re-serves.")
SPEED_NOTE = "speed = median seconds between consecutive right-first-time melody notes."


def share(value: float, notes: float) -> str:
    return f"{value:.0%}" if notes >= MIN_NOTES else "–"


def week_line(week: pd.Timestamp, row: pd.Series) -> str:
    row = row.fillna(0)
    speed = f"{row['speed_seconds']:.2f}s" if row["speed_n"] >= MIN_NOTES else "–"
    return (f"  {week:%Y-%m-%d}  {int(row['days']):>4}"
            f"  {int(row['melody_n']):>5} {share(row['melody_raw'], row['melody_n']):>5}"
            f" {share(row['melody_adjusted'], row['melody_n']):>5}"
            f"    {int(row['novel_n']):>5} {share(row['novel_raw'], row['novel_n']):>5}"
            f"    {int(row['drill_n']):>5} {share(row['drill_raw'], row['drill_n']):>5}"
            f" {share(row['drill_adjusted'], row['drill_n']):>5}   {speed:>6}")


def gap_lines(weeks_skipped: int) -> list[str]:
    plural = "" if weeks_skipped == 1 else "s"
    return [f"  ⋯ {weeks_skipped} week{plural} without practice"] if weeks_skipped > 0 else []


def table_lines(table: pd.DataFrame, this_week: pd.Timestamp) -> list[str]:
    lines = []
    following = list(table.index[1:]) + [this_week + pd.Timedelta(weeks=1)]
    for (week, row), next_week in zip(table.iterrows(), following):
        lines.append(week_line(week, row))
        lines += gap_lines((next_week - week).days // 7 - 1)
    return lines


def ranked(spots: pd.DataFrame, name: Callable[[float], str]) -> str:
    return " · ".join(f"{name(value)} {row['accuracy']:.0%} ({int(row['n'])})"
                      for value, row in spots.iterrows()) or "not enough notes"


def weak_lines(window: pd.DataFrame) -> list[str]:
    intervals = weak_spots(window, "expectedInterval").head(5)
    degrees = weak_spots(window, "expectedScaleDegree").head(3)
    return [
        f"  Weakest intervals (first guess, melodies and drills, {MIN_NOTES}+ notes): "
        + ranked(intervals, interval_label),
        "  Weakest scale degrees of the target note: " + ranked(degrees, lambda d: f"degree {int(d)}"),
    ]


def caveat_lines(history: PracticeHistory, window: pd.DataFrame) -> list[str]:
    settings = settings_used(history.settings, window)
    used = "; ".join(f"{row['label']} from {row['day']:%Y-%m-%d}" for _, row in settings.iterrows())
    return [
        ADJ_NOTE,
        f"  Last never-heard melody: {last_new_melody(history.attempts):%Y-%m-%d}, so melody numbers "
        f"since then include memorisation. {SPEED_NOTE}",
        f"  Settings: {used}. {octave_forgiven_share(window):.0%} of right first guesses were "
        "played in another octave than asked.",
    ]


def practice_tab_lines(history: PracticeHistory, weeks: int, today: pd.Timestamp) -> list[str]:
    window = last_practiced_weeks(history.attempts, weeks)
    title = f"PRACTICE TAB on the {history.device}"
    if window.empty:
        return [f"{title}: nothing recorded"]
    table = weekly_progress(window)
    if table[["melody_n", "drill_n"]].max().max() < MIN_NOTES:
        return [f"{title}: last used {window['day'].max():%Y-%m-%d}, and no week has "
                f"{MIN_NOTES}+ graded notes, too few to chart"]
    this_week = week_of(pd.Series([today]))[0]
    return [f"{title}: its last {len(table)} weeks with practice (first guess at each note)",
            COLUMNS, *table_lines(table, this_week), *caveat_lines(history, window),
            *weak_lines(window)]
