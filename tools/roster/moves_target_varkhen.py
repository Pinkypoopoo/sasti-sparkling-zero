"""The TARGET tier's Varkhen: his key poses pushed past what a body can do, as an animator would (user order of 2026-12-25). Original work, hand-keyed.

Built on moves_varkhen.py: the same movements, contact frames and lengths, so timing, reach and hits are the same. Eight drawings are new: stance,
the two straights, the shoulder, the heavy, the cast, the dash, the hit. Two more heavies to choose from: heavy_b (hammer), heavy_c (scythe hook).
"""
import os

_here = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else "tools/roster"
_base = {"__name__": "base"}
exec(compile(open(os.path.join(_here, "moves_varkhen.py")).read(), "moves_varkhen", "exec"), _base)
CONTACT = dict(_base["CONTACT"], heavy_b=6, heavy_c=6)


def clips(P, mirror):
    t = dict(_base["clips"](P, mirror))
    # Stance: the shoulders roll over the hips, one fist far forward, the other a hammer behind him.
    V = P(hips=(0.02, -0.06, -0.24), hips_rot=(-10, 6, 12), spine=(-14, 4, 6), chest=(-10, 12, 6), neck=(8, -8, -8), head=(16, -12, -14),
          foot_l=(0.34, 0.56, 0.085), foot_r=(-0.52, -0.46, 0.085), knee_l=(0.6, 1.0, 0.1), knee_r=(-1.0, 0.7, 0.0), toe_r=0, yaw_l=-2, yaw_r=58,
          hand_l=(0.22, 0.46, 0.02), elbow_l=(1.0, 0.1, -0.5), wrist_l=(0, 0, 0), hand_r=(-0.34, -0.20, -0.22), elbow_r=(-0.8, -1.0, 0.5), wrist_r=(0, 0, 0))
    v_in = P(V, hips=(0.02, -0.05, -0.215), chest=(-5, 12, 6), hand_l=(0.23, 0.46, 0.06), hand_r=(-0.36, -0.21, -0.19))
    v_out = P(V, hips=(0.02, -0.06, -0.265), chest=(-14, 12, 6), hand_l=(0.21, 0.47, -0.02), hand_r=(-0.32, -0.18, -0.25))
    idle = [(0, V), (8, v_in), (12, v_in), (20, v_out), (24, V)]

    # The two straights: from a coil that hides the fist to an arm longer than an arm is, the back heel off the ground.
    jab_load = P(V, hips=(-0.04, -0.12, -0.24), hips_rot=(-4, 0, -18), spine=(-6, 0, -16), chest=(-4, 0, -20), head=(12, 0, 34), hand_l=(-0.34, -0.02, 0.10), elbow_l=(0.8, -0.6, 0.1))
    jab_hit = P(V, hips=(0.06, 0.34, -0.26), hips_rot=(-16, 0, 40), spine=(-18, 0, 20), chest=(-10, 0, 28), neck=(10, 0, -24), head=(16, 0, -52), foot_l=(0.26, 0.86, 0.085), foot_r=(-0.42, -0.52, 0.16), toe_r=-52, yaw_r=36,
                hand_l=(-0.02, 0.72, 0.10), elbow_l=(0.6, 0.1, -0.8), hand_r=(-0.30, -0.36, 0.02), elbow_r=(-0.9, -0.6, 0.6))
    jab_push = P(jab_hit, hips=(0.06, 0.40, -0.27), hand_l=(0.12, 0.66, -0.02))
    ram_load = P(V, hips=(-0.06, -0.10, -0.28), hips_rot=(0, -6, 56), spine=(-4, -6, 24), chest=(2, -8, 30), neck=(0, 0, -30), head=(4, 0, -66), hand_r=(-0.22, -0.40, 0.06), elbow_r=(-0.8, -0.8, 0.8), hand_l=(0.06, 0.40, 0.14))
    ram_hit = P(V, hips=(0.04, 0.40, -0.30), hips_rot=(-14, 0, -46), spine=(-18, 0, -24), chest=(-10, 0, -34), neck=(10, 0, 30), head=(16, 0, 60), foot_l=(0.30, 0.88, 0.085), foot_r=(-0.30, -0.50, 0.24), toe_r=-66, yaw_r=8,
                hand_r=(0.10, 0.74, 0.08), elbow_r=(-0.9, 0.1, -0.3), hand_l=(0.36, -0.24, 0.04), elbow_l=(0.8, -0.8, 0.5))
    ram_push = P(ram_hit, hips=(0.04, 0.46, -0.31), hand_r=(0.22, 0.70, 0.12))
    bull_load = P(V, hips=(0, -0.16, -0.36), hips_rot=(-14, 0, 60), spine=(-20, 0, 16), chest=(-14, 0, 16), neck=(10, 0, -24), head=(24, 0, -58), foot_l=(0.22, 0.24, 0.085), foot_r=(-0.40, -0.58, 0.10), toe_r=-24, hand_l=(-0.30, 0.10, -0.10), elbow_l=(0.6, 0.9, 0.0), hand_r=(-0.34, -0.36, -0.10))
    bull_hit = P(bull_load, hips=(0, 0.56, -0.24), hips_rot=(-28, 0, 72), spine=(-22, 0, 16), chest=(-12, 0, 8), neck=(14, 0, -26), head=(28, 0, -60), foot_l=(0.14, 0.96, 0.085), foot_r=(-0.22, -0.40, 0.34), toe_r=-78, hand_l=(-0.18, 0.36, 0.06), elbow_l=(0.5, 1.0, 0.3), hand_r=(-0.32, -0.44, 0.14))
    bull_thru = P(bull_hit, hips=(0, 0.66, -0.18), hips_rot=(-18, 0, 60), chest=(4, 0, 26), hand_l=(0.30, 0.34, 0.24))

    # Heavy A, the door kick: he falls backward behind his own boot, both arms flung out as weights.
    boot_load = P(V, hips=(0.08, -0.12, -0.14), hips_rot=(-14, 0, -10), spine=(-22, 0, -6), chest=(-16, 0, -8), neck=(10, 0, 0), head=(20, 0, 16), foot_l=(0.18, 0.04, 0.085), knee_l=(0.8, 0.9, 0.0), foot_r=(-0.10, 0.22, 0.86), knee_r=(-0.1, 1.0, 1.0), toe_r=20, yaw_r=4, hand_l=(0.16, 0.30, -0.10), elbow_l=(1.0, -0.2, -0.2), hand_r=(-0.16, 0.26, -0.12), elbow_r=(-1.0, -0.2, -0.2))
    boot_hit = P(V, hips=(0.16, 0.10, -0.16), hips_rot=(34, 22, -14), spine=(20, 14, -6), chest=(14, 16, -10), neck=(-14, -14, 0), head=(-26, -20, 14), foot_l=(0.26, -0.10, 0.085), toe_l=0, yaw_l=48, knee_l=(1.0, 0.7, 0.0),
                 foot_r=(-0.12, 1.10, 1.06), knee_r=(-0.5, 0.3, 1.0), toe_r=84, yaw_r=2, hand_l=(0.48, -0.14, 0.12), elbow_l=(0.5, -0.8, -0.7), hand_r=(-0.50, -0.20, 0.04), elbow_r=(-0.5, -0.8, -0.6))
    boot_down = P(V, hips=(0, 0.44, -0.34), hips_rot=(-18, 0, -34), spine=(-20, 0, -14), chest=(-12, 0, -14), head=(20, 0, 44), foot_l=(0.30, -0.24, 0.14), toe_l=-40, yaw_l=-14, foot_r=(-0.26, 0.84, 0.085), toe_r=0, yaw_r=4, hand_l=(0.40, -0.20, 0.00), hand_r=(-0.10, 0.36, -0.30))

    # Heavy B, the hammer: both fists from far behind the head straight down, the whole man folding over them.
    ham_load = P(V, hips=(0, -0.10, -0.02), hips_rot=(18, 0, 0), spine=(24, 0, 0), chest=(22, 0, 0), neck=(-8, 0, 0), head=(-20, 0, 0), foot_l=(0.30, 0.40, 0.085), foot_r=(-0.30, -0.36, 0.12), toe_r=-34, yaw_r=20,
                 hand_l=(-0.10, -0.16, 0.52), elbow_l=(0.8, 0.5, 0.6), hand_r=(0.10, -0.16, 0.52), elbow_r=(-0.8, 0.5, 0.6))
    ham_hit = P(V, hips=(0, 0.26, -0.40), hips_rot=(-34, 0, 0), spine=(-28, 0, 0), chest=(-20, 0, 0), neck=(18, 0, 0), head=(38, 0, 0), foot_l=(0.44, 0.66, 0.085), foot_r=(-0.46, -0.40, 0.14), toe_r=-46, knee_l=(0.9, 1.0, 0.0), knee_r=(-1.0, 0.8, 0.0),
                hand_l=(-0.13, 0.62, -0.12), elbow_l=(0.9, 0.0, 0.3), hand_r=(0.13, 0.62, -0.12), elbow_r=(-0.9, 0.0, 0.3))
    ham_low = P(ham_hit, hips=(0, 0.30, -0.46), spine=(-34, 0, 0), hand_l=(-0.13, 0.50, -0.46), hand_r=(0.13, 0.50, -0.46))

    # Heavy C, the scythe: a hook that starts behind his own back and carries the whole body round; one leg leaves the ground.
    scy_load = P(V, hips=(-0.08, -0.08, -0.30), hips_rot=(-4, -14, 74), spine=(-6, -10, 34), chest=(0, -14, 38), neck=(0, 6, -36), head=(4, 10, -84), foot_l=(0.30, 0.48, 0.085), foot_r=(-0.46, -0.36, 0.085),
                 hand_r=(-0.40, -0.44, 0.20), elbow_r=(-0.5, -1.0, 0.6), hand_l=(0.10, 0.40, 0.18), elbow_l=(1.0, 0.0, -0.3))
    scy_hit = P(V, hips=(0.10, 0.34, -0.22), hips_rot=(-14, 26, -44), spine=(-12, 18, -30), chest=(-6, 20, -40), neck=(8, -16, 30), head=(12, -24, 66), foot_l=(0.34, 0.62, 0.085), knee_l=(0.9, 0.9, 0.0), yaw_l=20, foot_r=(-0.64, -0.22, 0.52), knee_r=(-1.0, 0.4, 0.4), toe_r=-60, yaw_r=20,
                hand_r=(-0.20, 0.70, 0.14), elbow_r=(-1.0, 0.0, 0.5), hand_l=(0.42, -0.34, 0.16), elbow_l=(0.7, -0.8, 0.5))
    scy_thru = P(scy_hit, hips=(0.10, 0.40, -0.26), hips_rot=(-16, 22, -78), chest=(-6, 14, -54), head=(14, -16, 90), hand_r=(0.42, 0.44, 0.02), elbow_r=(-0.6, 0.6, 0.6), foot_r=(-0.34, 0.20, 0.30))

    # Cast: he tears the air open; arms wider than wide, chest out, on bent knees.
    bank = P(V, hips=(0, -0.10, -0.34), hips_rot=(-14, 0, 0), spine=(-24, 0, 0), chest=(-20, 0, 0), neck=(10, 0, 0), head=(26, 0, 0), foot_l=(0.44, 0.16, 0.085), foot_r=(-0.44, -0.14, 0.085), yaw_l=24, yaw_r=24, hand_l=(-0.36, 0.20, 0.08), elbow_l=(0.4, 0.8, -0.5), hand_r=(0.36, 0.22, 0.02), elbow_r=(-0.4, 0.8, -0.5))
    blaze = P(bank, hips=(0, 0.22, -0.34), hips_rot=(-4, 0, 0), spine=(12, 0, 0), chest=(20, 0, 0), neck=(-8, 0, 0), head=(-14, 0, 0), foot_l=(0.52, 0.52, 0.085), foot_r=(-0.54, -0.44, 0.10), knee_l=(0.8, 1.0, 0.0), knee_r=(-1.0, 0.8, 0.0), toe_r=-20,
              hand_l=(0.50, 0.26, 0.20), elbow_l=(0.5, -0.5, -0.9), hand_r=(-0.50, 0.26, 0.20), elbow_r=(-0.5, -0.5, -0.9))
    blaze_over = P(blaze, hips=(0, 0.26, -0.36), chest=(26, 0, 0), hand_l=(0.52, 0.12, 0.30), hand_r=(-0.52, 0.12, 0.30))

    # Dash and hit: a spear, and a body snapped open round the blow.
    lunge = P(bull_hit, hips=(0, 0.40, -0.34), hips_rot=(-40, 0, 54), head=(40, 0, -48), foot_l=(0.14, 0.92, 0.14), toe_l=20, foot_r=(-0.20, -0.86, 0.40), toe_r=-86, hand_r=(-0.30, -0.50, 0.24))
    snap = P(V, hips=(0.04, -0.24, -0.20), hips_rot=(18, 8, -14), spine=(24, 10, -20), chest=(20, 14, -26), neck=(10, 0, -20), head=(16, 18, -54), foot_l=(0.26, 0.40, 0.14), toe_l=24, foot_r=(-0.44, -0.62, 0.085), hand_l=(0.40, 0.18, 0.26), elbow_l=(0.8, -0.3, -0.7), hand_r=(-0.44, 0.20, 0.10), elbow_r=(-0.8, -0.3, -0.7))
    brace = P(V, hips=(0, -0.16, -0.34), hips_rot=(-14, 0, 20), spine=(-22, 0, 8), chest=(-14, 0, 14), head=(20, 0, -30), foot_r=(-0.52, -0.62, 0.085), hand_l=(-0.10, 0.34, 0.14))

    def three(load, hit, thru, n=10):
        return [(0, load), (2, hit), (4, hit), (6, thru), (n, V)]
    rival = lambda load, hit, out: [(0, V), (3, load), (5, hit), (7, hit), (10, out), (14, V)]
    t.update({
        "fist_idle": idle, "idle": idle,
        "jab_l": three(jab_load, jab_hit, jab_push), "cross_r": three(ram_load, ram_hit, ram_push),
        "light_3": [(0, bull_load), (4, bull_load), (6, bull_hit), (8, bull_hit), (11, bull_thru), (16, V)],
        "hook_heavy": [(0, boot_load), (4, boot_load), (6, boot_hit), (9, boot_hit), (11, boot_down), (13, boot_down), (16, V)],
        "heavy_b": [(0, ham_load), (4, ham_load), (6, ham_hit), (8, ham_hit), (10, ham_low), (13, ham_low), (16, V)],
        "heavy_c": [(0, scy_load), (4, scy_load), (6, scy_hit), (8, scy_hit), (11, scy_thru), (13, scy_thru), (16, V)],
        "cleave_arc": [(0, V), (3, bank), (5, bank), (7, blaze), (11, blaze_over), (15, V)],
        "dash_lunge": [(0, bull_load), (2, lunge), (7, lunge), (9, V)],
        "hit_recoil": [(0, snap), (2, snap), (5, brace), (9, V)],
        "slash_side": rival(jab_load, jab_hit, jab_push), "slash_up": rival(ram_load, ram_hit, ram_push),
        "slash_down": [(0, V), (3, boot_load), (5, boot_hit), (7, boot_hit), (10, boot_down), (14, V)],
    })
    return t
