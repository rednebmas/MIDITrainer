#!/bin/bash
# Build the Debug app from this checkout, uncommitted work included, then install and launch it on Sam's iPad.
# Switchboard's "Run on Sam's iPad" build (.switchboard/builds.json) runs this.
# Run outside the Bash sandbox: xcodebuild and devicectl can't reach the iPad inside it.
set -euo pipefail
cd "$(dirname "$0")/.."

IPAD="${1:-00008027-001968EE0A87002E}"
BUNDLE_ID=com.sambender.TheMIDITrainer
DERIVED=build/device
APP="$DERIVED/Build/Products/Debug-iphoneos/MIDITrainer.app"
mkdir -p "$DERIVED"

echo "[1/2] Building $(git rev-parse --short HEAD)…"
xcodebuild build -project MIDITrainer.xcodeproj -scheme MIDITrainer -configuration Debug \
    -destination "generic/platform=iOS" -derivedDataPath "$DERIVED" -allowProvisioningUpdates \
    > "$DERIVED/build.log" 2>&1 || { grep -E "error:" "$DERIVED/build.log" || tail -20 "$DERIVED/build.log"; exit 1; }

echo "[2/2] Installing…"
xcrun devicectl device install app --device "$IPAD" "$APP" >/dev/null
xcrun devicectl device process launch --device "$IPAD" --terminate-existing "$BUNDLE_ID" >/dev/null \
    && echo "✓ MIDITrainer $(git rev-parse --short HEAD) running on the iPad, built from $PWD" \
    || echo "✓ installed on the iPad (unlock it and open MIDI Trainer)"
