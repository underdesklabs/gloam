# Gloam — state

Stage: prototype (since 2026-11-27) · Updated: 2026-11-29
Focus: release prep for a free, open-source, direct-download Mac utility (rename to Gloam, tests, icon, README, website page). Not a revenue product.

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
| Real screenshots for README and website | idea | needs the app running on Quang's Mac (asks first: it switches real sleep) |
| Product page `/gloam/` on underdesklabs.com | doing | built by an agent from `docs/ART.md`, not deployed |
| Developer ID signing, notarization, DMG on GitHub Releases | idea | existing Apple membership; Quang approves each step |
| Public repo + first release | idea | after the hand check, screenshots, page |
| Privileged helper with watchdog, Sparkle, Pro, Homebrew, translations | parked | not racing the competitors (DECISIONS "Gloam") |

## Next
- Quang hand-checks the signed build: first-run password dialog, switching on/off, notification on auto-off.
- Screenshots (light + dark) for README and the website page.
- Review the website page, then Quang approves the exact deploy command.
- Developer ID + notarize + DMG, then make the repo public and publish v0.1.0.

## Open questions
- Does Notification permission behave in an ad-hoc signed bundle (it needs a bundle id and a signed app)?
- Developer ID: use the existing Individual account (legal name shows in the Gatekeeper dialog).

## Decisions
- 2026-11-29: Free, MIT, open source, direct download; purpose is experience and a portfolio repo. No stop criterion: publish and leave it. Reasons: `_org/DECISIONS.md` "Gloam".
- 2026-11-29: Renamed LidAwake to Gloam (10+ same-name repos in the niche). Bundle `com.underdesklabs.gloam`, sudoers file `/etc/sudoers.d/gloam`.
- 2026-11-29: Keep the sudoers mechanism for now; a privileged helper is the later fix for the "killed app leaves the flag on" gap.
- 2026-11-29: Copyright line "Underdesk Labs" (default; Quang can change it).

## Done
- 2026-11-27: Prototype on the personal account: menu bar switch, timer, schedule, safety limits, DMG script.
- 2026-11-29: Moved to the org (`underdesklabs/gloam`, private); split into `GloamCore` + app + tests; fixed turn-off verification, DST, silent schedule end, unlimited-duration memory; notifications; hardened runtime; icon; docs.
