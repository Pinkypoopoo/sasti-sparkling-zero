"""Rhaziel's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

The idea: a pilgrim who has carried iron for years. He is bent under the helm, the wrists hang as if still chained together, and he
drags one leg. He never throws one arm: the fists go together, swung like a hammer from the hips, and when that is not enough he
uses the helm.
Read by tools/roster/build_moves.py. Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans
forward, Z+ = left shoulder forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    Z = P(hips=(0, -0.04, -0.20), hips_rot=(-10, 0, -10), spine=(-20, 0, -4), chest=(-14, 0, -4), neck=(10, 0, 4), head=(30, 0, 10),
          foot_l=(0.18, 0.26, 0.085), foot_r=(-0.22, -0.28, 0.085), knee_l=(0.4, 1.0, 0.0), knee_r=(-0.4, 1.0, 0.0), yaw_l=-14, yaw_r=34,
          hand_l=(-0.10, 0.28, -0.38), elbow_l=(0.8, -0.4, 0.0), wrist_l=(0, 0, 0), hand_r=(0.10, 0.28, -0.40), elbow_r=(-0.8, -0.4, 0.0), wrist_r=(0, 0, 0))

    # Idle: the furnace breathes for him: the whole back lifts and falls.
    draw = P(Z, hips=(0, -0.05, -0.18), spine=(-15, 0, -4), chest=(-8, 0, -4), hand_l=(-0.10, 0.26, -0.35), hand_r=(0.10, 0.26, -0.37), head=(24, 0, 10))
    blow = P(Z, hips=(0, -0.03, -0.23), spine=(-24, 0, -4), chest=(-18, 0, -4), hand_l=(-0.10, 0.30, -0.42), hand_r=(0.10, 0.30, -0.44), head=(34, 0, 10))

    # Guard: forearms up side by side, the helm behind them.
    guard = P(Z, hips=(0, -0.08, -0.28), spine=(-22, 0, 0), chest=(-16, 0, 0), head=(20, 0, 4), hand_l=(-0.10, 0.28, 0.10), elbow_l=(0.4, 0.3, -0.9), hand_r=(0.10, 0.28, 0.10), elbow_r=(-0.4, 0.3, -0.9))
    guard_a = P(guard, hips=(0.02, -0.08, -0.29), spine=(-22, 3, 0))
    guard_b = P(guard, hips=(-0.02, -0.08, -0.29), spine=(-22, -3, 0))

    # Light 1: both fists swung up from his right hip to the left.
    low_r = P(Z, hips=(-0.05, -0.04, -0.28), hips_rot=(-10, 0, -34), spine=(-20, 0, -14), chest=(-10, 0, -20), head=(28, 0, 50), hand_l=(-0.40, 0.06, -0.26), elbow_l=(0.5, 0.7, 0.0), hand_r=(-0.12, -0.08, -0.36), elbow_r=(-0.6, -0.8, 0.0))
    swing_l = P(Z, hips=(0.03, 0.18, -0.22), hips_rot=(-10, 0, 8), spine=(-12, 0, 8), chest=(-6, 0, 14), head=(20, 0, -20), foot_l=(0.18, 0.50, 0.085), foot_r=(-0.20, -0.32, 0.12), toe_r=-30, hand_l=(0.00, 0.52, 0.02), elbow_l=(0.8, -0.2, -0.5), hand_r=(0.18, 0.46, 0.00), elbow_r=(-0.8, 0.0, -0.4))
    past_l = P(swing_l, chest=(-4, 0, 34), spine=(-10, 0, 16), hand_l=(0.26, 0.36, 0.14), hand_r=(0.42, 0.24, 0.10), head=(18, 0, -40))

    # Light 2: and back again, level, with the weight behind it.
    swing_r_load = P(past_l, hips=(0.05, 0.10, -0.26), chest=(-6, 0, 38))
    swing_r = P(Z, hips=(-0.03, 0.22, -0.26), hips_rot=(-12, 0, -4), spine=(-16, 0, -10), chest=(-8, 0, -18), head=(26, 0, 26), foot_l=(0.18, 0.50, 0.085), foot_r=(-0.20, -0.26, 0.14), toe_r=-40, hand_l=(-0.20, 0.46, -0.04), elbow_l=(0.8, 0.0, -0.4), hand_r=(0.00, 0.53, -0.04), elbow_r=(-0.8, -0.2, -0.4))
    past_r = P(swing_r, chest=(-10, 0, -40), hand_l=(-0.42, 0.18, -0.14), hand_r=(-0.26, 0.36, -0.12), head=(26, 0, 48))

    # Light 3: the helm. He bends back once and drives the iron through.
    bend = P(Z, hips=(0, 0.02, -0.20), hips_rot=(4, 0, 0), spine=(18, 0, 0), chest=(14, 0, 0), neck=(16, 0, 0), head=(20, 0, 0), hand_l=(0.20, -0.14, -0.38), elbow_l=(0.7, -0.6, 0.2), hand_r=(-0.20, -0.14, -0.38), elbow_r=(-0.7, -0.6, 0.2))
    butt = P(Z, hips=(0, 0.34, -0.24), hips_rot=(-26, 0, 0), spine=(-26, 0, 0), chest=(-20, 0, 0), neck=(-6, 0, 0), head=(-6, 0, 0), foot_l=(0.18, 0.60, 0.085), foot_r=(-0.20, -0.34, 0.16), toe_r=-54, hand_l=(0.26, -0.24, -0.24), elbow_l=(0.6, -0.6, 0.5), hand_r=(-0.26, -0.24, -0.24), elbow_r=(-0.6, -0.6, 0.5))
    heave = P(butt, hips=(0, 0.26, -0.28), spine=(-30, 0, 0), head=(20, 0, 0), hand_l=(0.10, 0.12, -0.42), hand_r=(-0.10, 0.12, -0.42))

    # Heavy: the anvil. Both fists over the helm, he comes off his heels and brings the floor up to meet them.
    raise_ = P(Z, hips=(0, -0.08, -0.26), spine=(-6, 0, 0), chest=(0, 0, 0), head=(20, 0, 0), hand_l=(-0.12, 0.10, 0.30), elbow_l=(0.8, 0.0, 0.2), hand_r=(0.12, 0.10, 0.30), elbow_r=(-0.8, 0.0, 0.2))
    high = P(raise_, hips=(0, 0.06, -0.02), hips_rot=(6, 0, 0), spine=(14, 0, 0), chest=(14, 0, 0), head=(12, 0, 0), foot_l=(0.18, 0.26, 0.12), toe_l=-24, foot_r=(-0.20, -0.22, 0.14), toe_r=-36, hand_l=(-0.12, -0.04, 0.50), hand_r=(0.12, -0.04, 0.50))
    anvil = P(Z, hips=(0, 0.28, -0.40), hips_rot=(-24, 0, 0), spine=(-28, 0, 0), chest=(-16, 0, 0), head=(44, 0, 0), foot_l=(0.22, 0.52, 0.085), foot_r=(-0.24, -0.26, 0.12), toe_r=-36, hand_l=(-0.12, 0.50, -0.20), elbow_l=(0.8, -0.1, 0.2), hand_r=(0.12, 0.50, -0.20), elbow_r=(-0.8, -0.1, 0.2))
    floor = P(anvil, hips=(0, 0.26, -0.56), spine=(-38, 0, 0), hand_l=(-0.12, 0.40, -0.42), hand_r=(0.12, 0.40, -0.42), head=(50, 0, 0))

    # Special: he opens the furnace: arms wrenched apart as if a chain had snapped.
    strain = P(Z, hips=(0, -0.04, -0.34), spine=(-28, 0, 0), chest=(-20, 0, 0), head=(10, 0, 0), foot_l=(0.26, 0.20, 0.085), foot_r=(-0.28, -0.20, 0.085), hand_l=(-0.14, 0.26, -0.14), elbow_l=(0.9, 0.1, 0.0), hand_r=(0.14, 0.26, -0.14), elbow_r=(-0.9, 0.1, 0.0))
    snap = P(strain, hips=(0, 0.14, -0.20), hips_rot=(-4, 0, 0), spine=(8, 0, 0), chest=(16, 0, 0), neck=(8, 0, 0), head=(16, 0, 0), foot_l=(0.26, 0.42, 0.085), hand_l=(0.46, 0.02, -0.12), elbow_l=(0.4, -0.8, 0.0), hand_r=(-0.46, 0.02, -0.12), elbow_r=(-0.4, -0.8, 0.0))
    snap_b = P(snap, chest=(20, 0, 0), hand_l=(0.48, -0.12, -0.04), hand_r=(-0.48, -0.12, -0.04))
    # Awakening: down on both fists, then upright for the first time, the chimney to the sky.
    fours = P(floor, hips=(0, 0.06, -0.62), foot_l=(0.22, 0.20, 0.085), foot_r=(-0.24, -0.36, 0.14), toe_r=-60, hand_l=(0.06, 0.30, -0.46), hand_r=(-0.06, 0.30, -0.46), head=(30, 0, 0))
    straight = P(snap, hips=(0, 0.02, -0.03), foot_l=(0.20, 0.12, 0.085), foot_r=(-0.20, -0.12, 0.085), spine=(12, 0, 0), chest=(18, 0, 0), neck=(14, 0, 0), head=(24, 0, 0), hand_l=(0.34, -0.16, -0.36), hand_r=(-0.34, -0.16, -0.36))

    # Hit: he hardly moves; the iron rings, he shakes the helm and leans back in.
    ring = P(Z, hips=(0, -0.14, -0.22), hips_rot=(-2, 0, -14), spine=(-6, 0, -8), chest=(2, 6, -8), neck=(12, 8, 0), head=(34, 14, -6), foot_l=(0.18, 0.22, 0.10), toe_l=10, foot_r=(-0.24, -0.42, 0.085))
    shake = P(Z, hips=(0, -0.12, -0.28), spine=(-24, 0, -4), head=(26, -16, 24), foot_r=(-0.24, -0.40, 0.085))

    # Walk: left foot steps, right foot is dragged after it, flat on the floor.
    wk_a = P(Z, hips=(0.05, 0.02, -0.18), hips_rot=(-12, 5, -4), head=(28, 0, 4), foot_l=(0.13, 0.34, 0.085), toe_l=12, yaw_l=-6, foot_r=(-0.16, -0.36, 0.085), toe_r=-14, yaw_r=26, hand_l=(-0.10, 0.22, -0.42), hand_r=(0.10, 0.24, -0.43))
    wk_b = P(wk_a, hips=(0.07, 0.04, -0.13), foot_l=(0.13, 0.04, 0.085), toe_l=0, foot_r=(-0.17, -0.22, 0.085), toe_r=-6, spine=(-16, 0, -4))
    wk_c = P(wk_a, hips=(-0.01, 0.0, -0.22), hips_rot=(-12, -3, 4), foot_l=(0.13, -0.28, 0.12), toe_l=-34, foot_r=(-0.16, 0.14, 0.085), toe_r=0, spine=(-24, 0, -4), hand_l=(-0.10, 0.28, -0.43), hand_r=(0.10, 0.28, -0.44))
    wk_d = P(wk_a, hips=(-0.03, 0.02, -0.17), foot_l=(0.14, 0.04, 0.20), toe_l=-14, foot_r=(-0.16, -0.10, 0.085), toe_r=0)

    # Run: a charge with the head down, the fists pumping together.
    rn_l = P(hips=(0.03, 0.10, -0.24), hips_rot=(-26, 0, -8), spine=(-22, 0, 0), chest=(-10, 0, -6), neck=(10, 0, 0), head=(34, 0, 6), foot_l=(0.14, 0.50, 0.18), toe_l=14, knee_l=(0.3, 1.0, 0.4), foot_r=(-0.14, -0.50, 0.32), toe_r=-60, knee_r=(-0.3, 1.0, 0.0),
             hand_l=(-0.12, 0.34, -0.20), elbow_l=(0.8, -0.2, -0.2), hand_r=(0.12, 0.34, -0.22), elbow_r=(-0.8, -0.2, -0.2))
    rp_l = P(rn_l, hips=(0.05, 0.10, -0.32), foot_l=(0.14, 0.0, 0.085), toe_l=0, foot_r=(-0.15, 0.08, 0.32), toe_r=-26, hand_l=(-0.12, 0.24, -0.36), hand_r=(0.12, 0.24, -0.38))
    rn_r = P(rn_l, hips=(-0.03, 0.10, -0.24), hips_rot=(-26, 0, 8), chest=(-10, 0, 6), head=(34, 0, -4), foot_l=(0.14, -0.50, 0.32), toe_l=-60, knee_l=(0.3, 1.0, 0.0), foot_r=(-0.14, 0.50, 0.18), toe_r=14, knee_r=(-0.3, 1.0, 0.4))
    rp_r = P(rn_r, hips=(-0.05, 0.10, -0.32), foot_l=(0.15, 0.08, 0.32), toe_l=-26, foot_r=(-0.14, 0.0, 0.085), toe_r=0, hand_l=(-0.12, 0.24, -0.36), hand_r=(0.12, 0.24, -0.38))
    brace = P(Z, hips=(0, -0.10, -0.34), spine=(-28, 0, 0))
    ram = P(rn_l, hips=(0, 0.30, -0.24), hips_rot=(-46, 0, 0), spine=(-22, 0, 0), head=(44, 0, 0), foot_l=(0.15, -0.04, 0.16), toe_l=-40, foot_r=(-0.15, -0.60, 0.40), toe_r=-76, hand_l=(-0.12, 0.40, 0.04), hand_r=(0.12, 0.40, 0.04))

    # Intro: he arrives on foot, sets the invisible load down, and lifts the helm.
    load = P(wk_c, hips=(0, -0.04, -0.30), spine=(-34, 0, 0), hand_l=(-0.06, -0.02, 0.10), elbow_l=(0.8, 0.3, 0.3), hand_r=(0.06, -0.02, 0.10), elbow_r=(-0.8, 0.3, 0.3), head=(30, 0, 0))
    set_down = P(floor, hips=(0, 0.06, -0.52), foot_l=(0.18, 0.26, 0.085), foot_r=(-0.22, -0.28, 0.085), toe_r=0)

    # Win: he kneels, rests the helm on his fists; the fire goes down to embers.
    knee = P(Z, hips=(0, 0.0, -0.56), hips_rot=(-4, 0, 0), spine=(-16, 0, 0), chest=(-10, 0, 0), head=(6, 0, 0), foot_l=(0.16, 0.28, 0.085), foot_r=(-0.16, -0.36, 0.14), toe_r=-60, hand_l=(-0.12, 0.26, -0.10), elbow_l=(0.8, 0.0, -0.5), hand_r=(0.12, 0.26, -0.10), elbow_r=(-0.8, 0.0, -0.5))
    rest = P(knee, hips=(0, 0.0, -0.58), spine=(-28, 0, 0), chest=(-18, 0, 0), neck=(-8, 0, 0), head=(-14, 0, 0), hand_l=(-0.12, 0.26, 0.02), hand_r=(0.12, 0.26, 0.02))

    return {
        "fist_idle": [(0, Z), (6, draw), (12, Z), (18, blow), (24, Z)],
        "idle": [(0, Z), (6, draw), (12, Z), (18, blow), (24, Z)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, wk_a), (6, wk_b), (12, wk_c), (18, wk_d), (24, wk_a)],
        "run_stride": [(0, rn_l), (4, rp_l), (8, rn_r), (12, rp_r), (16, rn_l)],
        "dash_lunge": [(0, brace), (2, ram), (7, ram), (9, Z)],
        "jab_l": [(0, low_r), (2, swing_l), (4, swing_l), (6, past_l), (10, Z)],
        "cross_r": [(0, swing_r_load), (2, swing_r), (4, swing_r), (6, past_r), (10, Z)],
        "light_3": [(0, bend), (4, bend), (6, butt), (9, butt), (12, heave), (16, Z)],
        "hook_heavy": [(0, raise_), (2, raise_), (4, high), (6, anvil), (8, floor), (12, floor), (16, Z)],
        "cleave_arc": [(0, Z), (3, strain), (5, strain), (7, snap), (11, snap_b), (15, Z)],
        "awaken_roar": [(0, Z), (4, fours), (6, fours), (8, straight), (13, straight), (16, Z)],
        "hit_recoil": [(0, ring), (2, ring), (6, shake), (9, Z)],
        "slash_side": [(0, Z), (3, low_r), (5, swing_l), (7, swing_l), (10, past_l), (14, Z)],
        "slash_up": [(0, Z), (3, swing_r_load), (5, swing_r), (7, swing_r), (10, past_r), (14, Z)],
        "slash_down": [(0, Z), (3, high), (5, anvil), (8, floor), (10, floor), (14, Z)],
        "intro": [(0, load), (6, P(load, foot_l=(0.13, 0.10, 0.085), toe_l=0, hips=(0.03, -0.02, -0.26))), (12, load), (20, set_down), (26, set_down), (32, blow), (38, Z)],
        "win_pose": [(0, Z), (10, knee), (20, knee), (30, rest), (48, rest)],
    }
