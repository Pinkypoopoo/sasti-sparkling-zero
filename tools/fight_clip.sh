#!/usr/bin/env bash
# A bot fight as an mp4 with the game's sound (tools/fight_clip.gd), 60 pictures a second.
#   bash tools/fight_clip.sh <out.mp4> <player slot> <rival slot> <region 0..2> <seconds> <seed> [v2|current] [tier 0..3]
# The movie is drawn picture by picture, slower than real time, so in a throwaway copy of the project the wall clock is replaced by the
# picture count (slow motion, combo windows and flashes last as long as in the game). Needs a display, ffmpeg, rsync.
# The copy and the raw movie live in ~/.cache/ssz-clip (about 1 GB), not in /tmp.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(realpath -m "$1")"; shift
WORK="${SSZ_CLIP_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/ssz-clip}"
COPY="$WORK/project"
MOVIE="$WORK/raw.avi"
mkdir -p "$COPY" "$WORK/profile" "$(dirname "$OUT")"
rsync -a --delete --exclude .git --exclude .godot --exclude build --exclude docs/archive ./ "$COPY/"
godot --headless --path "$COPY" --import >/dev/null 2>&1
for f in "$COPY"/*.gd; do
	case "$(basename "$f")" in perf_hud.gd | perf_governor.gd | *_test.gd) continue ;; esac
	sed -i -e 's/Time\.get_ticks_msec()/int(Engine.get_process_frames() * 1000.0 \/ 60.0)/g' -e 's/Time\.get_ticks_usec()/int(Engine.get_process_frames() * 1000000.0 \/ 60.0)/g' "$f"
done
printf '[display]\nwindow/size/viewport_width=1600\nwindow/size/viewport_height=720\n[editor]\nmovie_writer/mjpeg_quality=0.9\n' > "$COPY/override.cfg"
rm -f "$MOVIE"
XDG_DATA_HOME="$WORK/profile" godot --path "$COPY" --fixed-fps 60 --write-movie "$MOVIE" -s res://tools/fight_clip.gd -- "$@" 2>&1 | grep -E "FIGHT_CLIP|SCRIPT ERROR|Parse Error"
# The first 41 pictures are the scene loading. The movie's JPEG pictures are full range; phones expect video range (else: crushed blacks).
ffmpeg -y -loglevel error -ss 0.683 -i "$MOVIE" -vf "scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p" \
	-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -preset slow -crf 23 -c:a aac -b:a 160k -movflags +faststart "$OUT"
rm -f "$MOVIE"
echo "FIGHT_CLIP_MP4 $OUT"
