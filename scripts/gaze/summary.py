"""Sum up a gaze log: how far ahead of the music Sam's eyes were, and where they jumped back.

Usage: python3 scripts/gaze/summary.py <gaze-log.jsonl>
"""
import collections
import json
import sys
from datetime import datetime

JUMP_BACK_BARS = 3


def read(path):
    with open(path) as handle:
        for text in handle:
            try:
                yield json.loads(text)
            except json.JSONDecodeError:
                continue


def summary(lines):
    readings = [line for line in lines if "event" not in line]
    playing = [line for line in readings if line.get("playing")]
    seen = [line for line in playing if line.get("face")]
    on_bar = [line for line in seen if line.get("lookingSection") == line["playing"] and line.get("musicBar")]
    ahead = collections.Counter(line["lookingBar"] - line["musicBar"] for line in on_bar)
    return {
        "readings": len(readings),
        "playing": len(playing),
        "face_share": share(len(seen), len(playing)),
        "on_a_bar_share": share(len(on_bar), len(seen)),
        "bars_ahead": dict(sorted(ahead.items())),
        "jumps_back": jumps_back(seen),
        "calibrations": [line.get("errorPoints") for line in lines if line.get("event") == "calibrated"],
    }


def share(part, whole):
    return round(part / whole, 3) if whole else None


def jumps_back(seen):
    """Times his eyes went back three bars or more in the section playing, as a start again would."""
    jumps, last = [], None
    for line in seen:
        bar = line.get("nearestBar")
        if bar is None:
            continue
        if last and last["playing"] == line["playing"] and last["nearestBar"] - bar >= JUMP_BACK_BARS:
            jumps.append({"at": clock(line["t"]), "from": last["nearestBar"], "to": bar, "music": line.get("musicBar")})
        last = line
    return jumps


def clock(seconds):
    return datetime.fromtimestamp(seconds).strftime("%Y-%m-%d %H:%M:%S")


def show(result):
    print(f"{result['readings']} readings, {result['playing']} while a section played")
    print(f"face seen {pct(result['face_share'])}, eyes on a bar of the section {pct(result['on_a_bar_share'])}")
    print("calibration error (points):", ", ".join(f"{e:.0f}" for e in result["calibrations"] if e is not None) or "none")
    total = sum(result["bars_ahead"].values())
    print("\nbars ahead of the music (eyes minus music):")
    for ahead, count in result["bars_ahead"].items():
        print(f"  {ahead:+3d}  {'#' * round(40 * count / total):40s} {pct(count / total)}")
    print(f"\njumps back of {JUMP_BACK_BARS}+ bars while playing: {len(result['jumps_back'])}")
    for jump in result["jumps_back"][-20:]:
        print(f"  {jump['at']}  bar {jump['from']} → {jump['to']}  (music on {jump['music']})")


def pct(value):
    return "–" if value is None else f"{value * 100:.0f}%"


if __name__ == "__main__":
    show(summary(list(read(sys.argv[1]))))
