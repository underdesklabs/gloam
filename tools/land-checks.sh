#!/usr/bin/env bash
# Fast checks run by the lander (land.sh) before the verifier. One line per check.
set -eu
cd "$(dirname "$0")/.."

# Status docs: cover page, docs/work items, decision log (the one work.py ships in studio-core; no CI here)
STUDIO_CORE="${STUDIO_CORE:-/Volumes/DATA/underdesklabs/studio-plugins/plugins/studio-core}"
if [ -f "$STUDIO_CORE/scripts/work.py" ]; then
  python3 "$STUDIO_CORE/scripts/work.py" --root . lint
else
  echo "land-checks: skipping work lint, $STUDIO_CORE/scripts/work.py not found"
fi
