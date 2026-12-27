#!/usr/bin/env bash
# Baseline of this PC: every quality tier in every arena (tools/tier_bench.gd), a break before each run until the processor is at 55 C or below.
#   bash tools/tier_bench.sh <out dir> [seconds per arena = 30]
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="$1"; SEC="${2:-30}"; mkdir -p "$OUT"; : > "$OUT/raw.txt"
heat() { echo "$(($(sort -n /sys/class/thermal/thermal_zone*/temp 2>/dev/null | tail -1) / 1000)) $(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader 2>/dev/null || echo 0)"; }
for tier in 0 1 2 3; do
	for _i in $(seq 1 40); do read -r c _ <<< "$(heat)"; [ "$c" -le 55 ] && break; sleep 5; done
	echo "HEAT $tier start $(heat)" | tee -a "$OUT/raw.txt"
	H=$(mktemp -d); XDG_DATA_HOME=$H timeout 400 godot --path . --resolution 2400x1080 --audio-driver Dummy -s res://tools/tier_bench.gd -- "$OUT" "tier=$tier" "seconds=$SEC" 2>&1 | grep -E "^TIER|SCRIPT ERROR|SHOT" >> "$OUT/raw.txt"; rm -r -- "$H"
	echo "HEAT $tier end $(heat)" | tee -a "$OUT/raw.txt"
done
echo TIER_BENCH_DONE
