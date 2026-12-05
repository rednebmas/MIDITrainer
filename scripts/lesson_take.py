"""What scripts/lesson-take.sh works out for a demo take: the lesson's id, the keys to strike, how long the
take lasts, and what the app kept of it.

    lesson_take.py id <bundle folder>
    lesson_take.py keys <file>
    lesson_take.py seconds <bundle folder> <section id> <takes> [tempo]
    lesson_take.py passes <section id> <takes> <database>…    exits 1 until that many whole passes are kept
"""
import json
import sqlite3
import sys
from pathlib import Path


def lesson(bundle: Path) -> dict:
    try:
        return json.loads((bundle / "lesson.json").read_text())
    except FileNotFoundError:
        raise SystemExit(f"{bundle} is no lesson bundle: it has no lesson.json")


def lesson_id(bundle: Path) -> str:
    return lesson(bundle)["id"]


def keys(written: str) -> str:
    """A list written by hand, `beat:key` with `#` before a comment, as LESSON_DEMO_STRIKES takes it."""
    return ",".join(pair for line in written.splitlines() for pair in line.split("#")[0].replace(",", " ").split())


def seconds(lesson: dict, section_id: str, takes: int, tempo: int | None) -> float:
    """The count-in bar and each time through."""
    sections = {section["id"]: section for section in lesson["sections"]}
    if section_id not in sections:
        raise SystemExit(f"The lesson has no section {section_id}. It has {', '.join(sections)}")
    section = sections[section_id]
    length = sum(bar["beats"] for bar in section["bars"])
    return (section["beatsPerBar"] + takes * length) * 60 / (tempo or section["tempo"])


def kept(databases: list[Path], section_id: str) -> list[dict]:
    """The bodies of the section's passes, whole and left partway, in the order they were played."""
    rows: list[tuple[float, str]] = []
    for database in databases:
        with sqlite3.connect(database) as db:
            if db.execute("SELECT 1 FROM sqlite_master WHERE name = 'lesson_result'").fetchone():
                rows += db.execute("SELECT at, body FROM lesson_result WHERE kind = 'pass' AND targetId = ?", [section_id])
    return [json.loads(body) for _, body in sorted(rows)]


def is_whole(body: dict) -> bool:
    return "leftAtBar" not in body


def told(body: dict) -> str:
    played = body.get("pass", body)
    missed = played["missedBars"]
    bars = body.get("bars")
    parts = [
        f"♩{played['tempo']}", f"share {played['share']:g}", "clean" if played["clean"] else "not clean",
        missed and f"short in bar{'s' * (len(missed) > 1)} {', '.join(map(str, missed))}",
        bars and f"bars {bars['from']} to {bars['to']}",
        "leftAtBar" in body and f"left at bar {body['leftAtBar']}",
        played.get("playAlong") and "keyboard playing along",
    ]
    return ", ".join(part for part in parts if part)


def main(command: str, *arguments: str) -> int:
    if command == "id":
        print(lesson_id(Path(arguments[0])))
    elif command == "keys":
        print(keys(Path(arguments[0]).read_text()))
    elif command == "seconds":
        bundle, section_id, takes, *tempo = arguments
        print(round(seconds(lesson(Path(bundle)), section_id, int(takes), int(tempo[0]) if tempo else None)))
    elif command == "passes":
        section_id, takes, *databases = arguments
        bodies = kept([Path(database) for database in databases], section_id)
        for body in bodies:
            print(f"{section_id}: {told(body)}")
        return 0 if sum(map(is_whole, bodies)) >= int(takes) else 1
    else:
        raise SystemExit(__doc__)
    return 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
