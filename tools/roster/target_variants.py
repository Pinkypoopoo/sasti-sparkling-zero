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
SPRINGS = {  # hair chains of head_varkhen.py CHAINS: joints, stiffness, drag, gravity
	"HairTail": (4, 0.9, 0.35, 0.7), "HairTopL": (2, 5.0, 0.45, 0.05), "HairTopC": (2, 5.0, 0.45, 0.05), "HairTopR": (2, 5.0, 0.45, 0.05),
	"HairLockL": (2, 12.0, 0.5, 0.0), "HairLockR": (2, 12.0, 0.5, 0.0),
}
out_dir = os.path.join(ROOT, "data", "roster", "target")
os.makedirs(out_dir, exist_ok=True)
for key in ("a", "b"):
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
	d["spring_settings"] = {"stiffness": 1.4, "drag": 0.6, "gravity": 0.9}  # the coat swings but does not flip over his head
	d["springs"] = d["springs"] + [{"name": n, "joints": ["%s_%d" % (n, i) for i in range(k)], "stiffness": s, "drag": g, "gravity": w} for n, (k, s, g, w) in SPRINGS.items()]
	d["moves"]["file"] = "res://models/moves/target_varkhen_moves.glb"
	clips = d["moves"]["clips"]
	for name in ("jab_l", "cross_r", "light_3", "hook_heavy", "slash_side", "slash_up", "slash_down", "dash_lunge"):
		clips[name] = dict(clips.get(name, {}), hold=1)  # fast swings: every drawing of the 24
	for name in ("fist_idle", "idle", "guard_sway", "walk_prowl", "cleave_arc", "hit_recoil", "win_pose"):
		clips[name] = dict(clips.get(name, {}), hold=2)  # held poses: 12 a second
	json.dump(d, open(os.path.join(out_dir, "varkhen_%s.json" % key), "w"), indent="\t", ensure_ascii=False)
	print("TARGET_VARIANT", d["id"])
