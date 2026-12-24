"""Ismere's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

Read by tools/roster/build_moves.py. The idea: a moth round a lamp. She stands tall and narrow on the balls of her feet, side-on,
the wrists hang loose below the hips and never stop drifting. Nothing is thrown from the shoulder: the body turns first and the
limb follows it like a sleeve. Edge of the hand, back of the hand, then the heel, and she turns out of every blow.
Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans forward, Z+ = left shoulder
forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    Z = P(hips=(0, 0, -0.07), hips_rot=(0, 0, -34), spine=(2, 0, -8), chest=(4, 0, -8), neck=(0, 0, 14), head=(2, 0, 32),
          foot_l=(0.07, 0.24, 0.12), toe_l=-26, foot_r=(-0.10, -0.20, 0.13), toe_r=-30, knee_l=(0.2, 1.0, 0.0), knee_r=(-0.5, 1.0, 0.0), yaw_l=-14, yaw_r=52,
          hand_l=(0.16, 0.24, -0.40), elbow_l=(0.8, -0.5, 0.0), wrist_l=(-24, 0, 0), hand_r=(-0.16, 0.04, -0.44), elbow_r=(-0.8, -0.5, 0.0), wrist_r=(-24, 0, 0))

    # Idle: the weight circles over the toes, the wrists lag half a turn behind.
    z_a = P(Z, hips=(0.03, 0.02, -0.09), spine=(1, 3, -10), hand_l=(0.20, 0.22, -0.36), hand_r=(-0.13, 0.08, -0.45), head=(3, -3, 34))
    z_b = P(Z, hips=(-0.03, -0.01, -0.06), spine=(3, -3, -6), hand_l=(0.13, 0.27, -0.43), hand_r=(-0.20, 0.02, -0.40), head=(1, 3, 30))

    # Guard: the back of both forearms in front, elbows in, the chin behind the lead shoulder.
    guard = P(Z, hips=(0, -0.05, -0.12), spine=(-4, 0, -12), chest=(-4, 0, -12), head=(8, 0, 40), hand_l=(-0.10, 0.26, 0.10), elbow_l=(0.5, 0.2, -0.9), wrist_l=(20, 0, 0),
              hand_r=(0.16, 0.24, -0.02), elbow_r=(-0.6, 0.1, -0.8), wrist_r=(20, 0, 0))
    guard_a = P(guard, hips=(0.02, -0.05, -0.13), hand_l=(-0.08, 0.27, 0.12))
    guard_b = P(guard, hips=(-0.02, -0.05, -0.12), hand_r=(0.14, 0.25, 0.01))

    # Light 1: a flick with the edge of the lead hand, straight out of the hip turn.
    flick_load = P(Z, hips=(-0.02, -0.03, -0.12), hips_rot=(0, 0, -52), chest=(2, 0, -22), head=(4, 0, 60), hand_l=(-0.18, 0.20, -0.06), elbow_l=(0.7, 0.3, -0.5))
    flick_hit = P(Z, hips=(0.02, 0.16, -0.10), hips_rot=(-2, 0, -14), spine=(0, 0, 8), chest=(2, 0, 16), neck=(0, 0, 0), head=(2, 0, -4), foot_l=(0.08, 0.46, 0.085), toe_l=0,
                  hand_l=(0.02, 0.55, 0.06), elbow_l=(0.7, -0.2, -0.6), wrist_l=(0, 0, 0), hand_r=(-0.26, -0.14, -0.34))
    flick_out = P(flick_hit, chest=(4, 0, 2), hand_l=(0.30, 0.38, 0.10), wrist_l=(-30, 0, 0), head=(2, 0, 10))

    # Light 2: she lets the turn run on and the back of the rear hand arrives at the end of it.
    back_load = P(Z, hips=(0, 0.04, -0.12), hips_rot=(0, 0, 16), spine=(-2, 0, 12), chest=(0, 0, 18), head=(2, 0, -40), hand_r=(0.24, 0.24, -0.02), elbow_r=(-0.7, 0.4, -0.4), hand_l=(0.10, -0.10, -0.40))
    back_hit = P(Z, hips=(0.02, 0.20, -0.09), hips_rot=(0, 0, -4), spine=(2, 0, -10), chest=(4, 0, -18), neck=(0, 0, 6), head=(2, 0, 26), foot_l=(0.10, 0.42, 0.085), toe_l=0, foot_r=(-0.12, -0.12, 0.16), toe_r=-44,
                 hand_r=(-0.12, 0.54, 0.12), elbow_r=(-0.9, 0.0, -0.3), wrist_r=(-10, 0, 0), hand_l=(0.24, -0.18, -0.34), elbow_l=(0.6, -0.8, 0.0))
    back_out = P(back_hit, chest=(6, 0, -32), hand_r=(-0.42, 0.28, 0.16), wrist_r=(-34, 0, 0), head=(2, 0, 40))

    # Light 3: a full turn on the lead toe; the rear heel swings flat through the ribs and the arms trail it.
    turn_load = P(Z, hips=(0.02, 0.06, -0.14), hips_rot=(-4, 0, 60), spine=(-6, 0, 16), chest=(-4, 0, 20), neck=(0, 0, -16), head=(0, 0, -62), foot_l=(0.06, 0.26, 0.10), toe_l=-20, yaw_l=50,
                  foot_r=(-0.10, -0.02, 0.24), toe_r=-30, hand_l=(-0.10, 0.18, -0.28), hand_r=(0.14, 0.18, -0.28))
    turn_hit = P(Z, hips=(0.02, 0.14, 0.02), hips_rot=(10, -34, 84), spine=(4, -14, 10), chest=(2, -4, 8), neck=(0, 0, -24), head=(0, 10, -64), foot_l=(0.06, 0.14, 0.13), toe_l=-36, yaw_l=88, knee_l=(0.6, 0.8, 0.0),
                 foot_r=(-0.02, 0.98, 1.02), knee_r=(-0.8, 0.3, 0.5), toe_r=30, yaw_r=84, hand_l=(0.34, -0.22, 0.04), elbow_l=(0.4, -0.8, 0.4), hand_r=(-0.30, -0.10, -0.22), elbow_r=(-0.5, -0.8, 0.2))
    turn_out = P(turn_hit, hips=(0, 0.12, -0.04), hips_rot=(4, -20, 30), foot_r=(0.36, 0.62, 0.70), head=(0, 4, -18), hand_l=(0.40, 0.04, -0.06))

    # Heavy: she rises off both feet, folds the legs under her and drops one heel through the guard like a needle.
    rise_load = P(Z, hips=(0, -0.03, -0.30), spine=(-14, 0, -6), chest=(-10, 0, -6), head=(20, 0, 32), foot_l=(0.09, 0.20, 0.10), foot_r=(-0.12, -0.18, 0.13), hand_l=(0.24, -0.16, -0.40), hand_r=(-0.24, -0.20, -0.38))
    rise_up = P(Z, hips=(0, 0.12, 0.34), hips_rot=(14, 0, -10), spine=(4, 0, 0), chest=(8, 0, 0), neck=(-4, 0, 4), head=(-16, 0, 8), foot_l=(0.10, 0.10, 0.62), toe_l=-60, knee_l=(0.4, 1.0, 0.2),
                foot_r=(-0.08, 0.26, 0.96), toe_r=-20, knee_r=(-0.3, 1.0, 0.6), hand_l=(0.46, -0.04, 0.24), elbow_l=(0.3, -0.7, 0.6), wrist_l=(-30, 0, 0), hand_r=(-0.46, -0.04, 0.24), elbow_r=(-0.3, -0.7, 0.6), wrist_r=(-30, 0, 0))
    needle = P(Z, hips=(0, 0.24, 0.08), hips_rot=(18, 0, -8), spine=(-8, 0, 0), chest=(-6, 0, 0), head=(4, 0, 8), foot_l=(0.12, -0.02, 0.44), toe_l=-64, foot_r=(-0.04, 0.98, 0.78), toe_r=26, yaw_r=0, knee_r=(-0.2, 0.8, 0.6),
               hand_l=(0.44, -0.18, 0.30), elbow_l=(0.3, -0.6, 0.7), hand_r=(-0.44, -0.18, 0.30), elbow_r=(-0.3, -0.6, 0.7))
    alight = P(Z, hips=(0, 0.26, -0.30), hips_rot=(-8, 0, -14), spine=(-14, 0, 0), chest=(-8, 0, 0), head=(20, 0, 14), foot_l=(0.12, -0.16, 0.13), toe_l=-44, foot_r=(-0.08, 0.52, 0.085), toe_r=0, yaw_r=0,
               hand_l=(0.40, -0.06, -0.02), elbow_l=(0.5, -0.7, 0.3), hand_r=(-0.36, 0.06, -0.12), elbow_r=(-0.6, -0.7, 0.1))

    # Special: wrists cross over the heart, then both wings open in one beat.
    shut = P(Z, hips=(0, -0.04, -0.20), hips_rot=(0, 0, 0), spine=(-14, 0, 0), chest=(-14, 0, 0), neck=(-4, 0, 0), head=(-6, 0, 0), foot_l=(0.08, 0.10, 0.11), foot_r=(-0.08, -0.10, 0.12), yaw_l=0, yaw_r=0,
             hand_l=(-0.22, 0.20, -0.08), elbow_l=(0.6, 0.4, -0.6), hand_r=(0.22, 0.24, -0.10), elbow_r=(-0.6, 0.4, -0.6))
    beat = P(shut, hips=(0, 0.20, 0.02), hips_rot=(6, 0, 0), spine=(8, 0, 0), chest=(12, 0, 0), neck=(0, 0, 0), head=(-8, 0, 0), foot_l=(0.09, 0.34, 0.13), toe_l=-36, foot_r=(-0.09, -0.20, 0.20), toe_r=-54,
             hand_l=(0.50, 0.16, 0.14), elbow_l=(0.3, -0.8, 0.3), wrist_l=(30, 0, 0), hand_r=(-0.50, 0.16, 0.14), elbow_r=(-0.3, -0.8, 0.3), wrist_r=(30, 0, 0))
    beat_b = P(beat, hips=(0, 0.22, 0.00), hand_l=(0.48, 0.06, 0.24), hand_r=(-0.48, 0.06, 0.24))

    # Awakening: she sinks with her face covered, then floats up onto her toes, chin first.
    veil = P(shut, hips=(0, 0, -0.38), spine=(-20, 0, 0), head=(-14, 0, 0), foot_l=(0.12, 0.16, 0.10), foot_r=(-0.12, -0.18, 0.14), hand_l=(-0.10, 0.22, 0.20), hand_r=(0.10, 0.22, 0.20))
    lift = P(beat, hips=(0, 0.02, 0.06), spine=(10, 0, 0), chest=(14, 0, 0), head=(-26, 0, 0), foot_l=(0.05, 0.06, 0.16), toe_l=-60, foot_r=(-0.05, -0.04, 0.16), toe_r=-60, hand_l=(0.40, -0.12, -0.26), hand_r=(-0.40, -0.12, -0.26))

    # Hit: she is spun by it rather than stopped, and catches the turn on one toe.
    spun = P(Z, hips=(0.02, -0.16, -0.12), hips_rot=(8, 0, -58), spine=(12, 0, -16), chest=(10, 6, -20), neck=(6, 0, -8), head=(12, 0, -20), foot_l=(0.10, 0.18, 0.22), toe_l=-10, foot_r=(-0.10, -0.38, 0.09), toe_r=-10,
             hand_l=(0.36, 0.30, -0.02), elbow_l=(0.7, -0.6, 0.0), hand_r=(-0.40, 0.10, 0.04), elbow_r=(-0.5, -0.8, 0.2))
    caught = P(Z, hips=(-0.02, -0.22, -0.26), hips_rot=(-4, 0, -40), spine=(-10, 0, -8), head=(14, 0, 34), foot_l=(0.14, 0.16, 0.10), foot_r=(-0.14, -0.46, 0.13), hand_l=(0.28, 0.20, -0.30))

    # Walk: a tightrope. Each foot is set in front of the other, toes first.
    step_l = P(Z, hips=(0.01, 0.02, -0.08), hips_rot=(0, 0, -8), spine=(2, 0, -2), chest=(4, 0, -4), head=(2, 0, 10), foot_l=(0.02, 0.36, 0.10), toe_l=-18, yaw_l=0, foot_r=(-0.02, -0.34, 0.16), toe_r=-50, yaw_r=10, knee_r=(-0.1, 1.0, 0.0),
               hand_l=(0.20, -0.08, -0.42), hand_r=(-0.20, 0.18, -0.40))
    pass_l = P(step_l, hips=(0.02, 0.02, -0.04), foot_l=(0.02, 0.02, 0.10), foot_r=(-0.05, 0.00, 0.24), toe_r=-34, hand_l=(0.22, 0.04, -0.42), hand_r=(-0.22, 0.06, -0.42))
    step_r = P(step_l, hips=(-0.01, 0.02, -0.08), hips_rot=(0, 0, 8), chest=(4, 0, 4), head=(2, 0, -8), foot_l=(0.02, -0.34, 0.16), toe_l=-50, knee_l=(0.1, 1.0, 0.0), foot_r=(-0.02, 0.36, 0.10), toe_r=-18, yaw_r=0,
               hand_l=(0.20, 0.18, -0.40), hand_r=(-0.20, -0.08, -0.42))
    pass_r = P(step_r, hips=(-0.02, 0.02, -0.04), foot_l=(0.05, 0.00, 0.24), toe_l=-34, foot_r=(-0.02, 0.02, 0.10), hand_l=(0.22, 0.06, -0.42), hand_r=(-0.22, 0.04, -0.42))

    # Run: tall, long strides, the arms left behind her like wings folded back.
    run_l = P(hips=(0.01, 0.06, -0.08), hips_rot=(-12, 0, -8), spine=(-8, 0, -2), chest=(-2, 0, -4), neck=(4, 0, 4), head=(12, 0, 6), foot_l=(0.05, 0.62, 0.24), toe_l=6, knee_l=(0.1, 1.0, 0.4), foot_r=(-0.05, -0.60, 0.46), toe_r=-74, knee_r=(-0.1, 1.0, -0.2),
              hand_l=(0.28, -0.34, -0.24), elbow_l=(0.6, -0.4, 0.7), wrist_l=(-20, 0, 0), hand_r=(-0.24, -0.24, -0.32), elbow_r=(-0.6, -0.4, 0.7), wrist_r=(-20, 0, 0))
    run_pl = P(run_l, hips=(0.02, 0.06, -0.14), foot_l=(0.05, 0.00, 0.09), toe_l=-8, foot_r=(-0.05, 0.14, 0.48), toe_r=-30, hand_l=(0.30, -0.30, -0.20), hand_r=(-0.30, -0.30, -0.20))
    run_r = P(run_l, hips=(-0.01, 0.06, -0.08), hips_rot=(-12, 0, 8), chest=(-2, 0, 4), head=(12, 0, -4), foot_l=(0.05, -0.60, 0.46), toe_l=-74, knee_l=(0.1, 1.0, -0.2), foot_r=(-0.05, 0.62, 0.24), toe_r=6, knee_r=(-0.1, 1.0, 0.4),
              hand_l=(0.24, -0.24, -0.32), hand_r=(-0.28, -0.34, -0.24))
    run_pr = P(run_r, hips=(-0.02, 0.06, -0.14), foot_l=(0.05, 0.14, 0.48), toe_l=-30, foot_r=(-0.05, 0.00, 0.09), toe_r=-8, hand_l=(0.30, -0.30, -0.20), hand_r=(-0.30, -0.30, -0.20))

    # Dash: one long glide on the front toe, arms swept, the back leg drawn out behind.
    glide_in = P(Z, hips=(0, -0.05, -0.24), spine=(-12, 0, -6), head=(14, 0, 30))
    glide = P(Z, hips=(0, 0.26, -0.12), hips_rot=(-26, 0, -6), spine=(-10, 0, 0), chest=(2, 0, 0), neck=(10, 0, 2), head=(22, 0, 4), foot_l=(0.05, 0.40, 0.16), toe_l=-30, yaw_l=0, knee_l=(0.2, 1.0, 0.2), foot_r=(-0.05, -0.66, 0.40), toe_r=-84, yaw_r=6, knee_r=(-0.1, 1.0, -0.4),
              hand_l=(0.36, -0.32, 0.08), elbow_l=(0.4, -0.5, 0.7), hand_r=(-0.36, -0.32, 0.08), elbow_r=(-0.4, -0.5, 0.7))

    # Intro: she settles out of the air, one toe at a time, and lets the wings fall shut.
    hover = P(lift, hips=(0, 0, 0.50), foot_l=(0.05, 0.04, 0.66), foot_r=(-0.05, -0.12, 0.80), head=(16, 0, 0), hand_l=(0.48, -0.06, 0.18), hand_r=(-0.48, -0.06, 0.18))
    touch = P(hover, hips=(0, 0, 0.02), foot_l=(0.05, 0.06, 0.16), foot_r=(-0.06, -0.16, 0.30), toe_r=-60, head=(18, 0, 0), hand_l=(0.42, -0.02, 0.00), hand_r=(-0.42, -0.02, 0.00))
    settle = P(shut, hips=(0, 0, -0.10), spine=(-6, 0, 0), chest=(-4, 0, 0), head=(20, 0, 0), hand_l=(0.10, 0.18, -0.42), hand_r=(-0.10, 0.18, -0.42), elbow_l=(0.7, -0.6, 0.0), elbow_r=(-0.7, -0.6, 0.0))

    # Win: her back to the loser, one hand lifted as if something had landed on it.
    away = P(Z, hips=(0, 0, -0.05), hips_rot=(0, 0, 110), spine=(2, 0, 8), chest=(2, 0, 6), neck=(0, 0, -6), head=(6, 0, -20), foot_l=(0.06, 0.10, 0.09), toe_l=-6, yaw_l=100, foot_r=(-0.06, -0.08, 0.12), toe_r=-26, yaw_r=120, hand_l=(0.14, 0.02, -0.46), hand_r=(-0.14, 0.04, -0.46))
    perch = P(away, hand_l=(0.10, 0.34, 0.08), elbow_l=(0.6, -0.2, -0.8), wrist_l=(-40, 0, 0), head=(10, 0, -6), chest=(4, 0, 6))
    over = P(perch, head=(0, 0, -64), neck=(0, 0, -20), hand_l=(0.12, 0.33, 0.12))

    strike = lambda load, hit, out: [(0, load), (2, hit), (4, hit), (6, out), (10, Z)]
    rival = lambda load, hit, out: [(0, Z), (3, load), (5, hit), (7, hit), (10, out), (14, Z)]
    return {
        "fist_idle": [(0, Z), (6, z_a), (12, Z), (18, z_b), (24, Z)],
        "idle": [(0, Z), (6, z_a), (12, Z), (18, z_b), (24, Z)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, step_l), (6, pass_l), (12, step_r), (18, pass_r), (24, step_l)],
        "run_stride": [(0, run_l), (4, run_pl), (8, run_r), (12, run_pr), (16, run_l)],
        "dash_lunge": [(0, glide_in), (2, glide), (7, glide), (9, Z)],
        "jab_l": strike(flick_load, flick_hit, flick_out),
        "cross_r": strike(back_load, back_hit, back_out),
        "light_3": [(0, turn_load), (4, turn_load), (6, turn_hit), (8, turn_hit), (10, turn_out), (13, glide_in), (16, Z)],
        "hook_heavy": [(0, rise_load), (2, rise_load), (4, rise_up), (6, needle), (8, alight), (12, alight), (16, Z)],
        "cleave_arc": [(0, Z), (3, shut), (5, shut), (7, beat), (11, beat_b), (15, Z)],
        "awaken_roar": [(0, Z), (4, veil), (6, veil), (8, lift), (13, lift), (16, Z)],
        "hit_recoil": [(0, spun), (2, spun), (6, caught), (9, Z)],
        "slash_side": rival(flick_load, flick_hit, flick_out),
        "slash_up": rival(back_load, back_hit, back_out),
        "slash_down": [(0, Z), (3, rise_up), (5, needle), (7, alight), (10, alight), (14, Z)],
        "intro": [(0, hover), (8, touch), (12, touch), (18, settle), (28, settle), (38, Z)],
        "win_pose": [(0, Z), (8, away), (16, away), (24, perch), (32, over), (48, over)],
    }
