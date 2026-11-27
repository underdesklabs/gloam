#!/bin/bash
# Restores normal sleep and removes the app and the sudoers rule.
set -euo pipefail

pkill -x LidAwake 2>/dev/null || true
sudo /usr/bin/pmset -a disablesleep 0
sudo rm -f /etc/sudoers.d/lid-awake
rm -rf "$HOME/Applications/LidAwake.app"
echo "Removed. Check: pmset -g | grep SleepDisabled  (no line = normal sleep)"
