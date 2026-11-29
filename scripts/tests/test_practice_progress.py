import unittest

import pandas as pd

from difficulty_adjustment import accuracy_vs_expected
from history_data import weakest
from practice_activity import load_history
from practice_progress import (last_new_melody, last_practiced_weeks, octave_forgiven_share,
                               settings_used, week_of, weekly_progress)
from tests.practice_fixture import PracticeDB

STEP, LEAP = 2, 7


def first_guess_notes(week: str, interval: int, right: int, wrong: int) -> pd.DataFrame:
    return pd.DataFrame({"week": week, "expectedInterval": interval, "repeat_kind": "novel",
                         "isCorrect": [1] * right + [0] * wrong})


class AccuracyVsExpectedTests(unittest.TestCase):
    def adjusted(self, notes: list[pd.DataFrame]) -> pd.DataFrame:
        return accuracy_vs_expected(pd.concat(notes), "week").set_index("key")

    def test_same_skill_on_a_harder_mix_adjusts_to_the_same_accuracy(self) -> None:
        table = self.adjusted([
            first_guess_notes("easy week", STEP, 8, 0), first_guess_notes("easy week", LEAP, 1, 1),
            first_guess_notes("hard week", STEP, 2, 0), first_guess_notes("hard week", LEAP, 4, 4)])
        self.assertAlmostEqual(table["raw"]["easy week"], 0.9)
        self.assertAlmostEqual(table["raw"]["hard week"], 0.6)
        self.assertAlmostEqual(table["adjusted"]["easy week"], 0.75)
        self.assertAlmostEqual(table["adjusted"]["hard week"], 0.75)

    def test_improvement_hidden_by_a_harder_mix_shows_after_adjusting(self) -> None:
        table = self.adjusted([
            first_guess_notes("before", STEP, 8, 0), first_guess_notes("before", LEAP, 1, 1),
            first_guess_notes("after", STEP, 2, 0), first_guess_notes("after", LEAP, 6, 2)])
        self.assertLess(table["raw"]["after"], table["raw"]["before"])
        self.assertAlmostEqual(table["adjusted"]["before"], 0.81)
        self.assertAlmostEqual(table["adjusted"]["after"], 0.89)

    def test_first_notes_without_an_interval_are_left_out(self) -> None:
        opening = first_guess_notes("week", STEP, 0, 5).assign(expectedInterval=float("nan"))
        table = self.adjusted([first_guess_notes("week", STEP, 4, 0), opening])
        self.assertEqual(table["n"]["week"], 4)


class WeeklyProgressTests(unittest.TestCase):
    def setUp(self) -> None:
        db = PracticeDB(self)
        melody = [None, STEP, -3]
        db.ask("2026-11-03 20:00", seed=1, intervals=melody,
               playthroughs=[[[1], [0, 1], [1]], [[1], [1], [1]]])
        db.ask("2026-11-04 20:00", seed=1, intervals=melody, playthroughs=[[[1], [1], [1]]])
        db.ask("2026-11-04 20:05", seed=None, intervals=[None, LEAP], playthroughs=[[[1], [0, 1]]])
        db.ask("2026-11-17 20:00", seed=1, intervals=melody, playthroughs=[[[1], [1], [1]]])
        self.history = load_history(db.path)
        self.window = last_practiced_weeks(self.history.attempts, weeks=8)
        self.table = weekly_progress(self.window)

    def test_weeks_start_on_monday(self) -> None:
        sunday = pd.Series([pd.Timestamp("2026-11-08")])
        self.assertEqual(week_of(sunday)[0], pd.Timestamp("2026-11-02"))
        self.assertEqual(list(self.table.index),
                         [pd.Timestamp("2026-11-02"), pd.Timestamp("2026-11-16")])

    def test_only_the_most_recent_practiced_weeks_are_kept(self) -> None:
        window = last_practiced_weeks(self.history.attempts, weeks=1)
        self.assertEqual(set(window["week"]), {pd.Timestamp("2026-11-16")})

    def test_melodies_count_first_guesses_of_the_first_playthrough_only(self) -> None:
        first_week = self.table.loc["2026-11-02"]
        self.assertEqual(first_week["days"], 2)
        self.assertEqual(first_week["melody_n"], 4)
        self.assertAlmostEqual(first_week["melody_raw"], 0.75)

    def test_never_heard_counts_only_a_melodys_first_ask(self) -> None:
        self.assertEqual(self.table.loc["2026-11-02"]["novel_n"], 2)
        self.assertAlmostEqual(self.table.loc["2026-11-02"]["novel_raw"], 0.5)
        self.assertTrue(pd.isna(self.table.loc["2026-11-16"]["novel_n"]))
        self.assertEqual(last_new_melody(self.history.attempts).date(),
                         pd.Timestamp("2026-11-03").date())

    def test_drills_are_scored_on_their_target_note_apart_from_melodies(self) -> None:
        self.assertEqual(self.table.loc["2026-11-02"]["drill_n"], 1)
        self.assertEqual(self.table.loc["2026-11-02"]["drill_raw"], 0)

    def test_speed_is_the_median_gap_between_right_first_time_notes(self) -> None:
        self.assertAlmostEqual(self.table.loc["2026-11-16"]["speed_seconds"], 1.0)

    def test_settings_list_the_key_and_tempo_practiced(self) -> None:
        used = settings_used(self.history.settings, self.window)
        self.assertEqual(list(used["label"]), ["A major, 100 bpm"])
        self.assertEqual(used["day"][0], pd.Timestamp("2026-11-03"))


class WeakSpotTests(unittest.TestCase):
    def test_weakest_first_and_thin_samples_dropped(self) -> None:
        notes = pd.concat([first_guess_notes("w", STEP, 9, 1), first_guess_notes("w", LEAP, 4, 6),
                           first_guess_notes("w", 12, 0, 3)])
        spots = weakest(notes, "expectedInterval", min_notes=10)
        self.assertEqual(list(spots.index), [LEAP, STEP])
        self.assertAlmostEqual(spots["accuracy"][LEAP], 0.4)

    def test_octave_forgiven_share_counts_right_guesses_in_another_octave(self) -> None:
        guesses = pd.DataFrame({"playthrough": 0, "guess": 0, "isCorrect": [1, 1, 1, 0],
                                "expectedMidi": [60, 60, 60, 60], "guessedMidi": [60, 48, 72, 61]})
        self.assertAlmostEqual(octave_forgiven_share(guesses), 2 / 3)


if __name__ == "__main__":
    unittest.main()
