#!/bin/bash
# Builds the app and packs it into build/LidAwake-<version>.dmg
# (drag LidAwake into Applications). Not notarized: on another Mac, the first open
# needs System Settings > Privacy & Security > Open Anyway.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
STAGE=build/dmg
DMG="build/LidAwake-$VERSION.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/LidAwake.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname LidAwake -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
echo "Built $DMG"
