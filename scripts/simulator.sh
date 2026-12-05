#!/bin/bash
# The Simulator the scripts run the app in, and the Debug app of this checkout built for it. Sourced from the
# checkout's root, not run. SIMULATOR picks the device by name.
SIMULATOR_NAME="${SIMULATOR:-iPad Pro 11-inch (M5)}"
SIMULATOR_APP=build/sim/Build/Products/Debug-iphonesimulator/MIDITrainer.app

simulator_udid() {
    local udid
    udid="$(xcrun simctl list devices available | grep -F "$SIMULATOR_NAME (" | head -1 | grep -oE '[0-9A-F-]{36}')"
    [ -n "$udid" ] || { echo "No simulator named $SIMULATOR_NAME" >&2; return 2; }
    echo "$udid"
}

# Builds into build/sim for the device with that UDID, with any build settings given after it, and prints
# only what went wrong.
build_for_simulator() {
    local udid="$1"
    shift
    mkdir -p build/sim
    xcodebuild build -project MIDITrainer.xcodeproj -scheme MIDITrainer -configuration Debug -sdk iphonesimulator \
        -destination "id=$udid" -derivedDataPath build/sim "$@" > build/sim/build.log 2>&1 \
        || { grep -E "error:" build/sim/build.log || tail -20 build/sim/build.log; return 1; }
}
