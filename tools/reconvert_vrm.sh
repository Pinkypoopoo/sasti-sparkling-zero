#!/bin/bash
cd "$(dirname "$0")/.." || exit 1
godot --headless --path . -s res://tools/vrm_convert.gd -- AvatarSample_D_Darkness "$@" 2>&1 | grep -E "VRM_CONVERT_(OK|FAIL|ERR)" | cut -c1-30
git checkout models/vrm/AvatarSample_D_Darkness.face.png.import models/vrm/AvatarSample_D_Darkness.face_low.png.import 2>&1 | tail -1
godot --headless --path . --import 2>&1 | grep -iE "error" | head -3
