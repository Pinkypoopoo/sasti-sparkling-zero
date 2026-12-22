#!/usr/bin/env bash
# Block H: compare a roster fighter's silhouette with its design sheet (widths per height, both scaled to 1.80 m).
#   bash tools/roster/silhouette.sh <id> [label]
# Renders the game masks (roster_stills.gd ... mask, needs a display), crops the sheet's figures with the boxes in
# data/roster/<id>.json "sheet_front" and (optional) "sheet_side": {"box": [x, y, w, h] in sheet pixels, "threshold": %},
# and prints tools/roster/silhouette.py for each.
set -euo pipefail
cd "$(dirname "$0")/../.."
id="${1:?usage: silhouette.sh <id> [label]}"
label="${2:-${id}_mask}"
json="data/roster/${id}.json"
field() { python3 -I -c 'import json,sys
d = json.load(open(sys.argv[1])); v = d.get(sys.argv[2], {})
if sys.argv[3] == "sheet": print(d["sheet"])
elif sys.argv[3] == "box": b = v.get("box"); print("%dx%d+%d+%d" % (b[2], b[3], b[0], b[1]) if b else "")
else: print(v.get("threshold", 50))' "$json" "$1" "$2"; }
sheet=$(field "" sheet)
out="/tmp/ssz_stills/${label}"
rm -f "$out/${id}_mask.png" "$out/${id}_mask_side.png"
godot --path . --resolution 700x1100 -s res://tools/roster/roster_stills.gd -- "$id" "$label" 2 0 mask 2>&1 | grep -E "^ROSTER_" || true
for view in front side; do
	box=$(field "sheet_${view}" box)
	[ -n "$box" ] || continue
	mask="$out/${id}_mask.png"
	[ "$view" = front ] || mask="$out/${id}_mask_side.png"
	[ -f "$mask" ] || { echo "SILHOUETTE_FAIL: no $view mask rendered"; exit 1; }
	magick "$sheet" -crop "$box" +repage -colorspace gray -threshold "$(field "sheet_${view}" threshold)%" -compress none "$out/sheet_${view}.pgm"
	magick "$mask" -colorspace gray -threshold 50% -compress none "$out/mask_${view}.pgm"
	echo "== $view"
	python3 -I tools/roster/silhouette.py "$out/sheet_${view}.pgm" "$out/mask_${view}.pgm"
done
