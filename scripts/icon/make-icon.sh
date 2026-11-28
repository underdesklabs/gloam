#!/bin/bash
# Rebuilds the app icon from its geometry: Resources/AppIcon.svg (large sizes),
# Resources/AppIcon-small.svg (16-64 px: bigger body, no shadow, bolder glyph),
# Resources/AppIcon.iconset and Resources/AppIcon.icns.
# Needs Google Chrome (headless render) and iconutil. See docs/ART.md for the design rules.
set -euo pipefail
cd "$(dirname "$0")/../.."

CHROME="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
[ -x "$CHROME" ] || { echo "Chrome not found at: $CHROME (set CHROME=...)" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# 1. Regenerate both SVGs from the shared geometry.
python3 -I scripts/icon/gen-icon.py                 # writes AppIcon.svg in the current dir
python3 -I scripts/icon/gen-icon.py small           # writes AppIcon-small.svg
mv AppIcon.svg AppIcon-small.svg Resources/

render() { # svg size out
  printf "<html><body style='margin:0;background:transparent'><img src='file://%s' width=%s height=%s style='display:block'></body></html>" \
    "$1" "$2" "$2" > "$WORK/page.html"
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --default-background-color=00000000 --window-size="$2,$2" \
    --screenshot="$3" "file://$WORK/page.html" >/dev/null 2>&1
}

# 2. Render the iconset: the small variant below 128 px, the main one from 128 px up.
SET=Resources/AppIcon.iconset
rm -rf "$SET" && mkdir -p "$SET"
LARGE="$PWD/Resources/AppIcon.svg"
SMALL="$PWD/Resources/AppIcon-small.svg"
#       name                  svg     px
for spec in \
  "icon_16x16.png           $SMALL  16"  "icon_16x16@2x.png      $SMALL  32" \
  "icon_32x32.png           $SMALL  32"  "icon_32x32@2x.png      $SMALL  64" \
  "icon_128x128.png         $LARGE  128" "icon_128x128@2x.png    $LARGE  256" \
  "icon_256x256.png         $LARGE  256" "icon_256x256@2x.png    $LARGE  512" \
  "icon_512x512.png         $LARGE  512" "icon_512x512@2x.png    $LARGE  1024"; do
  set -- $spec
  render "$2" "$3" "$PWD/$SET/$1"
done

# 3. Compile.
iconutil -c icns "$SET" -o Resources/AppIcon.icns
echo "Built Resources/AppIcon.icns"
