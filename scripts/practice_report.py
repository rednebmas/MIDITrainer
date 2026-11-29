"""Plain-text practice summary: sources, the last days, then each tab's progress."""

from itertools import groupby

import pandas as pd

from intervals import INTERVAL_NAMES
from practice_activity import (IDLE_GAP_SECONDS, ROLLOVER, PracticeHistory, daily_activity,
                               events, newest_row, practice_date)
from practice_report_weekly import practice_tab_lines
from practice_tabs import harmony_intervals, sing_days, tunerval_days, tunerval_intervals

SINGULAR = {"melodies": "melody", "interval drills": "interval drill",
            "notes": "note", "answers": "answer", "days": "day"}
RECENT_ROWS = 6
NO_PRACTICE = "no practice"


def counted(count: int, unit: str) -> str:
    return f"{count} {SINGULAR[unit] if count == 1 else unit}"


def source_line(history: PracticeHistory, today: pd.Timestamp) -> str:
    newest = newest_row(history)
    copied = f"copied off the device {history.copied_at:%Y-%m-%d %H:%M}"
    if pd.isna(newest):
        return f"  {history.device:<7} nothing recorded · {copied}"
    age = (today - practice_date(newest)).days
    ago = "today" if age == 0 else f"{counted(age, 'days')} ago"
    return f"  {history.device:<7} newest row {newest:%a %Y-%m-%d %H:%M} ({ago}) · {copied}"


def tab_text(rows: pd.DataFrame) -> str:
    minutes = rows["minutes"].iloc[0]
    spent = "<1 min" if minutes < 1 else f"{minutes:.0f} min"
    asked = ", ".join(counted(row["count"], row["unit"]) for _, row in rows.iterrows())
    return f"{rows['tab'].iloc[0]} {spent} ({asked})"


def day_text(rows: pd.DataFrame) -> str:
    devices = []
    for device, on_device in rows.groupby("device"):
        tabs = [tab_text(tab_rows) for _, tab_rows in on_device.groupby("tab")]
        devices.append(f"{device}: " + " · ".join(tabs))
    return " | ".join(devices) or NO_PRACTICE


def span_text(newest_first: list[pd.Timestamp]) -> str:
    newest, oldest = newest_first[0], newest_first[-1]
    if newest == oldest:
        return f"{newest:%a %m-%d}"
    return f"{oldest:%a %m-%d} to {newest:%a %m-%d} ({len(newest_first)} days)"


def daily_lines(activity: pd.DataFrame, today: pd.Timestamp, days: int) -> list[str]:
    shown = pd.date_range(end=today, periods=days)[::-1]
    texts = [(day, day_text(activity[activity["day"] == day])) for day in shown]
    runs = groupby(texts, key=lambda pair: pair[1] == NO_PRACTICE or pair[0])
    lines = [f"  {span_text([day for day, _ in run])}  {run[0][1]}"
             for run in (list(run) for _, run in runs)]
    practiced = sum(text != NO_PRACTICE for _, text in texts)
    hour = ROLLOVER.components.hours
    title = (f"LAST {days} DAYS, newest first (a day runs {hour}am to {hour}am Pacific; minutes "
             f"skip idle gaps over {IDLE_GAP_SECONDS // 60} min): practiced on {practiced} of them")
    return [title, *lines]


def cents(value: float) -> str:
    return "–" if pd.isna(value) else f"{value:.0f}c"


def seconds(value: float) -> str:
    return "–" if pd.isna(value) else f"{value:.1f}s"


def sing_lines(histories: list[PracticeHistory]) -> list[str]:
    days = pd.concat([sing_days(h.sing).assign(device=h.device) for h in histories])
    lines = [f"  {row['day']:%Y-%m-%d}  {row['device']:<7} {row['drill']:<10} "
             f"{int(row['graded'])} held, {int(row['skipped'])} skipped · miss {cents(row['miss'])}"
             f" · wobble {cents(row['wobble'])} · hold {seconds(row['hold'])}"
             for _, row in days.sort_values("day").tail(RECENT_ROWS)[::-1].iterrows()]
    harmony = pd.concat([harmony_intervals(h.sing) for h in histories])
    lines += [f"  Harmony {INTERVAL_NAMES[int(row['intervalSemitones'])]} {row['direction']}: "
              f"{int(row['attempts'])} tries, {int(row['skipped'])} skipped · miss "
              f"{cents(row['miss'])} · hold {seconds(row['hold'])}" for _, row in harmony.iterrows()]
    title = ("SING, newest first (miss = mean cents off the note's center; "
             "hold = median seconds to find and hold it)")
    return [title, *lines] if lines else []


def tunerval_lines(histories: list[PracticeHistory]) -> list[str]:
    days = pd.concat([tunerval_days(h.tunerval).assign(device=h.device) for h in histories])
    lines = [f"  {row['day']:%Y-%m-%d}  {row['device']:<7} {counted(int(row['answers']), 'answers')}"
             f" · {row['right']:.0%} right · asked at {cents(row['asked'])} · best right "
             f"{cents(row['best'])} · {seconds(row['seconds'])} to answer"
             for _, row in days.sort_values("day").tail(RECENT_ROWS)[::-1].iterrows()]
    for history in histories:
        lines += [f"  {history.device} {INTERVAL_NAMES[int(row['intervalSemitones'])]}: "
                  f"{counted(int(row['answers']), 'answers')}, latest asked at {cents(row['latest'])}, "
                  f"best right {cents(row['best'])}"
                  for _, row in tunerval_intervals(history.tunerval).iterrows()]
    title = "TUNERVAL, newest first (cents = how small a mistuning he was asked to hear; lower is better)"
    return [title, *lines] if lines else []


def summary_lines(histories: list[PracticeHistory], now: pd.Timestamp, days: int,
                  weeks: int) -> list[str]:
    today = practice_date(now)
    activity = daily_activity(pd.concat([events(h) for h in histories]))
    sections = [
        [f"MIDITrainer practice as of {now:%a %Y-%m-%d %H:%M} Pacific",
         *(source_line(h, today) for h in histories)],
        daily_lines(activity, today, days),
        *(practice_tab_lines(h, weeks, today) for h in histories),
        sing_lines(histories),
        tunerval_lines(histories),
    ]
    return [line for section in sections if section for line in [*section, ""]][:-1]
