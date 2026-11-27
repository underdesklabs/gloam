#!/bin/bash
# Builds the app and copies it to ~/Applications, then opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh
mkdir -p "$HOME/Applications"
pkill -x LidAwake 2>/dev/null || true
rm -rf "$HOME/Applications/LidAwake.app"
cp -R build/LidAwake.app "$HOME/Applications/"
open "$HOME/Applications/LidAwake.app"
echo "Installed ~/Applications/LidAwake.app"
