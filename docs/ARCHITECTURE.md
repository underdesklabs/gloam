# Gloam — architecture

Verified: 2026-11-29

Gloam is a menu bar app. All logic that can be tested without a screen or root lives in the
`GloamCore` library; the `Gloam` executable is the AppKit/SwiftUI shell.

```
Package.swift
Sources/GloamCore/   no AppKit views; everything below is covered by tests
  AwakeController    state machine: mode, on/off, end time, safety checks, schedule
  SafetyPolicy       pure: battery + thermal + settings -> optional StopReason
  ScheduleRule       one weekly window; pure date math on an injected Calendar
  SettingsStore      UserDefaults wrapper (tests pass their own suite)
  Config             every changeable value in one place
  TimeFormat         user-facing time strings
  PowerControlling   protocol over pmset/sudo/battery; PowerControl is the real one
  Notifying          protocol over user notifications; SystemNotifier is the real one
  AppPresenting      protocol for "bring the app forward / show the setup error"
Sources/Gloam/       AppDelegate (status item, popover, 15 s timer, wake/power/thermal
                     observers), AppKitPresenter, LoginItem, PopoverView, SettingsView
Tests/GloamCoreTests/  swift-testing; Fakes.swift holds the fake power layer and notifier
Resources/           Info.plist, app icon (icon built by scripts/icon/make-icon.sh)
scripts/             build, make-dmg, install-app, uninstall, test, sudoers setup
```

## How sleep is switched

`PowerControl` runs `sudo -n /usr/bin/pmset -a disablesleep 1|0`. The first use installs
`/etc/sudoers.d/gloam` through the macOS administrator dialog; the rule allows exactly those two
commands for the current user and is checked with `visudo -cf` before it is installed. Reading
the state uses `pmset -g` (the `SleepDisabled` line is absent when the flag is 0).

The flag is system-wide and survives the app. So every switch-off is verified by reading the flag
back, retried once (`Config.restoreSleepRetries`), and reported through `note` plus a
notification if it is still set. `tick()` also retries a flag that is on while the app believes it is off.

## State machine

One mode at a time: `off`, `on`, `schedule`. Only `schedule` is restored after a restart; a manual
`on` never comes back by itself, and a leftover flag is cleared at start.

- `on`: ends at `endsAt` (or never), back to `off`.
- `schedule`: `ScheduleRule.window(containing:)` decides. A window turns the Mac on once
  (`handledWindowStart`), so a safety turn-off inside it is not undone until the next window. The
  end check runs before the window check so a finished window is reported.
- Safety (`SafetyPolicy`): battery at or below the floor while on battery (floor 0 = "Never", no
  battery check), and serious/critical thermal state when enabled. A battery stop is a pause:
  the mode stays, `waitingForCharger` is set, and the next tick on AC turns it back on for what is
  left of the timer (`pausedEnd`) or the current window; a timer or window that ended meanwhile
  ends the pause, and any mode change cancels it. A heat stop in `on` mode goes to `off` and does
  not resume. Notes carry the date. Checked on every tick and on thermal-state notifications.

Time, calendar and thermal reading are injected, so tests drive the machine without waiting.

## Dates and daylight saving

`ScheduleRule` builds window edges from wall-clock components (`Calendar.date(bySettingHour:...)`),
never by adding elapsed minutes to the start of the day, so "08:00" stays 08:00 on DST change days.
Tests pin America/New_York on 2026-03-08 and 2026-11-01 and cover windows that cross midnight.

## Tests

`./scripts/test.sh` selects the Xcode toolchain for that run. With only the Command Line Tools
selected, SwiftPM cannot find the `Testing` module and the test target does not build. Do not add
flags to `Package.swift` to work around it: a runner that cannot import `Testing` runs 0 tests and
exits 0, a silent false pass.

## Known limits and ideas

- A killed app (`kill -9`) leaves the flag set until the next launch; a privileged helper with a
  watchdog would fix it (not planned for now; see the decisions in `docs/decisions.md`).
- Deleting the app leaves `/etc/sudoers.d/gloam`; `scripts/uninstall.sh` removes it.
- `pmset disablesleep` is undocumented; a future macOS may change it.
- A schedule window refused at its start (low battery, heat) only sets a note, not a notification.
- While a stuck flag is reported, the popover header still reads "Normal sleep".
