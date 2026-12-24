"""Ilyth's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

The idea: a spider in the middle of her web. The feet are planted wide and hardly step; the arms are the front legs, held high and bent
with the claws hanging down over the elbows, and one of them is always feeling the air. She rakes from above, left, right, then
both together, and pulls what she catches towards herself.
Read by tools/roster/build_moves.py. Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans
forward, Z+ = left shoulder forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    Z = P(hips=(0, -0.02, -0.26), hips_rot=(-6, 0, -14), spine=(-8, 0, -4), chest=(-6, 0, -4), neck=(4, 0, 6), head=(12, 0, 14),
          foot_l=(0.30, 0.28, 0.085), foot_r=(-0.32, -0.20, 0.10), toe_r=-16, knee_l=(0.9, 1.0, 0.2), knee_r=(-1.0, 0.8, 0.2), yaw_l=-26, yaw_r=48,
          hand_l=(0.10, 0.36, 0.14), elbow_l=(0.8, -0.2, 0.7), wrist_l=(56, 0, 0), hand_r=(-0.20, 0.18, 0.24), elbow_r=(-0.8, -0.3, 0.7), wrist_r=(60, 0, 0))

    # Idle: one foreleg at a time lifts and taps.
    feel_l = P(Z, hips=(0.03, -0.01, -0.28), hand_l=(0.06, 0.42, 0.24), wrist_l=(30, 0, 0), head=(12, -6, 18))
    feel_r = P(Z, hips=(-0.03, -0.03, -0.28), hand_r=(-0.10, 0.30, 0.32), wrist_r=(34, 0, 0), head=(12, 6, 8))

    # Guard: the forelegs cross in front, claws outwards.
    guard = P(Z, hips=(0, -0.10, -0.32), spine=(-14, 0, 0), head=(20, 0, 14), hand_l=(-0.20, 0.30, 0.06), elbow_l=(0.8, 0.2, 0.2), wrist_l=(-20, 0, 0), hand_r=(0.20, 0.26, 0.10), elbow_r=(-0.8, 0.2, 0.2), wrist_r=(-20, 0, 0))
    guard_a = P(guard, hips=(0.03, -0.10, -0.33))
    guard_b = P(guard, hips=(-0.03, -0.10, -0.33))

    # Light 1: the lead claw rakes down and in.
    rake_load = P(Z, hips=(0, -0.05, -0.22), chest=(2, 0, -14), head=(10, 0, 28), hand_l=(0.24, 0.06, 0.46), elbow_l=(0.8, -0.4, 0.3), wrist_l=(-30, 0, 0))
    rake_hit = P(Z, hips=(0, 0.20, -0.32), hips_rot=(-14, 0, -4), spine=(-16, 0, 10), chest=(-12, 0, 20), head=(26, 0, -14), foot_l=(0.28, 0.52, 0.085), foot_r=(-0.30, -0.32, 0.14), toe_r=-40, hand_l=(-0.06, 0.52, 0.00), elbow_l=(0.8, -0.1, 0.5), wrist_l=(30, 0, 0))
    rake_out = P(rake_hit, hips=(0, 0.12, -0.34), chest=(-14, 0, 28), hand_l=(-0.28, 0.24, -0.30), elbow_l=(0.9, 0.1, 0.0))

    # Light 2: the rear claw comes across the other way, flat, at throat height.
    sweep_load = P(Z, hips=(-0.03, 0.02, -0.28), chest=(-4, 0, 16), spine=(-8, 0, 8), head=(12, 0, -10), hand_r=(-0.44, 0.02, 0.22), elbow_r=(-0.6, -0.8, 0.2), wrist_r=(-20, 0, 0), hand_l=(-0.10, 0.22, -0.16))
    sweep_hit = P(Z, hips=(0.03, 0.22, -0.28), hips_rot=(-8, 0, 8), spine=(-10, 0, -10), chest=(-6, 0, -26), neck=(2, 0, 0), head=(16, 0, 26), foot_l=(0.28, 0.50, 0.085), foot_r=(-0.28, -0.26, 0.16), toe_r=-48, hand_r=(0.04, 0.54, 0.14), elbow_r=(-0.9, 0.0, 0.3), wrist_r=(20, 0, 0), hand_l=(0.20, -0.02, 0.10))
    sweep_out = P(sweep_hit, chest=(-6, 0, -40), hand_r=(0.34, 0.30, 0.10), head=(16, 0, 40))

    # Light 3: she winds up like a spring on the front foot and the heel comes over in an arc, claws spread for balance.
    coil = P(Z, hips=(0.06, 0.10, -0.34), hips_rot=(-20, 0, 40), spine=(-20, 0, 20), chest=(-10, 0, 14), head=(20, 0, -46), foot_l=(0.12, 0.34, 0.085), yaw_l=50, foot_r=(-0.20, -0.20, 0.20), toe_r=-50, hand_l=(-0.12, 0.26, 0.02), hand_r=(-0.10, 0.26, 0.04))
    whip = P(coil, hips=(0.04, 0.20, -0.06), hips_rot=(-8, -40, 80), spine=(-6, -20, 10), chest=(0, -8, 8), neck=(0, 0, -20), head=(4, 10, -56), foot_l=(0.10, 0.18, 0.10), toe_l=-14, yaw_l=86, foot_r=(-0.02, 0.92, 1.24), knee_r=(-0.5, 0.2, 1.0), toe_r=40, yaw_r=70, hand_l=(0.40, -0.10, 0.22), elbow_l=(0.6, -0.7, 0.4), hand_r=(-0.34, -0.12, 0.18), elbow_r=(-0.6, -0.7, 0.4))
    whip_out = P(whip, hips=(0.02, 0.16, -0.14), hips_rot=(-8, -18, 24), foot_r=(0.30, 0.66, 0.60), head=(8, 0, -14))

    # Heavy: both forelegs straight up, she drops her whole weight on them and drags the catch in.
    rear = P(Z, hips=(0, -0.08, -0.14), spine=(8, 0, 0), chest=(12, 0, 0), head=(4, 0, 6), hand_l=(0.20, -0.02, 0.52), elbow_l=(0.8, -0.3, 0.2), wrist_l=(-40, 0, 0), hand_r=(-0.20, -0.02, 0.52), elbow_r=(-0.8, -0.3, 0.2), wrist_r=(-40, 0, 0), foot_l=(0.28, 0.24, 0.20), toe_l=10)
    rear_up = P(rear, hips=(0, 0.06, -0.04), chest=(18, 0, 0), foot_l=(0.26, 0.40, 0.30), hand_l=(0.22, 0.06, 0.56), hand_r=(-0.22, 0.06, 0.56))
    pounce = P(Z, hips=(0, 0.32, -0.40), hips_rot=(-26, 0, 0), spine=(-22, 0, 0), chest=(-14, 0, 0), neck=(10, 0, 0), head=(44, 0, 0), foot_l=(0.30, 0.64, 0.085), foot_r=(-0.30, -0.38, 0.16), toe_r=-54, hand_l=(-0.02, 0.50, -0.10), elbow_l=(0.9, 0.0, 0.5), wrist_l=(24, 0, 0), hand_r=(0.02, 0.50, -0.10), elbow_r=(-0.9, 0.0, 0.5), wrist_r=(24, 0, 0))
    drag = P(pounce, hips=(0, 0.18, -0.52), spine=(-28, 0, 0), hand_l=(0.02, 0.16, -0.38), elbow_l=(0.9, -0.5, 0.1), hand_r=(-0.02, 0.16, -0.38), elbow_r=(-0.9, -0.5, 0.1))

    # Special: the web. Hands to the mouth, then thrown wide and low.
    spin = P(Z, hips=(0, -0.06, -0.36), hips_rot=(-6, 0, 0), spine=(-22, 0, 0), chest=(-16, 0, 0), head=(-4, 0, 0), hand_l=(-0.16, 0.22, 0.06), elbow_l=(0.8, 0.2, -0.2), wrist_l=(0, 0, 0), hand_r=(0.16, 0.22, 0.02), elbow_r=(-0.8, 0.2, -0.2), wrist_r=(0, 0, 0))
    throw = P(spin, hips=(0, 0.18, -0.30), hips_rot=(-14, 0, 0), spine=(-6, 0, 0), chest=(8, 0, 0), head=(22, 0, 0), foot_l=(0.32, 0.50, 0.085), foot_r=(-0.32, -0.32, 0.14), toe_r=-44, hand_l=(0.46, 0.26, -0.10), elbow_l=(0.4, -0.8, 0.4), hand_r=(-0.46, 0.26, -0.10), elbow_r=(-0.4, -0.8, 0.4))
    throw_b = P(throw, hand_l=(0.50, 0.14, 0.04), hand_r=(-0.50, 0.14, 0.04))
    # Awakening: she arches back off the heels with the claws at her own throat, then opens like a fan.
    arch = P(Z, hips=(0, 0.12, -0.30), hips_rot=(20, 0, 0), spine=(22, 0, 0), chest=(20, 0, 0), neck=(10, 0, 0), head=(14, 0, 0), hand_l=(-0.10, 0.14, 0.12), elbow_l=(0.9, 0.0, -0.1), hand_r=(0.10, 0.14, 0.12), elbow_r=(-0.9, 0.0, -0.1))
    fan = P(rear, hips=(0, 0.02, -0.10), spine=(14, 0, 0), chest=(18, 0, 0), head=(-6, 0, 0), foot_l=(0.30, 0.20, 0.085), toe_l=0, hand_l=(0.40, 0.00, 0.38), hand_r=(-0.40, 0.00, 0.38), wrist_l=(20, 0, 0), wrist_r=(20, 0, 0))

    # Hit: the legs hold, only the top half is thrown; she comes back up claws first.
    bent = P(Z, hips=(0, -0.10, -0.28), hips_rot=(8, 0, 0), spine=(26, 0, 12), chest=(18, 8, 16), neck=(12, 0, 6), head=(20, 0, 16), hand_l=(0.42, 0.10, 0.10), elbow_l=(0.6, -0.8, 0.1), hand_r=(-0.44, 0.04, 0.02), elbow_r=(-0.6, -0.8, 0.1))
    low = P(Z, hips=(0, -0.14, -0.46), hips_rot=(-16, 0, -10), spine=(-26, 0, 0), chest=(-12, 0, 0), head=(44, 0, 8), hand_l=(0.10, 0.34, -0.10), hand_r=(-0.12, 0.30, -0.06))

    # Walk: sideways weight from wide foot to wide foot; hips lead, arms feel ahead by turns.
    wk_l = P(Z, hips=(0.08, 0.0, -0.28), hips_rot=(-6, 6, -10), foot_l=(0.24, 0.36, 0.085), toe_l=10, foot_r=(-0.24, -0.34, 0.14), toe_r=-40, yaw_r=20, hand_l=(0.10, 0.32, 0.08), hand_r=(-0.10, 0.36, 0.24))
    wp_l = P(wk_l, hips=(0.10, 0.0, -0.24), foot_l=(0.22, 0.0, 0.085), toe_l=0, foot_r=(-0.28, 0.0, 0.22), toe_r=-20)
    wk_r = P(wk_l, hips=(-0.08, 0.0, -0.28), hips_rot=(-6, -6, 10), foot_l=(0.24, -0.34, 0.14), toe_l=-40, yaw_l=-20, foot_r=(-0.24, 0.36, 0.085), toe_r=10, hand_l=(0.10, 0.36, 0.24), hand_r=(-0.10, 0.32, 0.08))
    wp_r = P(wk_r, hips=(-0.10, 0.0, -0.24), foot_l=(0.28, 0.0, 0.22), toe_l=-20, foot_r=(-0.22, 0.0, 0.085), toe_r=0)

    # Run: low and scuttling, claws out in front, short fast steps.
    rn_l = P(hips=(0.03, 0.10, -0.30), hips_rot=(-28, 4, -8), spine=(-14, 0, 0), chest=(-6, 0, -4), neck=(14, 0, 0), head=(36, 0, 6), foot_l=(0.18, 0.52, 0.16), toe_l=12, knee_l=(0.6, 1.0, 0.4), foot_r=(-0.18, -0.52, 0.34), toe_r=-66, knee_r=(-0.6, 1.0, 0.0),
             hand_l=(0.14, 0.34, -0.10), elbow_l=(0.9, -0.2, 0.5), wrist_l=(40, 0, 0), hand_r=(-0.10, 0.48, 0.10), elbow_r=(-0.9, -0.1, 0.5), wrist_r=(20, 0, 0))
    rp_l = P(rn_l, hips=(0.04, 0.10, -0.36), foot_l=(0.18, 0.0, 0.085), toe_l=-4, foot_r=(-0.22, 0.10, 0.36), toe_r=-30, hand_l=(0.14, 0.42, 0.00), hand_r=(-0.14, 0.42, 0.00))
    rn_r = P(rn_l, hips=(-0.03, 0.10, -0.30), hips_rot=(-28, -4, 8), chest=(-6, 0, 4), head=(36, 0, -4), foot_l=(0.18, -0.52, 0.34), toe_l=-66, knee_l=(0.6, 1.0, 0.0), foot_r=(-0.18, 0.52, 0.16), toe_r=12, knee_r=(-0.6, 1.0, 0.4), hand_l=(0.10, 0.48, 0.10), wrist_l=(20, 0, 0), hand_r=(-0.14, 0.34, -0.10), wrist_r=(40, 0, 0))
    rp_r = P(rn_r, hips=(-0.04, 0.10, -0.36), foot_l=(0.22, 0.10, 0.36), toe_l=-30, foot_r=(-0.18, 0.0, 0.085), toe_r=-4, hand_l=(0.14, 0.42, 0.00), hand_r=(-0.14, 0.42, 0.00))
    leap_in = P(Z, hips=(0, -0.08, -0.46), spine=(-20, 0, 0), head=(30, 0, 8))
    leap = P(rn_l, hips=(0, 0.26, -0.16), hips_rot=(-40, 0, 0), head=(46, 0, 0), foot_l=(0.20, -0.18, 0.34), toe_l=-70, foot_r=(-0.20, -0.52, 0.46), toe_r=-80, hand_l=(0.12, 0.54, 0.14), hand_r=(-0.12, 0.54, 0.14))

    # Intro: hanging head-down pose turned upright: she unfolds from a ball, one arm after the other.
    ball = P(Z, hips=(0, 0, -0.62), hips_rot=(-20, 0, 0), spine=(-40, 0, 0), chest=(-30, 0, 0), neck=(-10, 0, 0), head=(-20, 0, 0), foot_l=(0.20, 0.08, 0.085), foot_r=(-0.20, -0.04, 0.10), hand_l=(-0.16, 0.20, -0.20), elbow_l=(0.8, 0.4, 0.0), hand_r=(0.16, 0.20, -0.24), elbow_r=(-0.8, 0.4, 0.0))
    arm_one = P(ball, hips=(0, 0, -0.54), spine=(-24, 0, 0), chest=(-12, 0, 0), hand_l=(0.20, 0.10, 0.48), elbow_l=(0.8, -0.3, 0.2), head=(0, 0, 0))
    arm_two = P(arm_one, hips=(0, 0, -0.40), spine=(-10, 0, 0), chest=(0, 0, 0), hand_r=(-0.20, 0.10, 0.48), elbow_r=(-0.8, -0.3, 0.2), head=(30, 0, 0))

    # Win: she straightens, folds the arms, and draws one claw slowly along the other.
    rise = P(Z, hips=(0.06, 0, -0.05), hips_rot=(0, 8, -24), spine=(2, -4, 0), chest=(4, -4, 4), head=(4, 0, 22), foot_l=(0.14, 0.12, 0.085), yaw_l=-10, foot_r=(-0.10, -0.06, 0.085), toe_r=0, yaw_r=30, knee_l=(0.3, 1.0, 0.0), knee_r=(-0.3, 1.0, 0.0), hand_l=(-0.18, 0.24, -0.16), elbow_l=(0.9, -0.2, -0.3), wrist_l=(0, 0, 0), hand_r=(0.06, 0.28, -0.02), elbow_r=(-0.9, -0.1, -0.5), wrist_r=(0, 0, 0))
    hone = P(rise, hand_r=(-0.06, 0.32, 0.10), wrist_r=(-30, 0, 0), head=(8, 8, 10))
    smile = P(hone, hand_r=(-0.12, 0.26, 0.20), wrist_r=(20, 0, 0), head=(-6, 10, 26))

    strike = lambda load, hit, out: [(0, load), (2, hit), (4, hit), (6, out), (10, Z)]
    rival = lambda load, hit, out: [(0, Z), (3, load), (5, hit), (7, hit), (10, out), (14, Z)]
    return {
        "fist_idle": [(0, Z), (5, feel_l), (9, feel_l), (14, Z), (18, feel_r), (24, Z)],
        "idle": [(0, Z), (5, feel_l), (9, feel_l), (14, Z), (18, feel_r), (24, Z)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, wk_l), (6, wp_l), (12, wk_r), (18, wp_r), (24, wk_l)],
        "run_stride": [(0, rn_l), (4, rp_l), (8, rn_r), (12, rp_r), (16, rn_l)],
        "dash_lunge": [(0, leap_in), (2, leap), (7, leap), (9, Z)],
        "jab_l": strike(rake_load, rake_hit, rake_out),
        "cross_r": strike(sweep_load, sweep_hit, sweep_out),
        "light_3": [(0, coil), (4, coil), (6, whip), (8, whip), (10, whip_out), (13, leap_in), (16, Z)],
        "hook_heavy": [(0, rear), (2, rear), (4, rear_up), (6, pounce), (8, pounce), (11, drag), (16, Z)],
        "cleave_arc": [(0, Z), (3, spin), (5, spin), (7, throw), (11, throw_b), (15, Z)],
        "awaken_roar": [(0, Z), (4, arch), (6, arch), (8, fan), (13, fan), (16, Z)],
        "hit_recoil": [(0, bent), (2, bent), (6, low), (9, Z)],
        "slash_side": rival(sweep_load, sweep_hit, sweep_out),
        "slash_up": rival(rake_load, rake_hit, rake_out),
        "slash_down": [(0, Z), (3, rear_up), (5, pounce), (7, pounce), (10, drag), (14, Z)],
        "intro": [(0, ball), (8, ball), (13, arm_one), (18, arm_one), (23, arm_two), (28, arm_two), (38, Z)],
        "win_pose": [(0, Z), (8, rise), (18, rise), (26, hone), (34, smile), (48, smile)],
    }
