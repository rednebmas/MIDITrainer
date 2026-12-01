import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).parent.parent / "pull-audio-log.sh"
LOG = "".join(f"2026-12-01T08:19:{second:02d}.000Z event {second}\n" for second in range(30))

# Stands in for `xcrun devicectl`: the "device" is a folder holding the app's data container.
FAKE_XCRUN = r"""#!/bin/bash
[ -z "${FAKE_ERROR:-}" ] || { echo "ERROR: $FAKE_ERROR"; exit 1; }
while [ $# -gt 0 ]; do
    case "$1" in
        --source) source="$2"; shift ;;
        --destination) destination="$2"; shift ;;
    esac
    shift
done
[ -f "$FAKE_DEVICE/$source" ] || { echo "ERROR: no such file"; exit 1; }
cp "$FAKE_DEVICE/$source" "$destination"
"""


class PullAudioLogTests(unittest.TestCase):
    def setUp(self) -> None:
        self.root = Path(tempfile.mkdtemp())
        self.on_device = self.root / "device" / "Library" / "Application Support" / "audio-log.txt"
        self.on_device.parent.mkdir(parents=True)
        self.copies = self.root / "copies"
        xcrun = self.root / "bin" / "xcrun"
        xcrun.parent.mkdir()
        xcrun.write_text(FAKE_XCRUN)
        xcrun.chmod(0o755)

    def pull(self, *arguments: str, **extra: str) -> subprocess.CompletedProcess[str]:
        environment = os.environ | extra | {
            "PATH": f"{self.root / 'bin'}:{os.environ['PATH']}",
            "FAKE_DEVICE": str(self.root / "device"),
            "PRACTICE_DB_DIR": str(self.copies),
        }
        return subprocess.run([str(SCRIPT), *arguments], env=environment, capture_output=True, text=True)

    def test_the_last_lines_are_printed_and_the_whole_log_is_kept(self) -> None:
        self.on_device.write_text(LOG)

        result = self.pull("ipad", "3")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("times in UTC", result.stdout.splitlines()[0])
        self.assertEqual(result.stdout.splitlines()[1:], LOG.splitlines()[-3:])
        self.assertEqual((self.copies / "audio-log-ipad.txt").read_text(), LOG)
        self.assertEqual(self.on_device.read_text(), LOG, "the device is only read")

    def test_a_failed_pull_says_why_in_one_line_and_keeps_the_copy_before_it(self) -> None:
        self.on_device.write_text(LOG)
        self.pull()

        result = self.pull(FAKE_ERROR="The device is not connected.")

        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertEqual(len(result.stderr.splitlines()), 1)
        self.assertIn("can't read the audio log on the ipad", result.stderr)
        self.assertIn("ERROR: The device is not connected.", result.stderr)
        self.assertEqual((self.copies / "audio-log-ipad.txt").read_text(), LOG)

    def test_an_unknown_device_name_is_refused(self) -> None:
        self.assertEqual(self.pull("ipod").returncode, 2)


if __name__ == "__main__":
    unittest.main()
