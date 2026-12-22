"""Block M2: Dromak's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

Read by tools/roster/build_moves.py. The idea: a pair of jaws. He stands square and hunched with both stone gauntlets open in front
of him, elbows wide, head sunk between the shoulders. Nothing he does is a punch: he swats, he claps, he closes the jaws, and what
is inside gets buried from above. Slow to start, and nothing stops halfway.
Space and CONTACT: see moves_zevrik.py (torso Z+ = left shoulder forward: a right-hand blow turns Z-).
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5, "cleave_arc": 7}


def clips(P, mirror):
    D = P(hips=(0, 0.00, -0.17), hips_rot=(-6, 0, 0), spine=(-16, 0, 0), chest=(-16, 0, 0), neck=(10, 0, 0), head=(24, 0, 0),
          foot_l=(0.36, 0.12, 0.085), foot_r=(-0.36, -0.10, 0.085), knee_l=(0.9, 1.0, 0.1), knee_r=(-0.9, 1.0, 0.1), toe_r=0, yaw_l=26, yaw_r=30,
          hand_l=(0.26, 0.36, -0.20), elbow_l=(1.0, -0.1, 0.1), wrist_l=(0, 0, 0),
          hand_r=(-0.28, 0.32, -0.28), elbow_r=(-1.0, -0.1, 0.1), wrist_r=(0, 0, 0))

    # Idle: the weight goes from foot to foot and the jaws work slowly, one up while the other sinks.
    d_l = P(D, hips=(0.07, 0.01, -0.19), spine=(-17, 5, 0), hand_l=(0.28, 0.36, -0.28), hand_r=(-0.26, 0.36, -0.16), head=(25, -4, -4))
    d_r = P(D, hips=(-0.07, 0.01, -0.19), spine=(-17, -5, 0), hand_l=(0.25, 0.38, -0.10), hand_r=(-0.30, 0.30, -0.34), head=(25, 4, 4))

    # Guard: two slabs of stone, side by side, and only the eyes above them.
    guard = P(D, hips=(0, -0.04, -0.24), spine=(-20, 0, 0), chest=(-12, 0, 0), head=(26, 0, 0), hand_l=(-0.08, 0.34, 0.06), elbow_l=(0.6, 0.4, -0.9), hand_r=(0.08, 0.34, 0.06), elbow_r=(-0.6, 0.4, -0.9))
    guard_a = P(guard, hips=(0.03, -0.03, -0.25), spine=(-20, 3, 0))
    guard_b = P(guard, hips=(-0.03, -0.05, -0.25), spine=(-20, -3, 0))

    # Light 1: a swat with the flat of the left gauntlet, from outside in.
    swat_load = P(D, hips=(0.04, -0.05, -0.20), hips_rot=(-6, 0, -24), spine=(-12, 0, -12), chest=(-10, 0, -18), neck=(8, 0, 14), head=(20, 0, 36), hand_l=(0.50, -0.02, -0.04), elbow_l=(0.8, -0.6, 0.0))
    swat_hit = P(D, hips=(-0.02, 0.20, -0.22), hips_rot=(-8, 0, 20), spine=(-16, 0, 12), chest=(-12, 0, 16), neck=(8, 0, -14), head=(22, 0, -32), foot_l=(0.32, 0.40, 0.085), foot_r=(-0.34, -0.22, 0.10), toe_r=-16,
                 hand_l=(0.02, 0.56, -0.02), elbow_l=(1.0, 0.0, 0.2), wrist_l=(0, 0, 30), hand_r=(-0.34, 0.14, -0.34))
    swat_thru = P(swat_hit, chest=(-12, 0, 30), head=(22, 0, -44), hand_l=(-0.26, 0.42, -0.06))

    # Light 2: the other hand comes back the other way: a slow back-hand like a door of rock.
    slab_load = P(D, hips=(0.02, 0.02, -0.24), hips_rot=(-6, 0, -28), spine=(-18, 0, -14), chest=(-14, 0, -18), neck=(8, 0, 14), head=(24, 0, 40), hand_r=(0.32, 0.26, -0.12), elbow_r=(-0.6, 0.8, 0.2), hand_l=(0.34, 0.14, -0.30))
    slab_hit = P(D, hips=(0.02, 0.22, -0.20), hips_rot=(-6, 0, 8), spine=(-12, 0, 6), chest=(-8, 0, 8), neck=(8, 0, -6), head=(18, 0, -16), foot_l=(0.34, 0.36, 0.085), foot_r=(-0.32, -0.20, 0.12), toe_r=-20,
                 hand_r=(-0.04, 0.57, 0.02), elbow_r=(-1.0, 0.2, 0.0), wrist_r=(0, 0, -30), hand_l=(0.40, 0.04, -0.28))
    slab_thru = P(slab_hit, hips_rot=(-6, 0, 28), chest=(-4, 0, 26), head=(18, 0, -48), hand_r=(-0.46, 0.30, 0.10), elbow_r=(-0.9, -0.4, 0.0))

    # Light 3, the Grave Grip: the jaws open as wide as they go, then shut on him.
    open_ = P(D, hips=(0, -0.08, -0.22), hips_rot=(0, 0, 0), spine=(-4, 0, 0), chest=(6, 0, 0), neck=(2, 0, 0), head=(10, 0, 0), hand_l=(0.52, 0.18, 0.02), elbow_l=(0.8, -0.6, 0.1), hand_r=(-0.52, 0.18, 0.02), elbow_r=(-0.8, -0.6, 0.1))
    shut = P(D, hips=(0, 0.30, -0.26), hips_rot=(-14, 0, 0), spine=(-22, 0, 0), chest=(-14, 0, 0), neck=(14, 0, 0), head=(32, 0, 0), foot_l=(0.30, 0.54, 0.085), foot_r=(-0.32, -0.20, 0.14), toe_r=-34,
             hand_l=(-0.12, 0.52, -0.04), elbow_l=(1.0, 0.2, 0.2), hand_r=(0.12, 0.50, -0.12), elbow_r=(-1.0, 0.2, 0.2))
    crush = P(shut, hips=(0, 0.28, -0.16), hips_rot=(-4, 0, 0), spine=(-6, 0, 0), chest=(-2, 0, 0), head=(12, 0, 0), hand_l=(-0.18, 0.30, -0.10), hand_r=(0.18, 0.30, -0.14))

    # Heavy: both gauntlets locked together over his head, and the grave is dug from above.
    lift = P(D, hips=(0, -0.02, -0.26), spine=(-20, 0, 0), head=(30, 0, 0), hand_l=(-0.14, 0.34, -0.40), elbow_l=(0.9, -0.2, 0.0), hand_r=(0.14, 0.34, -0.40), elbow_r=(-0.9, -0.2, 0.0))
    over = P(D, hips=(0, -0.04, 0.02), hips_rot=(8, 0, 0), spine=(12, 0, 0), chest=(14, 0, 0), neck=(-6, 0, 0), head=(-14, 0, 0), foot_l=(0.32, 0.10, 0.12), toe_l=-24, foot_r=(-0.32, -0.12, 0.13), toe_r=-28,
             hand_l=(-0.16, -0.06, 0.54), elbow_l=(0.9, 0.3, 0.3), hand_r=(0.16, -0.06, 0.54), elbow_r=(-0.9, 0.3, 0.3))
    bury = P(D, hips=(0, 0.24, -0.34), hips_rot=(-20, 0, 0), spine=(-26, 0, 0), chest=(-14, 0, 0), neck=(12, 0, 0), head=(36, 0, 0), foot_l=(0.34, 0.44, 0.085), foot_r=(-0.34, -0.18, 0.12), toe_r=-24,
             hand_l=(-0.17, 0.56, -0.04), elbow_l=(0.9, 0.0, 0.5), hand_r=(0.17, 0.56, -0.04), elbow_r=(-0.9, 0.0, 0.5))
    buried = P(bury, hips=(0, 0.26, -0.48), hips_rot=(-26, 0, 0), spine=(-34, 0, 0), head=(50, 0, 0), hand_l=(-0.16, 0.38, -0.44), hand_r=(0.16, 0.38, -0.44))

    # Special: he claps the gauntlets together in front of his chest and the stone rings.
    spread = P(open_, hips=(0, -0.06, -0.12), chest=(12, 0, 0), hand_l=(0.54, 0.02, 0.10), hand_r=(-0.54, 0.02, 0.10))
    clap = P(D, hips=(0, 0.20, -0.22), hips_rot=(-8, 0, 0), spine=(-14, 0, 0), chest=(-10, 0, 0), head=(20, 0, 0), foot_l=(0.36, 0.38, 0.085), foot_r=(-0.36, -0.20, 0.10), toe_r=-16,
             hand_l=(-0.15, 0.54, 0.04), elbow_l=(1.0, 0.1, 0.0), hand_r=(0.15, 0.54, 0.04), elbow_r=(-1.0, 0.1, 0.0))
    ring = P(clap, hips=(0, 0.22, -0.23), hand_l=(-0.02, 0.54, 0.10), hand_r=(0.02, 0.54, 0.10), head=(14, 0, 0))

    # Awakening: knuckles on the floor, then he stands up all the way for the only time in the fight.
    knuckle = P(D, hips=(0, 0.02, -0.46), hips_rot=(-14, 0, 0), spine=(-34, 0, 0), chest=(-18, 0, 0), head=(46, 0, 0), hand_l=(0.06, 0.26, -0.52), elbow_l=(1.0, -0.2, 0.1), hand_r=(-0.06, 0.26, -0.52), elbow_r=(-1.0, -0.2, 0.1))
    full = P(D, hips=(0, 0.02, 0.00), hips_rot=(4, 0, 0), spine=(8, 0, 0), chest=(14, 0, 0), neck=(4, 0, 0), head=(8, 0, 0), hand_l=(0.50, 0.10, 0.14), elbow_l=(0.7, -0.3, -0.7), hand_r=(-0.50, 0.10, 0.14), elbow_r=(-0.7, -0.3, -0.7))

    # Hit: a wall that was struck. The head rocks, the arms swing out, the feet stay.
    snap = P(D, hips=(0.02, -0.10, -0.16), hips_rot=(2, 0, -6), spine=(2, 0, -8), chest=(2, 4, -8), neck=(8, 0, -6), head=(14, 6, -14), hand_l=(0.40, 0.24, -0.26), hand_r=(-0.42, 0.18, -0.30))
    settle = P(D, hips=(0, -0.05, -0.23), spine=(-20, 0, 0), head=(30, 0, 0), hand_l=(0.26, 0.32, -0.30), hand_r=(-0.28, 0.28, -0.36))

    # Walk: he heaves himself from one leg to the other, the free gauntlet swings round with the hip.
    lumber_l = P(D, hips=(0.08, 0.02, -0.16), hips_rot=(-6, 4, -12), spine=(-14, 4, -4), chest=(-14, 0, -6), neck=(8, 0, 8), head=(22, 0, 14), foot_l=(0.28, 0.32, 0.085), toe_l=8, foot_r=(-0.30, -0.30, 0.11), toe_r=-18, hand_l=(0.32, 0.12, -0.38), hand_r=(-0.20, 0.42, -0.26))
    lumber_pass_l = P(D, hips=(0.11, 0.02, -0.12), hips_rot=(-6, 7, 0), spine=(-14, 8, 0), foot_l=(0.26, 0.02, 0.085), foot_r=(-0.36, 0.02, 0.24), toe_r=-6, hand_l=(0.32, 0.22, -0.36), hand_r=(-0.30, 0.32, -0.28))
    lumber_r = P(D, hips=(-0.08, 0.02, -0.16), hips_rot=(-6, -4, 12), spine=(-14, -4, 4), chest=(-14, 0, 6), neck=(8, 0, -8), head=(22, 0, -14), foot_l=(0.30, -0.30, 0.11), toe_l=-18, foot_r=(-0.28, 0.32, 0.085), toe_r=8, hand_l=(0.20, 0.44, -0.24), hand_r=(-0.32, 0.12, -0.40))
    lumber_pass_r = P(D, hips=(-0.11, 0.02, -0.12), hips_rot=(-6, -7, 0), spine=(-14, -8, 0), foot_l=(0.36, 0.02, 0.24), toe_l=-6, foot_r=(-0.26, 0.02, 0.085), hand_l=(0.30, 0.34, -0.26), hand_r=(-0.32, 0.22, -0.38))

    # Run: an avalanche with arms. Both gauntlets are held out in front, open; the legs hurry to stay under him.
    rush_l = P(D, hips=(0.04, 0.10, -0.20), hips_rot=(-16, 3, -8), spine=(-18, 3, -2), chest=(-12, 0, -2), neck=(14, 0, 4), head=(32, 0, 8), foot_l=(0.24, 0.48, 0.12), toe_l=12, yaw_l=14, foot_r=(-0.26, -0.42, 0.30), toe_r=-52, yaw_r=16, knee_l=(0.4, 1.0, 0.3), knee_r=(-0.4, 1.0, 0.0),
               hand_l=(0.22, 0.46, -0.06), hand_r=(-0.24, 0.42, -0.18))
    rush_pass_l = P(rush_l, hips=(0.06, 0.10, -0.25), hips_rot=(-17, 5, 0), foot_l=(0.24, -0.04, 0.085), toe_l=0, foot_r=(-0.26, 0.14, 0.36), toe_r=-16, hand_l=(0.24, 0.44, -0.14), hand_r=(-0.24, 0.44, -0.12))
    rush_r = P(rush_l, hips=(-0.04, 0.10, -0.20), hips_rot=(-16, -3, 8), spine=(-18, -3, 2), chest=(-12, 0, 2), neck=(14, 0, -4), head=(32, 0, -8), foot_l=(0.26, -0.42, 0.30), toe_l=-52, knee_l=(0.4, 1.0, 0.0), foot_r=(-0.24, 0.48, 0.12), toe_r=12, knee_r=(-0.4, 1.0, 0.3),
               hand_l=(0.24, 0.42, -0.18), hand_r=(-0.22, 0.46, -0.06))
    rush_pass_r = P(rush_r, hips=(-0.06, 0.10, -0.25), hips_rot=(-17, -5, 0), foot_l=(0.26, 0.14, 0.36), toe_l=-16, foot_r=(-0.24, -0.04, 0.085), toe_r=0, hand_l=(0.24, 0.44, -0.12), hand_r=(-0.24, 0.44, -0.14))

    # Dash: he throws himself at the man's waist, arms first.
    tackle_load = P(D, hips=(0, -0.08, -0.30), spine=(-22, 0, 0), head=(32, 0, 0), hand_l=(0.36, 0.10, -0.30), hand_r=(-0.36, 0.10, -0.32))
    tackle = P(D, hips=(0, 0.28, -0.30), hips_rot=(-38, 0, 0), spine=(-18, 0, 0), chest=(-8, 0, 0), neck=(20, 0, 0), head=(42, 0, 0), foot_l=(0.22, 0.06, 0.20), toe_l=-30, yaw_l=10, foot_r=(-0.24, -0.54, 0.34), toe_r=-74, yaw_r=10, knee_l=(0.3, 1.0, 0.2), knee_r=(-0.3, 1.0, -0.2),
               hand_l=(0.20, 0.52, 0.10), elbow_l=(1.0, 0.0, 0.1), hand_r=(-0.20, 0.52, 0.06), elbow_r=(-1.0, 0.0, 0.1))

    # Intro: he drags himself out of the ground on his knuckles and beats the gauntlets together, twice.
    rise = P(knuckle, hips=(0, -0.10, -0.62), hips_rot=(-20, 0, 0), head=(20, 0, 0))
    up = P(D, hips=(0, 0, -0.10), spine=(-8, 0, 0), chest=(-4, 0, 0), head=(14, 0, 0), hand_l=(0.30, 0.34, -0.06), hand_r=(-0.30, 0.34, -0.06))
    knock = P(up, hips=(0, 0.02, -0.14), chest=(-10, 0, 0), hand_l=(-0.13, 0.42, 0.00), hand_r=(0.13, 0.42, 0.00))

    # Win: one fist on the ground, one knee, head bowed: he has buried another one.
    bow = P(D, hips=(0, 0, -0.34), hips_rot=(-10, 0, 0), spine=(-20, 0, 0), chest=(-12, 0, 0), head=(16, 0, 0), foot_l=(0.26, 0.26, 0.085), foot_r=(-0.24, -0.30, 0.14), toe_r=-50, hand_l=(0.14, 0.26, -0.36), hand_r=(-0.06, 0.24, -0.46))
    kneel = P(bow, hips=(0, -0.04, -0.60), hips_rot=(-8, 0, 0), spine=(-22, 0, 4), foot_l=(0.24, 0.32, 0.085), foot_r=(-0.20, -0.44, 0.12), toe_r=-66, knee_l=(0.5, 1.0, 0.4), knee_r=(-0.2, 1.0, -0.6),
              hand_l=(0.02, 0.36, -0.18), elbow_l=(1.0, 0.0, 0.2), hand_r=(-0.08, 0.22, -0.54), elbow_r=(-1.0, -0.2, 0.1), head=(-4, 0, 0))
    regard = P(kneel, head=(40, 0, 6), neck=(14, 0, 0))

    rival = lambda load, hit, out: [(0, D), (3, load), (5, hit), (7, hit), (10, out), (14, D)]
    return {
        "fist_idle": [(0, D), (6, d_l), (12, D), (18, d_r), (24, D)],
        "idle": [(0, D), (6, d_l), (12, D), (18, d_r), (24, D)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, lumber_l), (6, lumber_pass_l), (12, lumber_r), (18, lumber_pass_r), (24, lumber_l)],
        "run_stride": [(0, rush_l), (4, rush_pass_l), (8, rush_r), (12, rush_pass_r), (16, rush_l)],
        "dash_lunge": [(0, tackle_load), (2, tackle), (7, tackle), (9, D)],
        "jab_l": [(0, swat_load), (2, swat_hit), (4, swat_hit), (6, swat_thru), (10, D)],
        "cross_r": [(0, slab_load), (2, slab_hit), (4, slab_hit), (6, slab_thru), (10, D)],
        "light_3": [(0, open_), (4, open_), (6, shut), (8, shut), (10, crush), (13, crush), (16, D)],
        "hook_heavy": [(0, lift), (3, over), (4, over), (6, bury), (8, buried), (12, buried), (16, D)],
        "cleave_arc": [(0, D), (3, spread), (5, spread), (7, clap), (11, ring), (15, D)],
        "awaken_roar": [(0, D), (4, knuckle), (6, knuckle), (8, full), (13, full), (16, D)],
        "hit_recoil": [(0, snap), (2, snap), (6, settle), (9, D)],
        "slash_side": rival(swat_load, swat_hit, swat_thru),
        "slash_up": rival(slab_load, slab_hit, slab_thru),
        "slash_down": [(0, D), (3, over), (5, bury), (7, buried), (10, buried), (14, D)],
        "intro": [(0, rise), (8, rise), (16, up), (19, knock), (22, up), (25, knock), (30, up), (38, D)],
        "win_pose": [(0, D), (10, bow), (18, kneel), (28, kneel), (34, regard), (48, regard)],
    }
