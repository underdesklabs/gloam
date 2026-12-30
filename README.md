<p align="center">
  <img src="Resources/AppIcon.iconset/icon_256x256.png" width="128" alt="Gloam app icon: a cream crescent moon cradling a small coral sun on a deep green background">
</p>

<h1 align="center">Gloam</h1>

<p align="center"><strong>Stay awake, lid closed.</strong><br>
A menu bar switch that keeps an Apple Silicon MacBook running with the lid shut,
so builds, downloads and long agent sessions keep going while you are away.</p>

<p align="center">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-0F4C48?style=flat-square">
  <img alt="macOS 13 or later, Apple silicon" src="https://img.shields.io/badge/macOS-13%2B%20%C2%B7%20Apple%20silicon-303336?style=flat-square">
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/popover-off-dark.png">
    <img src="docs/images/popover-off-light.png" width="260" alt="Gloam popover in Off mode: Normal sleep, Mac sleeps as usual">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/popover-on-dark.png">
    <img src="docs/images/popover-on-light.png" width="260" alt="Gloam popover in On mode: Awake, lid can be closed, until 14:30, with 1h 2h 4h 8h and unlimited choices">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/popover-schedule-dark.png">
    <img src="docs/images/popover-schedule-light.png" width="260" alt="Gloam popover in Schedule mode: weekdays 08:00 to 18:00">
  </picture>
</p>
<p align="center"><sub>Rendered from the app's own SwiftUI views with sample data (the window is not active, so control colors are slightly muted).</sub></p>

> **Status: pre-release (v0.1.2).** Signed with Developer ID and notarized by Apple: see [Install](#install).

## What it does

Click the menu bar icon (moon = normal sleep, sun = kept awake) and pick one mode:

- **Off**: the Mac sleeps as usual.
- **On**: awake for 1 h, 2 h, 4 h, 8 h or until you switch it off, then back to Off.
- **Schedule**: awake inside one weekly window (days + from/to, for example weekdays
  08:00–18:00, set in **Settings…**), normal sleep outside it. Schedule survives a restart; On does not.

`caffeinate` cannot do this: closing the lid is a separate sleep trigger. Gloam sets the
kernel `SleepDisabled` flag with `pmset -a disablesleep 1/0` (undocumented by Apple, works on
Apple silicon) and clears it again when it should.

## Safety

Gloam restores normal sleep by itself, and tells you with a notification, when:

- the timer or the schedule window ends (switches back to Off / waits for the next window);
- the Mac is on battery and the charge falls to the floor you chose (10 / 20 / 30 / 40 %, default 20 %, or Never);
- macOS reports serious or critical thermal pressure (on by default);
- optional **Auto-pause** triggers (off by default in **Settings…**): stay awake only while a charger
  and/or an external display is connected (match any). Pauses after a 1-minute grace period (10 s
  when the lid is closed), and can be overridden for the current session with **Resume anyway** (or
  by turning **On** manually while away);
- the app quits or the Mac shuts down.

Low battery, heat and away stops are pauses: **On** or **Schedule** stays selected and resumes
automatically once safe and awake (charger connected, cooled back to nominal thermal state, or
desk signal returned) for what is left of the timer or window.

On launch it clears a flag left behind by a crash, and after every switch-off it reads the flag
back to make sure sleep really returned (it retries once and tells you the manual command if not).
Checks run every 15 seconds; thermal and display changes are handled immediately.

Still: do not leave a Mac running in a closed bag for hours. It can get warm and drain the battery.
Provided as is, under the MIT license.

## Install

Download `Gloam-<version>.dmg` from [Releases](https://github.com/underdesklabs/gloam/releases), open it and drag **Gloam** into Applications. Or build from source:

```bash
./scripts/install-app.sh     # build and open ~/Applications/Gloam.app
./scripts/make-dmg.sh        # or build/Gloam-<version>.dmg to drag into Applications
```

Needs macOS 13+ and Swift (the Command Line Tools are enough to build).
Release DMGs are signed with Developer ID and notarized, so they open without extra steps. A build
from source is ad-hoc signed: on another Mac its first open needs System Settings → Privacy &
Security → **Open Anyway**.

The first switch-on asks for your administrator password once, in the standard macOS dialog. It
installs `/etc/sudoers.d/gloam`, which allows only `/usr/bin/pmset -a disablesleep 1` and
`... 0` without a password. `./scripts/install-sudoers.sh` does the same from Terminal.
Gloam makes no network connections and collects nothing.

Optional: **Open at Login** in Settings.

## Check and undo

```bash
pmset -g | grep SleepDisabled   # "SleepDisabled 1" = on; no line = normal sleep
sudo pmset -a disablesleep 0    # manual off
./scripts/uninstall.sh          # remove the app and the sudoers rule, restore sleep
```

Deleting the app alone leaves the sudoers rule behind; use the uninstall script.

## Develop

```bash
./scripts/test.sh               # unit tests (swift-testing; picks the Xcode toolchain)
./scripts/build.sh              # build/Gloam.app, arm64, hardened runtime
```

Logic lives in the `GloamCore` library and is tested against fakes, so the tests never touch
`pmset`. The menu bar app is a thin layer on top. Code map: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
Design rules and the icon: [docs/ART.md](docs/ART.md).

## Support

If Gloam helps keep your work moving, you can [buy me a coffee on Ko-fi](https://ko-fi.com/underdesklabs).

## License

[MIT](LICENSE) © 2026 Underdesk Labs
