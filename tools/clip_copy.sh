#!/usr/bin/env bash
# A throwaway copy of the project whose wall clock is the picture count, for movies and fast headless fights (tools/fight_clip.sh,
# tools/pair_view.sh): drawn slower or faster than real time, slow motion, combo windows and flashes still last as long as in the game.
#   bash tools/clip_copy.sh <folder>
set -euo pipefail
cd "$(dirname "$0")/.."
COPY="$1"
mkdir -p "$COPY"
rsync -a --delete --exclude .git --exclude .godot --exclude build --exclude docs/archive ./ "$COPY/"
for f in "$COPY"/*.gd; do
	case "$(basename "$f")" in perf_hud.gd | perf_governor.gd | *_test.gd) continue ;; esac
	sed -i -e 's/Time\.get_ticks_msec()/int(Engine.get_process_frames() * 1000.0 \/ 60.0)/g' -e 's/Time\.get_ticks_usec()/int(Engine.get_process_frames() * 1000000.0 \/ 60.0)/g' "$f"
done
# A 20:9 window over the game's own base size: the HUD is as large against the picture as on the phone (1440 x 648 units).
printf '[display]\nwindow/size/window_width_override=1600\nwindow/size/window_height_override=720\n[editor]\nmovie_writer/mjpeg_quality=0.9\n' > "$COPY/override.cfg"
godot --headless --path "$COPY" --import >/dev/null 2>&1
