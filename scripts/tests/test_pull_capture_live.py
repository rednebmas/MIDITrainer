import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "pull-capture-live.sh"
OPEN = "20261130T023747002Z-73F90302-CD9F-4876-90A0-B8992177B87F.jsonl"
WAITING = "20261129T200000000Z-5B0C1A2E-0000-4000-8000-000000000001.jsonl"
CUT_OFF = '{"marker":"sessionStarted"}\n{"bytes":"8080903c64"}\n{"bytes":"80'

# Stands in for `xcrun devicectl`: the "device" is a folder holding recording/ and pending/.
FAKE_XCRUN = r"""#!/bin/bash
[ -z "${FAKE_ERROR:-}" ] || { echo "ERROR: $FAKE_ERROR"; exit 1; }
remote="Library/Application Support/midi-capture"
while [ $# -gt 0 ]; do
    case "$1" in
        files) listing=1 ;;
        --source) source="$2"; shift ;;
        --destination) destination="$2"; shift ;;
    esac
    shift
done
if [ -n "${listing:-}" ]; then
    echo "Name"
    if [ -n "${FAKE_LISTING:-}" ]; then echo "$FAKE_LISTING"; else (cd "$FAKE_DEVICE" && find . -type f | sed 's|^\./||'); fi
    exit 0
fi
file="$FAKE_DEVICE/${source#"$remote"/}"
[ -f "$file" ] || { echo "ERROR: no such file"; exit 1; }
cp "$file" "$destination"
"""

FAKE_CONVERTER = '#!/bin/bash\nfor file in "$@"; do echo "LISTED $(basename "$file")"; done\n'


class PullCaptureLiveTests(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp())
        self.device = self.root / "device"
        self.live = self.root / "live"
        for folder in ["recording", "pending"]:
            (self.device / folder).mkdir(parents=True)
        self.executable(self.root / "bin" / "xcrun", FAKE_XCRUN)
        self.executable(self.root / "memoryflash" / "scripts" / "midi-sessions.sh", FAKE_CONVERTER)

    def executable(self, path: Path, text: str) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        path.chmod(0o755)

    def pull(self, *arguments: str, **extra: str) -> subprocess.CompletedProcess[str]:
        environment = os.environ | extra | {
            "PATH": f"{self.root / 'bin'}:{os.environ['PATH']}",
            "FAKE_DEVICE": str(self.device),
            "CAPTURE_LIVE_DIR": str(self.live),
            "MEMORYFLASH_DIR": str(self.root / "memoryflash"),
        }
        return subprocess.run([str(SCRIPT), *arguments], env=environment, capture_output=True, text=True)

    def test_the_open_session_and_the_waiting_ones_are_copied_and_listed(self) -> None:
        (self.device / "recording" / OPEN).write_text(CUT_OFF)
        (self.device / "pending" / WAITING).write_text('{"marker":"sessionStarted"}\n')

        result = self.pull()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [f"LISTED {WAITING}", f"LISTED {OPEN}"])
        self.assertEqual((self.live / OPEN).read_text(), CUT_OFF, "a file cut off mid-line is copied as it is")
        self.assertTrue((self.device / "recording" / OPEN).exists(), "the device is only read")

    def test_an_unreachable_device_fails_with_one_line(self) -> None:
        result = self.pull(FAKE_ERROR="The device is not connected.")

        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertEqual(len(result.stderr.splitlines()), 1)
        self.assertIn("can't read MIDITrainer's capture files on the ipad", result.stderr)
        self.assertIn("ERROR: The device is not connected.", result.stderr)
        self.assertFalse(self.live.exists())

    def test_a_device_with_no_sessions_says_so(self) -> None:
        result = self.pull("iphone")

        self.assertEqual(result.returncode, 0)
        self.assertIn("No capture sessions on the iphone", result.stdout)

    def test_a_session_that_finished_after_it_was_listed_is_still_copied(self) -> None:
        (self.device / "pending" / OPEN).write_text("moved\n")

        result = self.pull(FAKE_LISTING=f"recording/{OPEN}")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.live / OPEN).read_text(), "moved\n")

    def test_a_session_uploaded_before_it_could_be_copied_is_reported_not_fatal(self) -> None:
        (self.device / "pending" / WAITING).write_text("kept\n")

        result = self.pull(FAKE_LISTING=f"recording/{OPEN}\npending/{WAITING}")

        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.splitlines(), [f"LISTED {WAITING}"])
        self.assertIn(f"{OPEN} left the ipad", result.stderr)

    def test_an_unknown_device_name_is_refused(self) -> None:
        self.assertEqual(self.pull("ipod").returncode, 2)


if __name__ == "__main__":
    unittest.main()
