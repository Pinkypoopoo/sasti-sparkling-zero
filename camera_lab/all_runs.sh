#!/usr/bin/env bash
# Many short fights at once, then one table. bash camera_lab/all_runs.sh [runs per worker=60] [new=1] [rate=60] [first seed=0] [workers=4]
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
RUNS="${1:-60}" NEW="${2:-1}" RATE="${3:-60}" FROM="${4:-0}" WORKERS="${5:-4}"
OUT="$(mktemp -d)"
trap 'rm -r -- "$OUT"' EXIT
for i in $(seq 0 $((WORKERS - 1))); do
	mkdir -p "$OUT/home$i"
	XDG_DATA_HOME="$OUT/home$i" timeout 1500 "${GODOT_BIN:-godot}" --headless --path . --fixed-fps "$RATE" -s res://camera_lab/many_runs.gd -- from=$((FROM + i * RUNS)) runs="$RUNS" new="$NEW" rate="$RATE" >"$OUT/$i.log" 2>&1 &
done
wait
grep -hE 'SCRIPT ERROR|Parse Error' -A3 "$OUT"/*.log | head -20
cat "$OUT"/*.log | python3 camera_lab/table.py
