#!/usr/bin/env bash
# Starts the game inside the drowned nave from this copy of the project, with its own save folder: your real save and your normal game stay as they are.
set -e
main() {
cd "$(dirname "$0")/.."
if [ "$(basename "$PWD")" = nave ]; then # only its own copy is ever moved to the newest version
	git clean -fq -- '*.uid' '*.import'
	git fetch -q origin Pinkypoopoo-patch-1 && git checkout -q --detach FETCH_HEAD || echo "could not get the newest version, playing the one that is here"
fi
GODOT="${GODOT:-$(command -v godot || command -v godot4 || true)}"
[ -n "$GODOT" ] || { echo "Godot was not found. Start it like this: env GODOT=/path/to/godot bash $0"; exit 1; }
SAVE="${XDG_CACHE_HOME:-$HOME/.cache}/ssz-work/nave-save"
mkdir -p "$SAVE"
if [ ! -f .godot/nave_ready ] || [ "$(cat .godot/nave_ready)" != "$(git rev-parse HEAD)" ]; then
	echo "Getting the pictures and sounds ready (only once per version, a few minutes) ..."
	"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
	git rev-parse HEAD > .godot/nave_ready
fi
export XDG_DATA_HOME="$SAVE" NAVE_REPORT="$HOME/ssz-nave-cost.txt"
exec "$GODOT" --path . --fullscreen -s res://world_lab/play.gd -- "$@"
}
main "$@"; exit
