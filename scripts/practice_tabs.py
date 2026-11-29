"""Progress numbers for the Sing and Tunerval tabs.

Sing: since hold-to-advance, a graded note was held within ±25 cents, so its
miss is small by construction; time to hold, wobble and skips show how hard
the note was to find.
Tunerval: difficultyCents is how small a mistuning the question asked Sam to
hear, and it shrinks as he answers right, so lower is better.
"""

import pandas as pd


def sing_days(sing: pd.DataFrame) -> pd.DataFrame:
    """Per practice day and drill: graded and skipped notes, mean miss and wobble, median hold."""
    notes = sing.assign(miss=sing["centerCents"].abs(),
                        graded=sing["outcome"] == "graded",
                        skipped=sing["outcome"] == "skipped")
    return notes.groupby(["day", "drill"]).agg(
        graded=("graded", "sum"), skipped=("skipped", "sum"), miss=("miss", "mean"),
        wobble=("wobbleCents", "mean"), hold=("secondsToHold", "median")).reset_index()


def harmony_intervals(sing: pd.DataFrame) -> pd.DataFrame:
    """Per Harmony interval and direction: attempts, skips, mean miss, median time to hold."""
    harmony = sing[sing["drill"] == "harmony"].dropna(subset=["intervalSemitones"])
    harmony = harmony.assign(miss=harmony["centerCents"].abs(),
                             skipped=harmony["outcome"] == "skipped")
    return harmony.groupby(["intervalSemitones", "direction"]).agg(
        attempts=("id", "size"), skipped=("skipped", "sum"), miss=("miss", "mean"),
        hold=("secondsToHold", "median")).reset_index()


def with_right_cents(tunerval: pd.DataFrame) -> pd.DataFrame:
    right = tunerval["isCorrect"] == 1
    return tunerval.assign(rightCents=tunerval["difficultyCents"].where(right))


def tunerval_days(tunerval: pd.DataFrame) -> pd.DataFrame:
    """Per practice day: answers, share right, mean mistuning asked, smallest one answered right."""
    return with_right_cents(tunerval).groupby("day").agg(
        answers=("id", "size"), right=("isCorrect", "mean"), asked=("difficultyCents", "mean"),
        best=("rightCents", "min"), seconds=("secondsToAnswer", "median")).reset_index()


def tunerval_intervals(tunerval: pd.DataFrame) -> pd.DataFrame:
    """Per interval: answers, the latest mistuning asked, and the smallest one answered right."""
    ordered = with_right_cents(tunerval).sort_values("when").groupby("intervalSemitones")
    return ordered.agg(answers=("id", "size"), latest=("difficultyCents", "last"),
                       best=("rightCents", "min")).reset_index()
