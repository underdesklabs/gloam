#!/bin/bash
# Builds the app and copies it to ~/Applications, then opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh
mkdir -p "$HOME/Applications"
pkill -x Gloam 2>/dev/null || true
rm -rf "$HOME/Applications/Gloam.app"
cp -R build/Gloam.app "$HOME/Applications/"
open "$HOME/Applications/Gloam.app"
echo "Installed ~/Applications/Gloam.app"
