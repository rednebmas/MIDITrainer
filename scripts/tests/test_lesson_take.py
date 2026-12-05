import json
import sqlite3
import tempfile
import unittest
from pathlib import Path

from lesson_take import keys, kept, lesson_id, seconds, told

BARS = [{"number": number, "beat": 4.0 * (number - 1), "beats": 4.0} for number in range(1, 9)]
LESSON = {"id": "2026-12-06", "sections": [{"id": "score-6", "tempo": 88, "beatsPerBar": 4.0, "bars": BARS}]}
PASS = {"tempo": 88, "share": 0.875, "clean": True, "missedBars": [2], "clickOn": True}


class KeysTests(unittest.TestCase):
    def test_a_list_written_by_hand_becomes_the_one_the_app_reads(self) -> None:
        written = "0:40 1:68   # the root, then a chord tone\n\n4:35, 5.5:66\n# bar 3 is left out\n"
        self.assertEqual(keys(written), "0:40,1:68,4:35,5.5:66")

    def test_nothing_written_is_nothing(self) -> None:
        self.assertEqual(keys("# only a note to myself\n"), "")


class SecondsTests(unittest.TestCase):
    def test_the_count_in_and_each_time_through_at_the_sections_tempo(self) -> None:
        self.assertAlmostEqual(seconds(LESSON, "score-6", takes=1, tempo=None), 36 * 60 / 88)
        self.assertAlmostEqual(seconds(LESSON, "score-6", takes=2, tempo=None), 68 * 60 / 88)

    def test_a_tempo_asked_for_is_the_one_it_takes(self) -> None:
        self.assertAlmostEqual(seconds(LESSON, "score-6", takes=1, tempo=60), 36.0)

    def test_a_section_the_lesson_lacks_is_said(self) -> None:
        with self.assertRaisesRegex(SystemExit, "score-9.*score-6"):
            seconds(LESSON, "score-9", takes=1, tempo=None)


class ToldTests(unittest.TestCase):
    def test_a_pass_is_its_share_whether_it_was_clean_and_the_bars_it_fell_short_in(self) -> None:
        self.assertEqual(told(PASS), "♩88, share 0.875, clean, short in bar 2")
        self.assertEqual(told(PASS | {"share": 1, "missedBars": []}), "♩88, share 1, clean")
        self.assertEqual(told(PASS | {"share": 0.5, "clean": False, "missedBars": [2, 4]}), "♩88, share 0.5, not clean, short in bars 2, 4")

    def test_a_time_through_he_left_says_where(self) -> None:
        self.assertEqual(told({"pass": PASS, "leftAtBar": 3}), "♩88, share 0.875, clean, short in bar 2, left at bar 3")

    def test_bars_on_repeat_and_the_keyboard_playing_along_are_said(self) -> None:
        on_repeat = {"pass": PASS | {"playAlong": True}, "bars": {"from": 5, "to": 8}}
        self.assertEqual(told(on_repeat), "♩88, share 0.875, clean, short in bar 2, bars 5 to 8, keyboard playing along")


class KeptTests(unittest.TestCase):
    def setUp(self) -> None:
        self.folder = Path(tempfile.mkdtemp())
        self.database = self.folder / "lesson-demo-1.sqlite"
        with sqlite3.connect(self.database) as db:
            db.execute("CREATE TABLE lesson_result (kind TEXT, targetId TEXT, at REAL, body TEXT)")
            db.executemany("INSERT INTO lesson_result VALUES (?, ?, ?, ?)", [
                ("pass", "score-6", 20.0, json.dumps(PASS | {"share": 1})),
                ("time", "score-6", 5.0, json.dumps({"seconds": 30})),
                ("pass", "score-6", 10.0, json.dumps(PASS)),
                ("pass", "score-7", 15.0, json.dumps(PASS)),
                ("pass", "score-6", 30.0, json.dumps({"pass": PASS, "leftAtBar": 1})),
            ])

    def test_the_sections_passes_in_the_order_they_were_played(self) -> None:
        self.assertEqual([body.get("share") for body in kept([self.database], "score-6")], [0.875, 1, None])

    def test_a_database_with_nothing_kept_yet_holds_none(self) -> None:
        empty = self.folder / "lesson-demo-2.sqlite"
        sqlite3.connect(empty).close()
        self.assertEqual(kept([empty, self.database], "score-7"), [PASS])


class LessonIdTests(unittest.TestCase):
    def test_it_is_read_from_the_bundle(self) -> None:
        bundle = Path(tempfile.mkdtemp())
        (bundle / "lesson.json").write_text(json.dumps(LESSON))
        self.assertEqual(lesson_id(bundle), "2026-12-06")

    def test_a_folder_that_is_no_bundle_is_said(self) -> None:
        with self.assertRaisesRegex(SystemExit, "lesson.json"):
            lesson_id(Path(tempfile.mkdtemp()))


if __name__ == "__main__":
    unittest.main()
