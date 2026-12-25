"""The TARGET tier's own Varkhen (user order of 2026-12-25): data/roster/varkhen.json plus what each face changes -> data/roster/target/varkhen_<a|b|c>.json.

  python3 -I tools/roster/target_variants.py      then: bash tools/roster/build_target.sh <a|b|c>

The files lie in a sub-folder on purpose: menus, tests and the other tiers look only at data/roster/*.json and never see them.
"""
import copy
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
base = json.load(open(os.path.join(ROOT, "data", "roster", "varkhen.json")))

FACES = {
    # A CLEAN: open, readable, the shadow in one wedge; the eyes carry it.
    "a": {"eyes": {"w": 44, "top": 6.8, "bot": 5.6, "slant": 0.20, "lid_pow": 3.2, "lid_w": 3.6, "iris_r": 6.0, "pupil_r": 1.7, "iris_y": 0.6, "bag": 0.0, "white": "#F2EADF",
                   "brow": [[-31, 5, 3.6], [-2, 13, 5.6], [33, 27, 1.2]]},
          "mouth": {"w": 46, "frown": 4.0, "line_w": 3.0, "lip_w": 14}, "paint": {"line_m": 0.0015, "jaw_line_m": 0.0, "jaw_facing": 2.0}},
    # B WORN: heavy brow low over small irises, bags, thick ink on nose and jaw.
    "b": {"eyes": {"w": 42, "top": 4.6, "bot": 5.4, "slant": 0.22, "lid_pow": 4.5, "lid_w": 4.6, "low_w": 1.4, "iris_r": 4.4, "pupil_r": 1.2, "iris_y": 1.2, "bag": 7, "white": "#DCCFC0",
                   "brow": [[-31, 2, 4.8], [-3, 9, 7.2], [33, 23, 2.0]]},
          "mouth": {"w": 54, "frown": 6.0, "line_w": 4.0, "lip_w": 22, "lip_y": 9}, "paint": {"line_m": 0.0026, "jaw_line_m": 0.003, "jaw_facing": 0.75, "shadow": "#6E5553"}},
    # C POSSESSED: wide staring eyes, tiny pupils, teeth.
    "c": {"eyes": {"w": 46, "top": 8.4, "bot": 6.8, "slant": 0.16, "lid_pow": 2.8, "lid_w": 3.2, "low_w": 1.6, "iris_r": 4.0, "pupil_r": 0.9, "iris_y": 0.4, "bag": 5, "white": "#FFF4E6",
                   "brow": [[-32, 6, 4.4], [-4, 14, 6.4], [34, 31, 1.0]]},
          "mouth": {"w": 58, "frown": 2.0, "line_w": 3.6, "lip_w": 20, "open": 9.0}, "paint": {"line_m": 0.0022, "jaw_line_m": 0.0, "jaw_facing": 2.0, "shadow": "#7A5D5C"}},
}
out_dir = os.path.join(ROOT, "data", "roster", "target")
os.makedirs(out_dir, exist_ok=True)
for key, change in FACES.items():
    d = copy.deepcopy(base)
    d["id"] = "target/varkhen_" + key
    d["out"] = "target/Varkhen_" + key.upper()
    d["parts"] = "res://models/roster/target/varkhen_parts.glb"
    d["build"] = "bash tools/roster/build_target.sh " + key
    d["detail"] = 2
    d["slot"] = 0
    for part, values in change.items():
        d["face"].setdefault(part, {}).update(values)
    d["spring_settings"] = {"stiffness": 1.4, "drag": 0.6, "gravity": 0.9}  # the coat swings but does not flip over his head
    d["palette"]["sheen"] = "#6A6472"
    d["moves"]["file"] = "res://models/moves/target_varkhen_moves.glb"
    clips = d["moves"]["clips"]
    for name in ("jab_l", "cross_r", "light_3", "hook_heavy", "slash_side", "slash_up", "slash_down", "dash_lunge"):
        clips[name] = dict(clips.get(name, {}), hold=1)  # fast swings: every drawing of the 24
    for name in ("fist_idle", "idle", "guard_sway", "walk_prowl", "cleave_arc", "hit_recoil", "win_pose"):
        clips[name] = dict(clips.get(name, {}), hold=2)  # held poses: 12 a second
    json.dump(d, open(os.path.join(out_dir, "varkhen_%s.json" % key), "w"), indent="\t", ensure_ascii=False)
    print("TARGET_VARIANT", d["id"])
