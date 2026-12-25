#!/usr/bin/env bash
# Several settings on the same phone, back to back, two runs each, in mirrored order (A B C C B A), so the phone warming up
# weighs on all of them alike. Prints one table per arena at the end, with battery and heat.
#   bash tools/bench_looks.sh looks <serial>     Current and Ink v2, each in first and in third person (_tpp)
#   bash tools/bench_looks.sh tonemap <serial>   Ink v2, Ink v2 + linear tonemap
#   bash tools/bench_looks.sh strokes <serial>   Ink v2, Ink v2 without the wall strokes
#   bash tools/bench_looks.sh pace <serial>      uncapped, steady 40
#   bash tools/bench_looks.sh scale <serial>     Gothic Eclipse at 0.65 and at 0.55
# The game must already carry the build to measure (tools/remote_bench.sh does not install here). LOW, 20 s per arena.
# Before every run the phone must be fit for it (tools/phone_state.sh: over 40 %, cool, no battery saver), else it stops with what it has.
# After every run a break: game closed, at least SSZ_BREAK_S (60) seconds, and on until the battery is within 1 C of the start (20 min at most).
# Every run is measured in one view, first person unless the setting says third (perf_hud.gd pins it: the view alone changes the numbers).
# Every run leaves bench/<device>/<date>_<label>.{md,json}. Nothing on the phone is deleted.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

SET="${1:-}"; SERIAL="${2:-}"
[ -n "$SERIAL" ] || { sed -n 2,15p "$0"; exit 1; }
FPP="cam_view_lock:2"; TPP="cam_view_lock:1"
case "$SET" in
	looks) RUNS=("current|ink_v2:0+tonemap_linear:0+$FPP|0" "ink_v2|ink_v2:1+tonemap_linear:0+$FPP|0" "current_tpp|ink_v2:0+tonemap_linear:0+$TPP|0" "ink_v2_tpp|ink_v2:1+tonemap_linear:0+$TPP|0") ;;
	tonemap) RUNS=("ink_v2|ink_v2:1+tonemap_linear:0+$FPP|0" "ink_v2_linear|ink_v2:1+tonemap_linear:1+$FPP|0") ;;
	strokes) RUNS=("ink_v2|ink_v2:1+$FPP|0" "ink_v2_no_strokes|ink_v2:1+ic2_stroke_lit:0+ic2_stroke_dark:0+$FPP|0") ;;
	pace) RUNS=("uncapped|$FPP|0" "steady_40|$FPP|40") ;;
	scale) RUNS=("scale_065|low_scale_055:0+$FPP|0" "gothic_055|low_scale_055:1+$FPP|0") ;;
	*) echo "unknown set '$SET'"; sed -n 2,15p "$0"; exit 1 ;;
esac
ORDER=("${RUNS[@]}")
for ((i = ${#RUNS[@]} - 1; i >= 0; i--)); do ORDER+=("${RUNS[i]}"); done

ADB="${ADB:-$(command -v adb || echo "$HOME/Android/Sdk/platform-tools/adb")}"
WHERE="$(ADB="$ADB" bash tools/find_phone.sh "$SERIAL")" || { echo "BENCH_LOOKS_NOT_STARTED $WHERE"; exit 1; }
SERIAL="${WHERE##* }"
state() { bash tools/phone_state.sh "$SERIAL"; }
tenths() { state | awk '{sub(/\./, "", $3); print $3}'; } # 31.4 C -> 314
level() { state | awk '{print $1}'; }
rest() {
	"$ADB" -s "$SERIAL" shell "am force-stop com.pinkypoopoo.sastisparklingzero; input keyevent 3" > /dev/null 2>&1 < /dev/null
	local from=$SECONDS
	sleep "${SSZ_BREAK_S:-60}"
	while [ $((SECONDS - from)) -lt 1200 ] && [ "$(tenths)" -gt $((COOL + 10)) ]; do sleep 15; done
	echo "  break of $((SECONDS - from)) s: $(state)"
}

bash tools/phone_state.sh "$SERIAL" --ready || { echo "BENCH_LOOKS_NOT_STARTED"; exit 1; }
COOL="$(tenths)"; LEVEL_FIRST="$(level)"; T_FIRST=$SECONDS
STAMP="$(mktemp)"
STOPPED=""
for run in "${ORDER[@]}"; do
	IFS='|' read -r label values cap <<<"$run"
	bash tools/phone_state.sh "$SERIAL" --ready > /dev/null || { STOPPED="before $label: $(bash tools/phone_state.sh "$SERIAL" --ready | tail -1)"; break; }
	args=(--serial "$SERIAL" --tier LOW --no-install --seconds 20 --cap "$cap" --label "$label")
	[ -n "$values" ] && args+=(--set "$values")
	bash tools/remote_bench.sh "${args[@]}" | grep -E "REMOTE_BENCH|^phone:|^\| [A-Z]" || { STOPPED="at $label"; break; }
	rest
done
mapfile -t FILES < <(find bench -name '*.json' -newer "$STAMP" | sort)
rm -f "$STAMP"
[ "${#FILES[@]}" -eq 0 ] || python3 -I tools/bench_table.py "${FILES[@]}"
MINUTES=$(((SECONDS - T_FIRST) / 60))
echo "battery: $LEVEL_FIRST % to $(level) % in $MINUTES min"
[ -z "$STOPPED" ] || { echo "BENCH_LOOKS_STOPPED $STOPPED (${#FILES[@]} of ${#ORDER[@]} runs)"; exit 1; }
echo BENCH_LOOKS_OK
