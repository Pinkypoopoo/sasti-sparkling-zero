#!/usr/bin/env bash
# Several settings on the same phone, back to back, two runs each, in mirrored order (A B C C B A), so the phone warming up
# weighs on all of them alike. Prints one table per arena at the end.
#   bash tools/bench_looks.sh looks <serial>     Current, Ink v2, Ink v2 + linear tonemap
#   bash tools/bench_looks.sh strokes <serial>   Ink v2, Ink v2 without the wall strokes
#   bash tools/bench_looks.sh pace <serial>      uncapped, steady 40
#   bash tools/bench_looks.sh scale <serial>     Gothic Eclipse at 0.65 and at 0.55
# The game must already carry the build to measure (tools/remote_bench.sh does not install here). LOW, 20 s per arena.
# Every run leaves bench/<device>/<date>_<label>.{md,json}.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

SET="${1:-}"; SERIAL="${2:-}"
[ -n "$SERIAL" ] || { sed -n 2,10p "$0"; exit 1; }
case "$SET" in
	looks) RUNS=("current|ink_v2:0+tonemap_linear:0|0" "ink_v2|ink_v2:1+tonemap_linear:0|0" "ink_v2_linear|ink_v2:1+tonemap_linear:1|0") ;;
	strokes) RUNS=("ink_v2|ink_v2:1|0" "ink_v2_no_strokes|ink_v2:1+ic2_stroke_lit:0+ic2_stroke_dark:0|0") ;;
	pace) RUNS=("uncapped||0" "steady_40||40") ;;
	scale) RUNS=("scale_065|low_scale_055:0|0" "gothic_055|low_scale_055:1|0") ;;
	*) echo "unknown set '$SET'"; sed -n 2,10p "$0"; exit 1 ;;
esac
ORDER=("${RUNS[@]}")
for ((i = ${#RUNS[@]} - 1; i >= 0; i--)); do ORDER+=("${RUNS[i]}"); done

STAMP="$(mktemp)"
for run in "${ORDER[@]}"; do
	IFS='|' read -r label values cap <<<"$run"
	args=(--serial "$SERIAL" --tier LOW --no-install --seconds 20 --cap "$cap" --label "$label")
	[ -n "$values" ] && args+=(--set "$values")
	bash tools/remote_bench.sh "${args[@]}" | grep -E "REMOTE_BENCH|^\| [A-Z]" || { echo "BENCH_LOOKS_FAILED at $label"; exit 1; }
	sleep 20
done
mapfile -t FILES < <(find bench -name '*.json' -newer "$STAMP" | sort)
rm -f "$STAMP"
python3 -I tools/bench_table.py "${FILES[@]}"
echo BENCH_LOOKS_OK
