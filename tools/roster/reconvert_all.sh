#!/usr/bin/env bash
# Block H: run the converter again for the sample and every roster fighter (needed after any vrm_converter.gd / vrm_map.gd /
# roster_shape.gd edit: gate [18] compares source hashes). Uses the committed parts GLBs, no Blender.
#   bash tools/roster/reconvert_all.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
bash tools/reconvert_vrm.sh 2>&1 | grep -o -E "VRM_CONVERT_(OK|FAIL|ERROR)" | sed 's/$/ sample/'
for json in data/roster/*.json; do
	id=$(basename "$json" .json)
	grep -q '"base_vrm"' "$json" || continue # not built yet (Block U: data for the locked slot only)
	base=$(python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))['base_vrm'])" "$json")
	godot --headless --path . -s res://tools/vrm_convert.gd -- "$base" --roster "$id" 2>&1 | grep -o -E "VRM_CONVERT_(OK|FAIL|ERROR)" | sed "s/\$/ $id/"
done
godot --headless --path . --import > /dev/null 2>&1 || true
