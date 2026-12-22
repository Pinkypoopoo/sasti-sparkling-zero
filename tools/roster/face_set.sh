#!/usr/bin/env bash
# Block H eye pass: the review sheet of one roster face: sheet | before | HIGH | LOW | Ink Comic close-ups, then the
# fight-distance shots.
#   bash tools/roster/face_set.sh <id> <label> [before_label]
# Shoots <label>_high / _low / _ink with face_look.sh; before_label = an earlier face_look.sh run (HIGH).
# Writes /tmp/ssz_stills/<label>/<id>_faces.png and <id>_expressions.png.
set -euo pipefail
cd "$(dirname "$0")/../.."
id="${1:?usage: face_set.sh <id> <label> [before_label]}"
label="$2"
before="${3:-}"
root="/tmp/ssz_stills"
mkdir -p "$root/$label"
bash tools/roster/face_look.sh "$id" "${label}_high" 2 0
bash tools/roster/face_look.sh "$id" "${label}_low" 0 0
bash tools/roster/face_look.sh "$id" "${label}_ink" 2 1
sheet=$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); b=d["sheet_face"]["box"]; print(d["sheet"], "%dx%d+%d+%d" % (b[2], b[3], b[0], b[1]))' "data/roster/${id}.json")
tile() { # <file> <crop> <text>
	magick "$1" -crop "$2" +repage -resize 520x520 -gravity north -pointsize 26 -fill white -undercolor '#000000A0' -annotate +0+6 "$3" miff:-
}
{
	tile "${sheet% *}" "${sheet#* }" "design sheet"
	[ -z "$before" ] || tile "$root/$before/${id}_closeup.png" 620x620+140+140 "before (HIGH)"
	tile "$root/${label}_high/${id}_closeup.png" 620x620+140+140 "after HIGH"
	tile "$root/${label}_low/${id}_closeup.png" 620x620+140+140 "after LOW"
	tile "$root/${label}_ink/${id}_closeup.png" 620x620+140+140 "after Ink Comic"
} | magick miff:- +append "$root/$label/${id}_top.png"
{
	[ -z "$before" ] || tile "$root/$before/${id}_closeup_34.png" 620x620+140+140 "before 3/4"
	tile "$root/${label}_high/${id}_closeup_34.png" 620x620+140+140 "after 3/4"
	tile "$root/${label}_high/${id}_fight.png" 330x330+285+300 "fight distance HIGH"
	tile "$root/${label}_low/${id}_fight.png" 330x330+285+300 "fight distance LOW"
	tile "$root/${label}_ink/${id}_fight.png" 330x330+285+300 "fight distance Ink Comic"
} | magick miff:- +append "$root/$label/${id}_bottom.png"
magick "$root/$label/${id}_top.png" "$root/$label/${id}_bottom.png" -append "$root/$label/${id}_faces.png"
cp "$root/${label}_high/${id}_expr_look.png" "$root/$label/${id}_expressions.png"
rm -f "$root/$label/${id}_top.png" "$root/$label/${id}_bottom.png"
echo "FACE_SET_OK $root/$label/${id}_faces.png"
