"""Load and transform MIDITrainer practice history from the app's SQLite DB.

Key concepts derived from the app's mechanics (PracticeEngine/ScoringService):
- The user keeps guessing a note until correct, so attempts at one noteIndex
  repeat until isCorrect=1. "First guess" = the first attempt at a note.
- After an imperfect playthrough the melody replays under the same sequenceId;
  a drop in noteIndex marks a new playthrough.
- A melody is identified by its generation seed. The same seed recurs when the
  mistake queue re-asks a failed melody and when the song library re-samples a
  phrase, so ask_no counts how many times that exact melody has been asked.
"""

import sqlite3
from pathlib import Path

import pandas as pd

PACIFIC = "America/Los_Angeles"

ATTEMPT_SQL = """
SELECT a.sequenceId, a.noteIndexInMelody AS noteIndex,
       a.expectedInterval, a.expectedScaleDegree,
       a.expectedMidiNoteNumber AS expectedMidi, a.guessedMidiNoteNumber AS guessedMidi,
       a.isCorrect, a.timestamp,
       s.seed, s.sourceName, s.sessionId,
       (SELECT COUNT(*) FROM melody_note mn WHERE mn.sequenceId = s.id) AS seqNotes
FROM note_attempt a
JOIN melody_sequence s ON s.id = a.sequenceId
WHERE a.melodyNoteId IS NOT NULL
ORDER BY a.sequenceId, a.timestamp
"""


def read_table(db_path: str, sql: str) -> pd.DataFrame:
    """Run a query against the DB opened read-only."""
    conn = sqlite3.connect(f"{Path(db_path).resolve().as_uri()}?mode=ro", uri=True)
    try:
        return pd.read_sql_query(sql, conn)
    finally:
        conn.close()


def local_time(epoch_seconds: pd.Series) -> pd.Series:
    when = pd.to_datetime(epoch_seconds.astype("float64"), unit="s", utc=True)
    return when.dt.tz_convert(PACIFIC).dt.tz_localize(None)


def load_attempts(db_path: str) -> pd.DataFrame:
    df = read_table(db_path, ATTEMPT_SQL)
    df["when"] = local_time(df["timestamp"])
    df["kind"] = df["seed"].isna().map({True: "interval drill", False: "melody"})
    df["source"] = df["sourceName"].isna().map(
        {True: "random melodies", False: "real songs"}
    )
    df.loc[df["kind"] == "interval drill", "source"] = "interval drill"
    mark_playthroughs(df)
    mark_ask_number(df)
    return df


def melodies_only(df: pd.DataFrame) -> pd.DataFrame:
    """Drop 2-note fragment drills, which have no generation seed."""
    return df[df["kind"] == "melody"]


def mark_playthroughs(df: pd.DataFrame) -> None:
    prev = df.groupby("sequenceId")["noteIndex"].shift()
    restart = df["noteIndex"] < prev.fillna(df["noteIndex"])
    df["playthrough"] = restart.groupby(df["sequenceId"]).cumsum()
    df["guess"] = df.groupby(["sequenceId", "playthrough", "noteIndex"]).cumcount()


def mark_ask_number(df: pd.DataFrame) -> None:
    seqs = (
        df.groupby("sequenceId")
        .agg(seed=("seed", "first"), session=("sessionId", "first"),
             start=("timestamp", "min"))
        .sort_values("start")
        .reset_index()
        .set_index("sequenceId")
    )
    seqs["ask_no"] = seqs.groupby("seed").cumcount()
    prev_session = seqs.groupby("seed")["session"].shift()
    kind = pd.Series("cross-session", index=seqs.index)
    kind[seqs["session"] == prev_session] = "same-session"
    kind[seqs["ask_no"] == 0] = "novel"
    df["ask_no"] = df["sequenceId"].map(seqs["ask_no"]).fillna(0)
    df["repeat_kind"] = df["sequenceId"].map(kind)


def first_guesses(df: pd.DataFrame) -> pd.DataFrame:
    """First guess at each note on the first playthrough of each melody."""
    return df[(df["playthrough"] == 0) & (df["guess"] == 0)]


def melody_stats(df: pd.DataFrame) -> pd.DataFrame:
    """Per melody ask: was the first playthrough perfect, guesses per note."""
    pt0 = df[df["playthrough"] == 0]
    per_seq = pt0.groupby("sequenceId").agg(
        when=("when", "min"),
        source=("source", "first"),
        notes=("noteIndex", "nunique"),
        attempts=("noteIndex", "size"),
        first_correct=("isCorrect", lambda s: s[pt0.loc[s.index, "guess"] == 0].mean()),
    )
    per_seq["perfect"] = per_seq["first_correct"] == 1.0
    per_seq["guesses_per_note"] = per_seq["attempts"] / per_seq["notes"]
    return per_seq.reset_index()


def weakest(firsts: pd.DataFrame, column: str, min_notes: int) -> pd.DataFrame:
    """Accuracy per value of `column`, weakest first, for values with enough notes."""
    stats = firsts.groupby(column)["isCorrect"].agg(accuracy="mean", n="size")
    return stats[stats["n"] >= min_notes].sort_values("accuracy")


def drill_doses(df: pd.DataFrame) -> pd.DataFrame:
    """First-guess attempts on the target note of each 2-note drill."""
    drills = df[(df["kind"] == "interval drill") & (df["noteIndex"] == 1)]
    return drills[drills["guess"] == 0]


def response_times(df: pd.DataFrame, max_dt: float = 20.0) -> pd.DataFrame:
    """Seconds between consecutive correct notes, both right on the first try.

    Restricted to adjacent notes inside the first playthrough so the gap
    measures recognition speed, not replay playback or retries.
    """
    c = df[(df["playthrough"] == 0) & (df["isCorrect"] == 1)].sort_values(
        ["sequenceId", "noteIndex"]
    )
    grp = c.groupby("sequenceId")
    dt = c["timestamp"] - grp["timestamp"].shift()
    adjacent = c["noteIndex"] == grp["noteIndex"].shift() + 1
    clean = adjacent & (c["guess"] == 0) & dt.between(0.05, max_dt)
    return c[clean].assign(dt=dt[clean])
