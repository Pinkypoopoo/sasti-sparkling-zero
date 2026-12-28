#!/usr/bin/env bash
# One start for every test on the branch sprite-lab: gets the newest version, prepares it, shows the list, starts what was picked, comes back to the list.
# Only a folder called ssz-tests is ever moved to the newest version; every test has a save of its own, so the real save and the normal game stay as they are.
main() {
cd "$(dirname "$0")/.." || exit 1
HERE="$PWD"
STATE="${XDG_CACHE_HOME:-$HOME/.cache}/ssz-tests"
mkdir -p "$STATE"
if [ "$(basename "$HERE")" = ssz-tests ] && [ "$SSZ_UPDATED" != 1 ]; then
	echo "Looking for a newer version ..."
	WAS="$(git rev-parse HEAD)"
	if timeout 600 git fetch -q --depth 1 origin sprite-lab && git checkout -qf --detach FETCH_HEAD; then
		[ "$WAS" = "$(git rev-parse HEAD)" ] || SSZ_UPDATED=1 exec bash play_all/start.sh "$@" # this file may be a newer one now
	else
		echo "Could not get the newest version. Starting the one that is here."
	fi
fi
find_godot || { echo "Godot 4.7 was not found. Start it like this:  env GODOT=/path/to/godot bash $HERE/play_all/start.sh"; exit 1; }
NOW="$(git rev-parse HEAD)"
if [ "$(cat .godot/ssz_ready 2>/dev/null)" != "$NOW" ]; then
	echo "Getting pictures and sounds ready. Only once per version, a few minutes the first time ..."
	"$GODOT" --headless --path . --import >"$STATE/import.log" 2>&1
	[ -d .godot/imported ] || { echo "That did not work. What Godot said: $STATE/import.log"; exit 1; }
	echo "$NOW" > .godot/ssz_ready
fi
export SSZ_CHOICE="$STATE/choice" SSZ_LAST="" SSZ_LOG="$STATE/last_test.log"
SSZ_VERSION="Version $(git log -1 --format='%h, %cd' --date=format:'%d %b %H:%M')"
export SSZ_VERSION
while true; do
	rm -f "$SSZ_CHOICE"
	XDG_DATA_HOME="$STATE/list" "$GODOT" --path . --fullscreen -s res://play_all/open.gd >"$STATE/list.log" 2>&1
	[ -s "$SSZ_CHOICE" ] || break
	mapfile -t RUN < "$SSZ_CHOICE"
	mkdir -p "$STATE/${RUN[0]}"
	echo "Starting ${RUN[0]} ..."
	XDG_DATA_HOME="$STATE/${RUN[0]}" NAVE_REPORT="$HOME/ssz-nave-cost.txt" "$GODOT" --path . --fullscreen "${RUN[@]:1}" >"$SSZ_LOG" 2>&1
	SSZ_LAST="${RUN[0]} $?"
done
}

# $GODOT, else a Godot 4.7 on the path, else the newest one in Downloads.
find_godot() {
	local one
	for one in "$GODOT" godot godot4 $(ls -1d "$HOME"/Downloads/Godot_v4.7*x86_64 "$HOME"/Downloads/*/Godot_v4.7*x86_64 2>/dev/null | sort -Vr); do
		if [ -n "$one" ] && [[ "$(timeout 20 "$one" --version 2>/dev/null)" == 4.7* ]]; then
			GODOT="$(command -v "$one")"
			return 0
		fi
	done
	return 1
}
main "$@"; exit
