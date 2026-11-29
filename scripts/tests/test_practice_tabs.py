import unittest

import pandas as pd

from practice_activity import load_history
from practice_tabs import harmony_intervals, sing_days, tunerval_days, tunerval_intervals
from tests.practice_fixture import PracticeDB


class SingTests(unittest.TestCase):
    def setUp(self) -> None:
        db = PracticeDB(self)
        db.sing("2026-11-29 15:00", "random", center=-10, wobble=20, hold=2)
        db.sing("2026-11-29 15:01", "random", center=20, wobble=None, hold=6)
        db.sing("2026-11-29 15:02", "random", outcome="skipped", center=None, wobble=None, hold=None)
        db.sing("2026-11-29 15:03", "harmony", center=8, hold=4, interval=4, direction="above")
        db.sing("2026-11-29 15:04", "harmony", outcome="skipped", center=None, wobble=None,
                hold=None, interval=4, direction="above")
        db.sing("2026-11-30 15:00", "harmony", center=-12, hold=10, interval=7, direction="below")
        self.sing = load_history(db.path).sing

    def test_days_split_by_drill_with_skips_kept_out_of_the_averages(self) -> None:
        days = sing_days(self.sing).set_index(["day", "drill"])
        random = days.loc[(pd.Timestamp("2026-11-29"), "random")]
        self.assertEqual((random["graded"], random["skipped"]), (2, 1))
        self.assertAlmostEqual(random["miss"], 15)
        self.assertAlmostEqual(random["wobble"], 20)
        self.assertAlmostEqual(random["hold"], 4)

    def test_harmony_is_broken_out_by_interval_and_direction(self) -> None:
        table = harmony_intervals(self.sing).set_index(["intervalSemitones", "direction"])
        third = table.loc[(4, "above")]
        self.assertEqual((third["attempts"], third["skipped"]), (2, 1))
        self.assertAlmostEqual(third["miss"], 8)
        self.assertAlmostEqual(table.loc[(7, "below")]["hold"], 10)


class TunervalTests(unittest.TestCase):
    def setUp(self) -> None:
        db = PracticeDB(self)
        db.tunerval("2026-11-28 22:00", correct=1, cents=90, seconds=2)
        db.tunerval("2026-11-28 22:01", correct=1, cents=86, seconds=4)
        db.tunerval("2026-11-28 22:02", correct=0, cents=83, seconds=9)
        db.tunerval("2026-11-29 09:00", correct=0, cents=86, interval=7)
        self.tunerval = load_history(db.path).tunerval

    def test_best_is_the_smallest_mistuning_answered_right(self) -> None:
        day = tunerval_days(self.tunerval).set_index("day").loc["2026-11-28"]
        self.assertEqual(day["answers"], 3)
        self.assertAlmostEqual(day["right"], 2 / 3)
        self.assertAlmostEqual(day["best"], 86)
        self.assertAlmostEqual(day["seconds"], 4)

    def test_a_day_with_no_right_answer_has_no_best(self) -> None:
        day = tunerval_days(self.tunerval).set_index("day").loc["2026-11-29"]
        self.assertTrue(pd.isna(day["best"]))

    def test_intervals_report_the_latest_mistuning_asked(self) -> None:
        fourth = tunerval_intervals(self.tunerval).set_index("intervalSemitones").loc[5]
        self.assertEqual(fourth["answers"], 3)
        self.assertAlmostEqual(fourth["latest"], 83)
        self.assertAlmostEqual(fourth["best"], 86)


if __name__ == "__main__":
    unittest.main()
