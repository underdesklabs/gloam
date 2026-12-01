---
title: Developer ID signing and notarization (v0.1.1)
status: blocked
kind: task
priority: p2
needs: quang
blocked_by: Quang creates a Developer ID Application certificate and an app-specific password on the Apple site
updated: 2026-12-01
---
# Developer ID signing and notarization (v0.1.1)
## Decisions
none (open: Developer ID would use the existing Individual account, so the legal name shows in the Gatekeeper dialog; Quang to confirm)
## Done
- v0.1.0 ships as a hardened-runtime, ad-hoc signed bundle with icon (`scripts/build.sh`), GitHub Release pre-release with DMG + SHA256SUMS.
## Next
### Goal
Get a Developer ID Application certificate and notarytool credentials (Quang), then sign, notarize and release v0.1.1; update the Install notes in README and on the site (release switches in `website/src/products/gloam/config.ts`).
### Done when
v0.1.1 DMG is signed with Developer ID, notarized and stapled; README and the site page match.
## Open findings
none
