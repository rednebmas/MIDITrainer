#!/bin/bash
# Sam's devices, the app's bundle ID, and where copies of the practice DB are kept. Sourced, not run.
BUNDLE_ID=com.sambender.TheMIDITrainer
IPAD_UDID=00008027-001968EE0A87002E
IPHONE_UDID=00008140-001475CE3C13001C
PRACTICE_DB_DIR="${PRACTICE_DB_DIR:-$HOME/Library/Application Support/piano-coach}"

udid_for() {
    case "$1" in
        ipad) echo "$IPAD_UDID" ;;
        iphone) echo "$IPHONE_UDID" ;;
        *) echo "unknown device '$1' (use ipad or iphone)" >&2; return 2 ;;
    esac
}
