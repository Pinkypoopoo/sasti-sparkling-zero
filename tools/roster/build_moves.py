"""Block M2: bakes one fighter's own key poses into models/moves/<id>_moves.glb.

  blender -b --factory-startup --python-exit-code 1 --python tools/roster/build_moves.py -- <id>

Poses: tools/roster/moves_<id>.py (original, hand-keyed). Rig and IK solver: tools/build_demo_fighter.py, reused as is, so the
clips sit on the same skeleton as the shared ones and vrm_fighter.gd retargets them the same way. The GLB holds an armature,
one invisible-size triangle (glTF needs a skin to keep a skeleton) and the actions; it is never drawn.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
who = sys.argv[sys.argv.index("--") + 1]

rig_path = os.path.join(ROOT, "tools", "build_demo_fighter.py")
source = open(rig_path).read().rstrip()
assert source.endswith("\nmain()"), "build_demo_fighter.py no longer ends with main()"
rig = {"__file__": rig_path, "__name__": "rig"}
exec(compile(source[: -len("main()")], rig_path, "exec"), rig)
import bpy  # noqa: E402  (after the rig script reset Blender)

pose_path = os.path.join(HERE, "moves_%s.py" % who)
moves = {"__file__": pose_path, "__name__": "moves"}
exec(compile(open(pose_path).read(), pose_path, "exec"), moves)
table = moves["clips"](rig["P"], rig["mirror"])
rig["clip_table"] = lambda: table

for name, contact in moves["CONTACT"].items():
    assert contact in [f for f, _ in table[name]], "%s has no key pose on its contact frame %d" % (name, contact)
for name, keys in table.items():
    frames = [f for f, _ in keys]
    assert frames[0] == 0 and frames == sorted(set(frames)), "%s: bad key frames %s" % (name, frames)

bpy.context.scene.render.fps = rig["FPS"]
arm = rig["build_armature"]()
mesh = bpy.data.meshes.new("MovesSkin")
mesh.from_pydata([(0, 0, 0), (0.001, 0, 0), (0, 0.001, 0)], [], [(0, 1, 2)])
skin = bpy.data.objects.new("MovesSkin", mesh)
bpy.context.scene.collection.objects.link(skin)
for bone in arm.data.bones:
    skin.vertex_groups.new(name=bone.name).add([0, 1, 2], 1.0 if bone.name == "Root" else 0.0001, "REPLACE")
skin.parent = arm
skin.modifiers.new("Armature", "ARMATURE").object = arm
names = rig["build_clips"](arm)

out = os.path.join(ROOT, "models", "moves", "%s_moves.glb" % who)
os.makedirs(os.path.dirname(out), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=False, export_skins=True,
                          export_animations=True, export_animation_mode="ACTIONS")
print("MOVES_OK %s clips=%d bytes=%d" % (os.path.relpath(out, ROOT), len(names), os.path.getsize(out)))
