#!/bin/bash
# Builds the app and packs it into build/Gloam-<version>.dmg
# (drag Gloam into Applications). Ad-hoc signed unless SIGN_IDENTITY is set (see build.sh);
# an ad-hoc build needs System Settings > Privacy & Security > Open Anyway on another Mac.
# For a notarized release use scripts/notarize.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
STAGE=build/dmg
DMG="build/Gloam-$VERSION.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/Gloam.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Gloam -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
if [ "${SIGN_IDENTITY:--}" != "-" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi
echo "Built $DMG"
