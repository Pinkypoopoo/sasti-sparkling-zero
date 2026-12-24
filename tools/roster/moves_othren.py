"""Othren's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

The idea: a tide. He never stops on a point; the weight pours back onto the rear leg, then forward onto the lead, and both hands move
together as if they held the edge of the water. Open palms, long pushes from the back heel, and everything he throws out he draws
in again. The wheel on his back keeps him upright: he turns, he does not bend.
Read by tools/roster/build_moves.py. Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans
forward, Z+ = left shoulder forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    Z = P(hips=(0, -0.10, -0.18), hips_rot=(0, 0, -30), spine=(0, 0, 0), chest=(0, 0, -4), neck=(0, 0, 10), head=(2, 0, 24),
          foot_l=(0.10, 0.32, 0.085), foot_r=(-0.18, -0.26, 0.085), knee_l=(0.2, 1.0, 0.0), knee_r=(-0.7, 1.0, 0.0), yaw_l=-4, yaw_r=60,
          hand_l=(0.00, 0.40, -0.12), elbow_l=(0.6, -0.3, -0.8), wrist_l=(-60, 0, 0), hand_r=(0.06, 0.24, -0.26), elbow_r=(-0.6, -0.4, -0.7), wrist_r=(-50, 0, 0))

    # Idle: the tide itself, one slow roll out and one back.
    ebb = P(Z, hips=(0, -0.16, -0.20), hand_l=(0.00, 0.30, -0.18), wrist_l=(-20, 0, 0), hand_r=(0.04, 0.16, -0.30), wrist_r=(-10, 0, 0))
    flood = P(Z, hips=(0, -0.02, -0.19), hand_l=(0.00, 0.46, -0.06), wrist_l=(-80, 0, 0), hand_r=(0.06, 0.32, -0.20), wrist_r=(-70, 0, 0))

    # Guard: two palms turning over each other in front of the chest.
    guard = P(Z, hips=(0, -0.16, -0.22), head=(4, 0, 26), hand_l=(-0.10, 0.34, 0.08), elbow_l=(0.6, -0.1, -0.8), hand_r=(0.12, 0.30, -0.12), elbow_r=(-0.7, -0.1, -0.7))
    guard_a = P(guard, hips=(0, -0.18, -0.23), hand_l=(-0.14, 0.34, 0.00), hand_r=(0.10, 0.33, -0.02))
    guard_b = P(guard, hand_l=(-0.04, 0.36, 0.10), hand_r=(0.14, 0.28, -0.16))

    # Light 1: a push from the rear heel, lead palm.
    push_load = P(Z, hips=(0, -0.20, -0.22), hips_rot=(0, 0, -44), hand_l=(0.02, 0.14, -0.06), wrist_l=(-70, 0, 0), hand_r=(0.02, 0.10, -0.24), head=(2, 0, 38))
    push_hit = P(Z, hips=(0, 0.20, -0.22), hips_rot=(-4, 0, -12), spine=(-4, 0, 6), chest=(-2, 0, 12), head=(4, 0, -4), foot_l=(0.10, 0.54, 0.085), foot_r=(-0.18, -0.30, 0.10), toe_r=-20, hand_l=(-0.02, 0.56, 0.02), elbow_l=(0.6, -0.2, -0.7), wrist_l=(-80, 0, 0), hand_r=(0.08, 0.22, -0.18))
    push_out = P(push_hit, hips=(0, 0.08, -0.21), hand_l=(0.04, 0.36, -0.10), wrist_l=(-20, 0, 0))

    # Light 2: the wave behind it, rear palm, rising from the hip.
    wave_load = P(Z, hips=(0, 0.00, -0.28), hips_rot=(0, 0, -8), chest=(0, 0, 12), head=(4, 0, -4), hand_r=(-0.06, -0.06, -0.36), elbow_r=(-0.5, -0.9, 0.0), wrist_r=(-40, 0, 0), hand_l=(-0.02, 0.38, -0.02))
    wave_hit = P(Z, hips=(0.02, 0.26, -0.20), hips_rot=(-4, 0, 22), spine=(-2, 0, -4), chest=(2, 0, -18), neck=(0, 0, 0), head=(4, 0, 2), foot_l=(0.11, 0.54, 0.085), foot_r=(-0.16, -0.22, 0.15), toe_r=-46, yaw_r=30, hand_r=(0.10, 0.56, 0.10), elbow_r=(-0.7, -0.2, -0.7), wrist_r=(-80, 0, 0), hand_l=(0.08, 0.12, -0.16), wrist_l=(-20, 0, 0))
    wave_out = P(wave_hit, hips=(0.01, 0.18, -0.20), hand_r=(0.12, 0.38, 0.22), wrist_r=(-10, 0, 0))

    # Light 3: a half turn, and the low sweep of the undertow taken up into a rising heel.
    ebb_turn = P(Z, hips=(0.02, 0.06, -0.36), hips_rot=(0, 0, 40), spine=(-4, 0, 10), chest=(-4, 0, 10), head=(4, 0, -44), foot_l=(0.08, 0.28, 0.085), yaw_l=40, foot_r=(-0.24, -0.16, 0.10), hand_l=(-0.12, 0.30, -0.10), hand_r=(0.08, 0.26, -0.18))
    breaker = P(ebb_turn, hips=(0.02, 0.14, -0.06), hips_rot=(20, -20, 60), spine=(6, -8, 6), head=(-4, 6, -50), foot_l=(0.06, 0.16, 0.085), yaw_l=74, foot_r=(-0.04, 0.94, 1.08), knee_r=(-0.5, 0.6, 0.8), toe_r=36, yaw_r=50, hand_l=(0.30, 0.10, 0.06), elbow_l=(0.6, -0.6, -0.4), hand_r=(-0.34, -0.10, -0.10), elbow_r=(-0.6, -0.7, -0.2))
    breaker_out = P(breaker, hips=(0.01, 0.16, -0.16), hips_rot=(4, -8, 10), foot_r=(0.06, 0.66, 0.40), head=(2, 0, -6))

    # Heavy: he gathers the whole sea to one hip, then both palms at once.
    gather = P(Z, hips=(-0.04, -0.24, -0.36), hips_rot=(0, 0, -54), spine=(-6, 0, -8), chest=(-4, 0, -12), head=(6, 0, 62), foot_l=(0.12, 0.34, 0.085), hand_l=(-0.30, 0.06, -0.26), elbow_l=(0.6, 0.5, -0.4), wrist_l=(-50, 0, 0), hand_r=(-0.08, -0.14, -0.28), elbow_r=(-0.7, -0.8, 0.0), wrist_r=(-50, 0, 0))
    swell = P(gather, hips=(0, -0.02, -0.40), hips_rot=(0, 0, -20), chest=(-6, 0, 0), head=(8, 0, 20), hand_l=(-0.10, 0.22, -0.30), hand_r=(0.08, 0.14, -0.32), foot_l=(0.12, 0.52, 0.16), toe_l=16)
    surge = P(Z, hips=(0, 0.36, -0.28), hips_rot=(-10, 0, 0), spine=(-6, 0, 0), chest=(-4, 0, 0), neck=(2, 0, 0), head=(12, 0, 0), foot_l=(0.13, 0.72, 0.085), foot_r=(-0.17, -0.32, 0.14), toe_r=-44, yaw_r=20, hand_l=(-0.08, 0.54, 0.02), elbow_l=(0.7, -0.2, -0.7), wrist_l=(-80, 0, 0), hand_r=(0.08, 0.54, 0.02), elbow_r=(-0.7, -0.2, -0.7), wrist_r=(-80, 0, 0))
    surge_on = P(surge, hips=(0, 0.42, -0.32), hand_l=(-0.02, 0.56, -0.04), hand_r=(0.02, 0.56, -0.04))

    # Special: arms sweep up a full circle from the floor and the wall of water goes with them.
    scoop = P(Z, hips=(0, -0.06, -0.48), hips_rot=(-8, 0, 0), spine=(-12, 0, 0), head=(14, 0, 0), foot_l=(0.24, 0.16, 0.085), foot_r=(-0.24, -0.14, 0.085), yaw_l=-20, yaw_r=20, hand_l=(0.10, 0.24, -0.46), elbow_l=(0.8, -0.4, 0.0), hand_r=(-0.10, 0.24, -0.46), elbow_r=(-0.8, -0.4, 0.0))
    wall = P(scoop, hips=(0, 0.14, -0.10), hips_rot=(4, 0, 0), spine=(6, 0, 0), chest=(8, 0, 0), head=(-2, 0, 0), foot_l=(0.20, 0.40, 0.085), foot_r=(-0.20, -0.22, 0.12), toe_r=-34, hand_l=(0.16, 0.38, 0.38), elbow_l=(0.7, -0.4, -0.5), hand_r=(-0.16, 0.38, 0.38), elbow_r=(-0.7, -0.4, -0.5))
    wall_b = P(wall, hand_l=(0.34, 0.22, 0.36), hand_r=(-0.34, 0.22, 0.36))
    # Awakening: palms pressed together, then turned out to both sides; the wheel does the rest.
    pray = P(Z, hips=(0, 0, -0.20), hips_rot=(0, 0, 0), chest=(-4, 0, 0), head=(-14, 0, 0), foot_l=(0.14, 0.06, 0.085), foot_r=(-0.14, -0.06, 0.085), yaw_l=-10, yaw_r=10, hand_l=(-0.17, 0.24, 0.00), elbow_l=(0.8, 0.0, -0.6), wrist_l=(-60, 0, 0), hand_r=(0.17, 0.24, 0.00), elbow_r=(-0.8, 0.0, -0.6), wrist_r=(-60, 0, 0))
    open_ = P(pray, hips=(0, 0, -0.06), spine=(4, 0, 0), chest=(8, 0, 0), head=(8, 0, 0), hand_l=(0.48, 0.12, 0.00), elbow_l=(0.2, -0.6, -0.6), hand_r=(-0.48, 0.12, 0.00), elbow_r=(-0.2, -0.6, -0.6))

    # Hit: he lets it push him, a step and a half, arms afloat, and settles where the wave leaves him.
    pushed = P(Z, hips=(0, -0.26, -0.14), hips_rot=(8, 0, -34), spine=(10, 0, 4), chest=(8, 4, 6), neck=(6, 0, 4), head=(14, 0, 22), foot_l=(0.12, 0.14, 0.14), toe_l=14, foot_r=(-0.18, -0.52, 0.085), hand_l=(0.10, 0.48, 0.06), wrist_l=(20, 0, 0), hand_r=(-0.12, 0.42, 0.00), wrist_r=(20, 0, 0))
    settle = P(Z, hips=(0, -0.28, -0.34), foot_l=(0.12, 0.16, 0.085), foot_r=(-0.20, -0.54, 0.085), hand_l=(0.04, 0.28, -0.26), hand_r=(0.00, 0.16, -0.32))

    # Walk: unhurried, heel to toe, the hands joined behind the sash.
    wk_l = P(Z, hips=(0.01, 0, -0.08), hips_rot=(0, 0, -6), chest=(2, 0, 2), head=(2, 0, 4), foot_l=(0.09, 0.34, 0.085), toe_l=16, foot_r=(-0.09, -0.32, 0.12), toe_r=-36, yaw_r=8, knee_r=(-0.1, 1.0, 0.0), hand_l=(-0.10, -0.16, -0.36), elbow_l=(0.8, -0.6, 0.0), wrist_l=(0, 0, 0), hand_r=(0.10, -0.16, -0.36), elbow_r=(-0.8, -0.6, 0.0), wrist_r=(0, 0, 0))
    wp_l = P(wk_l, hips=(0.02, 0, -0.04), foot_l=(0.09, 0.0, 0.085), toe_l=0, foot_r=(-0.09, 0.02, 0.20), toe_r=-18)
    wk_r = P(wk_l, hips=(-0.01, 0, -0.08), hips_rot=(0, 0, 6), chest=(2, 0, -2), head=(2, 0, -4), foot_l=(0.09, -0.32, 0.12), toe_l=-36, knee_l=(0.1, 1.0, 0.0), foot_r=(-0.09, 0.34, 0.085), toe_r=16, yaw_r=4)
    wp_r = P(wk_r, hips=(-0.02, 0, -0.04), foot_l=(0.09, 0.02, 0.20), toe_l=-18, foot_r=(-0.09, 0.0, 0.085), toe_r=0)

    # Run: upright under the wheel, long even strides, the arms swing low and open like oars.
    rn_l = P(hips=(0.01, 0.04, -0.14), hips_rot=(-14, 0, -8), spine=(-4, 0, 0), chest=(0, 0, -6), neck=(4, 0, 2), head=(12, 0, 6), foot_l=(0.09, 0.56, 0.20), toe_l=14, knee_l=(0.1, 1.0, 0.4), foot_r=(-0.09, -0.58, 0.42), toe_r=-70, knee_r=(-0.1, 1.0, -0.2),
             hand_l=(0.20, -0.26, -0.28), elbow_l=(0.7, -0.6, 0.2), wrist_l=(-30, 0, 0), hand_r=(-0.10, 0.38, -0.22), elbow_r=(-0.7, -0.4, -0.5), wrist_r=(-40, 0, 0))
    rp_l = P(rn_l, hips=(0.02, 0.04, -0.20), foot_l=(0.09, 0.0, 0.085), toe_l=-4, foot_r=(-0.09, 0.12, 0.42), toe_r=-28, hand_l=(0.22, 0.02, -0.38), hand_r=(-0.22, 0.10, -0.38))
    rn_r = P(rn_l, hips=(-0.01, 0.04, -0.14), hips_rot=(-14, 0, 8), chest=(0, 0, 6), head=(12, 0, -4), foot_l=(0.09, -0.58, 0.42), toe_l=-70, knee_l=(0.1, 1.0, -0.2), foot_r=(-0.09, 0.56, 0.20), toe_r=14, knee_r=(-0.1, 1.0, 0.4), hand_l=(0.10, 0.38, -0.22), elbow_l=(0.7, -0.4, -0.5), hand_r=(-0.20, -0.26, -0.28), elbow_r=(-0.7, -0.6, 0.2))
    rp_r = P(rn_r, hips=(-0.02, 0.04, -0.20), foot_l=(0.09, 0.12, 0.42), toe_l=-28, foot_r=(-0.09, 0.0, 0.085), toe_r=-4, hand_l=(0.22, 0.10, -0.38), hand_r=(-0.22, 0.02, -0.38))
    ride_in = P(Z, hips=(0, -0.16, -0.32))
    ride = P(Z, hips=(0, 0.28, -0.32), hips_rot=(-20, 0, -40), spine=(-4, 0, -6), head=(18, 0, 42), foot_l=(0.10, 0.60, 0.10), toe_l=6, foot_r=(-0.14, -0.62, 0.12), toe_r=-30, yaw_r=70, hand_l=(0.02, 0.50, -0.10), hand_r=(-0.30, -0.30, -0.06), elbow_r=(-0.5, -0.7, 0.3), wrist_r=(0, 0, 0))

    # Intro: sitting on his heels under the wheel; he pours himself up into the stance.
    sit = P(pray, hips=(0, -0.10, -0.66), foot_l=(0.12, -0.10, 0.14), toe_l=-60, foot_r=(-0.12, -0.14, 0.14), toe_r=-60, head=(-18, 0, 0))
    pour = P(scoop, hips=(0, -0.06, -0.40), head=(20, 0, 10), foot_l=(0.12, 0.28, 0.085), foot_r=(-0.18, -0.24, 0.085), yaw_l=-4, yaw_r=50)

    # Win: he bows, one fist in one palm, and turns so that the wheel is the last thing you see.
    bow = P(pray, hips=(0, -0.04, -0.06), hips_rot=(-26, 0, 0), spine=(-16, 0, 0), chest=(-6, 0, 0), head=(-10, 0, 0), foot_l=(0.07, 0.02, 0.085), foot_r=(-0.07, 0.0, 0.085), yaw_l=6, yaw_r=6)
    upright = P(bow, hips=(0, 0, -0.03), hips_rot=(0, 0, 0), spine=(2, 0, 0), chest=(2, 0, 0), head=(4, 0, 0))
    leave = P(wk_l, hips=(0, 0, -0.03), hips_rot=(0, 0, 140), foot_l=(0.05, 0.06, 0.085), yaw_l=130, foot_r=(-0.05, -0.06, 0.085), yaw_r=140, toe_l=0, toe_r=0, head=(4, 0, -20))

    strike = lambda load, hit, out: [(0, load), (2, hit), (4, hit), (6, out), (10, Z)]
    rival = lambda load, hit, out: [(0, Z), (3, load), (5, hit), (7, hit), (10, out), (14, Z)]
    return {
        "fist_idle": [(0, Z), (6, flood), (12, Z), (18, ebb), (24, Z)],
        "idle": [(0, Z), (6, flood), (12, Z), (18, ebb), (24, Z)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, wk_l), (6, wp_l), (12, wk_r), (18, wp_r), (24, wk_l)],
        "run_stride": [(0, rn_l), (4, rp_l), (8, rn_r), (12, rp_r), (16, rn_l)],
        "dash_lunge": [(0, ride_in), (2, ride), (7, ride), (9, Z)],
        "jab_l": strike(push_load, push_hit, push_out),
        "cross_r": strike(wave_load, wave_hit, wave_out),
        "light_3": [(0, ebb_turn), (4, ebb_turn), (6, breaker), (8, breaker), (10, breaker_out), (13, ride_in), (16, Z)],
        "hook_heavy": [(0, gather), (3, gather), (5, swell), (6, surge), (9, surge_on), (12, surge_on), (16, Z)],
        "cleave_arc": [(0, Z), (3, scoop), (5, scoop), (7, wall), (11, wall_b), (15, Z)],
        "awaken_roar": [(0, Z), (4, pray), (6, pray), (8, open_), (13, open_), (16, Z)],
        "hit_recoil": [(0, pushed), (2, pushed), (6, settle), (9, Z)],
        "slash_side": rival(push_load, push_hit, push_out),
        "slash_up": rival(wave_load, wave_hit, wave_out),
        "slash_down": [(0, Z), (3, gather), (5, surge), (8, surge_on), (10, surge_on), (14, Z)],
        "intro": [(0, sit), (12, sit), (20, pour), (26, pour), (32, flood), (38, Z)],
        "win_pose": [(0, Z), (8, bow), (18, bow), (26, upright), (36, leave), (48, leave)],
    }
