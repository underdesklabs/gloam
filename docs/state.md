# Gloam — state

Stage: live (v0.1.0 pre-release, 2026-11-29) · Updated: 2026-11-29
Focus: released as a free, open-source, direct-download pre-release (ad-hoc signed). Next real step is a notarized build; otherwise light maintenance only.

## Features
| Feature | Status | Notes |
|---|---|---|
| Menu bar switch: Off / On (1/2/4/8 h, unlimited) / Schedule (one weekly window) | done | popover + settings window |
| Safety: battery floor, thermal stop, quit/shutdown restore, crash-flag cleanup | done | `SafetyPolicy`, `AwakeController` |
| Verify that switch-off really restored sleep (read back, retry once, note) | done | fixed 2026-11-29 |
| Notification when the app restores sleep by itself | done | `SystemNotifier`; not yet checked by hand on the signed app |
| DST-correct schedule times | done | tests on America/New_York 2026-03-08 / 2026-11-01 |
| Unit tests (60, fakes only) | done | `./scripts/test.sh` needs the Xcode toolchain |
| App icon "Dusk dial" + reproducible build | done | `docs/ART.md`, `scripts/icon/` |
| Hardened-runtime ad-hoc signed bundle with icon | done | `scripts/build.sh` |
| LICENSE (MIT), README, CLAUDE.md, architecture doc | done | |
| Popover images for README and website | done | rendered from the real SwiftUI views with fake data (inactive-window colors); real screenshots later |
| Product page `/gloam/` + privacy (en/vi/ja) + support on underdesklabs.com | done | deployed 2026-11-29 in the "Coming soon" state; release switches in `website/src/products/gloam/config.ts` |
| Developer ID signing + notarization | idea | needs a Developer ID Application certificate and an app-specific password (Quang creates them on the Apple site); then v0.1.1 |
| Public repo + first release | done | repo public, GitHub Release v0.1.0 (pre-release) with DMG + SHA256SUMS; site page live 2026-11-29 |
| Privileged helper with watchdog, Sparkle, Pro, Homebrew, translations | parked | not racing the competitors (DECISIONS "Gloam") |

## Next
- Get a Developer ID Application certificate and notarytool credentials (Quang), then sign, notarize and release v0.1.1; update the Install notes in README and on the site.
- Fill the privacy page placeholders (legal name, dates, contact) with Quang; the same placeholders exist on the live Flingus Circus page.
- Real screenshots (Accessibility and Screen Recording are not granted to the agent terminal) when Quang wants them.

## Open questions
- Does the notification on auto-off appear in an ad-hoc signed bundle? Not checked on a real run (the Mac stayed on AC power, so no battery stop was triggered).
- Developer ID: use the existing Individual account (legal name shows in the Gatekeeper dialog).

## Decisions
- 2026-11-29: Free, MIT, open source, direct download; purpose is experience and a portfolio repo. No stop criterion: publish and leave it. Reasons: `_org/DECISIONS.md` "Gloam".
- 2026-11-29: Renamed LidAwake to Gloam (10+ same-name repos in the niche). Bundle `com.underdesklabs.gloam`, sudoers file `/etc/sudoers.d/gloam`.
- 2026-11-29: Keep the sudoers mechanism for now; a privileged helper is the later fix for the "killed app leaves the flag on" gap.
- 2026-11-29: Copyright line "Underdesk Labs" (default; Quang can change it).

## Done
- 2026-11-29: Real checks on the signed app: real power layer PASS 7/7 (sudo + pmset), launch without crash, Off-On-Off through the UI, first-run password dialog installed /etc/sudoers.d/gloam with exactly the two pmset commands. Released v0.1.0 and published the site page.
- 2026-11-27: Prototype on the personal account: menu bar switch, timer, schedule, safety limits, DMG script.
- 2026-11-29: Moved to the org (`underdesklabs/gloam`, private); split into `GloamCore` + app + tests; fixed turn-off verification, DST, silent schedule end, unlimited-duration memory; notifications; hardened runtime; icon; docs.
