#!/usr/bin/env bash
# A bot fight as an mp4 with the game's sound (tools/fight_clip.gd), 60 pictures a second.
#   bash tools/fight_clip.sh <out.mp4> <player slot> <rival slot> <region 0..2> <seconds> <seed> [v2|current] [tier 0..3]
# The movie is drawn picture by picture in a throwaway copy of the project whose wall clock is the picture count (tools/clip_copy.sh).
# Needs a display, ffmpeg, rsync. The copy and the raw movie live in ~/.cache/ssz-clip (about 1 GB), not in /tmp.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(realpath -m "$1")"; shift
WORK="${SSZ_CLIP_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/ssz-clip}"
COPY="$WORK/project"
MOVIE="$WORK/raw.avi"
mkdir -p "$WORK/profile" "$(dirname "$OUT")"
bash tools/clip_copy.sh "$COPY"
rm -f "$MOVIE"
XDG_DATA_HOME="$WORK/profile" godot --path "$COPY" --fixed-fps 60 --write-movie "$MOVIE" -s res://tools/fight_clip.gd -- "$@" 2>&1 | grep -E "FIGHT_CLIP|SCRIPT ERROR|Parse Error"
# The first 41 pictures are the scene loading. The movie's JPEG pictures are full range; phones expect video range (else: crushed blacks).
ffmpeg -y -loglevel error -ss 0.683 -i "$MOVIE" -vf "scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p" \
	-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset slow -crf 23 -c:a aac -b:a 160k -movflags +faststart "$OUT"
rm -f "$MOVIE"
echo "FIGHT_CLIP_MP4 $OUT"
