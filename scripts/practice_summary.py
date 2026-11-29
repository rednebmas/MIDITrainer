"""Print Sam's recent MIDITrainer practice and whether he is improving.

Run through practice-summary.sh, which supplies the dependencies and the
folder of device copies that pull-practice-db.sh maintains.
"""

import argparse
import os
import sys
from pathlib import Path

import pandas as pd

from history_data import PACIFIC
from practice_activity import device_name, load_history
from practice_report import summary_lines


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("databases", nargs="*", type=Path,
                        help="DB copies to read (default: every miditrainer*.sqlite in $PRACTICE_DB_DIR)")
    parser.add_argument("--days", type=int, default=14, help="days in the day-by-day list")
    parser.add_argument("--weeks", type=int, default=8, help="practiced weeks in the progress table")
    parser.add_argument("--now", type=pd.Timestamp, help="Pacific time to report as of (default: now)")
    return parser.parse_args()


def device_copies() -> list[Path]:
    folder = Path(os.environ.get("PRACTICE_DB_DIR", "."))
    return sorted(folder.glob("miditrainer*.sqlite"), key=device_name)


def main() -> None:
    args = parse_args()
    databases = args.databases or device_copies()
    if not databases:
        sys.exit("practice-summary: no DB copies found; run scripts/pull-practice-db.sh first")
    now = args.now or pd.Timestamp.now(tz=PACIFIC).tz_localize(None)
    histories = [load_history(path) for path in databases]
    print("\n".join(summary_lines(histories, now, args.days, args.weeks)))


if __name__ == "__main__":
    main()
