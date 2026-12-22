"""Block M2: Zevrik's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

Read by tools/roster/build_moves.py. The idea: a hunting bird. He stands low and pitched forward, the lead hand skims low in
front of him, the rear arm is folded back and up like a wing, the head stays level. He attacks out of that crouch with fast
open-hand cuts and finishes with his heels, and he always lands back in it.
Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans forward, Z+ = left shoulder
forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    Z = P(hips=(0, 0.02, -0.29), hips_rot=(-14, 0, -20), spine=(-17, 0, -6), chest=(-12, 0, -8), neck=(12, 0, 8), head=(30, 0, 24),
          foot_l=(0.15, 0.44, 0.085), foot_r=(-0.22, -0.40, 0.13), knee_l=(0.35, 1.0, 0.1), knee_r=(-0.6, 1.0, 0.0), toe_r=-38, yaw_l=-4, yaw_r=42,
          hand_l=(-0.04, 0.40, -0.30), elbow_l=(0.8, -0.3, -0.5), wrist_l=(10, 0, 0),
          hand_r=(-0.24, -0.30, -0.06), elbow_r=(-0.5, -0.3, 0.9), wrist_r=(0, 0, 0))

    # Idle: weight rolls from the back foot to the front one, the hands float after it.
    z_in = P(Z, hips=(0.02, 0.05, -0.33), spine=(-20, 2, -8), hand_l=(-0.02, 0.42, -0.35), hand_r=(-0.25, -0.31, -0.02), head=(33, 0, 25))
    z_back = P(Z, hips=(-0.03, -0.03, -0.27), spine=(-14, -2, -4), hand_l=(-0.07, 0.37, -0.25), hand_r=(-0.22, -0.29, -0.10), head=(27, 0, 22))

    guard = P(Z, hips=(0, -0.06, -0.33), spine=(-12, 0, -10), chest=(-10, 0, -14), head=(24, 0, 32),
              hand_l=(-0.12, 0.33, 0.06), elbow_l=(0.8, -0.1, -0.7), hand_r=(0.10, 0.24, -0.20), elbow_r=(-0.9, -0.2, -0.3))
    guard_a = P(guard, hips=(0.03, -0.07, -0.34), spine=(-12, 3, -10))
    guard_b = P(guard, hips=(-0.03, -0.05, -0.33), spine=(-12, -3, -10))

    # Light 1: a back-hand cut from the far hip, up and out like a wing opening.
    cut_load = P(Z, hips=(-0.02, -0.04, -0.34), spine=(-20, 0, 12), chest=(-14, 0, 22), head=(30, 0, -22),
                 hand_l=(-0.40, 0.18, -0.34), elbow_l=(0.5, 0.6, -0.4), hand_r=(-0.20, -0.32, 0.04))
    cut_hit = P(Z, hips=(0.02, 0.20, -0.34), hips_rot=(-16, 0, -10), spine=(-20, 0, -8), chest=(-10, 0, -20), head=(30, 0, 30),
                foot_l=(0.16, 0.58, 0.085), foot_r=(-0.20, -0.44, 0.16), toe_r=-48,
                hand_l=(0.10, 0.52, 0.10), elbow_l=(0.9, -0.2, -0.4), wrist_l=(0, 0, 0), hand_r=(-0.30, -0.36, 0.02))
    cut_out = P(cut_hit, chest=(-6, 0, -34), spine=(-18, 0, -14), head=(28, 0, 44), hand_l=(0.44, 0.24, 0.26), hand_r=(-0.24, -0.34, -0.12))

    # Light 2: the rear palm scoops from the floor and carries the whole body up with it.
    scoop_load = P(Z, hips=(-0.03, -0.02, -0.42), spine=(-30, 0, -16), chest=(-16, 0, -24), head=(42, 0, 38),
                   hand_r=(-0.20, -0.16, -0.46), elbow_r=(-0.7, -0.7, 0.1), hand_l=(-0.04, 0.34, -0.10))
    scoop_hit = P(Z, hips=(0.02, 0.24, -0.12), hips_rot=(-4, 0, 14), spine=(-4, 0, 14), chest=(4, 0, 24), neck=(0, 0, 0), head=(4, 0, -36),
                  foot_l=(0.15, 0.56, 0.085), foot_r=(-0.16, -0.24, 0.20), toe_r=-58,
                  hand_r=(0.10, 0.44, 0.24), elbow_r=(-0.9, 0.1, -0.5), wrist_r=(40, 0, 0), hand_l=(0.22, -0.28, -0.30), elbow_l=(0.6, -0.6, 0.5))
    scoop_out = P(scoop_hit, hips=(0.02, 0.26, -0.06), chest=(10, 0, 32), hand_r=(0.10, 0.24, 0.46), hand_l=(0.28, -0.32, -0.22))

    # Light 3: he drops a shoulder, turns his back for one drawing and the heel comes round at chest height.
    wheel_load = P(Z, hips=(0.02, 0.00, -0.40), hips_rot=(-10, 0, 46), spine=(-22, 0, 24), chest=(-14, 0, 26), head=(26, 0, -50),
                   foot_l=(0.12, 0.34, 0.085), foot_r=(-0.18, -0.10, 0.10), toe_r=-20, yaw_l=30,
                   hand_l=(-0.26, 0.22, -0.26), hand_r=(0.26, 0.22, -0.20), elbow_r=(-0.8, 0.0, -0.5))
    wheel_hit = P(Z, hips=(-0.04, 0.10, -0.10), hips_rot=(22, -28, 70), spine=(10, -10, 14), chest=(4, 0, 10), neck=(0, 0, -20), head=(-10, 0, -58),
                  foot_l=(0.04, 0.10, 0.085), knee_l=(0.4, 1.0, 0.0), yaw_l=70, foot_r=(-0.06, 0.92, 1.16), knee_r=(-0.6, 0.3, 0.8), toe_r=40, yaw_r=60,
                  hand_l=(0.36, -0.16, -0.24), elbow_l=(0.4, -0.9, 0.3), hand_r=(-0.26, -0.22, -0.30), elbow_r=(-0.4, -0.9, 0.2))
    wheel_out = P(wheel_hit, hips=(-0.02, 0.12, -0.18), hips_rot=(12, -20, 20), foot_r=(0.44, 0.60, 0.86), head=(4, 0, -10), chest=(-4, 0, -16),
                  hand_l=(0.40, 0.08, -0.16))

    # Heavy: a hop out of the crouch, the heel hangs over his own head for a drawing, then falls like an axe.
    axe_load = P(Z, hips=(0, -0.06, -0.48), spine=(-34, 0, 0), chest=(-18, 0, 0), head=(46, 0, 14), foot_l=(0.15, 0.30, 0.085), foot_r=(-0.18, -0.26, 0.12),
                 hand_l=(0.20, -0.34, -0.26), elbow_l=(0.5, -0.5, 0.8), hand_r=(-0.20, -0.36, -0.22), elbow_r=(-0.5, -0.5, 0.8))
    axe_up = P(Z, hips=(0, 0.10, 0.16), hips_rot=(20, 0, 8), spine=(8, 0, 4), chest=(6, 0, 4), neck=(-4, 0, 0), head=(-8, 0, -8),
               foot_l=(0.12, -0.04, 0.34), toe_l=-40, foot_r=(-0.10, 0.42, 1.78), knee_r=(-0.3, 0.2, 1.0), toe_r=30, yaw_r=8,
               hand_l=(0.40, 0.02, 0.06), elbow_l=(0.3, -1.0, 0.0), hand_r=(-0.40, -0.02, 0.02), elbow_r=(-0.3, -1.0, 0.0))
    axe_hit = P(Z, hips=(0, 0.20, -0.16), hips_rot=(-6, 0, 8), spine=(-22, 0, 4), chest=(-16, 0, 6), head=(34, 0, -8),
                foot_l=(0.14, -0.10, 0.12), toe_l=-30, foot_r=(-0.06, 0.96, 0.72), knee_r=(-0.3, 0.8, 0.6), toe_r=10, yaw_r=4,
                hand_l=(0.34, -0.26, 0.10), elbow_l=(0.4, -0.6, 0.7), hand_r=(-0.34, -0.28, 0.08), elbow_r=(-0.4, -0.6, 0.7))
    axe_down = P(Z, hips=(0, 0.34, -0.50), hips_rot=(-20, 0, 6), spine=(-30, 0, 2), chest=(-18, 0, 4), head=(52, 0, -6),
                 foot_l=(0.16, -0.30, 0.14), toe_l=-46, yaw_l=-30, foot_r=(-0.10, 0.74, 0.085), knee_r=(-0.3, 1.0, 0.2), toe_r=0, yaw_r=6,
                 hand_l=(0.36, -0.30, 0.16), elbow_l=(0.4, -0.5, 0.8), hand_r=(-0.10, 0.30, -0.44), elbow_r=(-0.8, -0.2, 0.0))

    # Special: he folds into himself, then both wings open and the gale goes out ahead of him.
    fold = P(Z, hips=(0, -0.08, -0.46), hips_rot=(-10, 0, 0), spine=(-34, 0, 0), chest=(-20, 0, 0), head=(20, 0, 0), foot_l=(0.24, 0.22, 0.085), foot_r=(-0.26, -0.28, 0.12),
             hand_l=(-0.34, 0.20, -0.16), elbow_l=(0.6, 0.6, -0.4), hand_r=(0.34, 0.20, -0.22), elbow_r=(-0.6, 0.6, -0.4))
    wings = P(Z, hips=(0, 0.26, -0.34), hips_rot=(-18, 0, 0), spine=(-10, 0, 0), chest=(8, 0, 0), neck=(6, 0, 0), head=(22, 0, 0),
              foot_l=(0.20, 0.68, 0.085), foot_r=(-0.22, -0.46, 0.18), toe_r=-54,
              hand_l=(0.46, -0.20, 0.18), elbow_l=(0.3, -0.6, 0.8), wrist_l=(0, 0, 20), hand_r=(-0.46, -0.20, 0.18), elbow_r=(-0.3, -0.6, 0.8), wrist_r=(0, 0, -20))
    wings_over = P(wings, hips=(0, 0.30, -0.36), chest=(12, 0, 0), hand_l=(0.42, -0.32, 0.24), hand_r=(-0.42, -0.32, 0.24))

    # Awakening: one hand on the floor, then up on his toes with everything thrown back.
    kneel = P(Z, hips=(0, 0.00, -0.56), hips_rot=(-16, 0, 0), spine=(-38, 0, 8), chest=(-20, 0, 10), head=(24, 0, -8), foot_l=(0.20, 0.30, 0.085), foot_r=(-0.20, -0.42, 0.16), toe_r=-60,
              hand_r=(0.04, 0.26, -0.48), elbow_r=(-0.9, 0.0, 0.2), hand_l=(0.30, -0.30, 0.10), elbow_l=(0.4, -0.4, 0.8))
    burst = P(Z, hips=(0, 0.06, 0.02), hips_rot=(6, 0, 0), spine=(12, 0, 0), chest=(16, 0, 0), neck=(6, 0, 0), head=(8, 0, 0), foot_l=(0.18, 0.14, 0.13), toe_l=-34, foot_r=(-0.18, -0.16, 0.14), toe_r=-36,
              hand_l=(0.30, -0.24, -0.38), elbow_l=(0.7, -0.7, 0.2), hand_r=(-0.30, -0.24, -0.38), elbow_r=(-0.7, -0.7, 0.2))

    # Hit: the head snaps away, he skids back and catches himself on his fingertips. Never upright, never flat.
    snap = P(Z, hips=(0.02, -0.22, -0.20), hips_rot=(10, 0, 10), spine=(18, 0, 16), chest=(14, 8, 20), neck=(10, 0, 10), head=(16, 0, 24),
             foot_l=(0.16, 0.20, 0.20), toe_l=24, foot_r=(-0.24, -0.46, 0.085), toe_r=0,
             hand_l=(0.30, 0.34, 0.06), elbow_l=(0.8, -0.2, -0.4), hand_r=(-0.36, 0.20, -0.02), elbow_r=(-0.7, -0.6, 0.0))
    skid = P(Z, hips=(-0.02, -0.30, -0.44), hips_rot=(-12, 0, -30), spine=(-26, 0, -10), chest=(-14, 0, -12), head=(38, 0, 36),
             foot_l=(0.22, 0.32, 0.085), foot_r=(-0.26, -0.58, 0.12), hand_l=(0.02, 0.24, -0.48), elbow_l=(0.8, 0.0, 0.2))

    # Prowl: a stalking walk; the crouch never rises, the lead hand stays out front.
    prowl_l = P(Z, hips=(0.02, 0.02, -0.33), hips_rot=(-14, 0, -8), head=(30, 0, 14), spine=(-19, 0, -4), chest=(-12, 0, -4),
                foot_l=(0.10, 0.40, 0.085), toe_l=14, foot_r=(-0.10, -0.40, 0.16), toe_r=-44, yaw_r=14, knee_r=(-0.2, 1.0, 0.0))
    prowl_pass_l = P(prowl_l, hips=(0.03, 0.02, -0.29), foot_l=(0.09, 0.02, 0.085), toe_l=0, foot_r=(-0.10, -0.02, 0.24), toe_r=-20)
    prowl_r = P(prowl_l, hips=(-0.02, 0.02, -0.33), hips_rot=(-14, 0, 8), head=(30, 0, 6), foot_l=(0.10, -0.40, 0.16), toe_l=-44, yaw_l=-14, knee_l=(0.2, 1.0, 0.0),
                foot_r=(-0.10, 0.40, 0.085), toe_r=14, hand_l=(-0.06, 0.36, -0.26), hand_r=(-0.22, -0.24, -0.12))
    prowl_pass_r = P(prowl_r, hips=(-0.03, 0.02, -0.29), foot_l=(0.10, -0.02, 0.24), toe_l=-20, foot_r=(-0.09, 0.02, 0.085), toe_r=0)

    # Run: a long low skim. The lead arm reaches and pulls like a swimmer, the rear one stays folded: never both arms back.
    run_l = P(hips=(0.01, 0.10, -0.24), hips_rot=(-22, 0, -14), spine=(-22, 0, -8), chest=(-14, 0, -12), neck=(16, 0, 8), head=(42, 0, 22),
              foot_l=(0.10, 0.62, 0.20), toe_l=16, foot_r=(-0.10, -0.62, 0.44), toe_r=-70, knee_l=(0.15, 1.0, 0.4), knee_r=(-0.15, 1.0, -0.2),
              hand_l=(0.10, -0.16, -0.36), elbow_l=(0.8, -0.5, 0.4), hand_r=(-0.10, 0.42, -0.16), elbow_r=(-0.9, -0.1, -0.4))
    run_pass_l = P(run_l, hips=(0.02, 0.10, -0.32), hips_rot=(-24, 0, 0), foot_l=(0.10, -0.02, 0.085), toe_l=-6, foot_r=(-0.10, 0.10, 0.50), toe_r=-30,
                   hand_l=(0.02, 0.16, -0.40), hand_r=(-0.20, 0.10, -0.30))
    run_r = P(run_l, hips=(-0.01, 0.10, -0.24), hips_rot=(-22, 0, 10), chest=(-14, 0, 8), head=(42, 0, -6), foot_l=(0.10, -0.62, 0.44), toe_l=-70, knee_l=(0.15, 1.0, -0.2),
              foot_r=(-0.10, 0.62, 0.20), toe_r=16, knee_r=(-0.15, 1.0, 0.4), hand_l=(0.02, 0.48, -0.14), elbow_l=(0.9, -0.1, -0.4), hand_r=(-0.26, -0.28, -0.04), elbow_r=(-0.5, -0.3, 0.9))
    run_pass_r = P(run_r, hips=(-0.02, 0.10, -0.32), hips_rot=(-24, 0, 0), foot_l=(0.10, 0.10, 0.50), toe_l=-30, foot_r=(-0.10, -0.02, 0.085), toe_r=-6,
                   hand_l=(0.06, 0.20, -0.36), hand_r=(-0.24, -0.14, -0.16))

    # Dash: flat out, one knee under the chest, the other leg a straight line behind.
    dash_load = P(Z, hips=(0, -0.06, -0.42), spine=(-34, 0, 0), chest=(-18, 0, 0), head=(50, 0, 10))
    dash_out = P(Z, hips=(0, 0.26, -0.26), hips_rot=(-46, 0, 0), spine=(-20, 0, -4), chest=(-8, 0, -6), neck=(22, 0, 4), head=(48, 0, 6),
                 foot_l=(0.10, 0.12, 0.34), toe_l=-30, knee_l=(0.2, 1.0, 0.2), foot_r=(-0.08, -0.66, 0.52), toe_r=-84, knee_r=(-0.1, 1.0, -0.6),
                 hand_l=(-0.04, 0.50, 0.06), elbow_l=(0.9, -0.2, -0.3), hand_r=(-0.26, -0.36, 0.10), elbow_r=(-0.4, -0.4, 0.9))

    # Intro: he falls in from above, lands on three points, lets the scarf settle and looks up.
    fall = P(Z, hips=(0, -0.04, 0.62), hips_rot=(-20, 0, 0), spine=(-20, 0, 0), chest=(-10, 0, 0), head=(-6, 0, 0), foot_l=(0.14, 0.18, 0.86), toe_l=-40, foot_r=(-0.16, -0.24, 0.72), toe_r=-60,
             hand_l=(0.40, -0.10, 0.28), elbow_l=(0.3, -0.7, 0.6), hand_r=(-0.40, -0.10, 0.28), elbow_r=(-0.3, -0.7, 0.6))
    land = P(kneel, hips=(0, 0.02, -0.60), head=(-4, 0, 0))
    look = P(land, hips=(0, 0.02, -0.57), head=(44, 0, 6), hand_l=(0.32, -0.32, 0.02))
    rise = P(Z, hips=(0, -0.02, -0.22), spine=(-12, 0, -4), head=(22, 0, 20), hand_l=(0.30, 0.10, -0.30), elbow_l=(0.8, -0.6, 0.0))

    # Win: he turns side-on, stands up at last, draws the scarf over his mouth and leaves you with a glance.
    turn = P(Z, hips=(0, 0, -0.14), hips_rot=(0, 0, 40), spine=(-4, 0, 8), chest=(0, 0, 6), neck=(4, 0, -10), head=(6, 0, -30), foot_l=(0.14, 0.12, 0.085), foot_r=(-0.16, -0.12, 0.085), toe_r=0, yaw_l=30, yaw_r=50,
             hand_l=(0.10, 0.10, -0.46), hand_r=(-0.12, 0.10, -0.46), elbow_r=(-0.6, -0.9, 0.0))
    scarf = P(turn, hips=(0.02, 0, -0.04), hips_rot=(0, 0, 58), spine=(4, 0, 6), chest=(4, 0, 6), head=(4, 0, -44),
              foot_l=(0.11, 0.10, 0.085), foot_r=(-0.13, -0.08, 0.085), hand_r=(0.20, 0.20, 0.06), elbow_r=(-0.8, 0.2, -0.7), wrist_r=(20, 0, 30), hand_l=(0.10, -0.04, -0.50))
    glance = P(scarf, hips=(0.03, 0, -0.03), head=(-4, 0, -62), neck=(2, 0, -16), hand_r=(0.18, 0.21, 0.09))

    strike = lambda load, hit, out, c, end: [(0, load), (c, hit), (c + 2, hit), (c + 4, out), (end, Z)]
    rival = lambda load, hit, out: [(0, Z), (3, load), (5, hit), (7, hit), (10, out), (14, Z)]
    return {
        "fist_idle": [(0, Z), (6, z_in), (12, Z), (18, z_back), (24, Z)],
        "idle": [(0, Z), (6, z_in), (12, Z), (18, z_back), (24, Z)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, prowl_l), (6, prowl_pass_l), (12, prowl_r), (18, prowl_pass_r), (24, prowl_l)],
        "run_stride": [(0, run_l), (4, run_pass_l), (8, run_r), (12, run_pass_r), (16, run_l)],
        "dash_lunge": [(0, dash_load), (2, dash_out), (7, dash_out), (9, Z)],
        "jab_l": strike(cut_load, cut_hit, cut_out, 2, 10),
        "cross_r": strike(scoop_load, scoop_hit, scoop_out, 2, 10),
        "light_3": [(0, wheel_load), (4, wheel_load), (6, wheel_hit), (8, wheel_hit), (10, wheel_out), (13, dash_load), (16, Z)],
        "hook_heavy": [(0, axe_load), (2, axe_load), (4, axe_up), (6, axe_hit), (8, axe_down), (12, axe_down), (16, Z)],
        "cleave_arc": [(0, Z), (3, fold), (5, fold), (7, wings), (11, wings_over), (15, Z)],
        "awaken_roar": [(0, Z), (4, kneel), (6, kneel), (8, burst), (13, burst), (16, Z)],
        "hit_recoil": [(0, snap), (2, snap), (6, skid), (9, Z)],
        # The clips the AI rival plays: the same blows on the shared strike timing (contact at 0.21 s).
        "slash_side": rival(cut_load, cut_hit, cut_out),
        "slash_up": rival(scoop_load, scoop_hit, scoop_out),
        "slash_down": [(0, Z), (3, axe_up), (5, axe_hit), (7, axe_down), (10, axe_down), (14, Z)],
        "intro": [(0, fall), (5, land), (14, land), (18, look), (26, look), (32, rise), (38, Z)],
        "win_pose": [(0, Z), (8, turn), (16, scarf), (24, scarf), (30, glance), (48, glance)],
    }
