#!/bin/bash
# Copy the MIDI capture sessions still on a device (the one being written and any waiting to upload),
# turn each into a MIDI file and list them: start, last event, notes, markers, open or ended.
# Usage: pull-capture-live.sh [ipad|iphone]   (default: ipad)
# Only reads from the device. A session copied while the app is writing it can end mid-line; that is expected.
# Needs a development-signed build on the device, and the Memory Flash checkout, whose converter it uses
# (MEMORYFLASH_DIR, default ~/code/memoryflash). Copies go to ~/Library/Application Support/piano-coach/midi/live.
# Run outside the Bash sandbox: devicectl can't reach the devices inside it.
set -uo pipefail
source "$(dirname "$0")/devices.sh"

REMOTE="Library/Application Support/midi-capture"
LIVE_DIR="${CAPTURE_LIVE_DIR:-$PRACTICE_DB_DIR/midi/live}"
CONVERTER="${MEMORYFLASH_DIR:-$HOME/code/memoryflash}/scripts/midi-sessions.sh"
SESSION_FILE='[0-9]{8}T[0-9]+Z-[0-9A-Fa-f-]{36}\.jsonl'

device="${1:-ipad}"
udid="$(udid_for "$device")" || exit $?

reason_in() {
    echo "$1" | grep -m1 '^ERROR' || echo "$1" | tail -1
}

# Names are read from the JSON listing as well as the table, which may shorten a long name.
sessions_on_device() {
    local listing json
    json="$(mktemp)"
    listing="$(xcrun devicectl device info files --device "$udid" --timeout 60 --json-output "$json" \
        --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" --subdirectory "$REMOTE" 2>&1)" || {
        echo "✗ can't read MIDITrainer's capture files on the $device (unreachable, or not a development build): $(reason_in "$listing")" >&2
        return 1
    }
    { cat "$json"; echo "$listing"; } | { grep -oE "$SESSION_FILE" || true; } | sort -u
}

copy_session() {
    xcrun devicectl device copy from --device "$udid" --timeout 120 \
        --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
        --source "$REMOTE/$1/$2" --destination "$3" >/dev/null 2>&1
}

# The session being written is in recording, finished ones in pending; one can move between listing and copying.
pull() {
    local name="$1" staged="$2/$1"
    copy_session recording "$name" "$staged" || copy_session pending "$name" "$staged" || return 1
    mv -f "$staged" "$LIVE_DIR/$name"
}

names="$(sessions_on_device)" || exit 1
[ -n "$names" ] || { echo "No capture sessions on the $device: nothing recorded, or everything has been uploaded."; exit 0; }

mkdir -p "$LIVE_DIR"
staging="$(mktemp -d)"
pulled=()
while read -r name; do
    if pull "$name" "$staging"; then
        pulled+=("$LIVE_DIR/$name")
    else
        echo "✗ $name left the $device before it could be copied (uploaded meanwhile)" >&2
    fi
done <<< "$names"

[ ${#pulled[@]} -gt 0 ] || exit 1
[ -x "$CONVERTER" ] || { echo "✗ copied ${#pulled[@]} session(s) to $LIVE_DIR, but the converter is missing: $CONVERTER" >&2; exit 1; }
exec "$CONVERTER" "${pulled[@]}"
