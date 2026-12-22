#!/usr/bin/env bash
# Block M2: contact sheet (own key poses above, shared ones below, per action) or a fight video of one fighter.
#   bash tools/roster/moves_sheet.sh <id> <label> [side|front]     -> /tmp/ssz_stills/<label>/sheet.png
#   bash tools/roster/moves_sheet.sh <id> <label> fight [seconds]  -> /tmp/ssz_stills/<label>/fight.mp4 (needs ffmpeg)
set -euo pipefail
cd "$(dirname "$0")/../.."
id="$1"; label="$2"; mode="${3:-side}"
out="/tmp/ssz_stills/$label"
if [ "$mode" = fight ]; then
	rm -f "$out"/f*.jpg
	godot --path . --resolution 1280x576 -s res://tools/roster/moves_sheet.gd -- "$id" "$label" fight "${4:-10}" 2>&1 | grep -E "FIGHT_|MOVES_|SCRIPT ERROR"
	ffmpeg -y -loglevel error -framerate 24 -i "$out/f%04d.jpg" -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -pix_fmt yuv420p -crf 20 "$out/fight.mp4"
	echo "FIGHT_CLIP $out/fight.mp4"
	exit 0
fi
godot --path . --resolution 900x900 -s res://tools/roster/moves_sheet.gd -- "$id" "$label" "$mode" 2>&1 | grep -E "CONTACT|MOVES_|SCRIPT ERROR|WARNING: roster"
rows=()
for clip in $(sed -n 's/^own_\(.*\)_0$/\1/p' "$out/cells.txt"); do
	magick "$out"/own_"${clip}"_*.png -crop 800x800+50+60 +repage -resize 250x250 +append "$out/a.png"
	magick "$out"/shared_"${clip}"_*.png -crop 800x800+50+60 +repage -resize 250x250 -modulate 80,60 +append "$out/b.png"
	magick "$out/a.png" "$out/b.png" -append -gravity northwest -pointsize 22 -fill white -undercolor '#000000A0' -annotate +6+4 "$clip" \
		-gravity west -pointsize 14 -annotate +6+20 "shared below" -bordercolor '#101014' -border 5 "$out/row_${clip}.png"
	rows+=("$out/row_${clip}.png")
done
magick montage "${rows[@]}" -tile 3x -geometry +4+4 -background '#101014' -gravity northwest "$out/sheet.png"
rm -f "$out/a.png" "$out/b.png"
echo "MOVES_SHEET $out/sheet.png"
