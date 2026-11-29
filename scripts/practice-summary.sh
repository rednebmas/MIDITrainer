#!/bin/bash
# Print Sam's recent MIDITrainer practice and whether he is improving, from the device copies.
# Usage: practice-summary.sh [--pull] [--days N] [--weeks N] [db.sqlite…]
#   --pull  refresh the copies from the iPad and iPhone first (run outside the Bash sandbox)
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPTS/devices.sh"

if [ "${1:-}" = "--pull" ]; then
    shift
    "$SCRIPTS/pull-practice-db.sh" || true
fi

export PRACTICE_DB_DIR
exec "$SCRIPTS/venv-python.sh" "$SCRIPTS/practice_summary.py" "$@"
