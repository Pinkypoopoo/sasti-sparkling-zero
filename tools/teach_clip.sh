#!/usr/bin/env bash
# The teaching fight as an mp4 with the game's sound (tools/teach_clip.gd), 60 pictures a second, the player's fingers painted in.
#   bash tools/teach_clip.sh <out.mp4> [player slot, 1] [seconds to read a line, 2.2]
# Works like tools/fight_clip.sh: a throwaway copy whose clock is the picture count, everything big in ~/.cache/ssz-clip.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(realpath -m "$1")"
WORK="${SSZ_CLIP_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/ssz-clip}"
COPY="$WORK/project"
MOVIE="$WORK/raw.avi"
LOG="$WORK/teach.log"
mkdir -p "$WORK" "$(dirname "$OUT")"
bash tools/clip_copy.sh "$COPY"
rm -f "$MOVIE"
PROFILE="$(mktemp -d "$WORK/teach_profile.XXXXXX")" # a new player every time
trap 'case "$PROFILE" in */teach_profile.*) rm -r -- "$PROFILE" ;; esac' EXIT
XDG_DATA_HOME="$PROFILE" godot --path "$COPY" --fixed-fps 60 --write-movie "$MOVIE" -s res://tools/teach_clip.gd -- "${2:-1}" "${3:-2.2}" >"$LOG" 2>&1 || true
grep -E "TEACH_CLIP|SCRIPT ERROR|Parse Error" "$LOG"
START="$(sed -n 's/^TEACH_CLIP starts at frame \([0-9]*\)$/\1/p' "$LOG")"
[ -n "$START" ] || { echo "TEACH_CLIP_FAILED (see $LOG)"; exit 1; }
# Without the loading. The movie's pictures are full range; phones expect video range (else: crushed blacks).
ffmpeg -y -loglevel error -ss "$(awk "BEGIN { print $START / 60 }")" -i "$MOVIE" -vf "scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p" \
	-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset slow -crf 25 -c:a aac -b:a 128k -movflags +faststart "$OUT"
rm -f "$MOVIE"
echo "TEACH_CLIP_MP4 $OUT ($(du -h "$OUT" | cut -f1))"
