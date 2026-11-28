#!/bin/bash
# Restores normal sleep and removes the app and the sudoers rule.
# Also removes the rule and app of the pre-release name (LidAwake), if present.
set -euo pipefail

pkill -x Gloam 2>/dev/null || true
pkill -x LidAwake 2>/dev/null || true
sudo /usr/bin/pmset -a disablesleep 0
sudo rm -f /etc/sudoers.d/gloam /etc/sudoers.d/lid-awake
rm -rf "$HOME/Applications/Gloam.app" "$HOME/Applications/LidAwake.app"
echo "Removed. Check: pmset -g | grep SleepDisabled  (no line = normal sleep)"
