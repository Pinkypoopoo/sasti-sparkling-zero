"""Block M2: Varkhen's own key poses. Original work, hand-keyed here for this game (no mocap, no traced or copied animation).

Read by tools/roster/build_moves.py. The idea: a gate that walks. He stands tall and square, one forearm out in front below his chin, the other
fist loaded at the hip, chest out, chin down. He never leans back and never gives ground: every blow is a short step INTO the
other man (forearm, body straight, shoulder) and the finisher is the flat of his boot.
Space and CONTACT: see moves_zevrik.py (torso Z+ = left shoulder forward: a right-hand blow turns Z-).
"""

CONTACT = {"jab_l": 2, "cross_r": 2, "light_3": 6, "hook_heavy": 6, "slash_side": 5, "slash_up": 5, "slash_down": 5, "cleave_arc": 7}


def clips(P, mirror):
    V = P(hips=(0, -0.02, -0.16), hips_rot=(-6, 0, 20), spine=(-7, 0, 5), chest=(-5, 5, 9), neck=(2, 0, -8), head=(6, -4, -24),
          foot_l=(0.31, 0.40, 0.085), foot_r=(-0.42, -0.36, 0.085), knee_l=(0.45, 1.0, 0.1), knee_r=(-0.9, 0.8, 0.0), toe_r=0, yaw_l=-4, yaw_r=50,
          hand_l=(0.14, 0.40, -0.12), elbow_l=(1.0, 0.0, -0.5), wrist_l=(0, 0, 0),
          hand_r=(-0.27, -0.10, -0.33), elbow_r=(-0.9, -0.8, 0.2), wrist_r=(0, 0, 0))

    # Idle: one slow breath through the whole armour. Only the chest and the fists move.
    v_in = P(V, hips=(0, -0.01, -0.145), chest=(-1, 5, 9), hand_l=(0.15, 0.40, -0.09), hand_r=(-0.29, -0.11, -0.31), head=(4, -4, -24))
    v_out = P(V, hips=(0, -0.01, -0.18), spine=(-9, 0, 5), chest=(-8, 5, 9), hand_l=(0.14, 0.41, -0.15), hand_r=(-0.26, -0.08, -0.35), head=(8, -4, -24))

    # Guard: both forearms shut like two leaves of a door.
    guard = P(V, hips=(0, 0.03, -0.13), hips_rot=(0, 0, 0), spine=(-6, 0, 0), chest=(-4, 0, 0), neck=(0, 0, 0), head=(2, 0, 0), foot_l=(0.24, 0.20, 0.085), foot_r=(-0.26, -0.20, 0.085),
              hand_l=(-0.13, 0.28, 0.12), elbow_l=(0.3, 0.3, -1.0), hand_r=(0.13, 0.28, 0.12), elbow_r=(-0.3, 0.3, -1.0))
    guard_a = P(guard, hips=(0, 0.05, -0.15), spine=(-8, 0, 0))
    guard_b = P(guard, hips=(0, 0.02, -0.12), spine=(-4, 0, 0))

    # Light 1: the door slams. The upright forearm goes out with a stamp, elbow under the fist.
    door_load = P(V, hips=(0, -0.05, -0.10), chest=(6, 0, -6), spine=(3, 0, -4), head=(-8, 0, 2), hand_l=(-0.20, 0.14, 0.04), elbow_l=(0.6, 0.0, -0.9))
    door_hit = P(V, hips=(0, 0.18, -0.13), hips_rot=(-4, 0, 24), spine=(-6, 0, 12), chest=(-2, 0, 18), neck=(0, 0, -14), head=(-2, 0, -36),
                 foot_l=(0.20, 0.50, 0.085), foot_r=(-0.24, -0.26, 0.10), toe_r=-22, hand_l=(-0.04, 0.58, 0.10), elbow_l=(0.6, 0.1, -0.9), hand_r=(0.00, -0.14, -0.34))
    door_push = P(door_hit, hips=(0, 0.21, -0.14), hand_l=(0.02, 0.50, 0.00))

    # Light 2: a straight from the hip to the breastbone, the whole back leg behind it.
    ram_load = P(V, hips=(-0.02, -0.02, -0.14), hips_rot=(0, 0, 34), spine=(2, 0, 14), chest=(4, 0, 18), neck=(-2, 0, -16), head=(-6, 0, -46), hand_r=(0.00, -0.18, -0.30))
    ram_hit = P(V, hips=(0.02, 0.22, -0.17), hips_rot=(-6, 0, -26), spine=(-8, 0, -14), chest=(-4, 0, -20), neck=(2, 0, 18), head=(0, 0, 40),
                foot_l=(0.20, 0.50, 0.085), foot_r=(-0.18, -0.30, 0.14), toe_r=-44, yaw_r=20,
                hand_r=(0.08, 0.61, 0.00), elbow_r=(-0.9, 0.0, -0.3), hand_l=(-0.08, 0.10, 0.02), elbow_l=(0.8, -0.3, -0.7))
    ram_push = P(ram_hit, hips=(0.02, 0.26, -0.18), hand_r=(0.12, 0.60, 0.03))

    # Light 3: he drops behind the pauldron and walks through the man: shoulder first, forearm across it.
    bull_load = P(V, hips=(0, -0.10, -0.24), hips_rot=(-6, 0, 46), spine=(-10, 0, 14), chest=(-8, 0, 12), neck=(4, 0, -18), head=(8, 0, -48),
                  foot_l=(0.16, 0.24, 0.085), foot_r=(-0.26, -0.40, 0.10), toe_r=-20, hand_l=(-0.26, 0.10, -0.14), elbow_l=(0.6, 0.8, -0.2), hand_r=(-0.10, -0.20, -0.34))
    bull_hit = P(bull_load, hips=(0, 0.40, -0.18), hips_rot=(-14, 0, 58), spine=(-16, 0, 14), chest=(-8, 0, 8), neck=(8, 0, -22), head=(18, 0, -54),
                 foot_l=(0.12, 0.72, 0.085), foot_r=(-0.16, -0.20, 0.20), toe_r=-60, hand_l=(-0.16, 0.34, 0.02), elbow_l=(0.5, 1.0, 0.1), hand_r=(-0.16, -0.36, -0.22))
    bull_thru = P(bull_hit, hips=(0, 0.50, -0.14), chest=(-2, 0, 20), hand_l=(0.10, 0.34, 0.08))

    # Heavy: the knee comes up to the belt, then the flat of the boot breaks the door down.
    boot_load = P(V, hips=(0.03, -0.02, -0.06), hips_rot=(4, 0, -6), spine=(4, 0, 0), chest=(6, 0, -4), head=(-10, 0, 8), foot_l=(0.14, 0.10, 0.085), foot_r=(-0.12, 0.16, 0.50), knee_r=(-0.1, 1.0, 0.8), toe_r=10, yaw_r=4,
                  hand_l=(0.10, 0.20, -0.16), elbow_l=(0.9, -0.3, -0.4), hand_r=(-0.12, 0.06, -0.34))
    boot_up = P(boot_load, hips=(0.03, -0.04, -0.02), hips_rot=(8, 0, -4), foot_r=(-0.10, 0.34, 0.86), knee_r=(-0.1, 0.8, 1.0), toe_r=24, hand_l=(0.20, 0.10, -0.20), hand_r=(-0.20, -0.08, -0.30))
    boot_hit = P(V, hips=(0.10, 0.10, -0.09), hips_rot=(16, 16, -10), spine=(8, 10, -4), chest=(4, 10, -6), neck=(-8, -10, 0), head=(-14, -14, 10), foot_l=(0.20, 0.02, 0.085), toe_l=0, yaw_l=34, knee_l=(0.8, 0.8, 0.0),
                 foot_r=(-0.10, 0.98, 0.96), knee_r=(-0.4, 0.4, 1.0), toe_r=78, yaw_r=2, hand_l=(0.40, -0.10, -0.02), elbow_l=(0.6, -0.8, -0.5), hand_r=(-0.42, -0.16, -0.12), elbow_r=(-0.6, -0.8, -0.4))
    boot_down = P(V, hips=(0, 0.36, -0.20), hips_rot=(-8, 0, -22), spine=(-8, 0, -8), chest=(-4, 0, -8), head=(4, 0, 34), foot_l=(0.18, -0.14, 0.12), toe_l=-30, yaw_l=-10, foot_r=(-0.16, 0.70, 0.085), toe_r=0, yaw_r=4,
                  hand_l=(0.10, 0.08, -0.26), hand_r=(-0.02, 0.20, -0.20), elbow_r=(-0.8, -0.4, -0.4))

    # Special: he crosses both arms over the breastplate, then tears them down and apart; the heat goes forward.
    bank = P(V, hips=(0, -0.04, -0.20), hips_rot=(-4, 0, 0), spine=(-10, 0, 0), chest=(-10, 0, 0), neck=(4, 0, 0), head=(14, 0, 0), foot_l=(0.30, 0.10, 0.085), foot_r=(-0.30, -0.10, 0.085), yaw_l=16, yaw_r=16,
             hand_l=(-0.30, 0.20, 0.12), elbow_l=(0.4, 0.7, -0.7), hand_r=(0.30, 0.22, 0.06), elbow_r=(-0.4, 0.7, -0.7))
    blaze = P(bank, hips=(0, 0.14, -0.26), hips_rot=(-10, 0, 0), spine=(-4, 0, 0), chest=(6, 0, 0), neck=(-2, 0, 0), head=(-4, 0, 0), foot_l=(0.40, 0.40, 0.085), foot_r=(-0.42, -0.34, 0.10), knee_l=(0.6, 1.0, 0.0), knee_r=(-0.8, 0.9, 0.0), toe_r=-20,
              hand_l=(0.40, 0.30, 0.06), elbow_l=(0.6, -0.3, -0.8), hand_r=(-0.40, 0.30, 0.06), elbow_r=(-0.6, -0.3, -0.8))
    blaze_over = P(blaze, hips=(0, 0.17, -0.27), chest=(9, 0, 0), hand_l=(0.44, 0.24, 0.10), hand_r=(-0.44, 0.24, 0.10))

    # Awakening: fists together at the belt, then the blades and the chest go up.
    stoke = P(bank, hips=(0, 0, -0.22), spine=(-16, 0, 0), head=(20, 0, 0), hand_l=(-0.12, 0.20, -0.38), elbow_l=(1.0, 0.0, 0.0), hand_r=(0.12, 0.20, -0.38), elbow_r=(-1.0, 0.0, 0.0))
    roar = P(bank, hips=(0, 0.02, -0.05), hips_rot=(4, 0, 0), spine=(10, 0, 0), chest=(16, 0, 0), neck=(4, 0, 0), head=(8, 0, 0), hand_l=(0.28, 0.06, -0.20), elbow_l=(0.8, -0.4, -0.6), hand_r=(-0.28, 0.06, -0.20), elbow_r=(-0.8, -0.4, -0.6))

    # Hit: the armour takes it. His head turns, one boot slides half a step, the forearm stays up.
    snap = P(V, hips=(0.01, -0.10, -0.10), hips_rot=(4, 0, -4), spine=(8, 0, -10), chest=(8, 4, -14), neck=(4, 0, -12), head=(2, 6, -34), foot_r=(-0.25, -0.34, 0.085), hand_l=(-0.02, 0.24, 0.02), hand_r=(-0.12, 0.06, -0.38))
    brace = P(V, hips=(0, -0.06, -0.16), spine=(-6, 0, 6), chest=(-4, 0, 12), head=(4, 0, -24), foot_r=(-0.25, -0.38, 0.085), hand_l=(-0.13, 0.29, 0.10))

    # Walk: a march. The boot is lifted and put down flat, the fists hang and barely swing.
    march_l = P(V, hips=(0.02, 0.01, -0.06), hips_rot=(0, 0, 6), spine=(2, 0, 2), chest=(4, 0, 0), neck=(-4, 0, -2), head=(-6, 0, -6), foot_l=(0.13, 0.34, 0.085), toe_l=10, foot_r=(-0.14, -0.32, 0.12), toe_r=-24, yaw_r=10, knee_r=(-0.2, 1.0, 0.0),
                hand_l=(0.04, 0.06, -0.44), elbow_l=(0.8, -0.7, 0.0), hand_r=(-0.04, 0.14, -0.40), elbow_r=(-0.8, -0.7, 0.0))
    march_pass_l = P(march_l, hips=(0.04, 0.01, -0.03), foot_l=(0.12, 0.00, 0.085), toe_l=0, foot_r=(-0.12, 0.08, 0.34), toe_r=0, knee_r=(-0.1, 1.0, 0.5))
    march_r = P(march_l, hips=(-0.02, 0.01, -0.06), hips_rot=(0, 0, -6), head=(-6, 0, 2), foot_l=(0.14, -0.32, 0.12), toe_l=-24, yaw_l=-10, knee_l=(0.2, 1.0, 0.0), foot_r=(-0.13, 0.34, 0.085), toe_r=10,
                hand_l=(0.04, 0.14, -0.40), hand_r=(-0.04, 0.04, -0.44))
    march_pass_r = P(march_r, hips=(-0.04, 0.01, -0.03), foot_l=(0.12, 0.08, 0.34), toe_l=0, knee_l=(0.1, 1.0, 0.5), foot_r=(-0.12, 0.00, 0.085), toe_r=0)

    # Run: a charge behind the pauldron. The top half is locked, only the legs drive.
    charge_l = P(V, hips=(0, 0.08, -0.12), hips_rot=(-10, 0, 34), spine=(-12, 0, 10), chest=(-6, 0, 8), neck=(4, 0, -18), head=(12, 0, -34), foot_l=(0.10, 0.48, 0.12), toe_l=10, foot_r=(-0.12, -0.44, 0.34), toe_r=-56, yaw_l=0, yaw_r=6, knee_l=(0.1, 1.0, 0.3), knee_r=(-0.1, 1.0, 0.0),
                 hand_l=(-0.20, 0.22, 0.02), elbow_l=(0.4, 0.9, -0.2), hand_r=(-0.10, -0.16, -0.36), elbow_r=(-0.6, -0.9, 0.2))
    charge_pass_l = P(charge_l, hips=(0.01, 0.08, -0.17), foot_l=(0.10, -0.04, 0.085), toe_l=0, foot_r=(-0.10, 0.18, 0.46), toe_r=-20, knee_r=(-0.1, 1.0, 0.6), hand_r=(-0.10, -0.08, -0.38))
    charge_r = P(charge_l, foot_l=(0.10, -0.44, 0.34), toe_l=-56, knee_l=(0.1, 1.0, 0.0), foot_r=(-0.12, 0.48, 0.12), toe_r=10, knee_r=(-0.1, 1.0, 0.3), hand_r=(-0.06, 0.00, -0.38))
    charge_pass_r = P(charge_r, hips=(-0.01, 0.08, -0.17), foot_l=(0.10, 0.18, 0.46), toe_l=-20, knee_l=(0.1, 1.0, 0.6), foot_r=(-0.10, -0.04, 0.085), toe_r=0)

    # Dash: one long stamp, the shoulder already there.
    lunge_load = P(bull_load, hips=(0, -0.06, -0.20))
    lunge = P(bull_hit, hips=(0, 0.26, -0.20), foot_l=(0.12, 0.62, 0.14), toe_l=16, foot_r=(-0.14, -0.52, 0.30), toe_r=-74)

    # Intro: he walks in out of the smoke, plants the second boot, closes the gate.
    walk_in = P(march_l, hips=(0.02, -0.40, -0.06), foot_l=(0.13, -0.06, 0.085), foot_r=(-0.14, -0.72, 0.12))
    walk_mid = P(march_pass_l, hips=(0.03, -0.18, -0.03), foot_l=(0.12, -0.12, 0.085), foot_r=(-0.12, -0.08, 0.36))
    plant = P(V, hips=(0, 0.00, -0.18), hips_rot=(0, 0, -6), spine=(-8, 0, -4), chest=(-4, 0, -4), head=(10, 0, 10), foot_l=(0.22, -0.06, 0.085), foot_r=(-0.22, 0.24, 0.085), yaw_r=12, hand_l=(0.10, 0.04, -0.44), elbow_l=(0.8, -0.7, 0.0), hand_r=(-0.10, 0.10, -0.42))
    tower = P(plant, hips=(0, 0.02, -0.03), spine=(6, 0, -2), chest=(12, 0, -2), head=(-12, 0, 6))

    # Win: he turns his back, folds his arms and looks over the pauldron. Nothing else to see here.
    turn = P(V, hips=(0, 0, -0.04), hips_rot=(0, 0, -60), spine=(4, 0, -10), chest=(6, 0, -8), neck=(-2, 0, 10), head=(-4, 0, 24), foot_l=(0.20, 0.10, 0.085), foot_r=(-0.20, -0.08, 0.085), yaw_l=70, yaw_r=-40,
             hand_l=(0.02, 0.12, -0.42), elbow_l=(0.8, -0.7, 0.0), hand_r=(-0.02, 0.12, -0.42))
    fold = P(turn, hips=(0, 0, -0.02), hips_rot=(0, 0, -76), chest=(12, 0, -8), head=(-8, 0, 46), hand_l=(-0.24, 0.22, -0.18), elbow_l=(0.8, 0.3, -0.5), hand_r=(0.24, 0.26, -0.22), elbow_r=(-0.8, 0.3, -0.5))
    stare = P(fold, head=(-12, 0, 62), neck=(-4, 0, 18), chest=(15, 0, -8))

    rival = lambda load, hit, out: [(0, V), (3, load), (5, hit), (7, hit), (10, out), (14, V)]
    return {
        "fist_idle": [(0, V), (8, v_in), (12, v_in), (20, v_out), (24, V)],
        "idle": [(0, V), (8, v_in), (12, v_in), (20, v_out), (24, V)],
        "guard_sway": [(0, guard), (3, guard_a), (6, guard), (9, guard_b), (12, guard)],
        "walk_prowl": [(0, march_l), (6, march_pass_l), (12, march_r), (18, march_pass_r), (24, march_l)],
        "run_stride": [(0, charge_l), (4, charge_pass_l), (8, charge_r), (12, charge_pass_r), (16, charge_l)],
        "dash_lunge": [(0, lunge_load), (2, lunge), (7, lunge), (9, V)],
        "jab_l": [(0, door_load), (2, door_hit), (4, door_hit), (6, door_push), (10, V)],
        "cross_r": [(0, ram_load), (2, ram_hit), (4, ram_hit), (6, ram_push), (10, V)],
        "light_3": [(0, bull_load), (4, bull_load), (6, bull_hit), (8, bull_hit), (11, bull_thru), (16, V)],
        "hook_heavy": [(0, boot_load), (3, boot_up), (6, boot_hit), (8, boot_hit), (11, boot_down), (13, boot_down), (16, V)],
        "cleave_arc": [(0, V), (3, bank), (5, bank), (7, blaze), (11, blaze_over), (15, V)],
        "awaken_roar": [(0, V), (4, stoke), (6, stoke), (8, roar), (13, roar), (16, V)],
        "hit_recoil": [(0, snap), (2, snap), (5, brace), (9, V)],
        "slash_side": rival(door_load, door_hit, door_push),
        "slash_up": rival(ram_load, ram_hit, ram_push),
        "slash_down": [(0, V), (3, boot_up), (5, boot_hit), (7, boot_hit), (10, boot_down), (14, V)],
        "intro": [(0, walk_in), (8, walk_mid), (13, plant), (19, plant), (26, tower), (32, tower), (38, V)],
        "win_pose": [(0, V), (10, turn), (18, fold), (28, fold), (34, stare), (48, stare)],
    }
