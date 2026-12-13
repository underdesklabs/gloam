#!/bin/bash
# Release build: signs the app and the DMG with Developer ID, has Apple notarize the DMG,
# staples the ticket and checks that Gatekeeper accepts it.
#
# This uploads the DMG to Apple's notary service (the only network step in this repo).
#
# One-time setup on the release Mac:
#   1. A "Developer ID Application" certificate in the login keychain
#      (Xcode > Settings > Accounts > Manage Certificates > + > Developer ID Application).
#   2. notarytool credentials stored in the keychain under a profile name:
#      xcrun notarytool store-credentials gloam-notary --apple-id <id> --team-id <TEAMID>
#      (asks for an app-specific password from account.apple.com).
#
# Usage: ./scripts/notarize.sh            (identity found in the keychain, profile gloam-notary)
#        SIGN_IDENTITY="Developer ID Application: ..." NOTARY_PROFILE=name ./scripts/notarize.sh
set -euo pipefail
cd "$(dirname "$0")/.."

NOTARY_PROFILE="${NOTARY_PROFILE:-gloam-notary}"
if [ -z "${SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY=$(security find-identity -v -p codesigning \
        | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
fi
if [ -z "$SIGN_IDENTITY" ]; then
    echo "No Developer ID Application certificate in the keychain (see the header of this script)." >&2
    exit 1
fi
export SIGN_IDENTITY
echo "Signing as: $SIGN_IDENTITY"

./scripts/make-dmg.sh

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
DMG="build/Gloam-$VERSION.dmg"

codesign --verify --strict --deep build/Gloam.app
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
(cd build && shasum -a 256 "Gloam-$VERSION.dmg" > SHA256SUMS)
echo "Notarized $DMG"
