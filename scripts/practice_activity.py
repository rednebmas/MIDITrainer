"""What was practiced when, across the app's Practice, Sing and Tunerval tabs.

A practice day rolls over at 4am (PracticeDay.swift), so a late-night session
counts toward the day it began. The app stores no session end, so time spent
is the span of timestamped activity with idle gaps removed.
"""

from dataclasses import dataclass
from pathlib import Path

import pandas as pd

from history_data import load_attempts, local_time, read_table

ROLLOVER = pd.Timedelta(hours=4)
IDLE_GAP_SECONDS = 120
UNITS = {"melody": "melodies", "interval drill": "interval drills"}
SING_COLUMNS = ["id", "at", "outcome", "drill", "centerCents", "wobbleCents",
                "secondsToHold", "intervalSemitones", "direction"]
TUNERVAL_COLUMNS = ["id", "at", "intervalSemitones", "isCorrect", "difficultyCents",
                    "secondsToAnswer"]
EVENT_COLUMNS = ["when", "day", "tab", "unit", "question"]
SETTINGS_SQL = """
SELECT ps.id AS sessionId, ss.keyRoot, ss.scaleType, ss.bpm
FROM practice_session ps JOIN settings_snapshot ss ON ss.id = ps.settingsSnapshotId
"""


@dataclass(frozen=True)
class PracticeHistory:
    device: str
    copied_at: pd.Timestamp
    attempts: pd.DataFrame
    settings: pd.DataFrame
    sing: pd.DataFrame
    tunerval: pd.DataFrame


def practice_day(when: pd.Series) -> pd.Series:
    return (when - ROLLOVER).dt.normalize()


def practice_date(moment: pd.Timestamp) -> pd.Timestamp:
    return (moment - ROLLOVER).normalize()


def load_rows(db_path: str, table: str, columns: list[str]) -> pd.DataFrame:
    """A tab's result rows; empty when the DB predates the tab."""
    exists = read_table(db_path, f"SELECT 1 FROM sqlite_master WHERE name = '{table}'")
    rows = read_table(db_path, f"SELECT * FROM {table}") if len(exists) else pd.DataFrame()
    rows = rows.reindex(columns=columns)
    rows["when"] = local_time(rows["at"])
    rows["day"] = practice_day(rows["when"])
    return rows


def device_name(db_path: Path) -> str:
    """pull-practice-db.sh names the iPad's copy miditrainer.sqlite and others miditrainer-<device>.sqlite."""
    return db_path.stem.removeprefix("miditrainer").lstrip("-") or "ipad"


def load_history(db_path: Path) -> PracticeHistory:
    attempts = load_attempts(str(db_path))
    attempts["day"] = practice_day(attempts["when"])
    return PracticeHistory(
        device=device_name(db_path),
        copied_at=local_time(pd.Series([db_path.stat().st_mtime]))[0],
        attempts=attempts,
        settings=read_table(str(db_path), SETTINGS_SQL),
        sing=load_rows(str(db_path), "sing_result", SING_COLUMNS),
        tunerval=load_rows(str(db_path), "tunerval_answer", TUNERVAL_COLUMNS),
    )


def with_starts(rows: pd.DataFrame, seconds_column: str) -> pd.DataFrame:
    """Each row again at the moment its question began, so its duration counts as activity."""
    timed = rows.dropna(subset=[seconds_column])
    began = timed["when"] - pd.to_timedelta(timed[seconds_column].astype("float64"), unit="s")
    return pd.concat([timed.assign(when=began), rows])


def tab_events(rows: pd.DataFrame, tab: str, unit: str | pd.Series, question: str) -> pd.DataFrame:
    return rows.assign(tab=tab, unit=unit, question=rows[question])[EVENT_COLUMNS]


def events(history: PracticeHistory) -> pd.DataFrame:
    """One row per moment of recorded activity: its tab, what was asked, and which question."""
    attempts = history.attempts
    tabs = [
        tab_events(attempts, "Practice", attempts["kind"].map(UNITS), "sequenceId"),
        tab_events(with_starts(history.sing, "secondsToHold"), "Sing", "notes", "id"),
        tab_events(with_starts(history.tunerval, "secondsToAnswer"), "Tunerval", "answers", "id"),
    ]
    return pd.concat(tabs).assign(device=history.device)


def active_minutes(when: pd.Series) -> float:
    gaps = when.sort_values().diff().dt.total_seconds()
    return gaps[gaps <= IDLE_GAP_SECONDS].sum() / 60


def daily_activity(all_events: pd.DataFrame) -> pd.DataFrame:
    """Per practice day, device, tab and unit: questions asked, with the tab's active minutes."""
    keys = ["day", "device", "tab"]
    minutes = all_events.groupby(keys)["when"].agg(active_minutes).rename("minutes")
    counts = all_events.groupby(keys + ["unit"])["question"].nunique().rename("count")
    return counts.reset_index().join(minutes, on=keys)


def newest_row(history: PracticeHistory) -> pd.Timestamp:
    return events(history)["when"].max()
