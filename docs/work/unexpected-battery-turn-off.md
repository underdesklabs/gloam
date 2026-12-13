---
title: M2 Pro turned itself off: battery stops now pause and resume on the charger
status: done
kind: bug
priority: p2
needs: agent
updated: 2026-12-14
---
# M2 Pro turned itself off: battery stops now pause and resume on the charger

## Goal
Quang, 2026-12-13: the app on the M2 Pro goes from On back to Off by itself although the Mac is "always on the
charger". Cause found and the surrounding fixes landed; one decision is left for Quang.

## Cause (evidence from the M2 Pro `macbook-pro`, 2026-12-13)
- The battery reading was right: the Mac did run on battery. `pmset -g log` shows it switching to battery on
  2026-12-07 (02:18, 05:19, 12:43) and 2026-12-09 (15:54, 17:14, 18:27), draining about 0.6 %/min under load, and
  reaching 20% at 19:35 on 2026-12-09: the popover note "Turned off at 19:32: battery 20%". It then ran down to 1%
  and got AC back at 02:54 on 2026-12-10. So the charger or cable drops (or was unplugged); charger reports 60 W.
- The note had no date, so on 2026-12-13 it read like a fresh event on a full battery.
- Not a refactor regression: the app installed and running on this Mac is the old `/Applications/LidAwake.app`
  (built 2026-11-27, bundle `io.github.quangnguyen98.lidawake`, running since 2026-12-01), not Gloam. That is why the
  earlier check found no Gloam process. Old and new builds share the same rule (floor 20%, On -> Off, no resume).

## Done
- Battery floor has a "Never" choice (`Config.batteryFloorNever`); a fresh install picks the unlimited duration.
- The auto-off note carries the date and says "on battery power, down to N%".

- Battery stop is a pause that resumes on the charger (D-20261213-3); 70 tests pass.

## Next
- None. 2026-12-14: Quang switched the M2 Pro from LidAwake to Gloam 0.1.2 (running, mode On, floor Never). Delete `/Applications/LidAwake.app` after a few quiet days.
