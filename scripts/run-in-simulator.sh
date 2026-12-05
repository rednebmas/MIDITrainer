#!/bin/bash
# Build the Debug app from this checkout and launch it in a Simulator, with any launch environment given as
# NAME=value arguments: scripts/run-in-simulator.sh SPOTIFY_DEMO=21,23
# A build setting is given as -NAME=value: scripts/run-in-simulator.sh -SPOTIFY_CLIENT_ID=abc
# Run outside the Bash sandbox. SIMULATOR picks the device by name (default: iPad Pro 11-inch (M5)).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/devices.sh

NAME="${SIMULATOR:-iPad Pro 11-inch (M5)}"
UDID="$(xcrun simctl list devices available | grep -F "$NAME (" | head -1 | grep -oE '[0-9A-F-]{36}')"
[ -n "$UDID" ] || { echo "No simulator named $NAME" >&2; exit 2; }

SETTINGS=()
for argument in "$@"; do
    case "$argument" in
        -*) SETTINGS+=("${argument#-}") ;;
        *) export "SIMCTL_CHILD_$argument" ;;
    esac
done

mkdir -p build/sim
xcodebuild build -project MIDITrainer.xcodeproj -scheme MIDITrainer -configuration Debug -sdk iphonesimulator \
    -destination "id=$UDID" -derivedDataPath build/sim ${SETTINGS[@]+"${SETTINGS[@]}"} > build/sim/build.log 2>&1 \
    || { grep -E "error:" build/sim/build.log || tail -20 build/sim/build.log; exit 1; }

xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" build/sim/Build/Products/Debug-iphonesimulator/MIDITrainer.app
xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID" > /dev/null
echo "✓ MIDITrainer $(git rev-parse --short HEAD) running in $NAME ($UDID)"
