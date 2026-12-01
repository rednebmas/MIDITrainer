#!/bin/bash
# Sam's devices, the app's bundle ID, and where copies of the practice DB are kept. Sourced, not run.
BUNDLE_ID=com.sambender.TheMIDITrainer
IPAD_UDID=00008027-001968EE0A87002E
IPHONE_UDID=00008140-001475CE3C13001C
PRACTICE_DB_DIR="${PRACTICE_DB_DIR:-$HOME/Library/Application Support/piano-coach}"

# devicectl can hang with "Timed out waiting for CoreDeviceService to fully initialize" until that service is
# restarted. launchd starts it again on the next request, so killing it is safe.
ensure_coredevice() {
    local out
    out="$(xcrun devicectl list devices 2>&1)" && return
    grep -q "CoreDeviceService" <<< "$out" || { echo "$out" >&2; return 1; }
    echo "CoreDeviceService was stuck; restarting it…" >&2
    pkill -x CoreDeviceService || true
    sleep 2
    xcrun devicectl list devices >/dev/null
}

udid_for() {
    case "$1" in
        ipad) echo "$IPAD_UDID" ;;
        iphone) echo "$IPHONE_UDID" ;;
        *) echo "unknown device '$1' (use ipad or iphone)" >&2; return 2 ;;
    esac
}
