#!/usr/bin/env bash
# Block H eye pass: close-ups of one roster face next to his sheet, every expression key, and the fight-distance shot.
#   bash tools/roster/face_look.sh <id> <label> [--convert] [tier 0..3] [ink_comic 0/1]
# --convert runs the converter first (no Blender: the parts GLB as committed), for json "face" / roster_shape.gd edits.
# Writes /tmp/ssz_stills/<label>/<id>_face_look.png (sheet | front | 3/4) and <id>_expr_look.png (all expressions).
set -euo pipefail
cd "$(dirname "$0")/../.."
id="${1:?usage: face_look.sh <id> <label> [--convert] [tier] [ink]}"
label="$2"
shift 2
if [ "${1:-}" = "--convert" ]; then
	shift
	base=$(python3 -I -c "import json,sys; print(json.load(open(sys.argv[1]))['base_vrm'])" "data/roster/${id}.json")
	godot --headless --path . -s res://tools/vrm_convert.gd -- "$base" --roster "$id" 2>&1 | grep -o -E "VRM_CONVERT_[A-Z]+|\"tris_high\":[0-9]+,\"tris_low\":[0-9]+|SCRIPT ERROR.*|\"eye_boxes\":\{[^}]*\}"
	godot --headless --path . --import > /dev/null 2>&1 || true
fi
godot --path . --resolution 900x900 -s res://tools/roster/roster_stills.gd -- "$id" "$label" "${1:-2}" "${2:-0}" face 2>&1 | grep -E "ROSTER_STILLS|ROSTER_FIGHT|SCRIPT ERROR"
out="/tmp/ssz_stills/${label}"
sheet=$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); b=d["sheet_face"]["box"]; print("%s@%dx%d+%d+%d" % (d["sheet"], b[2], b[3], b[0], b[1]))' "data/roster/${id}.json")
bash tools/roster/strip.sh "$out/${id}_face_look.png" 700 "$sheet" "$out/${id}_closeup.png@620x620+140+140" "$out/${id}_closeup_34.png@620x620+140+140"
magick montage "$out/${id}"_expr_{blink_half,blink_shut,focus,fierce,guard,pain,ko,joy,scream,surprised}.png -crop 520x420+190+240 +repage -tile 5x2 -geometry 360x+4+4 -label '%t' "$out/${id}_expr_look.png"
echo "FACE_LOOK_OK $out"
