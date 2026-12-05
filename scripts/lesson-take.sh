#!/bin/bash
# Plays a take of one section of a lesson in a Simulator, on the demo keyboard, and prints what the app kept of
# each time through: its tempo, the share that counted, whether that is a clean pass, and the bars that fell short.
#   scripts/lesson-take.sh <bundle folder> <section id> [--keys <file>] [--tempo 72] [--takes 2] [--shot <png>]
# Without --keys it plays the notes as they are written. A keys file is what to strike in one time through:
# `beat:key`, the beat counted from the start of the section as a note's `beat` is in lesson.json and the key a
# MIDI number, with spaces, commas or new lines between them and `#` before a comment:
#     0:40 1:68      # bar 1: the root on the One, a chord tone on the mark
#     4:35 5.5:66
# --tempo plays it at another tempo than the section's own, and --takes that many times through (1).
# --shot saves the page as the last time through left it, with what counted in it still green.
# It builds this checkout, copies the bundle into the Simulator's copy of the app and leaves the Simulator
# running: shut it down when you are done (xcrun simctl shutdown <udid>). The click is muted.
# Run outside the Bash sandbox. SIMULATOR picks the device by name (default: iPad Pro 11-inch (M5)).
set -euo pipefail

absolute() { echo "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; }

[ $# -ge 2 ] || { echo "usage: lesson-take.sh <bundle folder> <section id> [--keys <file>] [--tempo N] [--takes N] [--shot <png>]" >&2; exit 2; }
BUNDLE="$(absolute "$1")"
SECTION="$2"
shift 2
KEYS="" TEMPO="" TAKES=1 SHOT=""
while [ $# -ge 2 ]; do
    case "$1" in
        --keys) KEYS="$(absolute "$2")" ;;
        --tempo) TEMPO="$2" ;;
        --takes) TAKES="$2" ;;
        --shot) mkdir -p "$(dirname "$2")"; SHOT="$(absolute "$2")" ;;
        *) echo "unknown option $1" >&2; exit 2 ;;
    esac
    shift 2
done

cd "$(dirname "$0")/.."
source scripts/devices.sh
source scripts/simulator.sh
take() { scripts/venv-python.sh scripts/lesson_take.py "$@"; }

LESSON="$(take id "$BUNDLE")"
SECONDS_LONG="$(take seconds "$BUNDLE" "$SECTION" "$TAKES" $TEMPO)"
export SIMCTL_CHILD_LESSON_DEMO=clean SIMCTL_CHILD_LESSON_DEMO_MUTE=1
export SIMCTL_CHILD_LESSON_DEMO_PLAY="$SECTION" SIMCTL_CHILD_LESSON_DEMO_TAKES="$TAKES"
[ -z "$TEMPO" ] || export SIMCTL_CHILD_LESSON_DEMO_TEMPO="$TEMPO"
[ -z "$KEYS" ] || export SIMCTL_CHILD_LESSON_DEMO_STRIKES="$(take keys "$KEYS")"

UDID="$(simulator_udid)" || exit 2
build_for_simulator "$UDID" || exit 1
xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" "$SIMULATOR_APP"
DATA="$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)"
mkdir -p "$DATA/Library/Application Support/Lessons/$LESSON"
cp -R "$BUNDLE/" "$DATA/Library/Application Support/Lessons/$LESSON/"

LAUNCHED="$(mktemp)"
trap 'rm -f "$LAUNCHED"' EXIT
xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE_ID" > /dev/null
# The app has to be up before it can be handed the lesson to open.
sleep 3
xcrun simctl openurl "$UDID" "miditrainer://lesson/$LESSON"

# Prints the passes this launch has kept, and fails until the takes asked for are among them.
kept() {
    local databases=() database
    while IFS= read -r -d '' database; do databases+=("$database"); done \
        < <(find "$DATA/tmp" -name 'lesson-demo-*.sqlite' -newer "$LAUNCHED" -print0)
    take passes "$SECTION" "$TAKES" ${databases[@]+"${databases[@]}"}
}

for (( waited = 0; waited < SECONDS_LONG + 30; waited += 2 )); do
    sleep 2
    ! kept > /dev/null || break
done
kept || { echo "✗ $SECTION: $TAKES whole time(s) through were not kept in $(( SECONDS_LONG + 30 )) s" >&2; exit 1; }
if [ -n "$SHOT" ]; then
    sleep 1
    xcrun simctl io "$UDID" screenshot "$SHOT" > /dev/null 2>&1
    echo "screenshot: $SHOT"
fi
echo "✓ MIDITrainer $(git rev-parse --short HEAD) in $SIMULATOR_NAME ($UDID), left running"
