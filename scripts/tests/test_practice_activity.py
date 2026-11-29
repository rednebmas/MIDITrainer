import sqlite3
import unittest
from pathlib import Path

import pandas as pd

from history_data import read_table
from practice_activity import (active_minutes, daily_activity, device_name, events, load_history,
                               newest_row, practice_date, practice_day)
from tests.practice_fixture import PracticeDB


class PracticeDayTests(unittest.TestCase):
    def test_day_rolls_over_at_4am(self) -> None:
        when = pd.Series(pd.to_datetime(["2026-11-10 03:59:59", "2026-11-10 04:00:00"]))
        days = practice_day(when)
        self.assertEqual(list(days), [pd.Timestamp("2026-11-09"), pd.Timestamp("2026-11-10")])
        self.assertEqual(practice_date(when[0]), days[0])

    def test_late_night_attempt_counts_toward_the_day_it_began(self) -> None:
        db = PracticeDB(self)
        db.ask("2026-11-11 01:30", seed=1, intervals=[None], playthroughs=[[[1]]])
        attempts = load_history(db.path).attempts
        self.assertEqual(attempts["day"][0], pd.Timestamp("2026-11-10"))


class ActiveMinutesTests(unittest.TestCase):
    def test_idle_gaps_over_two_minutes_are_dropped(self) -> None:
        seconds = [0, 60, 120, 600, 630]
        when = pd.Timestamp("2026-11-10 20:00") + pd.to_timedelta(pd.Series(seconds), unit="s")
        self.assertAlmostEqual(active_minutes(when), 2.5)

    def test_single_event_is_zero_minutes(self) -> None:
        self.assertEqual(active_minutes(pd.Series([pd.Timestamp("2026-11-10 20:00")])), 0)


class DailyActivityTests(unittest.TestCase):
    def setUp(self) -> None:
        self.db = PracticeDB(self)
        self.db.ask("2026-11-10 20:00:00", seed=1, intervals=[None, 2], playthroughs=[[[1], [0, 1]]])
        self.db.ask("2026-11-10 20:01:00", seed=2, intervals=[None, 2], playthroughs=[[[1], [1]]])
        self.db.ask("2026-11-10 20:01:30", seed=None, intervals=[None, 5], playthroughs=[[[1], [1]]])
        self.db.tunerval("2026-11-10 21:00:30", correct=1, cents=90, seconds=30)
        self.db.sing("2026-11-11 09:00:00", "random", hold=None)
        self.activity = daily_activity(events(load_history(self.db.path)))

    def row(self, tab: str, unit: str) -> pd.Series:
        rows = self.activity[(self.activity["tab"] == tab) & (self.activity["unit"] == unit)]
        self.assertEqual(len(rows), 1)
        return rows.iloc[0]

    def test_questions_are_counted_once_per_kind(self) -> None:
        self.assertEqual(self.row("Practice", "melodies")["count"], 2)
        self.assertEqual(self.row("Practice", "interval drills")["count"], 1)
        self.assertEqual(self.row("Tunerval", "answers")["count"], 1)

    def test_practice_minutes_span_first_to_last_attempt(self) -> None:
        self.assertAlmostEqual(self.row("Practice", "melodies")["minutes"], 91 / 60)

    def test_time_to_answer_counts_as_activity(self) -> None:
        self.assertAlmostEqual(self.row("Tunerval", "answers")["minutes"], 0.5)

    def test_days_and_device_are_kept_apart(self) -> None:
        self.assertEqual(self.row("Sing", "notes")["day"], pd.Timestamp("2026-11-11"))
        self.assertEqual(set(self.activity["device"]), {"ipad"})

    def test_newest_row_spans_every_tab(self) -> None:
        self.assertEqual(newest_row(load_history(self.db.path)), pd.Timestamp("2026-11-11 09:00"))


class LoadingTests(unittest.TestCase):
    def test_db_from_before_sing_and_tunerval_loads_empty_tabs(self) -> None:
        history = load_history(PracticeDB(self, tabs=False).path)
        self.assertTrue(history.sing.empty and history.tunerval.empty)
        self.assertTrue(daily_activity(events(history)).empty)
        self.assertTrue(pd.isna(newest_row(history)))

    def test_db_is_opened_read_only(self) -> None:
        with self.assertRaises((sqlite3.OperationalError, pd.errors.DatabaseError)):
            read_table(str(PracticeDB(self).path), "DELETE FROM note_attempt")

    def test_device_comes_from_the_copy_name(self) -> None:
        self.assertEqual(device_name(Path("x/miditrainer.sqlite")), "ipad")
        self.assertEqual(device_name(Path("x/miditrainer-iphone.sqlite")), "iphone")


if __name__ == "__main__":
    unittest.main()
