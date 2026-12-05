#!/bin/bash
# Run some of the unit tests, by class: scripts/test-only.sh SpotifyPlayerTests LessonKeysTests
# With no class it runs them all. Builds into build/sim of this checkout and prints the failures, or the count.
# Run outside the Bash sandbox. SIMULATOR picks the device by name (default: iPad Pro 11-inch (M5)).
set -uo pipefail
cd "$(dirname "$0")/.."

source scripts/simulator.sh
UDID="$(simulator_udid)" || exit 2

ONLY=()
for class in "$@"; do ONLY+=("-only-testing:MIDITrainerTests/$class"); done

mkdir -p build/sim
LOG=build/sim/test.log
xcodebuild test -project MIDITrainer.xcodeproj -scheme MIDITrainer -sdk iphonesimulator \
    -destination "id=$UDID" -derivedDataPath build/sim ${ONLY[@]+"${ONLY[@]}"} > "$LOG" 2>&1
STATUS=$?

grep -E ":[0-9]+:[0-9]+: error:|Test case .* failed" "$LOG" | sed -E "s|$PWD/||" | sort -u | head -60
echo "$(grep -cE "Test case .* passed" "$LOG") passed, $(grep -cE "Test case .* failed" "$LOG") failed, $(grep -cE "Test case .* skipped" "$LOG") skipped"
grep -E "\*\* TEST (SUCCEEDED|FAILED) \*\*" "$LOG" || tail -5 "$LOG"
exit $STATUS
