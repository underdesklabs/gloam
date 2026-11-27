# LidAwake

A tiny menu bar switch that keeps an Apple Silicon MacBook awake with the lid closed,
so a Claude Code session (Remote Control) keeps running while you are away.
Turn it off and the Mac sleeps normally again.

It toggles the kernel `SleepDisabled` flag with `pmset -a disablesleep 1/0`
(undocumented by Apple, works on Apple Silicon). `caffeinate` cannot do this: closing
the lid is a separate sleep trigger.

## Use

Click the menu bar icon (moon = normal sleep, sun = kept awake):

Pick one mode:

- **Off** — normal sleep.
- **On** — awake for 1h / 2h / 4h / 8h / ∞, then back to Off.
- **Schedule** — awake inside one window (days + from/to, e.g. Weekdays 08:00–18:00,
  set in **Settings…**), normal sleep outside it. The window only starts while the
  Mac is awake. Schedule mode survives a restart; On does not.

## Safety

- Turns off by itself when:
  - the timer ends (1 / 2 / 4 / 8 hours, or until turned off),
  - on battery and the charge falls to the floor (10 / 20 / 30 / 40 %, default 20 %),
  - macOS reports serious or critical thermal pressure (on by default),
  - the app quits or the Mac shuts down.
- On launch it clears a flag left over from a crash. A reboot clears it too.
- Checks run every 30 s; thermal changes are handled immediately.

Still: do not leave the Mac running in a closed bag for hours.

## Install

```bash
./scripts/make-dmg.sh          # build/LidAwake-<version>.dmg: drag into Applications
./scripts/install-app.sh       # or: build and open ~/Applications/LidAwake.app directly
```

The first **Keep Awake** asks for your password once, in the standard macOS dialog.
It installs `/etc/sudoers.d/lid-awake`, allowing only
`/usr/bin/pmset -a disablesleep 1` and `... 0` without a password.
`./scripts/install-sudoers.sh` does the same from Terminal.

The app is ad-hoc signed and not notarized. On another Mac, the first open needs
System Settings → Privacy & Security → **Open Anyway**.

Then, in the menu: **Open at Login** if you want it after every restart.

## Check / undo

```bash
pmset -g | grep SleepDisabled   # "SleepDisabled 1" = on; no line = normal sleep
sudo pmset -a disablesleep 0    # manual off
./scripts/uninstall.sh          # remove app + sudoers rule, restore sleep
```

Requires macOS 13+, Swift (Command Line Tools are enough).
