"""Look round 6: a fighter's key poses from behind (the game's camera) and from the side, in about 2 s, before anything is baked.

  bash tools/roster/pose_view.sh <id> <clip:frame> [clip:frame ...]      e.g. varkhen idle:0 hook_heavy:6 cleave_arc:7

Reads tools/roster/moves_<id>.py and models/roster/<id>_parts.glb and writes only pictures. The armour is posed, not the skin, and the coat does not
swing; the game has the last word (tools/roster/moves_sheet.sh). Left and right are swapped against the game's picture.
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT, WHO, *WANTED = sys.argv[sys.argv.index("--") + 1:]
BASE = dict(hips=(0, 0, -0.025), hips_rot=(0, 0, 0), spine=(-2, 0, 0), chest=(-2, 0, 0), neck=(2, 0, 0), head=(0, 0, 0), halo=(0, 0, 0),
            veil_b=(0, 0, 0), veil_l=(0, 0, 0), veil_r=(0, 0, 0),
            hand_l=(0.13, 0.05, -0.51), elbow_l=(0.5, -1, 0), wrist_l=(0, 0, 0), hand_r=(-0.13, 0.05, -0.51), elbow_r=(-0.5, -1, 0), wrist_r=(0, 0, 0),
            foot_l=(0.17, 0.03, 0.085), knee_l=(0.15, 1, 0), toe_l=0, yaw_l=-10, foot_r=(-0.17, -0.03, 0.085), knee_r=(-0.15, 1, 0), toe_r=0, yaw_r=10)


def P(base=None, **kw):  # as in tools/build_demo_fighter.py
    return dict(base or BASE, **kw)


moves = {}
moves["__file__"] = os.path.join(HERE, "moves_%s.py" % WHO)
exec(compile(open(moves["__file__"]).read(), "moves", "exec"), moves)
table = moves["clips"](P, lambda pose: pose)
POSES = {w.replace(":", "_"): dict(table[w.split(":")[0]])[int(w.split(":")[1])] for w in WANTED}

sc = bpy.context.scene
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "models", "roster", "%s_parts.glb" % WHO.replace("target_", "")))
for o in [o for o in bpy.data.objects if o.name.startswith("Icosphere")]:
    bpy.data.objects.remove(o)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
S = Matrix(((1,0,0),(0,-1,0),(0,0,1)))
RB = {b.name: b for b in arm.data.bones}
MAP = {"Hips":"Hips","Spine":"Spine","Chest":"Chest","Neck":"Neck","Head":"Head"}
for s, w in (("L","Left"),("R","Right")):
    MAP.update({"Arm_"+s: w+"UpperArm","Elbow_"+s: w+"LowerArm","Hand_"+s: w+"Hand","Hip_"+s: w+"UpperLeg","Knee_"+s: w+"LowerLeg","Foot_"+s: w+"Foot"})
H = {k: S @ RB[v].head_local for k, v in MAP.items()}
PAR = {"Hips":None,"Spine":"Hips","Chest":"Spine","Neck":"Chest","Head":"Neck"}
for s in "LR": PAR.update({"Arm_"+s:"Chest","Elbow_"+s:"Arm_"+s,"Hand_"+s:"Elbow_"+s,"Hip_"+s:"Hips","Knee_"+s:"Hip_"+s,"Foot_"+s:"Knee_"+s})
K = H["Hip_L"].z / 0.92
def rot(d): return Euler([math.radians(a) for a in d], "XYZ").to_matrix()
def frame(d, pole):
    x = d.normalized(); y = pole - x * pole.dot(x)
    if y.length < 1e-5: y = x.orthogonal()
    y.normalize(); return Matrix((x, y, x.cross(y))).transposed()
def solve(p):
    G, Q = {}, {}
    def place(n):
        q = PAR[n]
        Q[n] = H[n] + Vector(p["hips"]) * K if q is None else Q[q] + G[q] @ (H[n] - H[q])
    def fk(n, d):
        place(n); G[n] = d if PAR[n] is None else G[PAR[n]] @ d
    for n, k in (("Hips","hips_rot"),("Spine","spine"),("Chest","chest"),("Neck","neck"),("Head","head")): fk(n, rot(p[k]))
    def ik(a, b, c, tgt, pole, prest):
        place(a); s = Q[a]; l1 = (H[b]-H[a]).length; l2 = (H[c]-H[b]).length
        to = tgt - s; d = min(max(to.length, abs(l1-l2)+0.02), (l1+l2)*0.999); u = to.normalized()
        q = pole - u * pole.dot(u); q = q.normalized() if q.length > 1e-5 else u.orthogonal().normalized()
        al = (l1*l1 - l2*l2 + d*d)/(2*d); out = math.sqrt(max(l1*l1 - al*al, 0)); mid = s + u*al + q*out; end = s + u*d
        G[a] = frame(mid-s, q) @ frame(H[b]-H[a], prest).inverted(); Q[b] = mid
        G[b] = frame(end-mid, q) @ frame(H[c]-H[b], prest).inverted()
    for s in "LR":
        l = s.lower(); place("Arm_"+s)
        yaw = rot((0,0,p["hips_rot"][2]+p["spine"][2]+p["chest"][2]))
        ik("Arm_"+s,"Elbow_"+s,"Hand_"+s, Q["Arm_"+s] + yaw @ Vector(p["hand_"+l]) * 0.86, yaw @ Vector(p["elbow_"+l]), Vector((0,-1,0)))
        fk("Hand_"+s, rot(p["wrist_"+l]))
        ik("Hip_"+s,"Knee_"+s,"Foot_"+s, Vector(p["foot_"+l]) * K, Vector(p["knee_"+l]), Vector((0,1,0)))
        place("Foot_"+s); G["Foot_"+s] = rot((p["toe_"+l],0,p["yaw_"+l]))
    return G, Q
for pb in arm.pose.bones: pb.matrix_basis = Matrix.Identity(4)
bpy.context.view_layer.update()
cam = bpy.data.objects.get("GameCam")
if cam is None:
    cam = bpy.data.objects.new("GameCam", bpy.data.cameras.new("GameCam")); sc.collection.objects.link(cam)
cam.data.sensor_fit = "VERTICAL"; cam.data.angle = math.radians(54)
sc.camera = cam
sc.render.engine = "BLENDER_WORKBENCH"; sh = sc.display.shading
sh.light = "FLAT"; sh.color_type = "MATERIAL"; sh.show_object_outline = True
sc.render.resolution_x = 460; sc.render.resolution_y = 520; sc.render.film_transparent = False
if sc.world is None: sc.world = bpy.data.worlds.new("W")
sc.world.color = (0.62, 0.5, 0.4)
for name, p in POSES.items():
    G, Q = solve(p)
    for n in PAR:
        pb = arm.pose.bones[MAP[n]]
        pb.matrix = Matrix.Translation(S @ Q[n]) @ (S @ G[n] @ S @ RB[MAP[n]].matrix_local.to_3x3()).to_4x4()
        bpy.context.view_layer.update()
    for view, at, to in (("back", (0.5, 3.3, 1.75), (0.0, 0.0, 1.0)), ("side", (3.4, 0.0, 1.1), (0.0, 0.0, 1.0))):
        cam.location = at; cam.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(OUT, "%s_%s.png" % (name, view))
        bpy.ops.render.render(write_still=True)
print("POSE_VIEW_OK %s" % " ".join(POSES))
