#!/bin/bash
# Copy the gaze log off a device and sum it up: where Sam's eyes were on the lesson page beside the bar the
# music was on (debug builds, with "Eyes on" in a lesson's controls). The log is kept beside the practice DB
# copies, in ~/Library/Application Support/piano-coach/gaze-log-<device>.jsonl.
# Usage: scripts/gaze/pull.sh [ipad|iphone]   (default: ipad)
# Only reads from the device. Run outside the Bash sandbox: devicectl can't reach the devices inside it.
set -uo pipefail
HERE="$(dirname "$0")"
source "$HERE/../devices.sh"

device="${1:-ipad}"
udid="$(udid_for "$device")" || exit $?
copy="$PRACTICE_DB_DIR/gaze-log-$device.jsonl"

mkdir -p "$PRACTICE_DB_DIR"
# The app writes the log ten times a second while the eyes are on, and a copy caught mid-write fails: try again.
for attempt in 1 2 3 4 5; do
    log="$(xcrun devicectl device copy from --device "$udid" --timeout 60 \
        --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
        --source "Library/Application Support/gaze-log.jsonl" --destination "$copy.new" 2>&1)" && break
    rm -f "$copy.new"
done
[ -f "$copy.new" ] || {
    echo "✗ can't read the gaze log on the $device (unreachable, not a development build, or Eyes never turned on): $(echo "$log" | grep -m1 '^ERROR' || echo "$log" | tail -1)" >&2
    exit 1
}
mv -f "$copy.new" "$copy"
echo "Gaze log from the $device: $copy"
python3 -I "$HERE/summary.py" "$copy"
