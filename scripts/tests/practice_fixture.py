"""Builds small practice DBs holding the columns the summary reads (full schema: Database.swift)."""

import sqlite3
import tempfile
import unittest
from pathlib import Path

import pandas as pd

from history_data import PACIFIC

PRACTICE_SCHEMA = """
CREATE TABLE settings_snapshot (id INTEGER PRIMARY KEY, keyRoot INTEGER, scaleType TEXT, bpm INTEGER);
CREATE TABLE practice_session (id INTEGER PRIMARY KEY, settingsSnapshotId INTEGER);
CREATE TABLE melody_sequence (id INTEGER PRIMARY KEY, sessionId INTEGER, seed INTEGER, sourceName TEXT);
CREATE TABLE melody_note (id INTEGER PRIMARY KEY, sequenceId INTEGER);
CREATE TABLE note_attempt (
    id INTEGER PRIMARY KEY, sequenceId INTEGER, melodyNoteId INTEGER, noteIndexInMelody INTEGER,
    expectedMidiNoteNumber INTEGER, guessedMidiNoteNumber INTEGER, expectedScaleDegree INTEGER,
    expectedInterval INTEGER, isCorrect INTEGER, timestamp REAL);
INSERT INTO settings_snapshot VALUES (1, 9, 'major', 100);
INSERT INTO practice_session VALUES (1, 1);
"""
TAB_SCHEMA = """
CREATE TABLE sing_result (
    id INTEGER PRIMARY KEY, outcome TEXT, drill TEXT, centerCents REAL, wobbleCents REAL,
    secondsToHold REAL, at REAL, intervalSemitones INTEGER, direction TEXT);
CREATE TABLE tunerval_answer (
    id INTEGER PRIMARY KEY, at REAL, intervalSemitones INTEGER, isCorrect INTEGER,
    difficultyCents REAL, secondsToAnswer REAL);
"""


def epoch(pacific_time: str) -> float:
    return pd.Timestamp(pacific_time, tz=PACIFIC).timestamp()


class PracticeDB:
    def __init__(self, test: unittest.TestCase, name: str = "miditrainer.sqlite",
                 tabs: bool = True) -> None:
        self.path = Path(test.enterContext(tempfile.TemporaryDirectory())) / name
        self.conn = sqlite3.connect(self.path, isolation_level=None)
        test.addCleanup(self.conn.close)
        self.conn.executescript(PRACTICE_SCHEMA + (TAB_SCHEMA if tabs else ""))

    def ask(self, at: str, seed: int | None, intervals: list[int | None],
            playthroughs: list[list[list[int]]]) -> None:
        """A question starting `at`: each playthrough lists, per note, every guess's correctness."""
        run = self.conn.execute
        sequence = run("INSERT INTO melody_sequence (sessionId, seed) VALUES (1, ?)", (seed,)).lastrowid
        notes = [run("INSERT INTO melody_note (sequenceId) VALUES (?)", (sequence,)).lastrowid
                 for _ in intervals]
        clock = epoch(at)
        for guesses_per_note in playthroughs:
            for index, guesses in enumerate(guesses_per_note):
                for correct in guesses:
                    run("INSERT INTO note_attempt VALUES (NULL, ?, ?, ?, 60, ?, 1, ?, ?, ?)",
                        (sequence, notes[index], index, 60 if correct else 61,
                         intervals[index], correct, clock))
                    clock += 1

    def sing(self, at: str, drill: str, outcome: str = "graded", center: float | None = 5,
             wobble: float | None = 10, hold: float | None = 2, interval: int | None = None,
             direction: str | None = None) -> None:
        self.conn.execute("INSERT INTO sing_result VALUES (NULL, ?, ?, ?, ?, ?, ?, ?, ?)",
                          (outcome, drill, center, wobble, hold, epoch(at), interval, direction))

    def tunerval(self, at: str, correct: int, cents: float, interval: int = 5,
                 seconds: float = 3) -> None:
        self.conn.execute("INSERT INTO tunerval_answer VALUES (NULL, ?, ?, ?, ?, ?)",
                          (epoch(at), interval, correct, cents, seconds))
