#!/usr/bin/env bash
# Vendored copies (CI cannot see the studio folders, so the repo carries copies): refresh or check.
#   bash tools/sync-vendored.sh           copy each source in, with a header: source, version, sha256
#   bash tools/sync-vendored.sh --check   fail when a copy's body no longer matches the sha256 in its
#                                         header (edited by hand). No source needed (land-checks.sh).
# Copies (destination <- source):
#   tools/work.py   <- template-godot-game tools/work.py (version = template commit)
#   (this repo carries only work.py: no verify.sh, doc_sync.py or structure_check.py)
# Header: the lines right after the shebang, ending with "# VENDORED-SHA256: <hex>"; the body (the
# file without them) is byte-identical to the source. Never edit a copy: fix the source, re-run this.
# Sources: env STUDIO_PLUGINS, TEMPLATE_REPO (default: the workspace folders).
set -euo pipefail
cd "$(dirname "$0")/.."

STUDIO_PLUGINS="${STUDIO_PLUGINS:-/Volumes/DATA/underdesklabs/studio-plugins}"
TEMPLATE_REPO="${TEMPLATE_REPO:-/Volumes/DATA/underdesklabs/template-godot-game}"
TAG="# VENDORED-SHA256:"
# dest|required|source label
ENTRIES=(
  "tools/work.py|0|template-godot-game tools/work.py"
)

sha() { if command -v sha256sum >/dev/null; then sha256sum | cut -d' ' -f1; else shasum -a 256 | cut -d' ' -f1; fi; }
header_end() {  # line number of the "# VENDORED-SHA256:" line (within the first 10 lines), else 0
  local n; n=$(head -10 "$1" | grep -n -m1 "^$TAG " | cut -d: -f1 || true); echo "${n:-0}"
}
body() {  # the file without its vendored header
  local n; n=$(header_end "$1")
  if [ "$n" = 0 ]; then cat "$1"; else head -1 "$1"; tail -n +"$((n + 1))" "$1"; fi
}
source_of() {  # source label -> path, version
  case "$1" in
    "studio-plugins "*) SRC="$STUDIO_PLUGINS/${1#studio-plugins }"
      VER="studio-godot $(sed -nE 's/.*"version": *"([^"]+)".*/\1/p' "$STUDIO_PLUGINS/plugins/studio-godot/.claude-plugin/plugin.json" | head -1)" ;;
    "template-godot-game "*) SRC="$TEMPLATE_REPO/${1#template-godot-game }"
      VER="template commit $(git -C "$TEMPLATE_REPO" log -1 --format=%h -- "${1#template-godot-game }" 2>/dev/null || echo '?')" ;;
  esac
}

if [ "${1:-}" = "--check" ]; then
  bad=0
  for e in "${ENTRIES[@]}"; do
    IFS='|' read -r dest req _ <<<"$e"
    [ -f "$dest" ] || continue
    n=$(header_end "$dest")
    if [ "$n" = 0 ]; then
      [ "$req" = 1 ] && { echo "sync-vendored: $dest has no vendored header (run bash tools/sync-vendored.sh)"; bad=1; }
      continue
    fi
    want=$(sed -n "${n}p" "$dest" | awk '{print $3}')
    got=$(body "$dest" | sha)
    if [ "$want" != "$got" ]; then
      echo "sync-vendored: $dest was edited by hand (body sha256 $got, header says $want): fix the source, then run bash tools/sync-vendored.sh"
      bad=1
    fi
  done
  exit $bad
fi
[ $# = 0 ] || { sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

for e in "${ENTRIES[@]}"; do
  IFS='|' read -r dest req label <<<"$e"
  if [ "$req" = 0 ] && git remote get-url origin 2>/dev/null | grep -qE '/template-godot-game(\.git)?$'; then
    echo "skip $dest (the template holds its source)"; continue
  fi
  source_of "$label"
  [ -f "$SRC" ] || { echo "sync-vendored: no source $SRC (set STUDIO_PLUGINS / TEMPLATE_REPO)"; exit 1; }
  if [ -f "$dest" ] && [ "$(cd "$(dirname "$SRC")" && pwd -P)/$(basename "$SRC")" = "$(pwd -P)/$dest" ]; then
    echo "skip $dest (this repo holds its source)"; continue
  fi
  hex=$(sha < "$SRC")
  { head -1 "$SRC"
    echo "# VENDORED COPY: never edit here; fix the source, then run \`bash tools/sync-vendored.sh\`."
    echo "#   Source: $label ($VER)."
    echo "$TAG $hex"
    tail -n +2 "$SRC"; } > "$dest.tmp"
  chmod "$(stat -f %Lp "$SRC" 2>/dev/null || stat -c %a "$SRC")" "$dest.tmp"
  mv "$dest.tmp" "$dest"
  echo "synced $dest <- $label ($VER, sha256 ${hex:0:12})"
done
