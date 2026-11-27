#!/bin/bash
# Builds LidAwake.app into build/ (ad-hoc signed, runs only on this kind of Mac).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64

APP=build/LidAwake.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/arm64-apple-macosx/release/LidAwake "$APP/Contents/MacOS/LidAwake"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
echo "Built $APP"
