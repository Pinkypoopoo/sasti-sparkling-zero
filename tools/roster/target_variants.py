"""The TARGET tier's own Varkhen (user orders of 2026-12-25): data/roster/varkhen.json plus his own head -> data/roster/target/varkhen_<a|b>.json.

  python3 -I tools/roster/target_variants.py      then: bash tools/roster/build_target.sh <a|b>

Two heads to compare, same eyes, brows, scar and hair (tools/roster/head_varkhen.py): a = the VRoid face he had, reshaped; b = Blender Studio's CC0 head.
The files lie in a sub-folder on purpose: menus, tests and the other tiers look only at data/roster/*.json and never see them.
"""
import copy
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
base = json.load(open(os.path.join(ROOT, "data", "roster", "varkhen.json")))
out_dir = os.path.join(ROOT, "data", "roster", "target")
os.makedirs(out_dir, exist_ok=True)
for key in ("b",):  # "a", his old face reshaped, was rejected by the user; head_varkhen.py can still build it
	d = copy.deepcopy(base)
	d["id"] = "target/varkhen_" + key
	d["out"] = "target/Varkhen_" + key.upper()
	d["parts"] = "res://models/roster/target/varkhen_%s_parts.glb" % key
	d["build"] = "bash tools/roster/build_target.sh " + key
	d["detail"] = 2
	d["slot"] = 0
	d["head"] = {"base": key, "info": "res://models/roster/target/varkhen_%s_head.json" % key, "iris": "#C22C12", "iris_dark": "#4A0C0A", "white": "#EFE6DA", "lid": "#7E5B55", "glow": 0.6}
	d["hide_materials"] = d["hide_materials"] + ["_Face_00_SKIN", "FaceMouth", "EyeWhite", "FaceEyeline", "FaceBrow", "EyeIris", "EyeHighlight", "EyeExtra"]
	d.pop("trim", None)
	d["palette"].update({"skin": "#CBA38F", "skin_shade": "#9A6E63", "skin_ink": "#22110F", "hair": "#1A161E", "tie": "#7A2A20"})
	d["skin"] = d["palette"]["skin"]
	d["cuff"] = [0.70, 0.92, 0.016, 0.026]  # the shortest of three sizes tried: hands free (2026-12-26)
	d["springs"] = []  # cloth and hair hang on target_cloth.gd, not on the add-on's springs
	d["moves"] = {"note": "His own movement, solved on his own skeleton: varkhen_moves.gd (key drawings), pose_solver.gd, tools/bake_moves.gd.",
		"licence": "Original, hand-keyed for this game (no motion capture, nothing traced or copied).", "library": "res://models/moves/target_varkhen.res"}
	json.dump(d, open(os.path.join(out_dir, "varkhen_%s.json" % key), "w"), indent="\t", ensure_ascii=False)
	print("TARGET_VARIANT", d["id"])
