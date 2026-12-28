#!/usr/bin/env bash
# Picks every test from the list as a person would, lets it run for some seconds and goes back with F10. Run it after a change in any of the folders.
#   bash play_all/check.sh              without a window, about a minute        bash play_all/check.sh <folder>     with a window, saves a picture of each test
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-godot}"
TO="$1"
WORK="$(mktemp -d)"
HOW=(--headless)
if [ -n "$TO" ]; then
	mkdir -p "$TO"
	HOW=(--resolution 1280x720 --audio-driver Dummy)
fi
"$GODOT" --headless --path . --import >"$WORK/import.log" 2>&1
one() {
	local n="$1" run
	SSZ_CHOICE="$WORK/$n" XDG_DATA_HOME="$WORK/list$n" timeout 60 "$GODOT" --headless --path . -s res://play_all/open.gd -- pick="$n" >"$WORK/pick$n.log" 2>&1
	mapfile -t run <"$WORK/$n"
	[[ " ${run[*]} " == *" -- "* ]] || run+=(--)
	XDG_DATA_HOME="$WORK/save$n" timeout "${MOST_S:-120}" "$GODOT" --path . "${HOW[@]}" --fixed-fps 60 "${run[@]:1}" shot="${TO:-$WORK}/${run[0]}.png" after="${AFTER:-300}" >"$WORK/$n.log" 2>&1
	local code=$?
	if [ $code = 0 ] && grep -q PLAY_ALL_SHOWN "$WORK/$n.log" && ! grep -qE "SCRIPT ERROR|Parse Error|Failed to load|Failed loading" "$WORK/$n.log"; then
		echo "  ok   $n ${run[0]}"
	else
		echo "  FAIL $n ${run[0]} (exit $code), log: $WORK/$n.log"
		return 1
	fi
}
BAD=0
MANY="$(grep -c '"id":' play_all/tests.gd)"
for ((n = 1; n <= MANY; n += 2)); do # two at a time
	one $n & A=$!
	if [ $((n + 1)) -le "$MANY" ]; then one $((n + 1)) || BAD=1; fi
	wait $A || BAD=1
done
[ $BAD = 0 ] && echo "PLAY_ALL_PASS" || { echo "PLAY_ALL_FAIL"; exit 1; }
