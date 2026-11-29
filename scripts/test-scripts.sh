#!/bin/bash
# Run the unit tests for the practice-history scripts. Extra arguments go to unittest (e.g. -v).
set -euo pipefail
cd "$(dirname "$0")"
exec ./venv-python.sh -m unittest discover -s tests -t . "$@"
