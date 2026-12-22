#!/usr/bin/env bash
# Block H: builds one roster fighter end to end.
#   bash tools/roster/build_fighter.sh <id>        (data/roster/<id>.json)
# 1. measure the base VRM on the fighter's own build ("body" in the json, roster_shape.gd) -> art/roster/<id>_rig.json
# 2. Blender builds the fighter's parts on that rig -> models/roster/<id>_parts.glb
# 3. Godot imports the GLB and the converter reshapes the base, grafts the parts -> models/vrm/<out>.fighter.scn
set -euo pipefail
id="$1"
json="data/roster/${id}.json"
base=$(python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))['base_vrm'])" "$json")
rig="art/roster/${id}_rig.json"
godot --headless --path . -s res://tools/roster/dump_rig.gd -- "$base" "$PWD/$rig" "res://$json" | grep -E "ROSTER_RIG_(OK|FAIL)"
blender -b --factory-startup --python-exit-code 1 --python "tools/roster/build_${id}.py" -- "$rig" "models/roster/${id}_parts.glb" "$json" 2>&1 | grep -E "ROSTER_PARTS_OK|Error|Traceback"
godot --headless --path . --import > /dev/null 2>&1 || true
godot --headless --path . -s res://tools/vrm_convert.gd -- "$base" --roster "$id" 2>&1 | grep -E "VRM_CONVERT_(OK|FAIL|ERROR)"
# 4. import the atlases the converter just wrote (without this the face atlas fails to load and the eyes draw white)
godot --headless --path . --import > /dev/null 2>&1 || true
