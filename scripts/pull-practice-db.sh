#!/bin/bash
# Copy the live practice database off Sam's iPad and iPhone for scripts/practice-summary.sh.
# Usage: pull-practice-db.sh [ipad|iphone]…   (default: both)
# Only reads from the device. A failed pull prints one line and keeps the previous copy.
# Run outside the Bash sandbox: devicectl can't reach the devices inside it.
set -uo pipefail
source "$(dirname "$0")/devices.sh"

SOURCE=Documents/miditrainer.sqlite
ATTEMPTS=3

udid_for() {
    case "$1" in
        ipad) echo "$IPAD_UDID" ;;
        iphone) echo "$IPHONE_UDID" ;;
        *) echo "pull-practice-db: unknown device '$1' (use ipad or iphone)" >&2; return 2 ;;
    esac
}

destination_for() {
    [ "$1" = ipad ] && echo "$PRACTICE_DB_DIR/miditrainer.sqlite" || echo "$PRACTICE_DB_DIR/miditrainer-$1.sqlite"
}

copy_once() {
    xcrun devicectl device copy from --device "$1" --timeout 60 \
        --domain-type appDataContainer --domain-identifier "$BUNDLE_ID" \
        --source "$SOURCE" --destination "$2" 2>&1
}

is_intact() {
    [ "$(sqlite3 -readonly "$1" 'PRAGMA integrity_check;' 2>/dev/null)" = ok ]
}

fetch() {
    local udid="$1" staged="$2" log=""
    for _ in $(seq "$ATTEMPTS"); do
        rm -f "$staged"
        log="$(copy_once "$udid" "$staged")" || break
        is_intact "$staged" && return 0
        log="ERROR: the copy failed SQLite's integrity check $ATTEMPTS times (was the app writing?)"
    done
    echo "$log" | grep -m1 '^ERROR' || echo "$log" | tail -1
    return 1
}

pull() {
    local name="$1" udid dest staging reason failed=0
    udid="$(udid_for "$name")" || exit $?
    dest="$(destination_for "$name")"
    mkdir -p "$PRACTICE_DB_DIR"
    staging="$(mktemp -d "$PRACTICE_DB_DIR/.pull.XXXXXX")"
    if reason="$(fetch "$udid" "$staging/db.sqlite")"; then
        chmod 600 "$staging/db.sqlite" && touch "$staging/db.sqlite" && mv -f "$staging/db.sqlite" "$dest"
        echo "✓ $name practice DB copied to $dest"
    else
        echo "✗ $name pull failed, previous copy kept: $reason" >&2
        failed=1
    fi
    rm -f "$staging/db.sqlite"; rmdir "$staging"
    return $failed
}

[ $# -gt 0 ] || set -- ipad iphone
status=0
for name in "$@"; do pull "$name" || status=1; done
exit $status
