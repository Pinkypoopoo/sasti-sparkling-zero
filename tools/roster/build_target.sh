#!/usr/bin/env bash
# Builds the TARGET tier's own Varkhen: bash tools/roster/build_target.sh <a|b>   (heads: target_variants.py). As build_fighter.sh, into sub-folders.
set -euo pipefail
cd "$(dirname "$0")/../.."
id="target/varkhen_$1"
python3 -I tools/roster/target_variants.py > /dev/null
json="data/roster/${id}.json"
base=$(python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))['base_vrm'])" "$json")
rig="art/roster/target_rig.json"
mkdir -p art/roster models/roster/target models/vrm/target
godot --headless --path . -s res://tools/roster/dump_rig.gd -- "$base" "$PWD/$rig" "res://$json" | grep -E "ROSTER_RIG_(OK|FAIL)"
blender -b --factory-startup --python-exit-code 1 --python tools/roster/build_varkhen.py -- "$rig" "models/roster/target/varkhen_$1_parts.glb" "$json" 2>&1 | grep -E "ROSTER_PARTS_OK|^HAIR|scalp shows|Error|Traceback|line "
godot --headless --path . --import > /dev/null 2>&1 || true
godot --headless --path . -s res://tools/vrm_convert.gd -- "$base" --roster "$id" --high 90000 --low 20000 --atlas 4096 2>&1 | grep -E "VRM_CONVERT_(OK|FAIL|ERROR)"
godot --headless --path . --import > /dev/null 2>&1 || true
godot --headless --path . -s res://tools/roster/mark_metal.gd -- "res://models/vrm/target/Varkhen_$(echo "$1" | tr a-z A-Z).fighter.scn" 2>&1 | grep METAL_MARKS
