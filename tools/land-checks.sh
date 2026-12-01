#!/usr/bin/env bash
# Fast checks run by the lander (land.sh) before the verifier. One line per check.
set -eu
cd "$(dirname "$0")/.."

# Status docs: cover page, docs/work items, decision log, landing log (rules: tools/work.py header)
python3 -I tools/work.py lint
# Vendored copies (tools/work.py): fail on hand edits (refresh: tools/sync-vendored.sh)
bash tools/sync-vendored.sh --check
