import unittest

import pandas as pd

from practice_activity import daily_activity, events, load_history
from practice_report import daily_lines, source_line, summary_lines
from practice_report_weekly import practice_tab_lines, table_lines
from tests.practice_fixture import PracticeDB

NOW = pd.Timestamp("2026-11-29 16:00")
TODAY = pd.Timestamp("2026-11-29")


def practiced_db(test: unittest.TestCase) -> PracticeDB:
    db = PracticeDB(test)
    for day in ["2026-11-03", "2026-11-04", "2026-11-17"]:
        for minute in range(12):
            db.ask(f"{day} 20:{minute:02d}", seed=minute, intervals=[None, 2, -3],
                   playthroughs=[[[1], [minute % 2], [1]]])
    db.ask("2026-11-17 20:30", seed=None, intervals=[None, 5], playthroughs=[[[1], [0, 1]]])
    db.sing("2026-11-28 10:00", "random")
    db.tunerval("2026-11-29 09:00", correct=1, cents=90)
    return db


class DailyLinesTests(unittest.TestCase):
    def setUp(self) -> None:
        activity = daily_activity(events(load_history(practiced_db(self).path)))
        self.lines = daily_lines(activity, TODAY, days=14)

    def test_title_counts_practiced_days(self) -> None:
        self.assertIn("practiced on 3 of them", self.lines[0])

    def test_each_practiced_day_names_device_tab_time_and_questions(self) -> None:
        self.assertEqual(self.lines[1], "  Sun 11-29  ipad: Tunerval <1 min (1 answer)")
        self.assertEqual(self.lines[4],
                         "  Tue 11-17  ipad: Practice 11 min (1 interval drill, 12 melodies)")

    def test_runs_of_days_without_practice_collapse_to_one_line(self) -> None:
        self.assertEqual(self.lines[3], "  Wed 11-18 to Fri 11-27 (10 days)  no practice")
        self.assertEqual(self.lines[5], "  Mon 11-16  no practice")
        self.assertEqual(len(self.lines), 6)


class WeeklyLinesTests(unittest.TestCase):
    def setUp(self) -> None:
        self.history = load_history(practiced_db(self).path)
        self.lines = practice_tab_lines(self.history, weeks=8, today=TODAY)

    def test_table_marks_weeks_without_practice(self) -> None:
        rows = [line for line in self.lines if line.startswith(("  2026", "  ⋯"))]
        self.assertTrue(rows[0].startswith("  2026-11-02     2     48   75%"))
        self.assertEqual(rows[1], "  ⋯ 1 week without practice")
        self.assertTrue(rows[2].startswith("  2026-11-16     1     24"))
        self.assertEqual(rows[3], "  ⋯ 1 week without practice")

    def test_cells_with_too_few_notes_show_a_dash(self) -> None:
        drill_cells = self.lines[4].split()[7:9]
        self.assertEqual(drill_cells, ["1", "–"])

    def test_current_week_practice_ends_the_table_without_a_gap(self) -> None:
        table = pd.DataFrame({"days": [1]}, index=[pd.Timestamp("2026-11-23")])
        table = table.reindex(columns=["days", "melody_n", "melody_raw", "melody_adjusted",
                                       "novel_n", "novel_raw", "drill_n", "drill_raw",
                                       "drill_adjusted", "speed_n", "speed_seconds"])
        self.assertEqual(len(table_lines(table, pd.Timestamp("2026-11-23"))), 1)

    def test_caveats_name_settings_new_melodies_and_weak_spots(self) -> None:
        text = "\n".join(self.lines)
        self.assertIn("Last never-heard melody: 2026-11-03", text)
        self.assertIn("Settings: A major, 100 bpm from 2026-11-03.", text)
        self.assertIn("Weakest intervals (first guess, melodies and drills, 20+ notes): ↑M2 50% (36)", text)

    def test_device_with_too_few_notes_gets_one_line(self) -> None:
        db = PracticeDB(self, "miditrainer-iphone.sqlite")
        db.ask("2026-04-28 20:00", seed=1, intervals=[None, 2], playthroughs=[[[1], [1]]])
        lines = practice_tab_lines(load_history(db.path), weeks=8, today=TODAY)
        self.assertEqual(lines, ["PRACTICE TAB on the iphone: last used 2026-04-28, and no week "
                                 "has 20+ graded notes, too few to chart"])


class SummaryTests(unittest.TestCase):
    def test_sources_show_how_stale_each_copy_is(self) -> None:
        line = source_line(load_history(practiced_db(self).path), TODAY)
        self.assertIn("ipad    newest row Sun 2026-11-29 09:00 (today)", line)
        stale = PracticeDB(self)
        stale.sing("2026-11-10 23:00", "random")
        self.assertIn("(19 days ago)", source_line(load_history(stale.path), TODAY))

    def test_summary_has_every_section_with_data(self) -> None:
        text = "\n".join(summary_lines([load_history(practiced_db(self).path)], NOW, days=14, weeks=8))
        for heading in ["MIDITrainer practice as of Sun 2026-11-29 16:00", "LAST 14 DAYS",
                        "PRACTICE TAB on the ipad", "SING, newest first", "TUNERVAL, newest first"]:
            self.assertIn(heading, text)

    def test_empty_and_pre_sing_databases_summarize_without_error(self) -> None:
        histories = [load_history(PracticeDB(self).path),
                     load_history(PracticeDB(self, "miditrainer-iphone.sqlite", tabs=False).path)]
        text = "\n".join(summary_lines(histories, NOW, days=3, weeks=8))
        self.assertIn("ipad    nothing recorded", text)
        self.assertIn("Fri 11-27 to Sun 11-29 (3 days)  no practice", text)
        self.assertIn("PRACTICE TAB on the iphone: nothing recorded", text)
        self.assertNotIn("SING", text)


if __name__ == "__main__":
    unittest.main()
