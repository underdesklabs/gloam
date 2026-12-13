---
title: Gloam turns off by itself on the M2 Pro while on AC (note shows battery 20%)
status: ready
kind: bug
priority: p2
needs: agent
updated: 2026-12-13
---
# Gloam turns off by itself on the M2 Pro while on AC (note shows battery 20%)

## Goal
Find and fix why Gloam goes from On back to Off by itself. Quang, 2026-12-13: the old build on the M1 Pro never
turned off; the refactored build he installed on the M2 Pro turns off again and again. Fix later (his call).

## Report (2026-12-13, Quang)
- Popover note: "Turned off at 19:32: battery 20%", mode Off, while the battery is full.
- He says the Mac was on the charger all of the day before.

## What the code does (read, not run)
- `AwakeController.tick` -> `safetyStop` -> `autoOff("battery N%")`: fires only when `battery.onBattery` and
  `percent <= batteryFloor` (default 20). Mode On then becomes Off and never resumes; the note has a time but no date.
- `PowerControl.battery()`: `onBattery` = `IOPSGetProvidingPowerSourceType == kIOPSBatteryPowerValue`; percent =
  current * 100 / max of the first power source that has both keys.

## Hypotheses (none verified)
- The reading is right and the Mac did run on battery (charger or cable dropping, low-wattage source, lid-closed
  dock) down to 20%, then charged again.
- The reading is wrong: first source in the list is not the internal battery, or a transient value at wake.
- Something else turned it off and the note is stale from an earlier day (no date on the note).

## Open facts to collect first
- The agent checked the Mac named `macbook-pro` (M2 Pro) on 2026-12-13 about 11:00: no Gloam process, no Gloam.app
  outside `build/`, no launchd or unified-log lines for Gloam, `SleepDisabled 0`, battery 100% on AC. Quang saw Gloam
  running on his M2 Pro at the same time: find out which install he means and why the check missed it.
- `pmset -g log` around the turn-off time (power source changes, battery level) on the affected Mac.

## Done when
- [ ] Cause found with evidence from the affected Mac.
- [ ] Fix landed with a test; the note carries a date and reads clearly ("Turned off at" was read as "off until").
- [ ] Decide with Quang: resume automatically when AC returns after a battery stop.
