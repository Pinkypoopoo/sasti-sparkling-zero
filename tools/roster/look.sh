#!/usr/bin/env bash
# Block H: build one roster fighter and put a quick look next to his sheet (HIGH stills: front, side, face).
#   bash tools/roster/look.sh <id> <label> [--no-build]      -> /tmp/ssz_stills/<label>/look.png
set -euo pipefail
cd "$(dirname "$0")/../.."
id="${1:?usage: look.sh <id> <label> [--no-build]}"
label="$2"
if [ "${3:-}" != "--no-build" ]; then
	bash tools/roster/build_fighter.sh "$id" 2>&1 | grep -o -E "ROSTER_PARTS_OK.*|ROSTER_RIG_FAIL.*|VRM_CONVERT_[A-Z]+|\"tris_high\":[0-9]+,\"tris_low\":[0-9]+|\"draw_calls\":[0-9]+|.*Error.*|.*Traceback.*"
fi
godot --path . --resolution 1200x540 -s res://tools/roster/roster_stills.gd -- "$id" "$label" 2 0 2>&1 | grep -E "ROSTER_STILLS|gpu_ms|SCRIPT ERROR"
sheet=$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); f=d["sheet_front"]["box"]; s=d["sheet_side"]["box"]; print("%s@%dx%d+%d+%d %s@%dx%d+%d+%d" % (d["sheet"], f[2], f[3], f[0], f[1], d["sheet"], s[2], s[3], s[0], s[1]))' "data/roster/${id}.json")
out="/tmp/ssz_stills/${label}"
# shellcheck disable=SC2086
bash tools/roster/strip.sh "$out/look.png" 900 $sheet "$out/${id}_front.png@330x540+435+0" "$out/${id}_side.png@330x540+435+0" "$out/${id}_face.png@480x540+360+0"
