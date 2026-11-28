#!/bin/bash
# Runs the unit tests. swift-testing needs the Xcode toolchain: with only the
# Command Line Tools selected (xcode-select -p), SwiftPM cannot find the Testing
# module and the test target fails to build. This picks Xcode for this run only
# and leaves the system-wide selection alone.
set -euo pipefail
cd "$(dirname "$0")/.."

XCODE=/Applications/Xcode.app/Contents/Developer
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "$XCODE" ]; then
    export DEVELOPER_DIR="$XCODE"
fi
exec swift test "$@"
