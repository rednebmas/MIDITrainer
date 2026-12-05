#!/bin/bash
# Build the Debug app from this checkout and launch it in a Simulator, with any launch environment given as
# NAME=value arguments: scripts/run-in-simulator.sh SPOTIFY_DEMO=21,23
# A build setting is given as -NAME=value: scripts/run-in-simulator.sh -SPOTIFY_CLIENT_ID=abc
# Run outside the Bash sandbox. SIMULATOR picks the device by name (default: iPad Pro 11-inch (M5)).
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/devices.sh
source scripts/simulator.sh

UDID="$(simulator_udid)" || exit 2

SETTINGS=()
for argument in "$@"; do
    case "$argument" in
        -*) SETTINGS+=("${argument#-}") ;;
        *) export "SIMCTL_CHILD_$argument" ;;
    esac
done

build_for_simulator "$UDID" ${SETTINGS[@]+"${SETTINGS[@]}"} || exit 1
xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" "$SIMULATOR_APP"
xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID" > /dev/null
echo "✓ MIDITrainer $(git rev-parse --short HEAD) running in $SIMULATOR_NAME ($UDID)"
