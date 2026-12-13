# Gloam

Free, open-source (MIT) macOS menu bar app: keeps an Apple Silicon MacBook awake with the lid closed (`pmset -a disablesleep`). Sun icon = kept awake, moon = normal sleep. Modes: Off / On (timer) / Schedule (one weekly window). Part of Underdesk Labs; goal is experience and a portfolio repo, not revenue (`_org/DECISIONS.md` "Gloam"). Formerly `lid-awake` / LidAwake.

## Stack
- Swift 6.2, SwiftPM, SwiftUI + AppKit, macOS 13+, arm64 only. No third-party dependencies. No network code (keep it that way; the privacy page says so).
- Not a Godot product: studio plugin `studio-core` only. Distributed as a Developer ID signed, notarized DMG (`scripts/notarize.sh`), never the Mac App Store (sandbox forbids `sudo`/`pmset`).

## Commands
```sh
./scripts/test.sh         # unit tests; selects Xcode for this run (swift-testing needs it)
./scripts/build.sh        # build/Gloam.app (arm64, hardened runtime, ad-hoc signed)
./scripts/make-dmg.sh     # build/Gloam-<version>.dmg
./scripts/notarize.sh     # release: Developer ID sign + notarize + staple (uploads to Apple; Quang's go)
./scripts/icon/make-icon.sh   # rebuild the icon from its geometry (needs Chrome)
```

## Safety rules for agents
- Never run `sudo`, `pmset` with a write flag, `scripts/install-sudoers.sh`, `scripts/uninstall.sh`, or launch `Gloam.app` without Quang's go: they change this Mac's real sleep behavior. Tests use fakes only.
- Never add a network call, analytics or auto-update without a recorded decision.

## Layout
`Sources/GloamCore` logic (tested) · `Sources/Gloam` app shell · `Tests/GloamCoreTests` · `Resources` plist + icon · `scripts` · `docs` · `tools` (`land-checks.sh`).

## Tunables
All in `Sources/GloamCore/Config.swift` (tick interval, durations, battery floors, defaults). Never inline a changeable value.

## Read before…
- `docs/state.md` (cover page), `docs/work/<slug>.md` (open items; `python3 "${STUDIO_CORE:-/Volumes/DATA/underdesklabs/studio-plugins/plugins/studio-core}/scripts/work.py" --root . board`; read the item before touching it, edit only your own, `status: done` + a `Log:` trailer when finished), `docs/decisions.md` (before changing a decided rule; coordinator writes it). Layout: `_org/PROCESS.md` "Docs map". Trusted over conversation memory.
- `docs/ARCHITECTURE.md`: before changing the state machine, the power layer, the schedule math or the tests.
- `docs/ART.md`: before touching the icon, colors, or the website page (`website/`, page `/gloam/`).
