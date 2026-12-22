#!/usr/bin/env bash
# Block H: crops of several stills side by side, all at one height (before/after checks, close-ups).
#   bash tools/roster/strip.sh <out.png> <height px> <file>[@WxH+X+Y] [<file>[@WxH+X+Y] ...]
set -euo pipefail
out="${1:?usage: strip.sh <out.png> <height> <file[@crop]>...}"
height="$2"
shift 2
args=()
for spec in "$@"; do
	file="${spec%%@*}"
	args+=("(" "$file")
	[ "$file" = "$spec" ] || args+=(-crop "${spec#*@}" +repage)
	args+=(-resize "x${height}" ")")
done
magick "${args[@]}" +append "$out"
echo "STRIP_OK $out"
