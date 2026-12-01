#!/bin/bash
# Print the audio log kept on a device: what the audio engine and the metronome's click did, each line with its
# time in UTC. Read it first when Sam says a sound was missing: it says whether the engine was running, where
# the sound was going and how loud, and whether each run of clicks reached the speaker or was dropped.
# Usage: pull-audio-log.sh [ipad|iphone] [lines]   (default: ipad, the last 200 lines)
# Only reads from the device. Needs a development-signed build on it. The whole log is kept beside the practice
# DB copies, in ~/Library/Application Support/piano-coach/audio-log-<device>.txt.
# Run outside the Bash sandbox: devicectl can't reach the devices inside it.
set -uo pipefail
source "$(dirname "$0")/devices.sh"

SOURCE="Library/Application Support/audio-log.txt"

device="${1:-ipad}"
lines="${2:-200}"
udid="$(udid_for "$device")" || exit $?
copy="$PRACTICE_DB_DIR/audio-log-$device.txt"

mkdir -p "$PRACTICE_DB_DIR"
log="$(xcrun devicectl device copy from --device "$udid" --timeout 60 \
    --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
    --source "$SOURCE" --destination "$copy.new" 2>&1)" || {
    rm -f "$copy.new"
    reason="$(echo "$log" | grep -m1 '^ERROR' || echo "$log" | tail -1)"
    echo "✗ can't read the audio log on the $device (unreachable, not a development build, or a build with no log yet): $reason" >&2
    exit 1
}
mv -f "$copy.new" "$copy"
echo "Audio log from the $device, times in UTC (now $(date -u +%H:%M) UTC, $(date +%H:%M) here). Whole log: $copy"
tail -n "$lines" "$copy"
