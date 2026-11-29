"""Week-by-week progress on the Practice tab, in numbers that survive its scheduling.

Raw accuracy is not progress: the mistake queue re-serves the melodies Sam
misses, and the mix of intervals drifts. Each week is therefore reported on
first guesses only, corrected for how hard its material was.
"""

import pandas as pd

from difficulty_adjustment import accuracy_vs_expected, with_interval
from history_data import (drill_doses, first_guesses, melodies_only, response_times,
                          weakest)

MIN_NOTES = 20
NOTE_NAMES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def week_of(day: pd.Series) -> pd.Series:
    return day - pd.to_timedelta(day.dt.day_of_week, unit="D")


def last_practiced_weeks(attempts: pd.DataFrame, weeks: int) -> pd.DataFrame:
    """Attempts from the most recent `weeks` weeks that have any, tagged with their week."""
    tagged = attempts.assign(week=week_of(attempts["day"]))
    return tagged[tagged["week"].isin(sorted(tagged["week"].unique())[-weeks:])]


def adjusted_by_week(firsts: pd.DataFrame, prefix: str) -> pd.DataFrame:
    table = accuracy_vs_expected(firsts, "week").set_index("key")
    return table[["n", "raw", "adjusted"]].add_prefix(prefix)


def weekly_progress(window: pd.DataFrame) -> pd.DataFrame:
    """Per week: practice days, then first-guess accuracy and speed on melodies and drills.

    A question's opening note has no interval and is left out throughout.
    """
    firsts = first_guesses(window)
    melodies = with_interval(melodies_only(firsts))
    novel = melodies[melodies["ask_no"] == 0].groupby("week")["isCorrect"]
    speed = response_times(melodies_only(window)).groupby("week")["dt"]
    columns = [
        window.groupby("week")["day"].nunique().rename("days"),
        adjusted_by_week(melodies, "melody_"),
        novel.agg(novel_n="size", novel_raw="mean"),
        adjusted_by_week(drill_doses(firsts), "drill_"),
        speed.agg(speed_n="size", speed_seconds="median"),
    ]
    return pd.concat(columns, axis=1).sort_index()


def weak_spots(window: pd.DataFrame, column: str) -> pd.DataFrame:
    """Weakest intervals or scale degrees on first guesses, melodies and drills together."""
    firsts = first_guesses(window)
    return weakest(firsts[firsts["expectedInterval"].abs() <= 12], column, MIN_NOTES)


def octave_forgiven_share(window: pd.DataFrame) -> float:
    """Share of right first guesses that were played in a different octave than asked."""
    right = first_guesses(window)
    right = right[right["isCorrect"] == 1]
    return float((right["expectedMidi"] != right["guessedMidi"]).mean())


def last_new_melody(attempts: pd.DataFrame) -> pd.Timestamp:
    melodies = melodies_only(attempts)
    return melodies[melodies["ask_no"] == 0]["when"].max()


def settings_used(settings: pd.DataFrame, window: pd.DataFrame) -> pd.DataFrame:
    """Each key, scale and tempo the window was practiced in, with the day it first appears."""
    used = window.join(settings.set_index("sessionId"), on="sessionId")
    used["label"] = (used["keyRoot"].map(lambda root: NOTE_NAMES[int(root)]) + " "
                     + used["scaleType"] + ", " + used["bpm"].astype(int).astype(str) + " bpm")
    return used.groupby("label")["day"].min().sort_values().reset_index()
