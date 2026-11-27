#!/bin/bash
# Lets the current user run exactly two commands without a password:
#   /usr/bin/pmset -a disablesleep 1
#   /usr/bin/pmset -a disablesleep 0
# Nothing else is allowed. Run once in Terminal; it asks for your password.
set -euo pipefail

USER_NAME="$(id -un)"
RULE_FILE=/etc/sudoers.d/lid-awake
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

echo "$USER_NAME ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0" > "$TMP"

# Never install a rule visudo rejects: a broken sudoers file locks out sudo.
/usr/sbin/visudo -cf "$TMP"
sudo install -m 0440 -o root -g wheel "$TMP" "$RULE_FILE"
echo "Installed $RULE_FILE:"
sudo cat "$RULE_FILE"
