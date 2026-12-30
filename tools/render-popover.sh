#!/usr/bin/env bash
# Renders the real menu bar popover (PopoverView + GloamCore, sample data) to PNGs.
# Usage: tools/render-popover.sh [out-dir] [pixels-per-point]   (defaults: docs/images, 4)
# README images (docs/images, shown 260 px wide) are fine at 2; the website shows 744 px, so it needs 4.
# The website copies popover-on-{light,dark}.png to website/public/gloam/popover-{light,dark}.png.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-docs/images}"; SCALE="${2:-4}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
# One module: GloamCore + the popover view (its "import GloamCore" line dropped) + the renderer.
sed '/^import GloamCore$/d' Sources/Gloam/PopoverView.swift > "$TMP/PopoverView.swift"
swiftc -O -o "$TMP/render" Sources/GloamCore/*.swift "$TMP/PopoverView.swift" \
  tools/render-popover/main.swift -framework IOKit -framework CoreGraphics -framework AppKit -framework SwiftUI 2>&1 | grep -v warning || true
mkdir -p "$OUT"
"$TMP/render" "$OUT" "$SCALE"
