---
title: Developer ID signing and notarization (v0.1.1)
status: blocked
kind: task
priority: p2
needs: quang
blocked_by: Quang creates a Developer ID Application certificate and stores notarytool credentials (steps in scripts/notarize.sh)
updated: 2026-12-13
---
# Developer ID signing and notarization (v0.1.1)
## Decisions
none (open: Developer ID would use the existing Individual account, so the legal name shows in the Gatekeeper dialog; Quang to confirm)
## Done
- v0.1.0 ships as a hardened-runtime, ad-hoc signed bundle with icon (`scripts/build.sh`), GitHub Release pre-release with DMG + SHA256SUMS.
- 2026-12-13: `scripts/notarize.sh` added (Developer ID sign of app and DMG, notarytool submit, staple, Gatekeeper check); `build.sh` / `make-dmg.sh` take `SIGN_IDENTITY`. Not run yet: the keychain on the M2 Pro holds only Apple Development and Apple Distribution certificates, no Developer ID Application.
## Next
### Goal
Get a Developer ID Application certificate and notarytool credentials (Quang; one-time steps in the header of `scripts/notarize.sh`), bump the version to 0.1.1 in `Resources/Info.plist`, run `scripts/notarize.sh`, release v0.1.1; update the Install notes in README and on the site (release switches in `website/src/products/gloam/config.ts`).
### Done when
v0.1.1 DMG is signed with Developer ID, notarized and stapled; README and the site page match.
## Open findings
none
