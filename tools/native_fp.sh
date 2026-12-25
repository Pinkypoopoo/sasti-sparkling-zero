#!/usr/bin/env bash
# Fingerprint of everything a patch .pck cannot change on an installed APK: engine version, the Android export preset (permissions,
# plugins), and project.godot outside [application] (global shader uniforms, input map, physics and rendering settings
# are read once at engine start). Equal fingerprint = an OTA patch is enough; different = a new APK is needed.
# What only iOS reads (its preset, settings ending in .ios) does not count: no phone needs a new APK for it.
#   bash tools/native_fp.sh                 this folder
#   bash tools/native_fp.sh --at <commit>   the files of that commit, by the same rule
#   bash tools/native_fp.sh --old <commit>  the files of that commit, by the rule up to apk-bdaa38d: every preset counted
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
RULE="${1:-}"
COMMIT="${2:-}"
file() { if [ -n "$COMMIT" ]; then git show "$COMMIT:$1"; else cat "$1"; fi; }
outside_application() { awk '/^\[/{skip = ($0 == "[application]")} !skip'; }
{
	"$GODOT_BIN" --version 2>/dev/null | head -1
	if [ "$RULE" = --old ]; then
		file export_presets.cfg
		file project.godot | outside_application
	else
		file export_presets.cfg | awk '/^\[preset\.[0-9]+\]$/ { if (ours) printf "%s", block; block = ""; ours = 0 }
			/^platform="Android"$/ { ours = 1 }
			{ block = block $0 "\n" }
			END { if (ours) printf "%s", block }'
		file project.godot | outside_application | awk '!/^[^=]*\.ios=/'
	fi
	find . -path ./.git -prune -o \( -name '*.gdextension' -o -path './android/*' \) -type f -print 2>/dev/null | sort | xargs -r sha256sum
} | sha256sum | cut -d' ' -f1
