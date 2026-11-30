#!/bin/bash
# Put a learning deck (the songs Sam is learning) into MIDITrainer on one of his devices.
# The app takes the file in the next time it comes to the front, and sync carries the deck to
# the other device. The format is in docs/plans/learning-melody-bank.md.
#
# Usage: push-learning-deck.sh <deck.json> [ipad|iphone]   check the file, then push it (default: ipad)
#        push-learning-deck.sh --check <deck.json>         only check the file
#        push-learning-deck.sh --status [ipad|iphone]      print what the app made of the last push
#        push-learning-deck.sh --dry-run <deck.json> [ipad|iphone]   check, then print the push command
#
# Pushing and --status reach the device, so run them outside the Bash sandbox.
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPTS/devices.sh"

DECK_FILE=Documents/learning-deck.json
STATUS_FILE=Documents/learning-deck-status.json
WORK="${TMPDIR:-/tmp}"
WORK="${WORK%/}/miditrainer-learning-deck"

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

check() {
    local domain="$SCRIPTS/../MIDITrainer/Domain/Learning"
    mkdir -p "$WORK"
    swiftc -O -o "$WORK/check-learning-deck" \
        "$domain/LearningDeck.swift" "$domain/LearningDeckImport.swift" "$SCRIPTS/learning_deck/main.swift"
    "$WORK/check-learning-deck" "$1"
}

container() {
    xcrun devicectl device copy "$1" --device "$2" --timeout 60 \
        --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" --source "$3" --destination "$4"
}

# The app dates a deck by its file's modification time, so the copy that is pushed is stamped now.
stage() {
    mkdir -p "$WORK"
    cp "$1" "$WORK/learning-deck.json"
    touch "$WORK/learning-deck.json"
}

push() {
    local deck="$1" name="${2:-ipad}" udid
    udid="$(udid_for "$name")"
    check "$deck"
    stage "$deck"
    if [ "$DRY_RUN" = 1 ]; then
        echo "would run: xcrun devicectl device copy to --device $udid --timeout 60 --domain-type appDataContainer" \
            "--domain-identifier $BUNDLE_ID --source $WORK/learning-deck.json --destination $DECK_FILE"
        return
    fi
    container to "$udid" "$WORK/learning-deck.json" "$DECK_FILE" >/dev/null
    echo "✓ pushed to the $name. Open MIDI Trainer there (or switch back to it), then run: $0 --status $name"
}

status() {
    local name="${1:-ipad}" udid
    udid="$(udid_for "$name")"
    mkdir -p "$WORK"
    rm -f "$WORK/status.json"
    container from "$udid" "$STATUS_FILE" "$WORK/status.json" >/dev/null \
        || { echo "✗ no import has been recorded on the $name yet" >&2; exit 1; }
    cat "$WORK/status.json"; echo
}

DRY_RUN=0
case "${1:-}" in
    --check) [ $# -eq 2 ] || usage; check "$2" ;;
    --status) [ $# -le 2 ] || usage; status "${2:-}" ;;
    --dry-run) [ $# -ge 2 ] && [ $# -le 3 ] || usage; DRY_RUN=1; push "$2" "${3:-}" ;;
    ""|-*) usage ;;
    *) [ $# -le 2 ] || usage; push "$1" "${2:-}" ;;
esac
