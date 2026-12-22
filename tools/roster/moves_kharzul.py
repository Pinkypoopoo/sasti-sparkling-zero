"""Block M2: Kharzul's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

Read by tools/roster/build_moves.py. The idea: a landslide. He squats wide and side-on behind the stone shoulder, the bare right
hand hangs open a hand's breadth over the floor. Everything starts from the ground: he scoops, hauls and drops his weight, and the
finisher is a stamp that breaks the floor under both of them.
Space and CONTACT: see moves_zevrik.py (torso Z+ = left shoulder forward: a right-hand blow turns Z-).
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5, "cleave_arc": 7}


def clips(P, mirror):
    K = P(hips=(0, -0.02, -0.27), hips_rot=(-4, 0, 48), spine=(-14, -4, 4), chest=(-10, -6, 2), neck=(6, 0, -20), head=(18, 0, -36),
          foot_l=(0.10, 0.46, 0.085), foot_r=(-0.26, -0.44, 0.085), knee_l=(0.6, 1.0, 0.1), knee_r=(-1.0, 0.7, 0.1), toe_r=0, yaw_l=-8, yaw_r=70,
          hand_l=(-0.10, 0.24, -0.28), elbow_l=(0.7, 0.5, -0.2), wrist_l=(0, 0, 0),
          hand_r=(-0.08, -0.02, -0.56), elbow_r=(-0.8, -0.6, 0.2), wrist_r=(0, 0, 0))

    # Idle: he rocks from leg to leg like a boulder that has not decided yet; the low hand sweeps with it.
    k_fwd = P(K, hips=(0.02, 0.05, -0.30), spine=(-17, -6, 4), hand_r=(-0.06, 0.08, -0.56), hand_l=(-0.10, 0.25, -0.31), head=(21, 0, -36))
    k_back = P(K, hips=(-0.03, -0.09, -0.25), spine=(-11, -2, 4), hand_r=(-0.10, -0.12, -0.54), hand_l=(-0.09, 0.23, -0.24), head=(15, 0, -36))

    # Guard: he turns the pauldron to it and hides behind.
    guard = P(K, hips=(0, -0.06, -0.33), hips_rot=(-4, 0, 64), spine=(-20, 0, 8), chest=(-12, 0, 8), neck=(6, 0, -26), head=(20, 0, -42), hand_l=(-0.14, 0.26, 0.08), elbow_l=(0.4, 1.0, 0.0), hand_r=(0.10, 0.18, -0.34))
    guard_a = P(guard, hips=(0.02, -0.03, -0.35), spine=(-22, 3, 8))
    guard_b = P(guard, hips=(-0.02, -0.08, -0.32), spine=(-18, -3, 8))

    # Light 1: the stone shoulder and elbow, straight out of the squat.
    slab_load = P(K, hips=(0, -0.12, -0.33), hips_rot=(-4, 0, 36), chest=(-10, 0, -8), head=(20, 0, -16), hand_l=(-0.28, 0.12, -0.20))
    slab_hit = P(K, hips=(0, 0.34, -0.27), hips_rot=(-12, 0, 50), spine=(-20, -8, 8), chest=(-6, -6, 8), neck=(8, 0, -26), head=(18, 0, -50), foot_l=(0.10, 0.66, 0.085), foot_r=(-0.22, -0.42, 0.12), toe_r=-20, yaw_r=50,
                 hand_l=(0.02, 0.60, -0.04), elbow_l=(0.8, 0.4, 0.3), hand_r=(-0.20, -0.20, -0.48))
    slab_out = P(slab_hit, hips=(0, 0.36, -0.28), chest=(-4, -6, 20), hand_l=(0.24, 0.40, -0.04))

    # Light 2: the bare hand scoops off the floor and slings a fistful of gravel through his chest.
    haul_load = P(K, hips=(-0.04, -0.10, -0.42), spine=(-24, 0, 10), chest=(-14, 0, 12), head=(34, 0, -48), hand_r=(-0.10, -0.26, -0.52), elbow_r=(-0.8, -0.5, 0.4), hand_l=(-0.10, 0.26, -0.20))
    haul_hit = P(K, hips=(0.02, 0.22, -0.20), hips_rot=(-2, 0, -24), spine=(-6, 8, -14), chest=(0, 6, -20), neck=(2, 0, 18), head=(6, 0, 36), foot_l=(0.14, 0.52, 0.085), foot_r=(-0.24, -0.30, 0.14), toe_r=-40, yaw_r=20, knee_r=(-0.5, 1.0, 0.0),
                 hand_r=(0.02, 0.54, 0.00), elbow_r=(-0.9, 0.0, -0.4), wrist_r=(30, 0, 0), hand_l=(0.20, -0.14, -0.36), elbow_l=(0.7, -0.7, 0.2))
    haul_out = P(haul_hit, hips=(0.02, 0.24, -0.15), chest=(6, 6, -30), hand_r=(0.16, 0.34, 0.36))

    # Light 3: both arms go up and wide, then the open right hand falls on him from above like a rock face.
    drop_load = P(K, hips=(0, -0.06, -0.12), hips_rot=(4, 0, 30), spine=(8, 6, 8), chest=(10, 6, 14), neck=(-4, 0, -16), head=(-6, 0, -36), foot_l=(0.12, 0.38, 0.085), hand_r=(-0.20, -0.10, 0.48), elbow_r=(-0.7, -0.7, 0.4), hand_l=(0.10, 0.36, 0.10), elbow_l=(0.8, 0.0, -0.5))
    drop_hit = P(K, hips=(0.02, 0.30, -0.30), hips_rot=(-12, 0, -18), spine=(-20, 4, -10), chest=(-14, 4, -16), neck=(8, 0, 12), head=(24, 0, 30), foot_l=(0.16, 0.62, 0.085), foot_r=(-0.22, -0.28, 0.16), toe_r=-46, yaw_r=20, knee_r=(-0.4, 1.0, 0.0),
                 hand_r=(0.08, 0.56, 0.02), elbow_r=(-0.8, 0.0, 0.6), wrist_r=(-30, 0, 0), hand_l=(0.24, -0.06, -0.34), elbow_l=(0.8, -0.6, 0.0))
    drop_down = P(drop_hit, hips=(0.02, 0.34, -0.44), spine=(-32, 4, -10), head=(40, 0, 30), hand_r=(0.08, 0.40, -0.42))

    # Heavy, the Fault Line: the knee climbs to his chest, he hangs there, and the boot comes down through the floor.
    stamp_load = P(K, hips=(0.03, -0.06, -0.30), hips_rot=(-4, 0, 20), foot_r=(-0.20, -0.16, 0.10), toe_r=-30, yaw_r=20, knee_r=(-0.4, 1.0, 0.0), hand_r=(-0.24, 0.10, -0.46), hand_l=(0.10, 0.20, -0.28))
    stamp_up = P(K, hips=(0.05, 0.00, 0.02), hips_rot=(10, 8, -4), spine=(8, 6, -4), chest=(10, 4, -4), neck=(-4, 0, 2), head=(-10, 0, 6), foot_l=(0.10, 0.10, 0.10), toe_l=-10, yaw_l=16, foot_r=(-0.14, 0.40, 0.92), knee_r=(-0.3, 0.8, 1.0), toe_r=20, yaw_r=6,
                 hand_l=(0.40, 0.02, 0.20), elbow_l=(0.6, -0.6, -0.4), hand_r=(-0.42, -0.02, 0.22), elbow_r=(-0.6, -0.6, -0.4))
    stamp_hit = P(K, hips=(0, 0.34, -0.36), hips_rot=(-12, 0, -24), spine=(-22, 0, -8), chest=(-14, 0, -6), neck=(6, 0, 14), head=(26, 0, 24), foot_l=(0.20, -0.20, 0.14), toe_l=-34, yaw_l=-20, foot_r=(-0.12, 0.86, 0.085), knee_r=(-0.3, 1.0, 0.4), toe_r=0, yaw_r=6,
                  hand_l=(0.34, -0.06, -0.26), elbow_l=(0.7, -0.6, 0.4), hand_r=(-0.34, 0.02, -0.30), elbow_r=(-0.7, -0.6, 0.4))
    stamp_low = P(stamp_hit, hips=(0, 0.36, -0.46), spine=(-30, 0, -8), head=(38, 0, 24), hand_l=(0.36, 0.06, -0.38), hand_r=(-0.32, 0.16, -0.42))

    # Special: both hands go into the floor and heave it up in front of him.
    grip = P(K, hips=(0, 0.00, -0.52), hips_rot=(-14, 0, 0), spine=(-34, 0, 0), chest=(-18, 0, 0), neck=(8, 0, 0), head=(40, 0, 0), foot_l=(0.36, 0.10, 0.085), foot_r=(-0.36, -0.10, 0.085), yaw_l=36, yaw_r=36, knee_l=(1.0, 0.8, 0.1), knee_r=(-1.0, 0.8, 0.1),
             hand_l=(0.02, 0.28, -0.48), elbow_l=(1.0, 0.0, 0.2), hand_r=(-0.02, 0.28, -0.48), elbow_r=(-1.0, 0.0, 0.2))
    heave = P(grip, hips=(0, 0.14, -0.12), hips_rot=(2, 0, 0), spine=(6, 0, 0), chest=(10, 0, 0), neck=(0, 0, 0), head=(-4, 0, 0), foot_l=(0.32, 0.24, 0.085), foot_r=(-0.32, -0.20, 0.085),
              hand_l=(0.10, 0.48, 0.16), elbow_l=(0.9, 0.0, -0.4), wrist_l=(40, 0, 0), hand_r=(-0.10, 0.48, 0.16), elbow_r=(-0.9, 0.0, -0.4), wrist_r=(40, 0, 0))
    heave_over = P(heave, hips=(0, 0.16, -0.08), chest=(15, 0, 0), hand_l=(0.14, 0.34, 0.38), hand_r=(-0.14, 0.34, 0.38))

    # Awakening: he beats the stone shoulder once with the bare fist and lets the veins answer.
    gather = P(K, hips=(0, 0, -0.38), spine=(-22, 0, 10), head=(30, 0, -40), hand_r=(0.36, 0.22, 0.02), elbow_r=(-0.6, 0.8, -0.2), hand_l=(-0.04, 0.26, -0.30))
    quake = P(grip, hips=(0, 0.02, -0.20), hips_rot=(0, 0, 0), spine=(8, 0, 0), chest=(14, 0, 0), neck=(4, 0, 0), head=(10, 0, 0), hand_l=(0.40, 0.14, -0.28), elbow_l=(0.8, -0.5, 0.2), hand_r=(-0.40, 0.14, -0.28), elbow_r=(-0.8, -0.5, 0.2))

    # Hit: he rolls with it round the heavy shoulder, one hand goes to the floor, he is back.
    snap = P(K, hips=(0.02, -0.14, -0.22), hips_rot=(4, 6, 20), spine=(6, 10, -10), chest=(8, 10, -14), neck=(4, 0, -16), head=(6, 6, -30), foot_l=(0.12, 0.34, 0.12), toe_l=14, hand_l=(0.16, 0.24, -0.24), hand_r=(-0.30, 0.06, -0.36))
    catch = P(K, hips=(-0.03, -0.18, -0.42), spine=(-26, -8, 8), head=(32, 0, -40), hand_r=(-0.18, -0.02, -0.56), foot_r=(-0.30, -0.52, 0.085))

    # Walk: a sideways trudge, one shoulder always first; the back foot drags up to the front one.
    trudge_a = P(K, hips=(0.02, 0.04, -0.28), foot_l=(0.10, 0.48, 0.085), toe_l=8, foot_r=(-0.20, -0.46, 0.10), toe_r=-20, hand_r=(-0.10, -0.14, -0.54))
    trudge_b = P(K, hips=(-0.03, 0.02, -0.20), foot_l=(0.10, 0.16, 0.085), foot_r=(-0.22, -0.16, 0.13), toe_r=-10, hand_r=(-0.08, 0.02, -0.56), spine=(-12, 4, 4))
    trudge_c = P(K, hips=(-0.03, 0.00, -0.26), foot_l=(0.10, -0.04, 0.085), foot_r=(-0.24, -0.02, 0.085), hand_r=(-0.06, 0.14, -0.54), spine=(-14, 6, 4))
    trudge_d = P(K, hips=(0.03, 0.02, -0.19), foot_l=(0.10, 0.20, 0.24), toe_l=10, foot_r=(-0.24, -0.26, 0.085), hand_r=(-0.10, 0.00, -0.56), spine=(-12, -8, 4))

    # Run: a rolling lope. He falls forward from leg to leg and the bare hand pushes off the floor in between.
    lope_l = P(K, hips=(0.02, 0.12, -0.34), hips_rot=(-24, 0, 26), spine=(-20, -6, 6), chest=(-10, -4, 4), neck=(14, 0, -14), head=(38, 0, -22), foot_l=(0.16, 0.56, 0.12), toe_l=12, yaw_l=4, foot_r=(-0.18, -0.52, 0.36), toe_r=-62, yaw_r=10, knee_l=(0.3, 1.0, 0.3), knee_r=(-0.3, 1.0, 0.0),
               hand_l=(-0.10, 0.20, -0.24), elbow_l=(0.7, 0.4, 0.2), hand_r=(-0.06, 0.34, -0.42), elbow_r=(-0.8, -0.2, 0.3))
    lope_down = P(lope_l, hips=(0.03, 0.12, -0.42), hips_rot=(-28, 0, 14), foot_l=(0.16, 0.02, 0.085), toe_l=0, foot_r=(-0.18, 0.12, 0.34), toe_r=-20, hand_r=(-0.10, 0.12, -0.56), head=(44, 0, -14))
    lope_r = P(lope_l, hips=(-0.02, 0.12, -0.26), hips_rot=(-18, 0, -4), chest=(-8, 6, -6), neck=(12, 0, 0), head=(30, 0, 6), foot_l=(0.16, -0.50, 0.38), toe_l=-62, knee_l=(0.3, 1.0, 0.0), foot_r=(-0.18, 0.58, 0.14), toe_r=12, knee_r=(-0.3, 1.0, 0.3), hand_r=(-0.24, -0.34, -0.26), hand_l=(-0.04, 0.32, -0.22))
    lope_up = P(lope_r, hips=(-0.03, 0.12, -0.32), hips_rot=(-20, 0, 10), foot_l=(0.16, 0.14, 0.40), toe_l=-20, foot_r=(-0.18, 0.02, 0.085), toe_r=0, hand_r=(-0.18, -0.04, -0.42), hand_l=(-0.08, 0.24, -0.26), head=(34, 0, -10))

    # Dash: the boulder rolls: tucked, shoulder down, feet off the ground behind it.
    roll_load = P(K, hips=(0, -0.10, -0.42), spine=(-26, 0, 8), head=(34, 0, -40))
    roll = P(K, hips=(0, 0.26, -0.34), hips_rot=(-34, 0, 40), spine=(-26, 0, 12), chest=(-14, 0, 8), neck=(14, 0, -24), head=(40, 0, -32), foot_l=(0.10, 0.20, 0.26), toe_l=-20, knee_l=(0.4, 1.0, 0.4), foot_r=(-0.16, -0.56, 0.34), toe_r=-70, yaw_r=20, knee_r=(-0.4, 1.0, 0.0),
             hand_l=(-0.18, 0.20, 0.00), elbow_l=(0.4, 1.0, 0.2), hand_r=(-0.18, -0.24, -0.38))

    # Intro: he is crouched with his palm on the floor, listening; he pulls the hand up as if it were rooted.
    listen = P(grip, hips=(0, 0.00, -0.58), hips_rot=(-12, 0, 20), head=(6, 0, -10), hand_r=(0.00, 0.26, -0.52), hand_l=(0.20, 0.10, -0.34), elbow_l=(0.9, -0.4, 0.2))
    hear = P(listen, head=(44, 0, -16))
    uproot = P(K, hips=(0, 0, -0.20), spine=(-6, 6, 4), chest=(-2, 6, 0), head=(8, 0, -34), hand_r=(-0.20, 0.10, -0.20), elbow_r=(-0.9, -0.3, -0.2))

    # Win: he sits down on his heels where he stands, forearms on his knees, and waits for the next one.
    sink = P(K, hips=(0, 0, -0.30), hips_rot=(-6, 0, -10), spine=(-14, 0, -4), chest=(-8, 0, -2), neck=(6, 0, 6), head=(14, 0, 10), foot_l=(0.26, 0.16, 0.085), foot_r=(-0.26, 0.02, 0.085), yaw_l=30, yaw_r=34, hand_l=(0.06, 0.24, -0.36), hand_r=(-0.06, 0.24, -0.36))
    squat = P(sink, hips=(0, -0.12, -0.60), hips_rot=(-10, 0, -16), spine=(-20, 0, -4), chest=(-10, 0, -2), head=(22, 0, 16), foot_l=(0.30, 0.18, 0.085), foot_r=(-0.28, 0.06, 0.12), toe_r=-30, knee_l=(0.9, 1.0, 0.3), knee_r=(-0.9, 1.0, 0.3),
              hand_l=(0.00, 0.40, -0.30), elbow_l=(1.0, 0.0, 0.0), wrist_l=(-40, 0, 0), hand_r=(0.00, 0.40, -0.32), elbow_r=(-1.0, 0.0, 0.0), wrist_r=(-40, 0, 0))
    nod = P(squat, head=(36, 0, 20), chest=(-6, 0, -2))

    rival = lambda load, hit, out: [(0, K), (3, load), (5, hit), (7, hit), (10, out), (14, K)]
    return {
        "fist_idle": [(0, K), (6, k_fwd), (12, K), (18, k_back), (24, K)],
        "idle": [(0, K), (6, k_fwd), (12, K), (18, k_back), (24, K)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, trudge_a), (6, trudge_b), (12, trudge_c), (18, trudge_d), (24, trudge_a)],
        "run_stride": [(0, lope_l), (4, lope_down), (8, lope_r), (12, lope_up), (16, lope_l)],
        "dash_lunge": [(0, roll_load), (2, roll), (7, roll), (9, K)],
        "jab_l": [(0, slab_load), (2, slab_hit), (4, slab_hit), (6, slab_out), (10, K)],
        "cross_r": [(0, haul_load), (2, haul_hit), (4, haul_hit), (6, haul_out), (10, K)],
        "light_3": [(0, haul_load), (3, drop_load), (4, drop_load), (6, drop_hit), (8, drop_hit), (10, drop_down), (12, drop_down), (16, K)],
        "hook_heavy": [(0, stamp_load), (3, stamp_up), (4, stamp_up), (6, stamp_hit), (8, stamp_low), (12, stamp_low), (16, K)],
        "cleave_arc": [(0, K), (3, grip), (5, grip), (7, heave), (11, heave_over), (15, K)],
        "awaken_roar": [(0, K), (4, gather), (6, gather), (8, quake), (13, quake), (16, K)],
        "hit_recoil": [(0, snap), (2, snap), (6, catch), (9, K)],
        "slash_side": rival(slab_load, slab_hit, slab_out),
        "slash_up": rival(haul_load, haul_hit, haul_out),
        "slash_down": [(0, K), (3, stamp_up), (5, stamp_hit), (7, stamp_low), (10, stamp_low), (14, K)],
        "intro": [(0, listen), (12, listen), (17, hear), (25, hear), (31, uproot), (38, K)],
        "win_pose": [(0, K), (8, sink), (16, squat), (26, squat), (32, nod), (48, nod)],
    }
