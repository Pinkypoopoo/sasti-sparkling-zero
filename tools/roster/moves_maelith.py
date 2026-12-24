"""Maelith's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

The idea: ice. She stands still, tall, one arm behind her back, the chin up; and between two drawings she is somewhere else, just as
still. No wind-up you could read in the shoulders, no follow-through: every blow stops dead at its end and stays there. The free
hand cuts with its edge; the crowned head never tilts.
Read by tools/roster/build_moves.py. Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans
forward, Z+ = left shoulder forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    BACK_R = dict(hand_r=(0.10, -0.20, -0.32), elbow_r=(-0.9, -0.4, 0.1), wrist_r=(0, 0, 0))
    Z = P(hips=(0, 0, -0.04), hips_rot=(0, 0, -24), spine=(4, 0, 0), chest=(6, 0, -2), neck=(4, 0, 6), head=(6, 0, 18),
          foot_l=(0.05, 0.18, 0.085), foot_r=(-0.09, -0.14, 0.085), knee_l=(0.1, 1.0, 0.0), knee_r=(-0.3, 1.0, 0.0), yaw_l=0, yaw_r=60,
          hand_l=(0.02, 0.38, -0.10), elbow_l=(0.5, -0.4, -0.8), wrist_l=(0, 0, 0), **BACK_R)

    # Idle: nothing moves but the breath in the raised hand.
    still = P(Z, hips=(0, 0, -0.045), hand_l=(0.02, 0.38, -0.08))
    # Guard: the forearm upright, edge out, one step narrower.
    guard = P(Z, hips=(0, -0.04, -0.07), hand_l=(-0.04, 0.32, 0.16), elbow_l=(0.4, 0.1, -0.9), head=(4, 0, 20))
    guard_a = P(guard, hips=(0, -0.04, -0.075))
    guard_b = P(guard, hips=(0, -0.045, -0.07), hand_l=(-0.02, 0.32, 0.16))

    # Light 1: a level cut, straight across from the far shoulder, and it stops.
    cut_load = P(Z, hips=(0, -0.02, -0.06), chest=(6, 0, -10), hand_l=(-0.26, 0.20, 0.08), elbow_l=(0.7, 0.4, -0.4))
    cut = P(Z, hips=(0, 0.18, -0.08), hips_rot=(0, 0, -4), chest=(4, 0, 10), head=(6, 0, 0), foot_l=(0.05, 0.42, 0.085), foot_r=(-0.09, -0.20, 0.10), toe_r=-20, hand_l=(0.06, 0.55, 0.08), elbow_l=(0.7, -0.4, -0.4))

    # Light 2: the hand behind the back was never idle: a straight thrust from there.
    thrust_load = P(Z, hips=(0, 0.04, -0.08), hips_rot=(0, 0, -36), hand_r=(-0.16, -0.24, -0.16), elbow_r=(-0.5, -0.8, 0.3))
    thrust = P(Z, hips=(0, 0.28, -0.12), hips_rot=(-4, 0, 26), spine=(2, 0, 0), chest=(4, 0, -20), neck=(4, 0, 0), head=(6, 0, 0), foot_l=(0.05, 0.54, 0.085), foot_r=(-0.08, -0.26, 0.14), toe_r=-44, yaw_r=20, hand_r=(0.06, 0.58, 0.06), elbow_r=(-0.8, -0.2, -0.5), hand_l=(-0.10, -0.20, -0.32), elbow_l=(0.9, -0.4, 0.1))

    # Light 3: the leg goes up straight to the side of the head and is simply there.
    chamber = P(Z, hips=(0, 0.04, -0.04), hips_rot=(4, 0, 40), chest=(4, 0, 0), head=(4, 0, -36), foot_l=(0.04, 0.12, 0.085), yaw_l=46, foot_r=(-0.02, 0.22, 0.56), knee_r=(-0.3, 1.0, 0.4), toe_r=-20, yaw_r=40, hand_l=(-0.10, -0.20, -0.32), elbow_l=(0.9, -0.4, 0.1))
    high_kick = P(chamber, hips=(0.02, 0.12, -0.01), hips_rot=(10, -44, 72), spine=(6, -14, 0), chest=(6, 0, 0), head=(2, 8, -56), yaw_l=80, foot_r=(-0.02, 0.86, 1.46), knee_r=(-0.5, 0.2, 1.0), toe_r=20, yaw_r=70)
    chamber_in = P(chamber, hips=(0.01, 0.10, -0.05), foot_r=(-0.02, 0.36, 0.50))

    # Heavy: the hand is raised, two fingers to the sky; it falls, and the cold with it.
    raise_ = P(Z, hips=(0, -0.02, -0.03), chest=(8, 0, -6), head=(4, 0, 22), hand_l=(0.10, 0.06, 0.52), elbow_l=(0.6, -0.4, 0.2))
    raise_b = P(raise_, hips=(0, 0.04, 0.02), foot_l=(0.05, 0.30, 0.24), toe_l=-10, knee_l=(0.1, 1.0, 0.4), hand_l=(0.10, 0.02, 0.56))
    fall = P(Z, hips=(0, 0.28, -0.20), hips_rot=(-8, 0, 0), spine=(-6, 0, 0), chest=(-4, 0, 14), neck=(6, 0, 0), head=(18, 0, -8), foot_l=(0.06, 0.60, 0.085), foot_r=(-0.10, -0.24, 0.12), toe_r=-36, hand_l=(0.00, 0.54, -0.12), elbow_l=(0.7, -0.4, 0.0))
    fallen = P(fall, hips=(0, 0.28, -0.24), hand_l=(0.02, 0.44, -0.32))

    # Special: both hands leave the back and meet in front: shards along the floor.
    gather = P(Z, hips=(0, -0.02, -0.06), hips_rot=(0, 0, 0), head=(8, 0, 0), foot_l=(0.07, 0.04, 0.085), foot_r=(-0.07, -0.04, 0.085), yaw_l=-6, yaw_r=6, hand_l=(0.30, -0.10, -0.38), elbow_l=(0.7, -0.7, 0.0), hand_r=(-0.30, -0.10, -0.38), elbow_r=(-0.7, -0.7, 0.0))
    shard = P(gather, hips=(0, 0.14, -0.10), hips_rot=(-4, 0, 0), foot_l=(0.07, 0.34, 0.085), foot_r=(-0.08, -0.18, 0.10), toe_r=-20, hand_l=(-0.12, 0.50, -0.02), elbow_l=(0.8, -0.2, -0.4), hand_r=(0.12, 0.50, -0.02), elbow_r=(-0.8, -0.2, -0.4))
    shard_b = P(shard, hand_l=(-0.12, 0.50, 0.10), hand_r=(0.12, 0.50, 0.10))
    # Awakening: she lifts her face and opens both hands at her sides. That is all.
    face_up = P(gather, neck=(14, 0, 0), head=(26, 0, 0), chest=(12, 0, 0), hand_l=(0.28, 0.02, -0.42), hand_r=(-0.28, 0.02, -0.42))
    open_ = P(face_up, hips=(0, 0, 0.0), chest=(16, 0, 0), foot_l=(0.05, 0.03, 0.12), toe_l=-24, foot_r=(-0.05, -0.03, 0.12), toe_r=-24, hand_l=(0.44, 0.06, -0.20), elbow_l=(0.4, -0.8, -0.1), wrist_l=(-40, 0, 0), hand_r=(-0.44, 0.06, -0.20), elbow_r=(-0.4, -0.8, -0.1), wrist_r=(-40, 0, 0))

    # Hit: a crack, not a stagger: the shoulder breaks out of line, she slides back upright and closes it again.
    crack = P(Z, hips=(0, -0.20, -0.06), hips_rot=(4, 6, -24), spine=(6, 8, 6), chest=(6, 12, 14), neck=(4, -6, 0), head=(10, -10, 16), foot_l=(0.05, 0.04, 0.085), foot_r=(-0.09, -0.34, 0.085), hand_l=(0.24, 0.28, -0.24))
    slide = P(Z, hips=(0, -0.24, -0.10), foot_l=(0.05, 0.0, 0.085), foot_r=(-0.09, -0.38, 0.085), hand_l=(0.04, 0.30, -0.20))

    # Walk: a measured court step, both hands behind her.
    BOTH = dict(hand_l=(-0.10, -0.20, -0.32), elbow_l=(0.9, -0.4, 0.1), **BACK_R)
    wk_l = P(Z, hips=(0, 0.02, -0.05), hips_rot=(0, 0, 0), chest=(6, 0, 0), neck=(4, 0, 0), head=(6, 0, 0), foot_l=(0.05, 0.34, 0.085), toe_l=6, foot_r=(-0.05, -0.32, 0.12), toe_r=-40, yaw_r=6, knee_r=(-0.1, 1.0, 0.0), **BOTH)
    wp_l = P(wk_l, hips=(0, 0.02, -0.02), foot_l=(0.05, 0.02, 0.085), toe_l=0, foot_r=(-0.05, 0.04, 0.16), toe_r=-20)
    wk_r = P(wk_l, foot_l=(0.05, -0.32, 0.12), toe_l=-40, foot_r=(-0.05, 0.34, 0.085), toe_r=6, yaw_r=0)
    wp_r = P(wk_r, hips=(0, 0.02, -0.02), foot_l=(0.05, 0.04, 0.16), toe_l=-20, foot_r=(-0.05, 0.02, 0.085), toe_r=0)

    # Run: skating. Long side-to-side glides on one leg, the trunk upright, one arm behind the back.
    sk_l = P(hips=(0.08, 0.06, -0.16), hips_rot=(-12, 8, -14), spine=(2, -4, 0), chest=(6, -4, 4), neck=(4, 0, 4), head=(10, 0, 8), foot_l=(0.12, 0.26, 0.085), toe_l=0, yaw_l=-14, knee_l=(0.2, 1.0, 0.0), foot_r=(-0.26, -0.56, 0.24), toe_r=-50, yaw_r=40, knee_r=(-0.4, 1.0, -0.2),
             hand_l=(0.06, 0.34, -0.24), elbow_l=(0.6, -0.5, -0.5), wrist_l=(0, 0, 0), **BACK_R)
    sk_lm = P(sk_l, hips=(0.05, 0.06, -0.10), foot_l=(0.10, 0.02, 0.085), foot_r=(-0.10, -0.10, 0.16), toe_r=-20, hips_rot=(-12, 4, -4))
    sk_r = P(sk_l, hips=(-0.08, 0.06, -0.16), hips_rot=(-12, -8, 14), spine=(2, 4, 0), chest=(6, 4, -4), head=(10, 0, -8), foot_l=(0.26, -0.56, 0.24), toe_l=-50, yaw_l=-40, knee_l=(0.4, 1.0, -0.2), foot_r=(-0.12, 0.26, 0.085), toe_r=0, yaw_r=14, knee_r=(-0.2, 1.0, 0.0), hand_l=(0.22, 0.14, -0.38))
    sk_rm = P(sk_r, hips=(-0.05, 0.06, -0.10), foot_l=(0.10, -0.10, 0.16), toe_l=-20, foot_r=(-0.10, 0.02, 0.085), hips_rot=(-12, -4, 4))
    set_ = P(Z, hips=(0, -0.06, -0.12))
    slide_on = P(Z, hips=(0, 0.24, -0.18), hips_rot=(-14, 0, -30), spine=(2, 0, 0), head=(14, 0, 26), foot_l=(0.05, 0.46, 0.085), foot_r=(-0.08, -0.50, 0.10), toe_r=-20, yaw_r=80, hand_l=(-0.04, 0.44, 0.06), elbow_l=(0.6, -0.3, -0.6))

    # Intro: a statue: arms crossed on the breast, head bowed. The head comes up; the hand comes out; she is awake.
    statue = P(gather, hips=(0, 0, -0.02), spine=(0, 0, 0), chest=(0, 0, 0), neck=(-6, 0, 0), head=(-20, 0, 0), hand_l=(-0.24, 0.16, -0.04), elbow_l=(0.7, 0.3, -0.7), hand_r=(0.24, 0.18, -0.04), elbow_r=(-0.7, 0.3, -0.7))
    wakes = P(statue, neck=(4, 0, 0), head=(8, 0, 0), chest=(6, 0, 0))

    # Win: she turns her back, both hands folded behind it, and looks up at something else.
    turned = P(wk_l, hips=(0, 0, -0.02), hips_rot=(0, 0, 150), foot_l=(0.05, 0.04, 0.085), yaw_l=140, toe_l=0, foot_r=(-0.05, -0.04, 0.085), yaw_r=156, toe_r=0)
    sky = P(turned, neck=(12, 0, 0), head=(22, 0, 0))

    # No travel between load and blow, no follow-through: the drawing of the blow is simply held.
    return {
        "fist_idle": [(0, Z), (12, still), (24, Z)],
        "idle": [(0, Z), (12, still), (24, Z)],
        "guard_sway": [(0, guard), (4, guard_a), (8, guard_b), (12, guard)],
        "walk_prowl": [(0, wk_l), (6, wp_l), (12, wk_r), (18, wp_r), (24, wk_l)],
        "run_stride": [(0, sk_l), (4, sk_lm), (8, sk_r), (12, sk_rm), (16, sk_l)],
        "dash_lunge": [(0, set_), (2, slide_on), (7, slide_on), (9, Z)],
        "jab_l": [(0, cut_load), (2, cut), (7, cut), (10, Z)],
        "cross_r": [(0, thrust_load), (2, thrust), (7, thrust), (10, Z)],
        "light_3": [(0, chamber), (4, chamber), (6, high_kick), (10, high_kick), (13, chamber_in), (16, Z)],
        "hook_heavy": [(0, raise_), (3, raise_), (5, raise_b), (6, fall), (8, fallen), (13, fallen), (16, Z)],
        "cleave_arc": [(0, Z), (3, gather), (5, gather), (7, shard), (11, shard_b), (15, Z)],
        "awaken_roar": [(0, Z), (4, face_up), (6, face_up), (8, open_), (13, open_), (16, Z)],
        "hit_recoil": [(0, crack), (3, crack), (6, slide), (9, Z)],
        "slash_side": [(0, Z), (3, cut_load), (5, cut), (10, cut), (14, Z)],
        "slash_up": [(0, Z), (3, thrust_load), (5, thrust), (10, thrust), (14, Z)],
        "slash_down": [(0, Z), (3, raise_b), (5, fall), (7, fallen), (10, fallen), (14, Z)],
        "intro": [(0, statue), (12, statue), (15, wakes), (26, wakes), (30, Z), (38, Z)],
        "win_pose": [(0, Z), (8, turned), (24, turned), (32, sky), (48, sky)],
    }
