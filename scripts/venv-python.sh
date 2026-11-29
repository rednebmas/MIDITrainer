#!/bin/bash
# Run Python with the analysis scripts' dependencies (scripts/requirements.txt).
# Usage: venv-python.sh <python args…>
# The first run builds the venv in ~/.miditrainer/venv and needs the network, so run it outside the Bash sandbox.
set -euo pipefail
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
VENV="$HOME/.miditrainer/venv"

if [ ! -x "$VENV/bin/python" ] || [ "$SCRIPTS/requirements.txt" -nt "$VENV/installed" ]; then
    python3 -m venv "$VENV" >&2
    "$VENV/bin/pip" install --quiet --disable-pip-version-check -r "$SCRIPTS/requirements.txt" >&2
    touch "$VENV/installed"
fi

exec "$VENV/bin/python" "$@"
