---
title: Developer ID signing and notarization (v0.1.1)
status: done
kind: task
priority: p2
needs: agent
updated: 2026-12-13
---
# Developer ID signing and notarization (v0.1.1)
## Done
- 2026-12-13: certificate "Developer ID Application: Hong Quang Nguyen (3VLFQFGM5P)" created on developer.apple.com
  (expires 2028-01-12; private key only in the login keychain of the M2 Pro). notarytool profile `gloam-notary` uses
  the studio App Store Connect API key (`_org/SERVICES.md` "asc-api").
- v0.1.1 notarized (submission f05081f6-1b97-4adf-957b-f1661176c37b, Accepted), stapled, released on GitHub as a
  pre-release with DMG + SHA256SUMS.txt; the downloaded asset passes Gatekeeper as "Notarized Developer ID".
## Next
- Website `/gloam/` still links v0.1.0 and shows the "not notarized" note: update `website/src/products/gloam/`
  (config.ts download URL, drop `notNotarized`) and deploy with Quang's go (skill `web-cloudflare-deploy`).
