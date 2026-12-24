"""Neris's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

The idea: a drowned saint carried by water. The feet stay together under the dress, so she drifts instead of stepping; the hands are
an offering, palms up, held low and apart. Her blows are gestures of a rite: a blessing, a baptism, a lifting up. The head hangs a
little to one side and never follows the hands.
Read by tools/roster/build_moves.py. Space (tools/build_demo_fighter.py): +Y forward, +Z up, L = +X; torso in degrees (X- leans
forward, Z+ = left shoulder forward), hands relative to their shoulder, feet absolute. Frames are 24 per second.
CONTACT = the frame the blow lands, the same as the shared clip it stands in for.
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5}


def clips(P, mirror):
    Z = P(hips=(0, 0, -0.06), hips_rot=(0, 0, -8), spine=(2, 0, 0), chest=(4, 0, 0), neck=(-4, 4, 2), head=(-6, 10, 6),
          foot_l=(0.07, 0.10, 0.10), toe_l=-10, foot_r=(-0.08, -0.08, 0.11), toe_r=-16, knee_l=(0.1, 1.0, 0.0), knee_r=(-0.2, 1.0, 0.0), yaw_l=-8, yaw_r=16,
          hand_l=(0.22, 0.30, -0.24), elbow_l=(0.8, -0.6, -0.2), wrist_l=(-30, 0, 60), hand_r=(-0.22, 0.30, -0.24), elbow_r=(-0.8, -0.6, -0.2), wrist_r=(-30, 0, -60))

    # Idle: she bobs like something under the surface.
    up = P(Z, hips=(0.01, 0.01, -0.03), hand_l=(0.24, 0.30, -0.18), hand_r=(-0.20, 0.31, -0.20), head=(-8, 12, 8))
    down = P(Z, hips=(-0.01, -0.01, -0.09), hand_l=(0.20, 0.30, -0.30), hand_r=(-0.24, 0.28, -0.27), head=(-4, 8, 4))

    # Guard: hands folded in prayer in front of the mask.
    guard = P(Z, hips=(0, -0.05, -0.12), spine=(-6, 0, 0), chest=(-8, 0, 0), head=(-10, 0, 4), hand_l=(-0.16, 0.24, 0.10), elbow_l=(0.7, 0.2, -0.8), wrist_l=(0, 0, 0), hand_r=(0.16, 0.24, 0.10), elbow_r=(-0.7, 0.2, -0.8), wrist_r=(0, 0, 0))
    guard_a = P(guard, hips=(0.01, -0.05, -0.13), head=(-12, 4, 4))
    guard_b = P(guard, hips=(-0.01, -0.05, -0.13), head=(-12, -4, 4))

    # Light 1: the blessing. The left hand goes out flat and slow-looking, and is suddenly there.
    bless_load = P(Z, hips=(0, -0.04, -0.08), chest=(4, 0, -12), hand_l=(0.10, 0.12, -0.10), wrist_l=(0, 0, 0))
    bless_hit = P(Z, hips=(0, 0.20, -0.08), hips_rot=(-6, 0, 2), chest=(2, 0, 16), head=(-2, 10, -8), foot_l=(0.07, 0.38, 0.085), toe_l=0, foot_r=(-0.07, -0.18, 0.15), toe_r=-50, hand_l=(-0.04, 0.55, 0.08), elbow_l=(0.7, -0.3, -0.6), wrist_l=(-50, 0, 0), hand_r=(-0.26, 0.10, -0.34))
    bless_out = P(bless_hit, hips=(0, 0.14, -0.07), hand_l=(0.12, 0.42, -0.02), wrist_l=(-20, 0, 40))

    # Light 2: the lifting. The right hand comes up from the floor, palm to the sky, and the body rises with it.
    lift_load = P(Z, hips=(0, 0.04, -0.22), spine=(-10, 0, 0), chest=(-4, 0, 10), hand_r=(-0.10, 0.14, -0.48), elbow_r=(-0.8, -0.5, 0.0), wrist_r=(-60, 0, 0))
    lift_hit = P(Z, hips=(0, 0.24, 0.00), hips_rot=(4, 0, 10), spine=(6, 0, 0), chest=(10, 0, -16), head=(-10, 10, 10), foot_l=(0.07, 0.34, 0.13), toe_l=-30, foot_r=(-0.07, 0.10, 0.16), toe_r=-50, hand_r=(0.08, 0.50, 0.22), elbow_r=(-0.8, 0.0, -0.6), wrist_r=(-60, 0, 0), hand_l=(0.28, 0.10, -0.32))
    lift_out = P(lift_hit, hips=(0, 0.22, 0.02), hand_r=(0.02, 0.32, 0.44), head=(-14, 10, 10))

    # Light 3: the current. She turns once on the spot, both sleeves out, and the second hand is the one that hits.
    eddy = P(Z, hips=(0, 0.06, -0.10), hips_rot=(0, 0, 70), chest=(2, 0, 16), neck=(-4, 0, 0), head=(-4, 6, -20), foot_l=(0.05, 0.14, 0.11), yaw_l=70, foot_r=(-0.06, 0.02, 0.13), yaw_r=80, hand_l=(-0.30, 0.18, -0.08), elbow_l=(0.6, 0.6, -0.4), hand_r=(-0.36, -0.14, -0.10), elbow_r=(-0.4, -0.9, 0.0))
    eddy_hit = P(Z, hips=(0, 0.24, -0.12), hips_rot=(-4, 0, 20), spine=(0, 0, 4), chest=(2, 0, -30), head=(-2, 12, 20), foot_l=(0.08, 0.42, 0.085), toe_l=0, foot_r=(-0.10, -0.12, 0.13), toe_r=-36, hand_r=(0.10, 0.54, 0.02), elbow_r=(-0.9, -0.1, -0.3), wrist_r=(0, 0, 0), hand_l=(0.44, -0.16, 0.00), elbow_l=(0.4, -0.8, 0.0))
    eddy_out = P(eddy_hit, chest=(4, 0, -46), hand_r=(0.36, 0.34, 0.04), hand_l=(0.42, -0.26, 0.06), head=(-2, 12, 36))

    # Heavy: the baptism. Both hands take the head and press it under.
    take = P(Z, hips=(0, 0.02, -0.02), spine=(6, 0, 0), chest=(10, 0, 0), head=(-12, 0, 0), foot_l=(0.07, 0.14, 0.13), toe_l=-30, foot_r=(-0.07, -0.02, 0.14), toe_r=-36, hand_l=(0.10, 0.26, 0.44), elbow_l=(0.8, -0.2, -0.2), wrist_l=(0, 0, 0), hand_r=(-0.10, 0.26, 0.44), elbow_r=(-0.8, -0.2, -0.2), wrist_r=(0, 0, 0))
    over = P(take, hips=(0, 0.14, 0.05), hand_l=(0.04, 0.40, 0.42), hand_r=(-0.04, 0.40, 0.42))
    under = P(Z, hips=(0, 0.26, -0.30), hips_rot=(-16, 0, 0), spine=(-24, 0, 0), chest=(-14, 0, 0), neck=(0, 0, 0), head=(6, 0, 0), foot_l=(0.09, 0.46, 0.085), toe_l=0, foot_r=(-0.09, -0.22, 0.15), toe_r=-54, hand_l=(-0.06, 0.48, -0.14), elbow_l=(0.8, -0.2, 0.2), wrist_l=(-40, 0, 0), hand_r=(0.06, 0.48, -0.14), elbow_r=(-0.8, -0.2, 0.2), wrist_r=(-40, 0, 0))
    hold = P(under, hips=(0, 0.26, -0.46), spine=(-32, 0, 0), hand_l=(-0.06, 0.34, -0.40), hand_r=(0.06, 0.34, -0.40), head=(10, 8, 0))

    # Special: hands apart like parting water, then brought together ahead of her.
    part = P(Z, hips=(0, -0.04, -0.10), chest=(8, 0, 0), head=(-6, 0, 0), hand_l=(0.50, 0.04, -0.04), elbow_l=(0.3, -0.9, 0.0), wrist_l=(0, 0, 0), hand_r=(-0.50, 0.04, -0.04), elbow_r=(-0.3, -0.9, 0.0), wrist_r=(0, 0, 0))
    close = P(part, hips=(0, 0.20, -0.10), hips_rot=(-8, 0, 0), chest=(-4, 0, 0), foot_l=(0.07, 0.36, 0.085), foot_r=(-0.07, -0.16, 0.15), toe_r=-48, hand_l=(-0.14, 0.52, 0.06), elbow_l=(0.8, -0.2, -0.3), hand_r=(0.14, 0.52, 0.06), elbow_r=(-0.8, -0.2, -0.3))
    close_b = P(close, hips=(0, 0.24, -0.11), hand_l=(-0.10, 0.54, 0.16), hand_r=(0.10, 0.54, 0.16))
    # Awakening: on her knees, then drawn up by the chest until only the toes touch.
    kneel = P(guard, hips=(0, -0.04, -0.58), hips_rot=(-6, 0, 0), spine=(-16, 0, 0), head=(-20, 0, 0), foot_l=(0.10, 0.10, 0.10), foot_r=(-0.10, -0.38, 0.14), toe_r=-60)
    drawn = P(Z, hips=(0, 0.04, 0.10), hips_rot=(12, 0, 0), spine=(14, 0, 0), chest=(22, 0, 0), neck=(14, 0, 0), head=(18, 0, 0), foot_l=(0.05, 0.02, 0.22), toe_l=-66, foot_r=(-0.05, -0.04, 0.21), toe_r=-66, hand_l=(0.34, -0.18, -0.34), hand_r=(-0.34, -0.18, -0.34))

    # Hit: it passes through her: the chest gives, the arms and head arrive later.
    give = P(Z, hips=(0, -0.18, -0.10), hips_rot=(-8, 0, 0), spine=(-14, 0, 0), chest=(-16, 0, 0), neck=(-8, 0, 0), head=(-20, 0, 0), foot_l=(0.08, 0.10, 0.12), foot_r=(-0.09, -0.32, 0.09), toe_r=0, hand_l=(0.10, 0.54, 0.02), elbow_l=(0.7, -0.4, -0.4), hand_r=(-0.10, 0.54, 0.02), elbow_r=(-0.7, -0.4, -0.4))
    follow = P(Z, hips=(0, -0.22, -0.16), spine=(12, 0, 0), chest=(12, 0, 0), neck=(8, 0, 0), head=(16, 14, 6), foot_l=(0.08, 0.02, 0.10), foot_r=(-0.09, -0.36, 0.10), hand_l=(0.28, 0.06, -0.34), hand_r=(-0.28, 0.06, -0.34))

    # Walk: a procession. Tiny steps, no rise, the hands hold a bowl that is not there.
    wk_l = P(Z, hips=(0, 0.02, -0.06), hips_rot=(0, 0, 0), foot_l=(0.05, 0.18, 0.09), toe_l=4, yaw_l=0, foot_r=(-0.05, -0.16, 0.11), toe_r=-24, yaw_r=4, hand_l=(-0.04, 0.32, -0.16), elbow_l=(0.8, -0.4, -0.4), hand_r=(0.04, 0.32, -0.16), elbow_r=(-0.8, -0.4, -0.4))
    wp_l = P(wk_l, hips=(0.004, 0.02, -0.05), foot_l=(0.05, 0.02, 0.09), toe_l=0, foot_r=(-0.05, 0.02, 0.13), toe_r=-14, head=(-6, 6, 4))
    wk_r = P(wk_l, foot_l=(0.05, -0.16, 0.11), toe_l=-24, foot_r=(-0.05, 0.18, 0.09), toe_r=4)
    wp_r = P(wk_r, hips=(-0.004, 0.02, -0.05), foot_l=(0.05, 0.02, 0.13), toe_l=-14, foot_r=(-0.05, 0.02, 0.09), toe_r=0, head=(-6, 12, 8))

    # Run: pulled forward by the chest; the feet only touch down now and then.
    rn_l = P(hips=(0, 0.06, -0.02), hips_rot=(-20, 0, -4), spine=(-2, 0, 0), chest=(12, 0, 0), neck=(4, 0, 0), head=(10, 8, 2), foot_l=(0.05, 0.36, 0.16), toe_l=-10, knee_l=(0.1, 1.0, 0.2), foot_r=(-0.05, -0.48, 0.30), toe_r=-78, knee_r=(-0.1, 1.0, -0.4),
             hand_l=(0.30, -0.26, -0.32), elbow_l=(0.7, -0.6, 0.2), wrist_l=(-20, 0, 30), hand_r=(-0.32, -0.20, -0.32), elbow_r=(-0.7, -0.6, 0.2), wrist_r=(-20, 0, -30))
    rp_l = P(rn_l, hips=(0, 0.06, -0.05), foot_l=(0.05, -0.04, 0.10), toe_l=-24, foot_r=(-0.05, 0.04, 0.26), toe_r=-50, hand_l=(0.34, -0.22, -0.28), hand_r=(-0.34, -0.22, -0.28))
    rn_r = P(rn_l, hips_rot=(-20, 0, 4), foot_l=(0.05, -0.48, 0.30), toe_l=-78, knee_l=(0.1, 1.0, -0.4), foot_r=(-0.05, 0.36, 0.16), toe_r=-10, knee_r=(-0.1, 1.0, 0.2), hand_l=(0.32, -0.20, -0.32), hand_r=(-0.30, -0.26, -0.32))
    rp_r = P(rn_r, hips=(0, 0.06, -0.05), foot_l=(0.05, 0.04, 0.26), toe_l=-50, foot_r=(-0.05, -0.04, 0.10), toe_r=-24, hand_l=(0.34, -0.22, -0.28), hand_r=(-0.34, -0.22, -0.28))
    sink = P(Z, hips=(0, -0.04, -0.18), chest=(-6, 0, 0))
    carried = P(rn_l, hips=(0, 0.24, 0.04), hips_rot=(-38, 0, 0), chest=(16, 0, 0), head=(24, 6, 0), foot_l=(0.04, -0.44, 0.34), toe_l=-84, knee_l=(0.1, 1.0, -0.6), foot_r=(-0.04, -0.56, 0.40), toe_r=-86, hand_l=(0.24, -0.40, -0.18), hand_r=(-0.24, -0.40, -0.18))

    # Intro: she rises out of the floor, arms crossed on her breast, and opens them last.
    deep = P(Z, hips=(0, 0, -0.60), spine=(0, 0, 0), chest=(0, 0, 0), head=(-14, 0, 0), foot_l=(0.10, 0.12, 0.085), foot_r=(-0.10, -0.34, 0.14), toe_r=-60, hand_l=(-0.24, 0.16, -0.04), elbow_l=(0.7, 0.3, -0.6), wrist_l=(0, 0, 0), hand_r=(0.24, 0.18, -0.06), elbow_r=(-0.7, 0.3, -0.6), wrist_r=(0, 0, 0))
    risen = P(deep, hips=(0, 0, 0.02), foot_l=(0.05, 0.04, 0.14), toe_l=-46, foot_r=(-0.05, -0.04, 0.14), toe_r=-46)

    # Win: she closes the eyes that are not there with two fingers, and bows over it.
    near = P(Z, hips=(0, 0.02, -0.04), head=(-8, 0, 0), foot_l=(0.05, 0.03, 0.085), toe_l=0, foot_r=(-0.05, 0.0, 0.085), toe_r=0, hand_r=(0.06, 0.36, 0.04), elbow_r=(-0.8, -0.2, -0.6), wrist_r=(0, 0, 0), hand_l=(-0.10, 0.18, -0.20), elbow_l=(0.8, 0.0, -0.3))
    closed = P(near, spine=(-8, 0, 0), chest=(-6, 0, 0), hand_r=(0.06, 0.38, -0.08), head=(-16, 10, 0))
    mourn = P(guard, hips=(0, 0, -0.04), spine=(-12, 0, 0), head=(-24, 8, 0), foot_l=(0.05, 0.03, 0.085), toe_l=0, foot_r=(-0.05, 0.0, 0.085), toe_r=0)

    strike = lambda load, hit, out: [(0, load), (2, hit), (4, hit), (6, out), (10, Z)]
    rival = lambda load, hit, out: [(0, Z), (3, load), (5, hit), (7, hit), (10, out), (14, Z)]
    return {
        "fist_idle": [(0, Z), (6, up), (12, Z), (18, down), (24, Z)],
        "idle": [(0, Z), (6, up), (12, Z), (18, down), (24, Z)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, wk_l), (6, wp_l), (12, wk_r), (18, wp_r), (24, wk_l)],
        "run_stride": [(0, rn_l), (4, rp_l), (8, rn_r), (12, rp_r), (16, rn_l)],
        "dash_lunge": [(0, sink), (2, carried), (7, carried), (9, Z)],
        "jab_l": strike(bless_load, bless_hit, bless_out),
        "cross_r": strike(lift_load, lift_hit, lift_out),
        "light_3": [(0, eddy), (4, eddy), (6, eddy_hit), (8, eddy_hit), (10, eddy_out), (16, Z)],
        "hook_heavy": [(0, take), (2, take), (4, over), (6, under), (9, hold), (12, hold), (16, Z)],
        "cleave_arc": [(0, Z), (3, part), (5, part), (7, close), (11, close_b), (15, Z)],
        "awaken_roar": [(0, Z), (4, kneel), (6, kneel), (8, drawn), (13, drawn), (16, Z)],
        "hit_recoil": [(0, give), (2, give), (6, follow), (9, Z)],
        "slash_side": rival(bless_load, bless_hit, bless_out),
        "slash_up": rival(lift_load, lift_hit, lift_out),
        "slash_down": [(0, Z), (3, over), (5, under), (8, hold), (10, hold), (14, Z)],
        "intro": [(0, deep), (8, deep), (20, risen), (28, risen), (38, Z)],
        "win_pose": [(0, Z), (10, near), (16, near), (24, closed), (34, mourn), (48, mourn)],
    }
