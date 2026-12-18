#!/usr/bin/env bash
# Fingerprint of everything a patch .pck cannot change on an installed APK: engine version, export preset (permissions,
# plugins), and project.godot outside [application] (global shader uniforms, input map, physics and rendering settings
# are read once at engine start). Equal fingerprint = an OTA patch is enough; different = a new APK is needed.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
GODOT_BIN="${GODOT_BIN:-godot}"
{
	"$GODOT_BIN" --version 2>/dev/null | head -1
	cat export_presets.cfg
	awk '/^\[/{skip = ($0 == "[application]")} !skip' project.godot
	find . -path ./.git -prune -o \( -name '*.gdextension' -o -path './android/*' \) -type f -print 2>/dev/null | sort | xargs -r sha256sum
} | sha256sum | cut -d' ' -f1
