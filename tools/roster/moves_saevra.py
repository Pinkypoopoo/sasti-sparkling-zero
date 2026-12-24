"""Saevra's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

The idea: a vulture on a branch. She waits hunched, both wrists tucked under the ribs, shoulders up round the mask, the head pushed
out ahead of the body. Nothing moves until it strikes; then one long straight peck and the arm is folded away again. She finishes
from above: a stoop with both hands.
Read by tools/roster/build_moves.py. Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans
forward, Z+ = left shoulder forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    Z = P(hips=(0, -0.04, -0.20), hips_rot=(-10, 0, -24), spine=(-16, 0, -4), chest=(-22, 0, -4), neck=(-6, 0, 10), head=(40, 0, 20),
          foot_l=(0.12, 0.24, 0.085), foot_r=(-0.16, -0.26, 0.10), toe_r=-20, knee_l=(0.3, 1.0, 0.0), knee_r=(-0.5, 1.0, 0.0), yaw_l=-6, yaw_r=40,
          hand_l=(-0.06, 0.20, -0.24), elbow_l=(1.0, -0.4, 0.3), wrist_l=(50, 0, 0), hand_r=(0.06, 0.16, -0.26), elbow_r=(-1.0, -0.4, 0.3), wrist_r=(50, 0, 0))

    # Idle: only the head works, side to side, in jerks. The body sinks half a breath.
    look_a = P(Z, hips=(0, -0.04, -0.21), head=(38, 8, 36), neck=(-6, 0, 16))
    look_b = P(Z, hips=(0, -0.05, -0.22), head=(42, -8, 4), neck=(-6, 0, 2), chest=(-24, 0, -4))

    # Guard: the mantle closes; both elbows come together in front of the mask.
    guard = P(Z, hips=(0, -0.10, -0.26), chest=(-26, 0, 0), spine=(-18, 0, 0), head=(44, 0, 12), hand_l=(-0.14, 0.22, 0.14), elbow_l=(0.4, 0.6, -0.7), wrist_l=(0, 0, 0), hand_r=(0.14, 0.22, 0.14), elbow_r=(-0.4, 0.6, -0.7), wrist_r=(0, 0, 0))
    guard_a = P(guard, head=(44, 0, 22), hips=(0.01, -0.10, -0.27))
    guard_b = P(guard, head=(44, 0, 2), hips=(-0.01, -0.10, -0.26))

    # Light 1: the peck. Lead hand, five fingertips together, dead straight from under the ribs.
    peck_load = P(Z, hips=(0, -0.08, -0.24), hips_rot=(-10, 0, -40), chest=(-20, 0, -14), head=(40, 0, 44), hand_l=(-0.02, 0.06, -0.22))
    peck_hit = P(Z, hips=(0, 0.22, -0.26), hips_rot=(-18, 0, -14), spine=(-20, 0, 10), chest=(-12, 0, 18), neck=(6, 0, 0), head=(40, 0, -10), foot_l=(0.12, 0.60, 0.085), foot_r=(-0.16, -0.36, 0.16), toe_r=-46,
                 hand_l=(-0.02, 0.58, 0.02), elbow_l=(0.8, -0.2, -0.5), wrist_l=(0, 0, 0))
    peck_out = P(peck_hit, hips=(0, 0.16, -0.25), chest=(-20, 0, 4), head=(42, 0, 4), hand_l=(-0.06, 0.24, -0.16), wrist_l=(50, 0, 0))

    # Light 2: the other hand goes low under the guard and turns up at the end like a hooked beak.
    hook_load = P(Z, hips=(-0.02, 0.02, -0.34), hips_rot=(-14, 0, 10), spine=(-24, 0, -10), chest=(-18, 0, -14), head=(48, 0, 16), hand_r=(0.02, 0.04, -0.32))
    hook_hit = P(Z, hips=(0.02, 0.26, -0.28), hips_rot=(-12, 0, 16), spine=(-14, 0, -8), chest=(-6, 0, -22), neck=(4, 0, 0), head=(30, 0, 16), foot_l=(0.13, 0.58, 0.085), foot_r=(-0.14, -0.26, 0.18), toe_r=-54,
                 hand_r=(0.10, 0.54, -0.10), elbow_r=(-0.9, -0.2, -0.5), wrist_r=(-40, 0, 0), hand_l=(-0.04, 0.16, -0.22))
    hook_out = P(hook_hit, hips=(0.01, 0.20, -0.24), hand_r=(0.14, 0.34, 0.10), wrist_r=(20, 0, 0))

    # Light 3: a stepping side kick with the mantle thrown back; the body leans away from it, the head stays on the prey.
    fold = P(Z, hips=(0.02, 0.04, -0.12), hips_rot=(4, -10, 60), spine=(-6, -6, 0), chest=(-10, 0, 0), neck=(0, 0, -12), head=(16, 0, -44), foot_l=(0.06, 0.12, 0.085), yaw_l=70, foot_r=(-0.02, 0.24, 0.62), knee_r=(-0.4, 1.0, 0.4), toe_r=10, yaw_r=60)
    kick = P(fold, hips=(0.0, 0.18, -0.02), hips_rot=(14, -46, 74), spine=(4, -14, 4), foot_r=(-0.02, 1.06, 0.92), knee_r=(-0.7, 0.5, 0.4), toe_r=30, yaw_r=76, hand_l=(0.30, -0.26, -0.14), elbow_l=(0.6, -0.7, 0.4), wrist_l=(0, 0, 0), hand_r=(-0.30, -0.18, -0.16), elbow_r=(-0.6, -0.7, 0.4), wrist_r=(0, 0, 0))
    kick_in = P(fold, hips=(0.0, 0.14, -0.10), foot_r=(-0.06, 0.40, 0.56))

    # Heavy: the stoop. Up with the mantle open, then both hands come down together on one point.
    perch = P(Z, hips=(0, -0.08, -0.44), spine=(-26, 0, 0), chest=(-26, 0, 0), head=(54, 0, 10), foot_l=(0.14, 0.16, 0.10), foot_r=(-0.16, -0.18, 0.12), hand_l=(0.26, -0.26, -0.22), elbow_l=(0.7, -0.5, 0.6), wrist_l=(0, 0, 0), hand_r=(-0.26, -0.26, -0.22), elbow_r=(-0.7, -0.5, 0.6), wrist_r=(0, 0, 0))
    soar = P(perch, hips=(0, 0.10, 0.36), hips_rot=(-24, 0, 0), spine=(-6, 0, 0), chest=(4, 0, 0), neck=(4, 0, 0), head=(38, 0, 0), foot_l=(0.12, -0.10, 0.62), toe_l=-60, foot_r=(-0.12, -0.24, 0.74), toe_r=-66, hand_l=(0.40, -0.06, 0.40), elbow_l=(0.6, -0.4, 0.6), hand_r=(-0.40, -0.06, 0.40), elbow_r=(-0.6, -0.4, 0.6))
    stoop = P(perch, hips=(0, 0.34, -0.10), hips_rot=(-44, 0, 0), spine=(-26, 0, 0), chest=(-18, 0, 0), neck=(16, 0, 0), head=(56, 0, 0), foot_l=(0.12, -0.02, 0.24), toe_l=-60, foot_r=(-0.12, -0.44, 0.44), toe_r=-80, hand_l=(-0.12, 0.48, -0.20), elbow_l=(0.8, 0.0, 0.4), hand_r=(0.12, 0.48, -0.20), elbow_r=(-0.8, 0.0, 0.4))
    landed = P(perch, hips=(0, 0.30, -0.54), hips_rot=(-24, 0, 0), spine=(-34, 0, 0), head=(62, 0, 0), foot_l=(0.18, 0.48, 0.085), foot_r=(-0.18, -0.20, 0.16), toe_r=-60, hand_l=(-0.08, 0.34, -0.44), elbow_l=(0.9, 0.0, 0.1), hand_r=(0.08, 0.34, -0.44), elbow_r=(-0.9, 0.0, 0.1))

    # Special: the mantle folds shut, then snaps out and the wind of it goes ahead.
    shut = P(Z, hips=(0, -0.06, -0.38), hips_rot=(-10, 0, 0), chest=(-30, 0, 0), head=(20, 0, 0), foot_l=(0.18, 0.12, 0.085), foot_r=(-0.18, -0.16, 0.10), hand_l=(-0.28, 0.16, -0.06), elbow_l=(0.6, 0.5, -0.5), hand_r=(0.28, 0.16, -0.10), elbow_r=(-0.6, 0.5, -0.5))
    snap = P(shut, hips=(0, 0.16, -0.28), hips_rot=(-22, 0, 0), spine=(-10, 0, 0), chest=(6, 0, 0), neck=(6, 0, 0), head=(34, 0, 0), foot_l=(0.22, 0.52, 0.085), foot_r=(-0.24, -0.40, 0.16), toe_r=-50, hand_l=(0.50, 0.10, 0.02), elbow_l=(0.2, -0.8, 0.5), wrist_l=(0, 0, 0), hand_r=(-0.50, 0.10, 0.02), elbow_r=(-0.2, -0.8, 0.5), wrist_r=(0, 0, 0))
    snap_b = P(snap, hand_l=(0.46, -0.14, 0.10), hand_r=(-0.46, -0.14, 0.10))
    # Awakening: she stands up to her full height for once and spreads.
    tall = P(snap, hips=(0, 0.02, 0.00), hips_rot=(0, 0, 0), spine=(6, 0, 0), chest=(12, 0, 0), head=(14, 0, 0), foot_l=(0.12, 0.06, 0.11), toe_l=-20, foot_r=(-0.12, -0.08, 0.11), toe_r=-20, hand_l=(0.42, -0.10, 0.30), hand_r=(-0.42, -0.10, 0.30))

    # Hit: knocked off the branch: one step back, a wing out to catch herself, the head already back on you.
    off = P(Z, hips=(0.02, -0.24, -0.18), hips_rot=(12, 0, -10), spine=(14, 0, 10), chest=(6, 6, 14), neck=(4, 0, 6), head=(24, 10, 20), foot_l=(0.14, 0.18, 0.18), toe_l=20, foot_r=(-0.18, -0.50, 0.085), toe_r=0, hand_l=(0.36, 0.22, -0.04), elbow_l=(0.7, -0.6, 0.0), wrist_l=(0, 0, 0), hand_r=(0.02, 0.18, -0.20))
    back = P(Z, hips=(0, -0.26, -0.36), hips_rot=(-14, 0, -20), foot_l=(0.16, 0.14, 0.085), foot_r=(-0.18, -0.54, 0.12), hand_l=(0.20, 0.20, -0.36), wrist_l=(0, 0, 0))

    # Walk: a carrion bird on the ground; stiff legs, a nod on every step.
    st_l = P(Z, hips=(0.03, 0.0, -0.18), hips_rot=(-8, 4, -6), head=(34, 0, 8), foot_l=(0.10, 0.36, 0.085), toe_l=12, yaw_l=0, foot_r=(-0.10, -0.34, 0.13), toe_r=-40, yaw_r=8, knee_r=(-0.2, 1.0, 0.0))
    ps_l = P(st_l, hips=(0.04, 0.0, -0.13), head=(46, 0, 8), foot_l=(0.09, 0.0, 0.085), toe_l=0, foot_r=(-0.10, 0.06, 0.32), toe_r=-20)
    st_r = P(st_l, hips=(-0.03, 0.0, -0.18), hips_rot=(-8, -4, 6), head=(34, 0, 2), foot_l=(0.10, -0.34, 0.13), toe_l=-40, knee_l=(0.2, 1.0, 0.0), foot_r=(-0.10, 0.36, 0.085), toe_r=12, yaw_r=0)
    ps_r = P(st_r, hips=(-0.04, 0.0, -0.13), head=(46, 0, 2), foot_l=(0.10, 0.06, 0.32), toe_l=-20, foot_r=(-0.09, 0.0, 0.085), toe_r=0)

    # Run: bent double, the arms half open behind as if about to lift off.
    rn_l = P(hips=(0.01, 0.08, -0.18), hips_rot=(-30, 0, -6), spine=(-16, 0, 0), chest=(-8, 0, 0), neck=(14, 0, 0), head=(44, 0, 4), foot_l=(0.08, 0.56, 0.22), toe_l=10, knee_l=(0.1, 1.0, 0.4), foot_r=(-0.08, -0.60, 0.46), toe_r=-74, knee_r=(-0.1, 1.0, -0.2),
             hand_l=(0.38, -0.22, 0.02), elbow_l=(0.4, -0.6, 0.7), hand_r=(-0.38, -0.22, 0.02), elbow_r=(-0.4, -0.6, 0.7))
    rp_l = P(rn_l, hips=(0.02, 0.08, -0.26), foot_l=(0.08, -0.02, 0.085), toe_l=-6, foot_r=(-0.08, 0.12, 0.46), toe_r=-30, hand_l=(0.40, -0.18, 0.12), hand_r=(-0.40, -0.18, 0.12))
    rn_r = P(rn_l, hips=(-0.01, 0.08, -0.18), hips_rot=(-30, 0, 6), foot_l=(0.08, -0.60, 0.46), toe_l=-74, knee_l=(0.1, 1.0, -0.2), foot_r=(-0.08, 0.56, 0.22), toe_r=10, knee_r=(-0.1, 1.0, 0.4))
    rp_r = P(rn_r, hips=(-0.02, 0.08, -0.26), foot_l=(0.08, 0.12, 0.46), toe_l=-30, foot_r=(-0.08, -0.02, 0.085), toe_r=-6, hand_l=(0.40, -0.18, 0.12), hand_r=(-0.40, -0.18, 0.12))
    dive_in = P(Z, hips=(0, -0.06, -0.36), chest=(-28, 0, 0))
    dive = P(rn_l, hips=(0, 0.28, -0.16), hips_rot=(-52, 0, 0), neck=(20, 0, 0), head=(56, 0, 0), foot_l=(0.07, -0.30, 0.44), toe_l=-80, knee_l=(0.1, 1.0, -0.4), foot_r=(-0.07, -0.66, 0.54), toe_r=-86, hand_l=(0.26, -0.40, 0.06), hand_r=(-0.26, -0.40, 0.06))

    # Intro: down out of the dark onto both feet, wings over her, and only then the mask comes up.
    drop = P(soar, hips=(0, 0, 0.62), foot_l=(0.12, 0.04, 0.80), foot_r=(-0.12, -0.10, 0.84), head=(20, 0, 0))
    crouch = P(landed, hips=(0, 0.02, -0.58), foot_l=(0.18, 0.18, 0.085), foot_r=(-0.18, -0.20, 0.12), head=(4, 0, 0), hand_l=(0.30, 0.10, -0.40), hand_r=(-0.30, 0.10, -0.40))
    unmask = P(crouch, hips=(0, 0.0, -0.50), head=(58, 0, 0))

    # Win: she steps up onto nothing, tucks the arms, tilts the head and studies what is left.
    stand = P(Z, hips=(0, 0, -0.08), hips_rot=(-2, 0, 0), spine=(-8, 0, 0), chest=(-14, 0, 0), head=(4, 0, 0), foot_l=(0.09, 0.06, 0.085), foot_r=(-0.09, -0.04, 0.085), toe_r=0, yaw_l=10, yaw_r=10)
    tilt = P(stand, head=(-6, 26, 10), neck=(-10, 6, 4))
    tilt_b = P(stand, head=(-8, -24, -10), neck=(-10, -6, -4))

    strike = lambda load, hit, out: [(0, load), (2, hit), (4, hit), (6, out), (10, Z)]
    rival = lambda load, hit, out: [(0, Z), (3, load), (5, hit), (7, hit), (10, out), (14, Z)]
    return {
        "fist_idle": [(0, Z), (6, look_a), (12, look_a), (15, look_b), (24, Z)],
        "idle": [(0, Z), (6, look_a), (12, look_a), (15, look_b), (24, Z)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, st_l), (6, ps_l), (12, st_r), (18, ps_r), (24, st_l)],
        "run_stride": [(0, rn_l), (4, rp_l), (8, rn_r), (12, rp_r), (16, rn_l)],
        "dash_lunge": [(0, dive_in), (2, dive), (7, dive), (9, Z)],
        "jab_l": strike(peck_load, peck_hit, peck_out),
        "cross_r": strike(hook_load, hook_hit, hook_out),
        "light_3": [(0, fold), (4, fold), (6, kick), (8, kick), (10, kick_in), (13, dive_in), (16, Z)],
        "hook_heavy": [(0, perch), (2, perch), (4, soar), (6, stoop), (8, landed), (12, landed), (16, Z)],
        "cleave_arc": [(0, Z), (3, shut), (5, shut), (7, snap), (11, snap_b), (15, Z)],
        "awaken_roar": [(0, Z), (4, shut), (6, shut), (8, tall), (13, tall), (16, Z)],
        "hit_recoil": [(0, off), (2, off), (6, back), (9, Z)],
        "slash_side": rival(peck_load, peck_hit, peck_out),
        "slash_up": rival(hook_load, hook_hit, hook_out),
        "slash_down": [(0, Z), (3, soar), (5, stoop), (7, landed), (10, landed), (14, Z)],
        "intro": [(0, drop), (6, crouch), (18, crouch), (24, unmask), (30, unmask), (38, Z)],
        "win_pose": [(0, Z), (8, stand), (14, stand), (18, tilt), (32, tilt), (35, tilt_b), (48, tilt_b)],
    }
