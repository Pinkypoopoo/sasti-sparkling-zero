#!/usr/bin/env bash
# How much of a fight both fighters are in the picture, for many seeds, without drawing a movie (headless, faster than real time).
#   bash tools/pair_view.sh <player slot> <rival slot> <region 0..2> <seconds> <seeds...>
#   SSZ_SET="cam_juggle:0" bash tools/pair_view.sh 1 9 0 20 19      (with a slider changed)
# Like tools/fight_clip.sh it works on the throwaway copy in ~/.cache/ssz-clip whose wall clock is the picture count.
set -euo pipefail
cd "$(dirname "$0")/.."
A="$1"; B="$2"; REGION="$3"; SECONDS_LONG="$4"; shift 4
WORK="${SSZ_CLIP_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/ssz-clip}"
bash tools/clip_copy.sh "$WORK/project"
for seed in "$@"; do
	echo "seed $seed"
	PROFILE="$(mktemp -d)"
	XDG_DATA_HOME="$PROFILE" timeout 300 godot --headless --path "$WORK/project" --fixed-fps 60 -s res://tools/fight_clip.gd -- "$A" "$B" "$REGION" "$SECONDS_LONG" "$seed" v2 0 2>&1 | grep -E "FIGHT_CLIP (both|view)|SCRIPT ERROR|Parse Error" | sed 's/^FIGHT_CLIP /  /' || true
	rm -r -- "$PROFILE"
done
