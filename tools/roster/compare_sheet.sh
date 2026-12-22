#!/usr/bin/env bash
# Block H: one comparison picture of a roster fighter next to its design sheet.
#   bash tools/roster/compare_sheet.sh <sheet.png> <stills_dir> <id> <label> <out.png>
# <stills_dir> comes from tools/roster/roster_stills.gd (<id>_{front,side,face,mid_hit,tpp_idle}.png, 1200x540).
# Top row: sheet | front | side | face (crops, scaled to 1080 high). Bottom row: mid-hit | TPP idle.
set -euo pipefail
sheet="$1"; dir="$2"; id="$3"; label="$4"; out="$5"
magick \
	\( "$sheet" -resize x1080 -gravity north -pointsize 34 -fill white -undercolor '#000000A0' -annotate +0+8 "design sheet" \) \
	\( "$dir/${id}_front.png" -gravity center -crop 440x540+0+0 +repage -resize x1080 -gravity north -pointsize 34 -fill white -undercolor '#000000A0' -annotate +0+8 "front ($label)" \) \
	\( "$dir/${id}_side.png" -gravity center -crop 440x540+0+0 +repage -resize x1080 -gravity north -pointsize 34 -fill white -undercolor '#000000A0' -annotate +0+8 "side" \) \
	\( "$dir/${id}_face.png" -gravity center -crop 540x540+0+0 +repage -resize x1080 -gravity north -pointsize 34 -fill white -undercolor '#000000A0' -annotate +0+8 "face" \) \
	+append "$out.top.png"
width=$(magick identify -format '%w' "$out.top.png")
magick \
	\( "$dir/${id}_mid_hit.png" -gravity north -pointsize 30 -fill white -undercolor '#000000A0' -annotate +0+8 "mid-hit" \) \
	\( "$dir/${id}_tpp_idle.png" -gravity north -pointsize 30 -fill white -undercolor '#000000A0' -annotate +0+8 "TPP idle" \) \
	+append -resize "${width}x" "$out.bottom.png"
magick "$out.top.png" "$out.bottom.png" -append -resize '50%' "$out"
rm -f "$out.top.png" "$out.bottom.png"
echo "COMPARE_OK $out"
