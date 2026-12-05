import importlib.util
import pathlib
import unittest

spec = importlib.util.spec_from_file_location("gaze_summary", pathlib.Path(__file__).parents[1] / "gaze" / "summary.py")
gaze_summary = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gaze_summary)


def reading(t, looking, nearest, music, face=True):
    return {"t": t, "face": face, "playing": "score-1", "lookingSection": "score-1" if looking else None,
            "lookingBar": looking, "nearestBar": nearest, "musicBar": music}


class GazeSummaryTest(unittest.TestCase):
    def test_counts_how_far_ahead_of_the_music_the_eyes_were(self):
        lines = [{"t": 0, "event": "calibrated", "errorPoints": 40.0},
                 reading(1, 2, 2, 1), reading(2, 3, 3, 2), reading(3, 3, 3, 3), reading(4, None, 3, 3, face=False)]
        result = gaze_summary.summary(lines)
        self.assertEqual(result["bars_ahead"], {0: 1, 1: 2})
        self.assertEqual(result["face_share"], 0.75)
        self.assertEqual(result["calibrations"], [40.0])

    def test_finds_the_eyes_going_back_to_the_start(self):
        lines = [reading(1, 7, 7, 6), reading(2, 8, 8, 7), reading(3, 1, 1, 8), reading(4, 2, 2, 1)]
        jumps = gaze_summary.summary(lines)["jumps_back"]
        self.assertEqual([(j["from"], j["to"], j["music"]) for j in jumps], [(8, 1, 8)])


if __name__ == "__main__":
    unittest.main()
