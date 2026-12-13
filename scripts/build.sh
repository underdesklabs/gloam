#!/bin/bash
# Builds Gloam.app into build/ with the hardened runtime.
# Ad-hoc signed by default; for a release set SIGN_IDENTITY to the Developer ID certificate,
# e.g. SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" (scripts/notarize.sh does it).
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64

APP=build/Gloam.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/arm64-apple-macosx/release/Gloam "$APP/Contents/MacOS/Gloam"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Notarization requires the hardened runtime and, for a real identity, a secure timestamp.
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
if [ "$SIGN_IDENTITY" = "-" ]; then
    codesign --force --options runtime --sign - "$APP"
else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $APP"
