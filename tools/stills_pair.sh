#!/usr/bin/env bash
# Side-by-side before/after sheets from two anime_stills.gd runs (same views, same framing).
#   bash tools/stills_pair.sh <before_dir> <after_dir> <out.png> [view ...]
# Default views: vrm_front vrm_three_quarter vrm_face vrm_tpp_punch procedural_three_quarter.
# Each row is one view: before on the left, after on the right, labelled.
set -euo pipefail
before="$1"; after="$2"; out="$3"; shift 3
views=("$@")
if [ ${#views[@]} -eq 0 ]; then
	views=(vrm_front vrm_three_quarter vrm_face vrm_tpp_punch procedural_three_quarter)
fi
args=()
for v in "${views[@]}"; do
	[ -f "$before/$v.png" ] && [ -f "$after/$v.png" ] || { echo "missing $v"; continue; }
	args+=(-label "$v  before" "$before/$v.png" -label "$v  after" "$after/$v.png")
done
montage "${args[@]}" -tile 2x -geometry 1200x540+4+4 -background '#111' -fill '#ddd' -pointsize 22 "$out"
echo "STILLS_PAIR $out"
