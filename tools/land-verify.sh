#!/usr/bin/env bash
# Default verifier for land.sh (studio-core flow-land).
set -euo pipefail
exec bash "$(dirname "$0")/../scripts/test.sh" "$@"
