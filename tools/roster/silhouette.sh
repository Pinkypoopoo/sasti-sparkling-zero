#!/usr/bin/env bash
# Block H: compare a roster fighter's front silhouette with its design sheet (widths per height, both scaled to 1.80 m).
#   bash tools/roster/silhouette.sh <id> [label]
# Renders the game mask (roster_stills.gd ... mask, needs a display), crops the sheet's front figure with the box in
# data/roster/<id>.json "sheet_front" ([x, y, w, h] in sheet pixels, "threshold" %), and prints tools/roster/silhouette.py.
set -euo pipefail
cd "$(dirname "$0")/../.."
id="${1:?usage: silhouette.sh <id> [label]}"
label="${2:-${id}_mask}"
json="data/roster/${id}.json"
sheet=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["sheet"])' "$json")
box=$(python3 -I -c 'import json,sys; b=json.load(open(sys.argv[1]))["sheet_front"]["box"]; print("%dx%d+%d+%d" % (b[2], b[3], b[0], b[1]))' "$json")
thr=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["sheet_front"].get("threshold", 50))' "$json")
out="/tmp/ssz_stills/${label}"
godot --path . --resolution 700x1100 -s res://tools/roster/roster_stills.gd -- "$id" "$label" 2 0 mask 2>&1 | grep -E "^ROSTER_" || true
[ -f "$out/${id}_mask.png" ] || { echo "SILHOUETTE_FAIL: no mask rendered"; exit 1; }
magick "$sheet" -crop "$box" +repage -colorspace gray -threshold "${thr}%" -compress none "$out/sheet_front.pgm"
magick "$out/${id}_mask.png" -colorspace gray -threshold 50% -compress none "$out/mask.pgm"
python3 -I tools/roster/silhouette.py "$out/sheet_front.pgm" "$out/mask.pgm"
