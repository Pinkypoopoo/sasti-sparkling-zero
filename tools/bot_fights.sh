#!/usr/bin/env bash
# Balance table: every pairing of the fighters in data/fighter_stats.json, both sides, headless and in parallel.
#   bash tools/bot_fights.sh [fights per side = 100] [seed = 1] [jobs = 12]
set -uo pipefail
cd "$(dirname "$0")/.."
N=${1:-100}; SEED=${2:-1}; JOBS=${3:-12}
OUT=$(mktemp -d); trap 'rm -r -- "$OUT"' EXIT
SLOTS=$(python3 -I -c 'import json;print(" ".join(json.load(open("data/fighter_stats.json"))["fighters"]))')
for a in $SLOTS; do for b in $SLOTS; do echo "$a $b"; done; done |
	xargs -P "$JOBS" -L 1 bash -c 'H=$(mktemp -d); XDG_DATA_HOME=$H timeout 3000 godot --headless --fixed-fps 60 --path . -s res://tools/bot_fights.gd -- "$2" "$3" "$0" "$1" 2>/dev/null | grep "^BOT"; rm -r -- "$H"' "$N" "$SEED" > "$OUT/raw.txt"
python3 -I tools/bot_table.py "$OUT/raw.txt" data/fighter_stats.json
