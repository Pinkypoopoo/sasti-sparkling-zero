#!/usr/bin/env bash
# Key poses of one fighter from behind and from the side, straight from moves_<id>.py: see pose_view.py.
#   bash tools/roster/pose_view.sh <id> <clip:frame> [clip:frame ...]   -> /tmp/ssz_stills/pose_<id>/sheet.png
set -euo pipefail
cd "$(dirname "$0")/../.."
id="$1"
out="/tmp/ssz_stills/pose_$id"
mkdir -p "$out"
blender -b --factory-startup --python-exit-code 1 --python tools/roster/pose_view.py -- "$out" "$@" 2>&1 | grep -E "POSE_VIEW_OK|Error"
cells=()
for want in "${@:2}"; do cells+=("$out/${want/:/_}_back.png" "$out/${want/:/_}_side.png"); done
magick montage "${cells[@]}" -tile 2x -geometry +3+3 "$out/sheet.png"
echo "POSE_SHEET $out/sheet.png"
