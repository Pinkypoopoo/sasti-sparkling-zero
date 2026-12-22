#!/usr/bin/env bash
# Block U: the pictures of the fighter grid, ui/roster/<id>.png (192x240, transparent).
#   bash tools/roster/build_cards.sh            all ten
#   bash tools/roster/build_cards.sh kharzul    one
# Built fighter (data/roster/<id>.json has "base_vrm"): a bust rendered by the game itself (roster_stills.gd ... portrait,
# needs a display). Unbuilt: a flat white shape cut from docs/roster/roster_sheet.png (only the outline, the sheet never ships).
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p ui/roster
for json in data/roster/*.json; do
	id=$(basename "$json" .json)
	[ $# -eq 0 ] || [ "$1" = "$id" ] || continue
	if grep -qE '"(base_vrm|model)"' "$json"; then
		godot --path . --resolution 768x960 -s res://tools/roster/roster_stills.gd -- "$id" cards 2 0 portrait 2>&1 | grep -E "ROSTER_STILLS_FAIL|SCRIPT ERROR" || true
		python3 -I tools/roster/cut_card.py portrait "/tmp/ssz_stills/cards/${id}_portrait.png" "ui/roster/${id}.png"
	else
		slot=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["slot"])' "$json")
		python3 -I tools/roster/cut_card.py silhouette docs/roster/roster_sheet.png "ui/roster/${id}.png" "$slot"
	fi
done
godot --headless --path . --import > /dev/null 2>&1 || true
