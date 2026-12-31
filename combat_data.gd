class_name CombatData
extends Node

const SAVE_PATH: String = "user://dev_profile.json"
# Version of the profile layout (story_state keeps its own number). A file with
# no version is 1.
const PROFILE_SCHEMA_VERSION: int = 18
# {version: {tuning key: [old default, new default]}}. A saved value moves only
# while it still equals the OLD default, so a deliberate tweak survives.
const DEFAULT_MIGRATIONS: Dictionary = {
	2: {"vertex_shadow_bias": [0.0, 1.0]},
	3: {"use_demo_fighter": [true, false]},
	# 6 (A1/D): the anime look. Only values still equal to the old default move; anything the user changed stays.
	6: {"fighter_model": [0.0, 1.0], "npr_rim_width": [0.22, 0.3], "npr_rim_strength": [0.9, 1.4], "outline_dist_scale": [0.0, 1.0],
		"npr_outline_px": [2.0, 1.4], "npr_outline_min_px": [1.0, 0.75], "npr_outline_max_px": [4.0, 3.0]},
	# 7 (C1 stage 3): attacks step at the same 12 fps as motion; the smear crescent lasts 2-3 frames.
	7: {"anime_hit_fps": [20.0, 12.0], "a4_smear_life": [0.09, 0.04]},
	# 8 (C1 stage 4): no round hit puffs at all (angular shards and ink slashes carry the hit).
	8: {"fx_puff_scale": [0.35, 0.0]},
	# 9 (anime look, 2026-12-22): the model's own colours, tinted shadows instead of near-black slabs, no radial fold wedges,
	# no extra core shadow, a quieter hair ring and hair rim (they broke the low-poly hair into white shards).
	9: {"ref_saturation": [0.35, 1.0], "ref_shadow_flat": [0.8, 0.0], "ref_fold_strength": [0.8, 0.0], "a5_core_shadow": [0.5, 0.0],
		"npr_hair_ring_strength": [0.8, 0.45], "vrm_hair_rim": [1.8, 1.0]},
	# 10 (2026-12-22, user: "migrate my profile to 12"): poses step at 12 fps like the attacks (C1 stage 3); a saved 24 was the old default.
	10: {"anime_step_fps": [24.0, 12.0]},
	# 11: seen on the Redmi: locked on up close, the fighter's legs ran out of the picture. The pivot comes all the way down with him.
	11: {"cam_ground_follow": [0.75, 1.0]},
	# 13 (F1): longer freezes on contact; the input-buffer slider moves onto the 240 ms that were in force while it did nothing.
	13: {"hitstop_light_f": [4.0, 6.0], "hitstop_heavy_f": [8.0, 12.0], "hitstop_parry_f": [10.0, 15.0], "buffer_window_ms": [130.0, 240.0]},
	# 14 (F1): the light inner edge of Ink v2 is a shell of its own inside the black line: thinner, steadier, in a wider line.
	14: {"ic2_rim_px": [2.2, 1.8], "ic2_rim_break": [0.5, 0.25], "ic2_line_px": [3.4, 4.2]},
	# 15 (F1): the 0.55 render scale now belongs to Gothic Eclipse alone (LOW tier) and is on.
	15: {"low_scale_055": [false, true]},
	# 16 (look rounds): Ink v2 keeps steel, cloth and hair apart, its light edge lies on the lit side only; the camera stands lower
	# and further to the side, so fighter and rival are both seen; Varkhen keeps his blades on LOW.
	16: {"ic2_mute": [0.62, 0.42], "ic2_detail": [0.02, 0.0], "ic2_cloth_min": [0.04, 0.012], "ic2_rim_px": [1.8, 3.0], "cam_shoulder_x": [0.45, 1.0],
		"cam_tpp_height": [1.25, 1.05], "fighter_back_blades_low": [false, true], "punch_burst_size": [1.1, 2.4]},
	# 17 (feel first): the lens opens less on a dash, so it can be read; the star of a hit no longer covers the fist that lands;
	# the view is the one the player chose, nothing switches it in a fight.
	17: {"cam_view_lock": [0.0, 1.0], "cam_dash_fov": [78.0, 62.0], "punch_burst_size": [2.4, 1.4]},
	# 18 (day order): the fighter fills 55 to 65 % of the height; the short dash is the usual one.
	18: {"cam_fight_dist": [3.5, 2.7], "cam_fight_top": [0.8, 0.84], "cam_fight_low": [0.92, 0.94], "dash_preset": [1.0, 0.0]},
	5: {"cam_fpp_enter_radius": [4.0, 3.5], "cam_fpp_exit_radius": [5.5, 6.5], "cam_fpp_min_hold": [0.8, 2.0]},
}

# =============================================================================
#  COMBAT FEEL TUNING
#  One place for every feel number. Dev Studio tab 8 builds its sliders by
#  reflecting over these three dictionaries: add a line here and a live slider
#  appears, saves to disk and loads again. No UI code, no new @export.
#  Read at runtime with tuning_get() / tuning_bool().
# =============================================================================
const TUNING_SPEC: Dictionary = {
	# key: [min, max, step, label]
	"enemy_damage":        [5.0,  300.0, 1.0,  "Enemy Hit Damage"],
	"player_damage_mult":  [0.1,  5.0,   0.05, "Your Damage x"],
	"posture_damage_mult": [0.1,  5.0,   0.05, "Posture Damage x"],
	"hitstop_scale":       [0.0,  3.0,   0.05, "Hitstop Length x"],
	"shake_scale":         [0.0,  3.0,   0.05, "Camera Shake x"],
	"parry_window":        [0.05, 1.0,   0.01, "Parry Window (s)"],
	"super_parry_window":  [0.02, 0.5,   0.01, "Super-Parry Window (s)"],
	"combo_grace":         [0.3,  5.0,   0.1,  "Combo Grace (s)"],
	"ko_slowmo_scale":     [0.05, 1.0,   0.05, "KO Slow-Mo Speed"],
	"ko_slowmo_time":      [0.0,  2.0,   0.05, "KO Slow-Mo (s)"],
	"hurt_vignette":       [0.0,  1.0,   0.05, "Hurt Vignette"],
	"dmg_number_size":     [0.5,  2.0, 0.1,  "Damage Number Size"],
	"quality_tier":        [0.0,  3.0, 1.0,  "Quality Tier (0 LOW-3 ULTRA)"],
	"render_scale":        [0.5,  1.0, 0.01, "Render Scale"],
	"sdf_face_softness":   [0.01, 0.25, 0.01, "SDF Face Softness"],
	"vertex_shadow_bias":  [0.0,  2.0, 0.05, "Vertex Shadow Bias"],
	"outline_dist_scale":  [0.0,  1.0, 0.05, "Outline Distance Falloff"],
	# V5 parkour + water floor
	"wall_run_speed":      [14.0, 48.0, 1.0,  "Wall Run Speed"],
	# Block 2C: free roam feel. Run speed scales the active profile (16 = 1x).
	"move_run_speed":      [8.0,  32.0, 0.5,  "Run Speed (Map Roam)"],
	"move_near_share":     [0.3,  1.0,  0.05, "Run Speed Near The Rival (share)"],
	"move_near_m":         [4.0,  40.0, 1.0,  "Run Speed: Near Means Within (m)"],
	"hit_step_light_m":    [0.0,  4.0,  0.1,  "Blows: step in, light (m)"],
	"hit_step_swipe_m":    [0.0,  4.0,  0.1,  "Blows: step in, swipe (m)"],
	"hit_step_heavy_m":    [0.0,  5.0,  0.1,  "Blows: step in, heavy (m)"],
	"hit_back_m":          [0.0,  1.0,  0.05, "Blows: step back when too near (m)"],
	"hit_slack_m":         [0.0,  1.0,  0.02, "Blows: still lands when short by (m)"],
	"hit_turn_deg":        [0.0,  120.0, 5.0, "Blows: turn to a rival within (deg), no lock-on"],
	"hit_arm_m":           [0.0,  0.8,  0.05, "Blows: the arm finds the body within (m)"],
	"hit_react":           [0.0,  2.0,  0.05, "Blows: how far the rival bends"],
	"face_bend":           [0.0,  2.0,  0.05, "New hits: how far cheek and jaw bend"],
	"face_whip":           [0.0,  2.0,  0.05, "New hits: how far the head is thrown round"],
	"face_arm_m":          [0.0,  1.0,  0.05, "New hits: the fist finds the face within (m)"],
	"feint_out_px":        [8.0,  80.0, 2.0,  "Feint: finger out by (px), the fake starts"],
	"feint_back_px":       [8.0,  80.0, 2.0,  "Feint: finger back by (px), the body turns"],
	"feint_fake_f":        [2.0,  12.0, 1.0,  "Feint: the fake is seen at least (frames)"],
	"feint_spin_f":        [8.0,  30.0, 1.0,  "Feint: turn until the elbow lands (frames)"],
	"feint_fooled_s":      [0.1,  1.5,  0.05, "Feint: a fooled rival covers the wrong side (s)"],
	"feint_jab_f":         [4.0,  20.0, 1.0,  "Feint: a rival who saw it jabs within (frames)"],
	"parry_touch_f":       [0.0,  20.0, 1.0,  "Parry and answer: the picture stands when the hand meets the wrist (frames)"],
	"parry_answer_f":      [6.0,  30.0, 1.0,  "Parry and answer: from there to the fist on the jaw (frames)"],
	"rival_kick_every":    [0.0,  12.0, 1.0,  "Kicks: every so many blows of the rival is a kick (0 = never)"],
	"rival_kick_damage":   [0.5,  2.5,  0.05, "Kicks: damage, times a punch"],
	"stop_light_f":        [0.0,  16.0, 1.0,  "New hits: the picture stands, light (frames)"],
	"stop_heavy_f":        [0.0,  24.0, 1.0,  "New hits: the picture stands, heavy (frames)"],
	"stop_parry_f":        [0.0,  24.0, 1.0,  "New hits: the picture stands, parry without a counter (frames)"],
	"stop_tremble_cm":     [0.0,  8.0,  0.5,  "New hits: the struck body trembles in the stop (cm)"],
	"fx_sparkle":          [0.0,  1.5,  0.05, "HIT EFFECTS: rings, stars, sparks, cuts, words (0 = none)"],
	"grab_reach_m":        [0.8,  3.0,  0.1,  "GRAB: how near he must be when the hands close (m)"],
	"grab_step_m":         [0.0,  4.0,  0.1,  "GRAB: the step he takes into it (m)"],
	"grab_reach_f":        [5.0,  24.0, 1.0,  "GRAB: from the gesture to the hands (frames)"],
	"grab_rest_s":         [0.05, 0.6,  0.05, "GRAB: the finger rests this long on the pad before it goes up (s)"],
	"grab_pull_px":        [24.0, 160.0, 8.0, "GRAB: how far the finger pulls for a throw (px)"],
	"grab_catch_f":        [0.0,  12.0, 1.0,  "GRAB: finger still down so long after a parry = the hand keeps the wrist (frames)"],
	"grab_hold_s":         [0.3,  3.0,  0.1,  "GRAB: he bursts loose after (s)"],
	"grab_damage":         [0.2,  3.0,  0.1,  "GRAB: damage of knees and throws"],
	"grab_throw_ms":       [6.0,  30.0, 1.0,  "GRAB: how fast he flies to a side (m/s)"],
	"grab_slip":           [0.0,  0.5,  0.02, "GRAB: how often he slips away, per threat tier"],
	"grab_cooldown_s":     [0.0,  3.0,  0.1,  "GRAB: before the next reach (s)"],
	"rival_grab":          [0.0,  1.0,  0.02, "GRAB: how often the rival reaches for you (three times as often behind a guard)"],
	"rival_grab_every_s":  [1.0,  30.0, 1.0,  "GRAB: seconds between two of his"],
	"rival_grab_warn_s":   [0.2,  1.2,  0.02, "GRAB: how long he shows it (s)"],
	"rival_grab_damage":   [0.0,  4.0,  0.1,  "GRAB: damage of his throw, in blows"],
	"grab_escape_s":       [0.1,  1.5,  0.05, "GRAB: time to get out of his hands (s)"],
	"motion_fps":          [12.0, 60.0, 6.0,  "MOTION: poses a second (60 = flowing, 24 and less = drawings as before)"],
	"sign_flick_dp":       [10.0, 60.0, 1.0,  "HAND SIGNS: length of a flick (dp)"],
	"sign_pair_s":         [0.1,  0.8,  0.05, "HAND SIGNS: both hands within (s)"],
	"sign_gap_s":          [0.1,  0.6,  0.05, "HAND SIGNS: shortest time between two signs (s)"],
	"sign_wait_s":         [1.0,  10.0, 0.5,  "HAND SIGNS: his hands sink after (s) without a sign"],
	"sign_damage":         [0.2,  3.0,  0.05, "HAND SIGNS: all damage"],
	"sign_mana_burst":     [0.0,  60.0, 1.0,  "INK BURST: mana"],
	"sign_burst_m":        [2.0,  10.0, 0.5,  "INK BURST: how far it pushes (m)"],
	"sign_mana_fang":      [0.0,  60.0, 1.0,  "INK FANG: mana"],
	"sign_fang_m":         [4.0,  40.0, 1.0,  "INK FANG: reach (m)"],
	"sign_fang_s":         [0.1,  1.0,  0.02, "INK FANG: the floor warns him so long (s)"],
	"sign_mana_edge":      [0.0,  80.0, 1.0,  "BLACK EDGE: mana"],
	"sign_edge_s":         [3.0,  40.0, 1.0,  "BLACK EDGE: how long it burns (s)"],
	"sign_edge_mult":      [1.0,  2.5,  0.05, "BLACK EDGE: his own blows hurt x"],
	"sign_mana_toll":      [0.0,  90.0, 1.0,  "TOLLKEEPER: mana"],
	"sign_call_s":         [0.3,  3.0,  0.1,  "TOLLKEEPER: he stands still so long after the last sign (s)"],
	"sign_call_push":      [0.0,  25.0, 1.0,  "TOLLKEEPER: the call throws back who is near (m/s)"],
	"sign_toll_s":         [3.0,  30.0, 1.0,  "TOLLKEEPER: how long it stays (s)"],
	"sign_toll_rest_s":    [0.0,  90.0, 1.0,  "TOLLKEEPER: rest before the next call (s)"],
	"sign_toll_dmg":       [10.0, 250.0, 5.0, "TOLLKEEPER: damage of a hand"],
	"sign_toll_warn_s":    [0.3,  2.0,  0.05, "TOLLKEEPER: its bell warns so long (s)"],
	"sign_toll_gap_s":     [0.2,  4.0,  0.1,  "TOLLKEEPER: between two blows (s)"],
	"sign_toll_stay_s":    [0.1,  2.0,  0.05, "TOLLKEEPER: the hand stays in the floor (s)"],
	"sign_toll_wide_m":    [0.5,  4.0,  0.05, "TOLLKEEPER: how wide a hand hits (m)"],
	"sign_toll_speed":     [0.0,  12.0, 0.5,  "TOLLKEEPER: how fast it drags itself (m/s)"],
	"big_hold_s":          [0.0,  0.5,  0.05, "MOTION: held drawings after a heavy hit or a parry (seconds)"],
	"trick_gap_s":         [0.0,  40.0, 1.0,  "Big tricks: pause between two (s)"],
	"trick_rest_s":        [0.0,  90.0, 1.0,  "Big tricks: rest of the same one (s)"],
	"trick_quiet_s":       [0.0,  90.0, 1.0,  "Big tricks: a plain heavy gets one after (s) without any"],
	"trick_comeback":      [0.0,  1.0,  0.05, "Big tricks: comeback under this much health"],
	"trick_ink":           [0.0,  6.0,  0.25, "Trick, black and white drawing: rest x (0 = never)"],
	"trick_one_bit":       [0.0,  6.0,  0.25, "Trick, silhouette: rest x (0 = never)"],
	"trick_grade":         [0.0,  6.0,  0.25, "Trick, colour of the world: rest x (0 = never)"],
	"trick_slash":         [0.0,  6.0,  0.25, "Trick, cut across the screen: rest x (0 = never)"],
	"trick_word":          [0.0,  6.0,  0.25, "Trick, drawn word: rest x (0 = never)"],
	"trick_shot":          [0.0,  6.0,  0.25, "Trick, camera shot: rest x (0 = never)"],
	"step_back_m":         [0.5,  5.0,  0.1,  "STEPS: one flick back, the step (m)"],
	"step_back_s":         [0.08, 0.5,  0.01, "STEPS: ... in (s)"],
	"step_gap_s":          [0.2,  1.0,  0.02, "STEPS: the next flick back counts on within (s): step, dash, leap"],
	"leap_back_ms":        [3.0,  16.0, 0.5,  "STEPS: the leap back, how fast (m/s)"],
	"leap_up_ms":          [4.0,  13.0, 0.5,  "STEPS: the leap back, how high (m/s up)"],
	"run_on_gap_m":        [1.5,  12.0, 0.1,  "STEPS: running on by himself he stops so far before the rival (m)"],
	"turn_s":              [0.1,  0.8,  0.02, "STEPS: turning round takes (s)"],
	"level_fake_f":        [3.0,  24.0, 1.0,  "FAKES UP/DOWN: the fake shows for (1/60 s)"],
	"level_blow_f":        [6.0,  30.0, 1.0,  "FAKES UP/DOWN: ... and the real blow lands after (1/60 s)"],
	"level_wait_s":        [0.04, 0.4,  0.02, "FAKES UP/DOWN: a finger that goes up or down shows as a fake after (s)"],
	"sweep_dmg":           [0.2,  2.0,  0.05, "FAKES UP/DOWN: damage of the low sweep (1 = a feint)"],
	"air_blows":           [2.0,  8.0,  1.0,  "AIR FIGHT: taps up there, the last one sends him down"],
	"air_wind_f":          [4.0,  20.0, 1.0,  "AIR FIGHT: a blow lands after (1/60 s)"],
	"air_end_f":           [6.0,  30.0, 1.0,  "AIR FIGHT: ... the last one after (1/60 s)"],
	"air_gap_f":           [0.0,  20.0, 1.0,  "AIR FIGHT: pause between two blows (1/60 s)"],
	"air_dmg":             [0.1,  2.0,  0.05, "AIR FIGHT: damage of a blow (1 = a swipe)"],
	"air_end_dmg":         [0.2,  3.0,  0.05, "AIR FIGHT: damage of the last one (1 = the third tap)"],
	"air_spike_ms":        [10.0, 45.0, 1.0,  "AIR FIGHT: into the floor with (m/s)"],
	"air_side_ms":         [8.0,  35.0, 1.0,  "AIR FIGHT: kicked away with (m/s)"],
	"air_up_ms":           [3.0,  16.0, 0.5,  "AIR FIGHT: kicked higher with (m/s)"],
	"air_reach_m":         [1.5,  8.0,  0.1,  "AIR FIGHT: he can be struck up there from (m)"],
	"air_chase_m":         [2.0,  15.0, 0.5,  "AIR FIGHT: jump after him from (m)"],
	"air_chase_s":         [0.12, 0.8,  0.02, "AIR FIGHT: ... up to him in (s)"],
	"dive_ms":             [10.0, 40.0, 1.0,  "KICK OUT OF THE AIR: how fast (m/s)"],
	"dive_reach_m":        [2.0,  15.0, 0.5,  "KICK OUT OF THE AIR: from how far (m)"],
	"dive_from_m":         [0.6,  4.0,  0.1,  "KICK OUT OF THE AIR: from how high over him (m)"],
	"dive_dmg":            [0.2,  3.0,  0.05, "KICK OUT OF THE AIR: damage (1 = a swipe)"],
	"dash_preset":         [0.0,  2.0,  1.0,  "DASH: 0 A short / 1 B balanced / 2 C long"],
	"dash_a_m":            [2.0,  16.0, 0.5,  "Dash A: way (m)"],
	"dash_a_s":            [0.1,  0.8,  0.01, "Dash A: time (s)"],
	"dash_b_m":            [2.0,  16.0, 0.5,  "Dash B: way (m)"],
	"dash_b_s":            [0.1,  0.8,  0.01, "Dash B: time (s)"],
	"dash_c_m":            [2.0,  16.0, 0.5,  "Dash C: way (m)"],
	"dash_c_s":            [0.1,  0.8,  0.01, "Dash C: time (s)"],
	"dash_cd_s":           [0.0,  1.0,  0.01, "Dash: pause before the next (s)"],
	"dash_brake_from":     [0.1,  0.9,  0.05, "Dash: brakes after this share of the time"],
	"dash_gap_m":          [0.9,  3.0,  0.05, "Dash: stops this far from the rival (m)"],
	"dash_evade_s":        [0.05, 0.6,  0.01, "Dash: slips blows for (s)"],
	"superdash_m":         [4.0,  30.0, 0.5,  "Superdash: way (m)"],
	"superdash_s":         [0.1,  1.0,  0.01, "Superdash: time (s)"],
	"pc_mouse_look_sens":  [0.02, 0.6,  0.01, "PC Mouse Look Sensitivity"],
	"wall_run_gravity_scale": [0.0, 1.0, 0.05, "Wall Run Gravity"],
	"wall_kick_force":     [8.0,  32.0, 1.0,  "Wall Kick-Off Force"],
	"water_wave_height":   [0.0,  0.65, 0.02, "Water Wave Height"],
	"water_ripple_strength": [0.0, 2.0, 0.05, "Water Ripple Strength"],
	# V5 Task 2: screen-space impact slash + 2-tone cel smoke
	"impact_slash_intensity": [0.0, 2.0, 0.05, "Impact Slash Intensity"],
	"cel_smoke_density":   [0.0,  2.0, 0.05, "Cel Smoke Density"],
	# V6 Task 3: 2-phase rival boss
	"boss_phase2_speed_mult": [1.0, 1.6, 0.02, "Boss Phase 2 Speed x"],
	# V6 Task 5: procedural synth mixer
	"sfx_volume":          [0.0,  1.0,   0.05, "Effects volume"],
	"music_volume":        [0.0,  1.0,   0.05, "Music volume"],
	"music_duck_heavy_db": [0.0,  24.0,  1.0,  "Music: how far a heavy hit pulls it down (dB)"],
	"music_duck_ko_db":    [0.0,  40.0,  1.0,  "Music: how far a KO pulls it down (dB)"],
	# V7 Task 3: sustained low-FPS thermal guard floor
	"thermal_fps_floor":   [45.0, 110.0, 5.0,  "Thermal FPS Floor"],
	# Block O: the range the automatic render scale moves in.
	# Item k: frame pacing + Redmi GPU savers (docs/VISION_GAP.md section 6). The perf_low_* ones act on the LOW tier only.
	# Block U menus: sizes in HUD units (the HUD is 648 high), times in seconds.
	"moves_walk_share":    [0.1,  0.9, 0.05, "Own walk clip below this share of the run speed"],
	"rival_counter_mult":    [0.0,   4.0,  0.1,   "Rival: damage of his counter to blind mashing (x a normal blow)"],
	"run_hp_easy":         [0.4,  4.0, 0.05, "Five-fight run, easy: the rivals' health"],
	"run_hp_normal":       [0.4,  4.0, 0.05, "Five-fight run, normal: the rivals' health"],
	"run_hp_hard":         [0.4,  4.0, 0.05, "Five-fight run, hard: the rivals' health"],
	"run_dmg_easy":        [5.0,  300.0, 1.0, "Five-fight run, easy: what a rival hits for"],
	"run_dmg_normal":      [5.0,  300.0, 1.0, "Five-fight run, normal: what a rival hits for"],
	"run_dmg_hard":        [5.0,  300.0, 1.0, "Five-fight run, hard: what a rival hits for"],
	"run_heal_easy":       [0.0,  1.0, 0.05, "Five-fight run, easy: health back after a win"],
	"run_heal_normal":     [0.0,  1.0, 0.05, "Five-fight run, normal: health back after a win"],
	"run_heal_hard":       [0.0,  1.0, 0.05, "Five-fight run, hard: health back after a win"],
	"run_warn_easy":       [0.5,  2.0, 0.05, "Five-fight run, easy: length of the rivals' warnings and pauses"],
	"run_warn_normal":     [0.5,  2.0, 0.05, "Five-fight run, normal: length of the rivals' warnings and pauses"],
	"run_warn_hard":       [0.5,  2.0, 0.05, "Five-fight run, hard: length of the rivals' warnings and pauses"],
	"run_grow":            [0.0,  0.4, 0.01, "Five-fight run: every next rival is this much tougher and stronger"],
	"rival_hp_mult":       [0.5,  4.0, 0.1, "Solo: the rival's health, times his own number"],
	"contact_light_f":     [2.0,  12.0, 1.0, "Contact: light wind-up, fighters without own stats (60 Hz frames)"],
	"contact_heavy_f":     [4.0,  24.0, 1.0, "Contact: heavy wind-up, fighters without own stats (60 Hz frames)"],
	"menu_btn_h":          [44.0, 96.0, 2.0, "Menu: button height"],
	"menu_btn_gap":        [4.0, 24.0, 1.0,  "Menu: gap between buttons"],
	"menu_pad":            [8.0, 64.0, 2.0,  "Menu: distance from the screen edge"],
	"menu_text_scale":     [0.7,  1.4, 0.05, "Menu: text size"],
	"menu_ink_px":         [2.0, 10.0, 0.5,  "Menu: ink edge thickness"],
	"menu_shade":          [0.5,  1.0, 0.02, "Menu: darkness behind the text"],
	"menu_grid_share":     [0.4,  0.7, 0.01, "Fighter select: grid width (share of the screen)"],
	"menu_cam_dist":       [2.4,  6.0, 0.1,  "Main menu: distance to the fighter (m)"],
	"menu_select_dist":    [3.0,  7.0, 0.1,  "Fighter select: distance to the fighter (m)"],
	"menu_cam_yaw":        [-60.0, 60.0, 1.0, "Menu: camera angle round the fighter"],
	"menu_fade_s":         [0.0,  0.6, 0.02, "Menu: page fade (s)"],
	"menu_swap_s":         [0.0,  0.6, 0.02, "Fighter select: wait before the fighter loads (s)"],
	"menu_arena":          [0.0,  2.0, 1.0,  "Menu: last arena picked"],
	"perf_fps_cap":        [0.0,  5.0, 1.0,  "FPS cap: 0 screen rate / 1 60 / 2 90 / 3 120 / 4 165 / 5 steady 40 (120 Hz screens)"],
	"perf_low_layers":     [0.0,  1.0, 0.25, "LOW tier: motes, debris, light shafts, painted sky (0 = off, cheaper)"],
	"perf_scale_min":      [0.4,  1.0,  0.05, "Auto Scale: Lowest"],
	"perf_scale_max":      [0.5,  1.0,  0.05, "Auto Scale: Highest"],
	# Remote benchmark (tools/remote_bench.sh): what the run uses when the launch line leaves a value out.
	"perf_remote_seconds": [3.0, 60.0, 1.0,  "Remote Bench: Seconds Per Window"],
	"perf_remote_start_s": [2.0, 30.0, 1.0,  "Remote Bench: Wait Before Start (s)"],
	"perf_remote_seed":    [0.0, 9999.0, 1.0, "Remote Bench: A/B Order Seed"],
	# V9 Wave 3: 12-FPS stepped pose quantization (character_body_3d animates
	# this, not a shader) + rival habit learning (gesture_combat.gd brain).
	"anim_stepped_12fps":         [0, 1, 1, "12-FPS Stepped Anime Pose"],
	"strive_cel":                 [0, 1, 1, "Strive cel (threshold + bias map)"],
	"fighter_key_enabled":        [0, 1, 1, "Per-fighter key light"],
	"ai_habit_adapt_enabled":     [0, 1, 1, "Rival Habit Adaptation"],
	# V10 Wave 4 (Tab 8): input buffer window. Contract data/wave4_contract.md §7.
	"buffer_window_ms":           [60.0, 300.0, 5.0, "Input Buffer Window (ms): a press made while stunned waits this long"],
	# The ATK pad (atk_gesture.gd): one press is one tap, one swipe, one bent swipe or a guard.
	"atk_swipe_px":               [10.0, 80.0, 1.0, "ATK pad: a swipe begins at (px); any longer one is still one strike"],
	"atk_tap_ms":                 [100.0, 500.0, 10.0, "ATK pad: a still press shorter than this is a tap, longer is only a guard (ms)"],
	"atk_bend_deg":               [60.0, 170.0, 5.0, "ATK pad: a swipe bent this sharply is the feint break (degrees)"],
	# Touch layout (touch_layout.gd). dp = 1/160 inch on a phone's own scale; 48 is the size a thumb hits without looking.
	"touch_min_dp":               [40.0, 72.0, 1.0, "Buttons: smallest side (dp); no button is ever smaller, wherever it stands"],
	"touch_edge_dp":              [4.0, 40.0, 1.0, "Buttons: distance from the screen edge and the camera hole (dp)"],
	"touch_gap_dp":               [2.0, 24.0, 1.0, "Buttons: space between two of them (dp)"],
	"touch_max_scale":            [1.2, 3.0, 0.1, "Buttons: how much bigger the edit mode can make one"],
	"touch_min_alpha":            [0.1, 0.6, 0.05, "Buttons: how faint the edit mode can make one"],
	"touch_step":                 [0.02, 0.25, 0.01, "Buttons: one tap on + or - in the edit mode"],
	# The teaching fight (teach_fight.gd).
	"teach_start_m":              [4.0, 20.0, 0.5, "Teaching fight: how far away the rival stands at first (m)"],
	"teach_windup_s":             [0.4, 2.0, 0.05, "Teaching fight: how long he raises his arm (s)"],
	"teach_slow":                 [0.05, 0.5, 0.01, "Teaching fight: speed of time while his blow waits for you"],
	"teach_hold_s":               [0.1, 1.0, 0.05, "Teaching fight: how long the guard must be held (s)"],
	"teach_pause_s":              [0.3, 3.0, 0.1, "Teaching fight: pause between two lessons (s)"],
	"teach_end_s":                [1.0, 8.0, 0.2, "Teaching fight: how long the last line stays (s)"],
	"teach_text_px":              [18.0, 48.0, 1.0, "Teaching fight: size of the line"],
	"teach_ko_share":             [0.05, 1.0, 0.05, "Teaching fight: the rival's health in the last lesson (share of all of it)"],
	# Block 2A: Void Wanderer body morphs (shape keys on the demo fighter).
	"morph_shoulder_width":  [0.0, 1.0, 0.05, "Morph: Shoulder Width"],
	"morph_torso_build":     [0.0, 1.0, 0.05, "Morph: Torso Build"],
	"morph_jaw_sharpness":   [0.0, 1.0, 0.05, "Morph: Jaw Sharpness"],
	"morph_chest_depth":     [0.0, 1.0, 0.05, "Morph: Chest Depth"],
	"morph_limb_bulk":       [0.0, 1.0, 0.05, "Morph: Limb Bulk"],
	"morph_collar_flare":    [0.0, 1.0, 0.05, "Morph: Collar Flare"],
	# Block 2A: vertex body denting.
	"dent_light_depth":      [0.0,  0.2,  0.005, "Dent Depth: Light (m)"],
	"dent_heavy_depth":      [0.0,  0.35, 0.005, "Dent Depth: Heavy (m)"],
	"dent_radius":           [0.1,  0.8,  0.01,  "Dent Radius (m)"],
	"dent_rebound_ms":       [60.0, 600.0, 10.0, "Dent Rebound (ms)"],
	# Block 2A: dual-thumb power cast.
	"dual_cast_hold_ms":     [80.0, 600.0, 10.0, "Power Cast Hold (ms)"],
	"dual_cast_charge_rate": [0.2,  3.0,  0.05,  "Power Cast Charge /s"],
	"dual_cast_ik_spread_m": [0.15, 0.8,  0.01,  "Power Cast Hand Spread (m)"],
	"dual_cast_tremor_amp":  [0.0,  0.06, 0.002, "Power Cast Tremor (m)"],
	# Block 2A: deflection parry.
	"deflect_riposte_mult":  [0.5,  3.0,  0.05,  "Deflect Riposte x"],
	# Block 3: grading, Ink Cut window and the hybrid camera.
	"lut_strength":          [0.0,  1.0,  0.05,  "LUT Strength"],
	"ink_cut_duration_ms":   [350.0, 1200.0, 10.0, "Ink Cut Window (ms)"],
	# Camera view: zones decide while the lock is AUTO.
	"cam_view_lock":         [0.0,  2.0,  1.0,   "View Lock: 0 Auto / 1 TPP / 2 FPP"],
	# Proximity view: first person when the opponent is close.
	"cam_fpp_enter_radius":  [1.0,  12.0, 0.25,  "Auto FPP: Enter Radius (m)"],
	"cam_fpp_exit_radius":   [1.5,  15.0, 0.25,  "Auto FPP: Leave Radius (m, past enter)"],
	"cam_fpp_min_hold":      [0.0,  3.0,  0.1,   "Auto FPP: Min Time Between Switches (s)"],
	"cam_fpp_after_s":       [0.0,  3.0,  0.1,   "Auto FPP: Calm After Combat (s)"],
	"cam_fpp_lock_dwell_s":  [0.0,  3.0,  0.05,  "Auto FPP: Locked-On Dwell (s)"],
	"cam_fpp_max_height_diff":[0.5, 12.0, 0.5,   "Auto FPP: Max Height Difference (m)"],
	"fpp_cast_forward_m":    [0.5,  1.2,  0.02,  "FPP Cast: Hands Forward (m)"],
	"fpp_cast_drop_m":       [0.0,  0.4,  0.01,  "FPP Cast: Hands Drop (m)"],
	"fpp_orb_scale":         [0.05, 0.6,  0.01,  "FPP Charge Orb: Size"],
	"fpp_orb_drop_m":        [0.0,  0.3,  0.01,  "FPP Charge Orb: Drop Below The Palm (m)"],
	"magic_release_fwd_m":   [0.3,  3.0,  0.05,  "WEAVE Release: Min Forward (m)"],
	"fx_word_floor_px":      [60.0, 200.0, 2.0,  "Callouts (CLANNG!): Keep Above Bottom (px)"],
	"fx_dome_max_scale":     [1.2,  3.0,  0.05,  "Phase II Dome: Largest Size"],
	"fx_flame_aura_width":   [0.3,  1.2,  0.05,  "Phase II Flame Column: Width"],
	"ui_victory_s":          [0.5,  4.0,  0.1,   "VICTORY Title Before The Rank Card (s)"],
	"cam_whip_s":            [0.04, 0.4,  0.01,  "View Switch: FOV Whip (s)"],
	"cam_whip_fov":          [0.0,  25.0, 0.5,   "View Switch: FOV Whip (deg)"],
	"cam_btn_hold_s":        [0.2,  1.2,  0.05,  "View Button: Hold for Auto (s)"],
	"cam_zone_hysteresis":   [0.0,  2.0,  0.1,   "Camera Zone: Edge Slack (m)"],
	"cam_zone_default_size": [2.0,  30.0, 0.5,   "New Camera Zone: Size (m)"],
	"cam_zone_default_blend":[0.0,  1.0,  0.02,  "New Camera Zone: Blend (s)"],
	# Arena edge: one visible wall per region, and how far a rival will roam.
	"world_arena_radius_0":  [46.0, 140.0, 2.0,  "Arena Radius: Ink Cathedral (m)"],
	"world_arena_radius_1":  [46.0, 140.0, 2.0,  "Arena Radius: Blame! (m)"],
	"world_arena_radius_2":  [46.0, 140.0, 2.0,  "Arena Radius: Gothic Eclipse (m)"],
	"ai_leash_radius":       [14.0, 90.0,  1.0,  "Rival Leash Radius (m)"],
	# Block 6: anime pose stepping, ink look and the test clock.
	"anime_step_fps":        [0.0,  24.0, 1.0,   "Anime Pose FPS (0 = Smooth)"],
	"cel_shadow_cut":        [0.1,  0.8,  0.01,  "Cel Shadow Cut"],
	"ink_outline_width":     [0.0,  0.05, 0.001, "Ink Outline Width"],
	"test_time_scale":       [0.1,  1.0,  0.05,  "Test Time Scale"],
	# Anime key light (light_rig.gd). light_ = light placement, npr_ = shader look.
	"light_cam_follow":      [0.0,   1.0,  0.05,  "Key Light: Follow Camera"],
	"light_key_yaw_offset":  [-90.0, 90.0, 5.0,   "Key Light: Side Angle"],
	"light_key_pitch":       [5.0,   80.0, 1.0,   "Key Light: Height Angle"],
	"light_key_smooth":      [1.0,   30.0, 1.0,   "Key Light: Smoothing"],
	"light_backlit_boost":   [0.0,   1.5,  0.05,  "Backlit Glow Boost"],
	"npr_shadow_floor":      [0.0,   0.15, 0.005, "Shadow Brightness Floor"],
	"npr_band_softness":     [0.0,   0.1,  0.005, "Shadow Edge Softness"],
	"npr_terminator_width":  [0.0,   0.15, 0.005, "Terminator Width"],
	"npr_mid_tone":          [0.0,   0.6,  0.05,  "Cel: mid tone (0 = flat colour + one shadow tone)"],
	"npr_rim_flat_guard":    [0.0,   1.0,  0.05,  "Rim: hide it on flat grazing faces (kills white shards)"],
	"npr_hair_ring_width":   [0.0,   0.3,  0.01,  "Hair: angel-ring band width"],
	"npr_hair_ring_strength":[0.0,   1.0,  0.05,  "Hair: angel-ring band strength"],
	"ref_saturation":        [0.0,   1.0,  0.05,  "Reference look: saturation (fighters + arena)"],
	"face_lit_bias":         [0.0,   0.6,  0.01,  "Anime face: stays lit (0 = half the face shades under a side light)"],
	"ref_shadow_flat":       [0.0,   1.0,  0.05,  "Reference look: flat shadow (0 = tinted)"],
	"ref_shadow_tone":       [0.0,   0.3,  0.005, "Reference look: shadow tone value"],
	"ref_shadow_blue":       [0.0,   1.0,  0.05,  "Reference look: shadow blue lean"],
	"ref_arena_bright":      [0.2,   1.5,  0.05,  "Reference look: arena brightness"],
	"ref_shaft_strength":    [0.0,   1.5,  0.05,  "Reference look: light shaft strength"],
	"ref_fold_strength":     [0.0,   1.0,  0.05,  "Reference look: painted cloth fold shadows"],
	"ref_fold_thr":          [0.5,   1.0,  0.01,  "Reference look: fold shadow threshold"],
	"npr_hair_ring_pos":     [0.2,   0.9,  0.01,  "Hair: angel-ring band height"],
	"npr_rim_width":         [0.0,   0.5,  0.01,  "Rim Width"],
	"npr_rim_strength":      [0.0,   2.5,  0.05,  "Rim Strength"],
	"npr_outline_px":        [0.0,   6.0,  0.25,  "Outline Width (px @1080p)"],
	"npr_outline_min_px":    [0.0,   3.0,  0.25,  "Outline Min (px)"],
	"npr_outline_max_px":    [1.0,   10.0, 0.25,  "Outline Max (px)"],
	"npr_outline_tint":      [0.0,   0.3,  0.01,  "Outline Colour Tint"],
	"fx_max_screen":         [0.10,  0.35, 0.01,  "FX: max screen share per effect"],
	"fx_step_fps":           [6.0,   30.0, 1.0,   "FX: animation steps per second"],
	"arena_bake_ms":         [1.0,   12.0, 0.5,   "Arena re-paint budget (ms per frame)"],
	"punch_smear_frames":    [0.0,   2.0,  0.5,   "Punch: smear length (drawn frames)"],
	"punch_smear_len":       [0.0,   1.5,  0.05,  "Punch: smear stretch"],
	"fpp_smear_len":         [0.0,   0.8,  0.02,  "First Person: punch smear stretch (m)"],
	"cam_lock_center":       [0.3,   1.0,  0.05,  "First Person lock: keep the rival in the central share of the screen"],
	"fx_lens_clear_m":       [0.0,   3.0,  0.1,   "Debris, embers: none closer to the lens than (m, 0 = off)"],
	"cam_clear_m":           [0.0,   0.6,  0.02,  "Camera: keep the lens this far out of walls (m, 0 = off)"],
	"punch_boil":            [0.0,   0.03, 0.001, "Punch: outline boil (m)"],
	"punch_ghosts":          [2.0,   4.0,  1.0,   "Punch: fist copies in a chain"],
	"punch_ghost_size":      [0.5,   2.0,  0.05,  "Punch: fist copy size"],
	"punch_ghost_fade":      [0.05,  0.4,  0.01,  "Punch: fist copy fade (s)"],
	"punch_chain_s":         [0.2,   1.0,  0.05,  "Punch: rapid chain window (s)"],
	"punch_burst_size":      [0.0,   4.0,  0.05,  "Punch: starburst size (m)"],
	"punch_line_mult":       [0.0,   2.0,  0.1,   "Punch: speed line count x"],
	"punch_smoke_size":      [0.0,   1.0,  0.05,  "Punch: smoke size while punching x"],
	"punch_dash_ghosts":     [0.0,   3.0,  1.0,   "Dash: ink copies per step"],
	"studio_me":             [0.0,   3.0,  1.0,   "STUDIO fighter on the player: 0 none, 1 the thorn swordswoman, 2 the hooded scribe, 3 the swordswoman in full armour"],
	"studio_eyes":           [0.0,   5.0,  1.0,   "STUDIO swordswoman, her eyes: 0 grey, 1 ice, 2 violet, 3 red, 4 gold, 5 green"],
	"studio_lips":           [0.0,   1.0,  1.0,   "STUDIO swordswoman, her lips: 0 charcoal, 1 natural"],
	"studio_mood":           [0.0,   1.0,  1.0,   "STUDIO fighter: brings his own sky and colours into the living map"],
	"studio_rival":          [0.0,   3.0,  1.0,   "STUDIO fighter on the rival: 0 none, 1 the thorn swordswoman, 2 the hooded scribe, 3 the swordswoman in full armour"],
	"look4_timing":          [0.0,   1.0,  0.1,   "DRAWN fighters: how much a held pose settles and drifts instead of standing still"],
	"look4_hold":            [0.0,  30.0,  1.0,   "DRAWN fighters: degrees the lens may walk round him before he is drawn anew (0 = he turns with it)"],
	"look4_flat":            [0.0,   1.0,  0.05,  "DRAWN fighters: how flat he stands on the picture (0 = a body with depth, 1 = a drawing)"],
	"look4_hair":            [0.0,   1.5,  0.05,  "DRAWN fighters: the loose locks of hair"],
	"look4_tufts":           [0.0,   1.0,  1.0,   "DRAWN fighters: all hair in drawn tufts (0 = solid hair with loose locks)"],
	"look4_favour":          [0.0,   1.0,  0.1,   "DRAWN fighters: the head prefers the angles an illustrator would draw"],
	"look4_flex":            [0.0,   1.5,  0.05,  "DRAWN fighters: how much muscles swell when an elbow or a knee closes (0 = not at all)"],
	"look4_tear":            [0.0,   1.0,  0.05,  "DRAWN fighters: how far their clothes tear as their health goes (0 = whole; nothing tears at gore CLEAN either)"],
	"look4_fit":             [0.0,   1.0,  0.05,  "DRAWN fighters: in the drawn country they take its colours and its pen (0 = their own colours)"],
	"look4_shapes":          [0.0,   1.5,  0.05,  "DRAWN fighters: bigger fist and drawn smear on a blow"],
	"gore":                  [0.0,   1.0,  0.05,  "GORE: 0 clean, 0.35 ink drops, 0.65 red blood that stays, 1 broken bones too"],
	"gore_bone_s":           [0.2,   4.0,  0.1,   "GORE: he sets a broken bone again after (s)"],
	"fx_blood_level":        [0.0,   2.0,  1.0,   "Blood: 0 off / 1 normal / 2 heavy"],
	"fx_blood_pool_s":       [2.0,   40.0, 1.0,   "Blood: floor pools last (s)"],
	"fx_slam_speed":         [3.0,   20.0, 0.5,   "Wall slam: from knockback speed (m/s)"],
	"fx_slam_hold":          [0.3,   0.5,  0.02,  "Wall slam: victim pinned (s)"],
	"fx_slam_crack_s":       [3.0,   20.0, 0.5,   "Wall slam: crack fades after (s)"],
	"fx_slam_crack_size":    [1.5,   8.0,  0.25,  "Wall slam: crack size (m)"],
	"fx_slam_chunks":        [0.0,   12.0, 1.0,   "Wall slam: concrete chunks"],
	"magic_mode":            [0.0,   1.0,  1.0,   "Magic: 0 Runic weave / 1 Elements"],
	"magic_hold_s":          [0.4,   4.0,  0.1,   "Magic: hold for full intensity (s)"],
	"fighter_model":         [0.0,   1.0,  1.0,   "Fighter model: 0 procedural / 1 VRM anime"],
	"vrm_model":             [0.0,  15.0,  1.0,   "Fighter (you), by roster slot: 0 test model, 1-10 the roster, 11 Void Wanderer, 12 Gilded Veil, 13 Ink-Vein Oni, 14 Eclipse Sovereign, 15 Ismere"],
	"vrm_rival_model":       [0.0,  15.0,  1.0,   "Fighter (rival), by roster slot: 0 test model, 1-10 the roster, 11 Void Wanderer, 12 Gilded Veil, 13 Ink-Vein Oni, 14 Eclipse Sovereign, 15 Ismere"],
	"fighter_blade_thick_cm": [1.0,  8.0,  0.25,  "Roster back blades: minimum thickness (cm) so they read from the side (built 2.4; more = faces pushed apart)"],
	"roster_face_rim": [0.0,  1.0,  0.05,  "Roster painted faces (Varkhen): share of the back-light rim on the face skin (1 = like the sample; the sheet's faces have none)"],
	# A3 Strive method
	"strive_threshold":      [0.02,  0.3,  0.01,  "Strive cel threshold (video range 0.05-0.14)"],
	"strive_bias_strength":  [0.0,   0.6,  0.01,  "Strive crevice bias strength"],
	"fighter_key_yaw":       [-180.0, 180.0, 5.0, "Player key light yaw offset (deg)"],
	"fighter_key_pitch":     [-60.0, 60.0, 5.0,   "Player key light pitch offset (deg)"],
	"rival_key_yaw":         [-180.0, 180.0, 5.0, "Rival key light yaw offset (deg)"],
	"rival_key_pitch":       [-60.0, 60.0, 5.0,   "Rival key light pitch offset (deg)"],
	"anime_hit_fps":         [12.0,  24.0, 1.0,   "Pose rate on hits and impacts (fps; 12 = same steps as motion)"],
	"hitstop_light_f":       [0.0,   16.0, 1.0,   "Hitstop: light hit (60 Hz frames)"],
	"hitstop_heavy_f":       [0.0,   16.0, 1.0,   "Hitstop: heavy hit (60 Hz frames)"],
	"hitstop_parry_f":       [0.0,   24.0, 1.0,   "Hitstop: parry / guard break / KO (60 Hz frames)"],
	"haptic_light_ms":       [0.0,   60.0, 1.0,   "Vibration: light hit (ms)"],
	"haptic_heavy_ms":       [0.0,   100.0, 1.0,  "Vibration: heavy hit (ms)"],
	"haptic_parry_ms":       [0.0,   60.0, 1.0,   "Vibration: parry, each of its two ticks (ms)"],
	"haptic_ko_ms":          [0.0,   200.0, 5.0,  "Vibration: KO, the long beat; the first is half of it (ms)"],
	"haptic_strength":       [0.25,  4.0,  0.25,  "Vibration strength x"],
	"shake_px_light":        [0.0,   60.0, 1.0,   "Directional shake: light hit (px)"],
	"shake_px_heavy":        [0.0,   60.0, 1.0,   "Directional shake: heavy hit (px)"],
	"shake_px_parry":        [0.0,   80.0, 1.0,   "Directional shake: parry / KO (px)"],
	"shake_f_light":         [3.0,   12.0, 1.0,   "Directional shake: light length (frames)"],
	"shake_f_heavy":         [3.0,   12.0, 1.0,   "Directional shake: heavy length (frames)"],
	"shake_f_parry":         [3.0,   12.0, 1.0,   "Directional shake: parry / KO length (frames)"],
	"fx_onebit_heavy_f":     [0.0,   4.0,  1.0,   "1-bit impact: fighter flips to black/white on a heavy hit (frames, 0 = off)"],
	"fx_onebit_parry_f":     [0.0,   6.0,  1.0,   "1-bit impact: on parry / KO (frames, 0 = off)"],
	"fx_hud_shards":         [0.0,   14.0, 1.0,   "Ink shards on the HUD layer, heavy hits and parries (count)"],
	"beat_parry_dist":       [1.2,   3.0,  0.05,  "Parry 2-shot: camera distance (m)"],
	"beat_parry_fov":        [30.0,  60.0, 1.0,   "Parry 2-shot: FOV"],
	"beat_parry_dutch":      [0.0,   15.0, 0.5,   "Parry 2-shot: dutch roll (+-deg)"],
	"beat_parry_f":          [8.0,   20.0, 1.0,   "Parry 2-shot: length (60 Hz frames, 12-14)"],
	"beat_parry_side":       [0.0,   1.5,  0.05,  "Parry 2-shot: sideways shift (m)"],
	"beat_guard_dist":       [1.2,   3.0,  0.05,  "Guard break low angle: distance (m)"],
	"beat_guard_fov":        [30.0,  60.0, 1.0,   "Guard break low angle: FOV"],
	"beat_guard_f":          [6.0,   20.0, 1.0,   "Guard break low angle: length (60 Hz frames)"],
	"beat_return_s":         [0.1,   0.3,  0.01,  "Close-up beats: ease back to the combat camera (s)"],
	"beat_cooldown_s":       [0.5,   3.0,  0.05,  "Close-up beats: cooldown (s)"],
	"vrm_face_mode":         [0.0,   1.0,  1.0,   "VRM face shadow: 0 SDF mask / 1 baked normals (proxy or flat plane)"],
	# A3 part 2
	"tone_ramp_enabled":     [0, 1, 1, "Tone ramp cel (half-Lambert + ramp texture)"],
	"matcap_strength":       [0.0,   2.0,  0.05,  "MatCap gloss strength (armour / gold)"],
	"fighter_ramp_set":      [0.0,   2.0,  1.0,   "Player tone ramp: 0 standard / 1 phase 2 / 2 soft"],
	"rival_ramp_set":        [0.0,   2.0,  1.0,   "Rival tone ramp: 0 standard / 1 phase 2 / 2 soft"],
	"phase2_ramp_set":       [0.0,   2.0,  1.0,   "Ramp a boss in phase 2 / awakened hero uses"],
	"vrm_look_strength":     [0.0,   1.0,  0.05,  "VRM eyes: iris follows the look target (0 = fixed)"],
	"ink_push_m":            [0.0,   0.2,  0.005, "Ink hull pushback from the camera (m, close-ups only)"],
	"pendulum_enabled":      [0, 1, 1, "Pendulum timing on attack clips"],
	"a4_hold_jab_l":         [0.0, 4.0, 1.0, "A4 hold: jab (drawings at 24/s, 0 = global rate)"],
	"a4_hold_cross_r":       [0.0, 4.0, 1.0, "A4 hold: cross (drawings at 24/s, 0 = global rate)"],
	"a4_hold_hook_heavy":    [0.0, 4.0, 1.0, "A4 hold: heavy hook (drawings at 24/s, 0 = global rate)"],
	"a4_hold_cleave_arc":    [0.0, 4.0, 1.0, "A4 hold: cleave special (drawings at 24/s, 0 = global rate)"],
	"a4_key_pose":           [0.0, 2.0, 0.05, "A4 key poses: anticipation + follow-through amount"],
	"a4_smear":              [0.0, 1.5, 0.05, "A4 smear ribbon length (0 = off)"],
	"a4_smear_life":         [0.02, 0.15, 0.01, "A4 smear ribbon lifetime (s, hard max 0.15)"],
	"a4_smear_width":        [0.04, 0.4, 0.01, "A4 smear ribbon width (m)"],
	"a4_impact_frames":      [0.0, 2.0, 1.0, "A4 impact frames on heavy hits (24/s, 0 = off)"],
	"tonemap_linear":        [0, 1, 1, "Linear tonemap"],
	"pendulum_hold":         [0.1,   0.7,  0.01,  "Pendulum: anticipation share of the clip (time)"],
	"pendulum_burst_s":      [0.04,  0.3,  0.01,  "Pendulum: burst length (s, 2-3 frames at 24)"],
	"pendulum_strength":     [0.0,   1.0,  0.05,  "Pendulum: strength (0 = linear)"],
	"cam_cinematic_fov":     [35.0,  45.0, 1.0,   "Victory / finisher / intro camera FOV"],
	"vrm_hair_rim":          [0.5,   4.0,  0.1,   "VRM hair: rim light strength"],
	"vrm_hull_cull":         [0.0,   1.0,  0.05,  "VRM ink: hide shells facing away (0 hides most, 1 = off)"],
	"vrm_expr_strength":     [0.0,   1.0,  0.05,  "VRM expressions: strength (0 = fixed face)"],
	"vrm_blink_s":           [1.0,   8.0,  0.2,   "VRM blink interval (s)"],
	"vrm_black_floor":       [0.0,   0.3,  0.01,  "VRM: darkest albedo (lifts pure-black texels)"],
	"a5_blush":              [0.0,   1.0,  0.05,  "A5 face: cheek blush"],
	"a5_under_eye":          [0.0,   1.0,  0.05,  "A5 face: shadow tint under the eyes"],
	"a5_forehead_shadow":    [0.0,   1.0,  0.05,  "A5 face: hair shadow flat on the forehead"],
	"a5_eye_pin":            [0.0,   1.0,  0.05,  "A5 face: eye highlight stays put (1 = pinned)"],
	"a5_lash_w":             [0.0,   0.01, 0.001, "A5 face: thicker lash / brow line"],
	"a5_core_shadow":        [0.0,   1.0,  0.05,  "A5 render: deeper core shadow (two-tone shadow)"],
	"a5_rim_shadow":         [0.0,   2.0,  0.05,  "A5 render: accent rim on the shadow side"],
	"a5_sil_width":          [0.5,   3.0,  0.1,   "A5 render: silhouette line width x"],
	"sketch_boil_amp":       [0.0,   0.012, 0.0005, "Ink sketch: outline boil amplitude (m)"],
	"sketch_boil_fps":       [2.0,   24.0, 1.0,   "Ink sketch: outline boil rate (changes/s; 8 = every 3rd frame @24)"],
	"sketch_line_noise":     [0.0,   1.0,  0.05,  "Ink sketch: uneven line weight"],
	"sketch_grain":          [0.0,   1.0,  0.05,  "Ink sketch: paper / pencil grain on the arena"],
	"sketch_lines":          [0.0,   1.0,  0.05,  "Ink sketch: sketch construction lines on the arena"],
	"sketch_sat":            [0.0,   1.0,  0.05,  "Ink sketch: arena desaturation (muted palette)"],
	# Block S "Ink Comic" look preset (switch `ink_comic`, off by default). Colours are region-look keys `ic_*` (Tab 5).
	"ic_outline_px":         [0.5,   6.0,  0.1,   "Ink Comic: fighter outline px at 1080p (constant screen width)"],
	"ic_rim_px":             [0.0,   4.0,  0.1,   "Ink Comic: bone inner rim px on dark cloth"],
	"ic_dark_luma":          [0.0,   0.5,  0.01,  "Ink Comic: cloth darker than this takes the dark cloth tones"],
	"ic_accent_sat":         [0.0,   1.0,  0.01,  "Ink Comic: cloth more saturated than this takes the accent"],
	"ic_accent_shade":       [0.2,   1.0,  0.01,  "Ink Comic: accent shadow brightness (x accent)"],
	"ic_other_shade":        [0.1,   1.0,  0.01,  "Ink Comic: other cloth / hair shadow brightness (x colour)"],
	"ic_hatch_density":      [4.0,   80.0, 1.0,   "Ink Comic: shadow hatch lines per metre (object / world space)"],
	"ic_hatch_width":        [0.05,  0.6,  0.01,  "Ink Comic: hatch ink share of each line"],
	"ic_hatch_angle":        [0.0,   180.0, 5.0,  "Ink Comic: hatch angle (degrees)"],
	"ic_hatch_skin":         [0.0,   1.0,  0.05,  "Ink Comic: hatch strength on skin shadows (faces stay clean at 0)"],
	"ic_arena_hatch":        [0.0,   1.0,  0.05,  "Ink Comic: hatch strength in arena shadows"],
	"ic_tile_m":             [0.5,   4.0,  0.1,   "Ink Comic: floor tile size (m)"],
	"ic_seam_m":             [0.0,   0.1,  0.002, "Ink Comic: inked tile seam width (m)"],
	"ic_cracks":             [0.0,   1.0,  0.05,  "Ink Comic: share of floor tiles with a crack stroke"],
	"ic_pillar_w":           [0.5,   6.0,  0.1,   "Ink Comic: wall faces narrower than this are pillars (m)"],
	"ic_pillar_shade":       [0.2,   1.0,  0.01,  "Ink Comic: pillar shadow brightness (x pillar colour)"],
	"menu_compare_gap":      [1.0,   3.0,  0.05,  "Menu: distance between the two fighters in COMPARE LOOKS (m)"],
	"menu_compare_dist":     [3.0,   9.0,  0.1,   "Menu: camera distance in COMPARE LOOKS (m)"],
	"menu_compare_flip_s":   [0.5,   5.0,  0.1,   "Menu: seconds per look when one fighter flips"],
	# "Ink Comic v2" (switch `ink_v2`, off by default; LOOK in the pause menu). Palette: the same `ic_*` colours.
	"ic2_black":             [0.0,   1.0,  0.02,  "Ink v2: how deep in shadow the solid black starts"],
	"ic2_shadow":            [-0.2,  0.6,  0.02,  "Ink v2: how much of the lit side the shadow takes"],
	"ic2_front":             [0.0,   3.0,  0.05,  "Ink v2: share of the ink light from the camera side"],
	"ic2_brush":             [0.0,   0.5,  0.01,  "Ink v2: brushed edge of the shadow shapes"],
	"ic2_brush_n":           [2.0,   40.0, 1.0,   "Ink v2: brush strokes per metre"],
	"ic2_contour":           [0.0,   1.0,  0.02,  "Ink v2: black along the contour away from the light"],
	"ic2_mute":              [0.0,   1.0,  0.02,  "Ink v2: colours pulled to earth (eyes keep theirs)"],
	"ic2_shade":             [0.1,   1.0,  0.02,  "Ink v2: second flat tone brightness"],
	"ic2_steps":             [0.3,   4.0,  0.1,   "Ink v2: brightness steps (low = flatter)"],
	"ic2_detail":            [0.0,   0.2,  0.005, "Ink v2: painted detail darker than this is ink"],
	"ic2_rim_px":            [0.0,   8.0,  0.1,   "Ink v2: light inner edge of every contour (px at 1080p; at least 1.6 px of the rendered picture, 0 = off)"],
	"ic2_rim_side":          [0.0,   1.0,  0.05,  "Ink v2: inner edge only where the light comes from"],
	"ic2_dark_gain":         [1.0,   8.0,  0.1,   "Ink v2: dark cloth and steel lit this much (keeps them apart)"],
	"ic2_rim_break":         [0.0,   1.0,  0.05,  "Ink v2: how broken the inner edge is"],
	"ic2_cloth_min":         [0.0,   0.2,  0.005, "Ink v2: darkest lit cloth"],
	"ic2_line_px":           [0.5,   10.0, 0.1,   "Ink v2: outline px at 1080p"],
	"ic2_uneven":            [0.0,   0.9,  0.05,  "Ink v2: uneven line width"],
	"ic2_line_dark":         [0.0,   3.0,  0.1,   "Ink v2: thicker line on the shadow side"],
	"ic2_crack_m":           [1.0,   10.0, 0.1,   "Ink v2: floor crack spacing (m)"],
	"ic2_crack_w":           [0.0,   0.2,  0.005, "Ink v2: floor crack width (m)"],
	"ic2_crack_split":       [0.0,   1.0,  0.05,  "Ink v2: share of floor pieces cracked again"],
	"ic2_wall_foot":         [0.0,   6.0,  0.1,   "Ink v2: black at the foot of dark walls (m)"],
	"ic2_strokes":           [1.0,   20.0, 0.5,   "Ink v2: wall strokes per metre"],
	"ic2_stroke_lit":        [0.0,   0.9,  0.02,  "Ink v2: stroke width on lit walls"],
	"ic2_stroke_dark":       [0.0,   0.9,  0.02,  "Ink v2: stroke width on dark walls"],
	"ic2_pool_m":            [2.0,   40.0, 0.5,   "Ink v2: light on the floor reaches (m)"],
	"ic2_pool_out_m":        [0.0,   90.0, 1.0,   "Ink v2: half light on the floor reaches (m, 0 = even)"],
	"ic2_haze_m":            [10.0,  120.0, 1.0,  "Ink v2: haze begins at (m)"],
	"ic2_haze":              [0.0,   1.0,  0.05,  "Ink v2: haze strength"],
	"target_glow":           [0.0,   2.0,  0.05,  "Target tier: glow (0 = off)"],
	"target_mirror":         [0.0,   1.0,  0.05,  "Target tier: reflections in the floor"],
	"target_haze":           [0.0,   1.0,  0.05,  "Target tier: haze between the layers"],
	"target_shafts":         [0.0,   1.5,  0.05,  "Target tier: light shafts from the moon (screen-space, dear)"],
	"target_beams":          [0.0,   1.5,  0.05,  "Target tier: light falling through the arches"],
	"target_grade":          [0.0,   1.0,  0.05,  "Target tier: one main colour"],
	"target_halo":           [0.0,   1.0,  0.05,  "Target tier: light spilling over dark edges"],
	"target_grain":          [0.0,   0.2,  0.01,  "Target tier: film grain"],
	"target_vignette":       [0.0,   1.0,  0.05,  "Target tier: dark corners"],
	"target_rush":           [0.0,   2.0,  0.1,   "Target tier: picture rushes to a heavy hit"],
	"target_heartbeat":      [0.0,   1.0,  0.05,  "Target tier: heartbeat at low health"],
	"target_cam_dist":       [1.6,   4.0,  0.05,  "Target tier: camera distance (m)"],
	"target_cam_min":        [1.6,   4.0,  0.05,  "Target tier: nearest locked camera (m)"],
	"target_cam_far":        [1.8,   4.5,  0.05,  "Target tier: farthest locked camera (m)"],
	"target_cam_height":     [0.7,   1.8,  0.05,  "Target tier: camera height (m)"],
	"target_cam_side":       [-1.2,  1.2,  0.05,  "Target tier: shoulder offset (m)"],
	"target_push":           [0.0,   14.0, 0.5,   "Target tier: camera pushes in on a heavy hit (deg)"],
	"target_hud":            [0.0,   1.0,  0.05,  "Target tier: how much of the HUD stays during a combo"],
	"target_smear":          [0.0,   1.5,  0.05,  "Target tier: smear length"],
	"target_smear_life":     [0.02,  0.15, 0.01,  "Target tier: smear lifetime (s)"],
	"target_smear_width":    [0.04,  0.4,  0.01,  "Target tier: smear width (m)"],
	"target_aura":           [0.0,   1.5,  0.05,  "Target tier: the old flame cards round a charging fighter"],
	"target_dash":           [0.0,   1.0,  0.05,  "Target tier: strokes over the picture in a dash"],
	"target_uncover":        [0.0,   1.0,  0.05,  "Target tier: a drawn column dissolves in front of a fighter (0 = never)"],
	"target_cloth_step":     [0.0,   1.0,  1.0,   "Target tier: cloth and hair (0 smooth, 1 drawn 12 a second)"],
	"target_cloth_whip":     [0.0,   2.0,  0.1,   "Target tier: how hard a heavy blow throws cloth and hair"],
	"target_cloth_pull":     [0.3,   3.0,  0.1,   "Target tier: how fast cloth goes back into shape"],
	"target_face_cut":       [-0.4,  0.4,  0.02,  "Target tier: face shadow (- less, + more)"],
	"target_face_asym":      [0.0,   2.0,  0.05,  "Face: how different its two halves are"],
	"target_face_lines":     [0.0,   2.0,  0.05,  "Face: thickness of the lines"],
	"target_face_far":       [0.02,  0.3,  0.005, "Face: fine lines fade at this many cm per pixel"],
	"target_face_shapes":    [0.0,   1.0,  0.05,  "Face: drawn shadow shapes"],
	"target_face_fit":       [0.0,   2.0,  0.1,   "Face: small corrections for side, 3/4 and low view"],
	"target_lines":          [0.0,   2880.0, 60.0, "Target tier: 3D picture has at most this many lines (0 = all)"],
	"weapon_size":           [0.8,   1.8,  0.05,  "Weapon: size in his hands (1 = as on his back)"],
	"weapon_tilt":           [0.0,   90.0, 1.0,   "Weapon: leans along the arm (deg)"],
	"wall_speed":            [8.0,   30.0, 0.5,   "Wall run: speed (m/s)"],
	"wall_time_s":           [0.5,   5.0,  0.1,   "Wall run: longest time (s)"],
	"wall_hop":              [0.0,   12.0, 0.5,   "Wall run: hop onto the wall (m/s)"],
	"wall_gravity":          [0.0,   30.0, 0.5,   "Wall run: how fast he sinks (m/s2)"],
	"wall_press_s":          [0.0,   0.5,  0.01,  "Wall run: hold the stick at the wall to get on it (s)"],
	"wall_climb_s":          [0.0,   2.0,  0.1,   "Wall run: straight up for (s)"],
	"wall_climb_speed":      [2.0,   16.0, 0.5,   "Wall run: straight up (m/s)"],
	"wall_lean_deg":         [0.0,   75.0, 1.0,   "Wall run: how far his body leans out (deg)"],
	"wall_cam_deg":          [0.0,   20.0, 0.5,   "Wall run: camera tilt (deg)"],
	"wall_kick":             [4.0,   24.0, 0.5,   "Wall run: jump off, away (m/s)"],
	"wall_kick_up":          [2.0,   16.0, 0.5,   "Wall run: jump off, up (m/s)"],
	"wall_strike_m":         [3.0,   20.0, 0.5,   "Wall run: a blow leaps at a rival within (m)"],
	"borrowed_cloth":      [0.0, 1.0,  0.02, "OTHER FIGHTERS, drawn moves: skirt and hair go along with the hips by (0 = they trail far behind, 1 = stiff)"],
	"target_blend":          [0.0,   3.0,  0.1,   "Moves: time from one into the next x"],
	"target_feet":           [0.0,   1.0,  0.1,   "Moves: feet keep their spot on the floor"],
	"target_step_lift":      [0.0,   0.3,  0.01,  "Moves: how high a foot is lifted for a step (m)"],
	"target_face_rival":     [0.0,   1.0,  0.1,   "Moves: head and chest turn to the rival"],
	"target_guard_wait_s":   [0.0,   0.4,  0.01,  "Moves: guard is drawn after holding (s; it blocks at once)"],
	"target_taunt_s":        [0.0,   30.0, 0.5,   "Moves: he taunts after standing still (s, 0 = he only breathes)"],
	"target_impact_frames":  [0.0,   2.0,  1.0,   "Heavy hit: drawn pictures in black, white and the arena's colour (0 = none)"],
	"target_impact_s":       [0.017, 0.12, 0.008, "Heavy hit: how long one of them stands (s)"],
	"target_impact_lines":   [0.0,   1.5,  0.1,   "Heavy hit: ink lines out of the blow"],
	"target_impact_lines_s": [0.05,  0.8,  0.02,  "Heavy hit: how long the lines last (s)"],
	"target_dust":           [0.0,   2.0,  0.1,   "Heavy hit: dust over the floor and the stain it leaves"],
	"target_burst_light":    [0.2,   1.5,  0.05,  "Hit star of a light blow x"],
	"target_burst_heavy":    [0.5,   2.5,  0.05,  "Hit star of a heavy blow x"],
	"target_throw_rest":     [0.0,   2.0,  0.05,  "Heavy hit: how much longer a thrown rival needs to come back (s)"],
	"target_throw":          [0.0,   30.0, 1.0,   "Heavy hit: how fast the rival is thrown back (m/s, never in a linked match)"],
	"target_ko_s":           [0.0,   4.0,  0.1,   "Knock-out: seconds the picture is free of any card (s)"],
	"target_cam_charge":     [40.0,  90.0, 1.0,   "Target tier: the lens looks from the side while he gathers a blast (deg)"],
	"target_restless_s":     [0.0,   30.0, 0.2,   "Moves: he gets restless and rolls a shoulder after standing still (s)"],
	"guard_push":            [0.0,   10.0, 0.5,   "Moves: a blocked blow drives him back (m/s, 0 = he stands)"],
	"target_tired_share":    [0.0,   0.6,  0.05,  "Moves: he stands tired below this share of his health"],
	"target_blast_shake":    [0.0,   0.05, 0.001, "Moves: he shakes with a full blast (m)"],
	"target_edge":           [0.0,   1.0,  0.05,  "Target tier: thin light on a fighter's outline"],
	"target_edge_px":        [0.5,   6.0,  0.1,   "Target tier: width of that light (px at 1080)"],
	"target_pool":           [0.0,   1.5,  0.05,  "Target tier: lighter floor round a fighter"],
	"target_part_0":         [0.0,   1.0,  0.05,  "Target tier: fighters stand free of the arena (Ink Cathedral)"],
	"target_part_1":         [0.0,   1.0,  0.05,  "Target tier: fighters stand free of the arena (Megastructure)"],
	"target_part_2":         [0.0,   1.0,  0.05,  "Target tier: fighters stand free of the arena (Gothic Eclipse)"],
	"target_life":           [0.0,   1.0,  0.1,   "Target tier: life in the arena (clouds, birds, lanterns, banners, figures)"],
	"target_wind":           [0.0,   2.5,  0.1,   "Target tier: wind"],
	"target_metal":          [0.0,   1.0,  0.05,  "Target tier: metal on the armour plates"],
	"target_metal_dark":     [0.1,   1.0,  0.02,  "Target tier: how dark a plate is between its lights"],
	"target_scratch":        [0.0,   1.0,  0.05,  "Target tier: scratches and gashes"],
	"target_dent":           [0.0,   2.0,  0.05,  "Target tier: dents"],
	"target_worn":           [0.0,   1.5,  0.05,  "Target tier: worn edges"],
	"target_updraft":        [0.0,   80.0, 1.0,   "Target tier: how hard a held blast lifts coat and hair"],
	"eyes_carry":          [0.0, 1.0,  0.05, "First person: the arms go along when he looks down or up, no cut shoulder in the picture (0 = as before)"],
	"eyes_level_deg":      [-30.0, 10.0, 1.0, "First person: the look the arms are drawn for (degrees)"],
	"eyes_long_arm":       [1.0, 4.0,  0.1,  "First person: a blow may make arm or leg so many times longer to reach him"],
	"target_fpp_cut":        [0.0,   0.8,  0.01,  "Target tier, first person: hide own parts nearer than (m)"],
	"target_fpp_hands":      [0.8,   2.5,  0.05,  "Target tier, first person: hand size x"],
	"target_float":          [0.0,   1.0,  0.05,  "Target tier: old floating blocks of the arena"],
	"target_finish":         [0.0,   3.0,  1.0,   "Target tier: finish (0 by arena, 1 blood moon, 2 ash and ember, 3 brass)"],
	"target_debris":         [0.0,   1.5,  0.1,   "Target tier: how hard floor pieces fly (0 = none)"],
	"target_key":            [0.5,   2.0,  0.05,  "Target tier: the fighters' own key light"],
	"target_rim":            [0.0,   4.0,  0.1,   "Target tier: the fighters' own rim light"],
	"target_rim_w":          [0.0,   0.8,  0.02,  "Target tier: width of that rim"],
	"ic2_brush_m":           [0.0,   12.0, 0.5,   "Ink v2: the painted brush on walls covers this many metres (0 = drawn by formula)"],
	"ic2_light":             [0.0,   0.6,  0.02,  "Ink v2: light strokes on black walls by the camera"],
	"ic2_light_m":           [1.0,   12.0, 0.5,   "Ink v2: light strokes end at this distance (m)"],
	"ic2_edge_w":            [0.5,   6.0,  0.1,   "Ink v2: edge ink on arena blocks x"],
	"a5_aura":               [0.0,   1.5,  0.05,  "A5 drama: aura flames while charging"],
	"a5_charge_lines":       [0.0,   1.5,  0.05,  "A5 drama: speed lines while charging (HIGH tiers)"],
	"a5_ground_cracks":      [0.0,   2.0,  0.1,   "A5 drama: floor cracks + chunks on heavy hits"],
	"a5_cutin_fov":          [35.0,  45.0, 1.0,   "A5 drama: super cut-in lens (FOV)"],
	"a5_cutin_roll":         [0.0,   20.0, 0.5,   "A5 drama: super cut-in dutch angle (deg)"],
	"a5_cutin_hold":         [0.0,   12.0, 1.0,   "A5 drama: super cut-in held drawing (frames @24)"],
	"a5_motes":              [0.0,   1.0,  0.05,  "A5 world: dust / ember density (0 = off)"],
	"a5_mote_count":         [0.0,   160.0, 5.0,  "A5 world: max motes"],
	"a5_mote_glow":          [0.0,   2.0,  0.05,  "A5 world: mote brightness"],
	"a5_wind":               [0.0,   3.0,  0.1,   "A5 world: wind on motes and debris"],
	"a5_debris":             [0.0,   1.0,  0.05,  "A5 world: foreground debris density (0 = off)"],
	"a5_sky_paint":          [0.0,   1.0,  0.05,  "A5 world: painted sky (ridge, ink stars)"],
	"a5_world_desat":        [0.0,   1.0,  0.05,  "A5 world: arena desaturation"],
	"a5_flat_shadow":        [0.0,   1.0,  0.05,  "A5 world: arena shadow flattened to black"],
	"vrm_spring_joints":     [0.0,   48.0, 4.0,   "VRM hair/cloth spring joints (0 = rigid)"],
	"vrm_albedo":            [0.0,   2.0,  1.0,   "VRM colour: 0 model default / 1 palette / 2 texture"],
	"vrm_fist_curl":         [0.0,   1.5,  0.05,  "VRM fists: finger curl (1 = full fist)"],
	"vrm_hand_outline":      [0.5,   4.0,  0.1,   "VRM hands: first-person ink width x"],
	"vrm_fpp_hand_scale":    [1.0,   3.0,  0.1,   "VRM first person: hand size x"],
	"vrm_fpp_arm_drop":      [-20.0, 60.0, 1.0,   "VRM first person: arms down (deg)"],
	"vrm_fpp_arm_spread":    [-20.0, 45.0, 1.0,   "VRM first person: arms out (deg)"],
	"magic_curve":           [0.4,   2.5,  0.05,  "Magic: intensity curve (1 = straight)"],
	"magic_th1":             [0.05,  0.95, 0.01,  "Magic: threshold 1 (intensity)"],
	"magic_th2":             [0.05,  0.99, 0.01,  "Magic: threshold 2 (intensity)"],
	"magic_th3":             [0.05,  1.0,  0.01,  "Magic: threshold 3 (intensity)"],
	"magic_dmg_growth":      [0.0,   4.0,  0.1,   "Magic: extra damage at full intensity x"],
	"magic_mana_growth":     [0.0,   4.0,  0.1,   "Magic: extra mana at full intensity x"],
	"magic_blast_radius":    [1.0,   8.0,  0.2,   "Magic: explosion radius (m)"],
	"magic_fire_burn_s":     [0.5,   8.0,  0.5,   "Fire: burn time (s)"],
	"magic_water_slow_s":    [0.5,   8.0,  0.5,   "Water: slow time (s)"],
	"magic_fire_size":        [0.3,   3.0,  0.05,  "Fire: ball size"],
	"magic_fire_size_max":    [0.3,   4.5,  0.05,  "Fire: ball size at full intensity"],
	"magic_fire_speed":       [10.0,  120.0, 1.0,  "Fire: speed (m/s)"],
	"magic_fire_speed_max":   [10.0,  140.0, 1.0,  "Fire: speed at full intensity"],
	"magic_fire_dmg":         [10.0,  400.0, 5.0,  "Fire: damage"],
	"magic_fire_mana":        [2.0,   60.0, 1.0,   "Fire: mana"],
	"magic_water_size":        [0.3,   3.0,  0.05,  "Water: ball size"],
	"magic_water_size_max":    [0.3,   4.5,  0.05,  "Water: ball size at full intensity"],
	"magic_water_speed":       [10.0,  120.0, 1.0,  "Water: speed (m/s)"],
	"magic_water_speed_max":   [10.0,  140.0, 1.0,  "Water: speed at full intensity"],
	"magic_water_dmg":         [10.0,  400.0, 5.0,  "Water: damage"],
	"magic_water_mana":        [2.0,   60.0, 1.0,   "Water: mana"],
	"magic_air_size":        [0.3,   3.0,  0.05,  "Air: ball size"],
	"magic_air_size_max":    [0.3,   4.5,  0.05,  "Air: ball size at full intensity"],
	"magic_air_speed":       [10.0,  120.0, 1.0,  "Air: speed (m/s)"],
	"magic_air_speed_max":   [10.0,  140.0, 1.0,  "Air: speed at full intensity"],
	"magic_air_dmg":         [10.0,  400.0, 5.0,  "Air: damage"],
	"magic_air_mana":        [2.0,   60.0, 1.0,   "Air: mana"],
	"magic_stone_size":        [0.3,   3.0,  0.05,  "Stone: ball size"],
	"magic_stone_size_max":    [0.3,   4.5,  0.05,  "Stone: ball size at full intensity"],
	"magic_stone_speed":       [10.0,  120.0, 1.0,  "Stone: speed (m/s)"],
	"magic_stone_speed_max":   [10.0,  140.0, 1.0,  "Stone: speed at full intensity"],
	"magic_stone_dmg":         [10.0,  400.0, 5.0,  "Stone: damage"],
	"magic_stone_mana":        [2.0,   60.0, 1.0,   "Stone: mana"],
	"cam_drama":             [0.0,   1.0,  0.05,  "Camera drama (0 = no shots)"],
	"cam_shot_gap":          [0.0,   6.0,  0.25,  "Camera drama: pause between shots (s)"],
	"fx_speed_strength":     [0.0,   1.0,  0.05,  "Speed tunnel: strength"],
	"fx_speed_line_ms":      [6.0,   40.0, 1.0,   "Speed lines: from this speed (m/s; 14 = studio-ref)"],
	"fx_speed_flash_s":      [0.05,  0.5,  0.01,  "Speed lines: flash length (s; 0.15 = 9 frames)"],
	"fx_speed_width":        [0.2,   1.2,  0.05,  "Speed lines: width (1.5-3.5 px at 0.5)"],
	"fx_speed_margin":       [0.05,  0.5,  0.01,  "Speed lines: outer screen margin (0.18 = outer 18%)"],
	"fx_puff_scale":         [0.0,   1.0,  0.05,  "Round cel-smoke puffs: amount (0 = none; hit shards + ink slashes replace them)"],
	"fx_hit_shards":         [0.0,   12.0, 1.0,   "Hit: angular shards on crater hits"],
	"c1_floor":              [0.0,   1.0,  1.0,   "Floor: low-contrast obsidian (1 = on, 0 = look's own)"],
	"hud_atk_ring_px":       [48.0,  200.0, 2.0,  "HUD: ATK ring size while held (px across)"],
	"c1_occlude":            [0.0,   1.0,  1.0,   "Occluder fade: walls between camera and player dither away (1 = on)"],
	"c1_occlude_radius":     [0.05,  0.5,  0.01,  "Occluder fade: radius around the player (viewport heights)"],
	"c1_occlude_max":        [0.2,   1.0,  0.05,  "Occluder fade: how see-through at the centre"],
	"punch_light_mult":      [0.0,   1.0,  0.05,  "Punch: hit light on fighters x"],
	"fpp_near_cut":          [0.0,   0.8,  0.01,  "First Person: hide own parts nearer than (m)"],
	"fpp_punch_kick":        [0.0,   3.0,  0.1,   "First Person: camera kick per hit x"],
	"fpp_outline_mult":      [1.0,   2.5,  0.05,  "First Person: outline width x"],
	"fpp_sleeve_cap_m":      [0.0,   0.4,  0.01,  "First Person: sleeve end cap depth (m)"],
	"fpp_outline_taper_m":   [0.0,   1.0,  0.02,  "First Person: outline taper length (m, 0 = off)"],
	"fpp_outline_taper_min": [0.0,   1.0,  0.05,  "First Person: outline kept at the sleeve end"],
	"cloak_max_lift":        [20.0,  78.0, 1.0,   "Cloak: max lift (degrees)"],
	"cloak_snap_m":          [0.5,   5.0,  0.1,   "Cloak: reset on a jump of (m)"],
	# Fight look (fx_rig.gd). fx_ = effects: fake VFX lights, hit flash, blob shadow.
	"fx_light_strength":     [0.0,   2.0,  0.05,  "VFX Lights: Strength"],
	"fx_light_radius":       [2.0,   20.0, 0.5,   "VFX Lights: Radius (m)"],
	"fx_light_attack_ms":    [10.0,  300.0, 5.0,  "VFX Lights: Attack (ms)"],
	"fx_light_decay_ms":     [60.0,  1500.0, 20.0, "VFX Lights: Decay (ms)"],
	"fx_hit_flash_strength": [0.0,   1.0,  0.05,  "Hit Flash Strength"],
	"fx_blob_shadow_alpha":  [0.0,   1.0,  0.05,  "Blob Shadow Opacity"],
	"fx_blob_shadow_size":   [0.3,   1.6,  0.05,  "Blob Shadow Size"],
	"cam_wall_mid":          [0.3,   1.0,  0.05,  "Fight camera: on a wall he stays in this middle share of the width"],
	"cam_fight_dist":        [2.0,   6.0,  0.05,   "Fight camera: nearest to you (m)"],
	"cam_fight_far":         [5.0,   16.0, 0.5,   "Fight camera: farthest (m)"],
	"cam_fight_across_near": [0.0,   70.0, 1.0,   "Fight camera: looks across you two, close (deg)"],
	"cam_fight_across_far":  [0.0,   45.0, 1.0,   "Fight camera: looks across you two, far (deg)"],
	"cam_fight_charge":      [0.0,   85.0, 1.0,   "Fight camera: looks across while you hold a blast (deg)"],
	"cam_fight_pitch":       [-20.0, 10.0, 0.5,   "Fight camera: tilt (deg, - = down)"],
	"cam_fight_quick":       [3.0,   25.0, 0.5,   "Fight camera: how fast it follows"],
	"cam_fight_wide":        [0.5,   1.0,  0.02,  "Fight camera: width of the picture used"],
	"cam_fight_top":         [0.5,   1.0,  0.02,  "Fight camera: room up to the health bars"],
	"cam_fight_low":         [0.5,   1.0,  0.02,  "Fight camera: room under the feet"],
	"cam_fight_shoulder":    [-1.2,  1.2,  0.05,  "Fight camera: beside you without a lock (m)"],
	"cam_fight_open":        [0.0,   30.0, 1.0,   "Fight camera: opens at a wall (deg)"],
	"cam_win_dist":          [2.4,   6.0,  0.1,   "Victory: distance to the winner (m)"],
	"cam_win_low":           [0.0,   0.9,  0.02,  "Victory: his feet this far under the middle of the picture"],
	"cam_shake_share":       [0.0,   1.5,  0.05,  "Camera: share of the shake"],
	"cam_roll_share":        [0.0,   1.5,  0.05,  "Camera: share of the roll"],
	"cam_shot_share":        [0.0,   1.0,  0.05,  "Camera: share of the zooms"],
	"cam_tpp_dist":          [2.0,   4.5,  0.05,  "TPP: spring arm length (m)"],
	"cam_tpp_height":        [0.8,   1.8,  0.05,  "TPP: pivot height (m)"],
	"cam_ground_follow":     [0.0,   1.0,  0.05,  "TPP: how far the pivot comes down with the grounded model"],
	"cam_tpp_fov":           [50.0,  65.0, 1.0,   "TPP: FOV"],
	"cam_shoulder_x":        [-1.0,  1.2,  0.05,  "TPP: shoulder offset (m, + = right)"],
	"cam_pitch_down":        [5.0,   45.0, 1.0,   "TPP: max look-down on the ground (deg)"],
	"cam_pitch_up":          [0.0,   30.0, 1.0,   "TPP: max look-up (deg)"],
	"cam_pitch_down_air":    [20.0,  60.0, 1.0,   "Air: max look-down (deg; 45 keeps the arena void out)"],
	"cam_lock_min":          [1.8,   3.5,  0.05,  "Lock-on arm, rival close (m)"],
	"cam_lock_far":          [2.2,   4.0,  0.05,  "Lock-on arm, rival far (m)"],
	"cam_lock_cap":          [3.0,   5.0,  0.1,   "Lock-on arm: maximum (m)"],
	"cam_air_pullout":       [1.0,   1.6,  0.05,  "Air: arm x (dash / launch / spell)"],
	"cam_air_dist_max":      [3.6,   5.0,  0.1,   "Air: arm maximum (m; never above 5)"],
	"cam_air_fov":           [50.0,  65.0, 1.0,   "Air: FOV"],
	"cam_air_follow":        [0.3,   1.0,  0.05,  "Air: how much of the player's height the pivot follows"],
	"cam_dash_fov":          [60.0,  85.0, 1.0,   "Dash FOV (third person)"],
	"cam_fpp_fov":           [60.0,  85.0, 1.0,   "First-person FOV"],
	"cam_kick_fov":          [0.0,   20.0, 0.5,   "View-switch FOV kick (deg)"],
	"cam_kick_in_s":         [0.03,  0.3,  0.01,  "FOV kick: out (s; 0.1 = 6 frames)"],
	"cam_kick_out_s":        [0.05,  0.5,  0.01,  "FOV kick: ease back (s; 0.167 = 10 frames)"],
	"cam_fov_max":           [70.0,  85.0, 1.0,   "FOV ceiling (nothing may exceed it)"],
	"fpp_feel":              [0.0,   1.5,  0.05,  "First person: how much hits and falls move your view"],
	"cam_fpp_hide_m":        [0.2,   1.0,  0.05,  "First person: hide the body at arm <= (m)"],
	"cam_fpp_show_m":        [0.3,   1.2,  0.05,  "First person: show the body again at arm >= (m)"],
	"jump_apex_m":           [1.0,   6.0,  0.1,   "Jump apex height (m)"],
	"jump_launcher_m":       [2.0,   9.0,  0.1,   "Launcher apex height (m; only launchers pass 4 m)"],
	"player_gravity":        [9.8,   45.0, 0.5,   "Player gravity (m/s2)"],
	"fast_fall_mult":        [1.0,   2.5,  0.05,  "Fast-fall gravity x"],
	"cam_lock_spread":       [0.0,   0.6,  0.02,  "Lock-on Spread"],
	# F2: both fighters in the picture while one is high up (pair_camera.gd), and nobody stands on a head (off_head.gd).
	"cam_juggle_max_m":      [0.0,   18.0, 0.5,   "High juggle, locked on: longest arm (m; 0 = the camera does not follow)"],
	"cam_juggle_from_m":     [1.0,   8.0,  0.25,  "High juggle: begins when the rival is this far off the floor (m)"],
	"cam_juggle_fov":        [54.0,  70.0, 1.0,   "High juggle: FOV"],
	"cam_juggle_turn":       [60.0,  900.0, 10.0, "High juggle: the camera turns at most this fast (degrees per second)"],
	"cam_juggle_top":        [0.4,   1.0,  0.02,  "High juggle: share of the upper half of the picture that is free (his health bar hangs above)"],
	"cam_juggle_edge":       [0.6,   1.0,  0.02,  "High juggle: share of the lower half of the picture that is free"],
	"cam_juggle_low_m":      [0.2,   2.0,  0.1,   "High juggle: the lens stays this far above the floor (m)"],
	"cam_juggle_lead_s":     [0.0,   0.6,  0.02,  "High juggle: look this far ahead of the climb (s)"],
	"cam_juggle_quick":      [3.0,   20.0, 0.5,   "High juggle: how fast it pulls out (higher = faster)"],
	"cam_juggle_back":       [1.0,   12.0, 0.5,   "High juggle: how fast it comes back (higher = faster)"],
	"head_slide_s":          [0.05,  0.6,  0.05,  "Landed on somebody's head: slides off within (s)"],
}

const TUNING_BOOLS: Dictionary = {
	"look4":                      "DRAWN fighters (sprite_lab/look4.gd, TARGET only): chosen shadows, a face that follows the lens, stretch on big moves",
	"look4_land":                "DRAWN fighters in the living drawn map, whatever look4 says: there the old ones look pasted in",
	"new_hits":                  "New hits: blows land on the face and bend it (off = the old fight; linked matches always the old one)",
	"close_fight":               "Hand to hand: catch his arm, hold him, throw him, and he does it too",
	"swipe_steps":               "Flicks back: step, dash, leap; ahead and straight back in one stroke: turn round",
	"swipe_run_on":              "... and after a flick ahead he runs on by himself until you touch the left half",
	"level_fakes":               "Half swipes up and down on ATK: look high and sweep the feet, look low and come up under the chin",
	"air_fight":                 "Blows, kicks and the axe while both are in the air; jump after a rival up there; tap in the air = a kick down at him",
	"moves_for_all":             "TARGET: the other fighters move, step, fake, grab and fall with the drawn moves too (their own stance and blows stay)",
	"hand_signs":                "Hand signs: a mode of its own, both thumbs draw, he stands still, and at the end something answers (solo fights)",
	"trick_director":            "Big tricks (colour change, drawing, silhouette, cut, word, shot) only in real moments",
	"fpp_arms_always":           "First Person: hands stay in view while running and when hit",
	"low_fighter_ink":           "LOW tier: ink outlines on the fighters (arena lines stay off)",
	"vrm_low_full_mesh":         "LOW tier: full anime mesh (off = 6k LOD, which breaks the hair into shards)",
	"fighter_back_blades":       "Roster props: show the back blades (Varkhen's twin crescents)",
	"fighter_back_blades_low":   "LOW tier: keep the back blades (off = hidden on LOW, saves 1 draw call)",
	"fpp_show_torso":            "First Person: show torso + cloak (can block the view)",
	"ink_sketch":                "Ink sketch experiment: boiling uneven outline, paper grain, sketch lines, muted palette (off by default)",
	"pvp_online":                "PvP room screen opens on ONLINE (OFF = Same Wi-Fi)",
	"menu_compare_flip":         "Menu: COMPARE LOOKS shows one fighter that changes look (OFF = two side by side)",
	"ic2_skyline":               "Ink v2: drawn gothic horizon in Gothic Eclipse instead of the plank wall",
	"ink_v2":                    "Ink Comic v2 look: large black shadow shapes, uneven thick lines, two flat earthy tones, cracked floor (off by default)",
	"ink_comic":                 "Ink Comic look preset: hard 2 bands, thick black ink, bone rim on dark cloth, object-space hatching, inked floor (off by default)",
	"cam_show_fpp_ring":         "Auto FPP: show the radius rings",
	"cam_fight":                 "Fight camera: whole bodies always in the picture (off = the old one)",
	"wall_run_new":              "Wall run: second version (Varkhen)",
	"world_court":               "Gothic Eclipse on TARGET: the east gate opens to a court beyond the wall",
	"target_comic":              "Target tier: short comic faces (a heavy that hits air, a taunt)",
	"cam_fpp_face_rival":        "Auto FPP: turn to the rival on entry (no lock-on)",
	"immortal_mode":       "Sandbox Immortal (cannot die)",
	"show_damage_numbers": "Floating Damage Numbers",
	"show_combo_counter":  "Combo Counter",
	"auto_lock_on":        "Auto Lock-On Near Rival",
	"auto_quality":        "Auto Quality (detect GPU on boot)",
	"wall_run_enabled":    "Parkour Wall-Run (sprint into a wall)",
	"impact_slash_enabled": "Screen-Space Impact Slash + Ring",
	"cel_smoke_enabled":   "2-Tone Cel-Smoke Puffs",
	"water_floor_enabled": "Stylized Anime Water Floor",
	"unlock_all_shortcuts": "Unlock All Shortcut Gates (sandbox)",
	"boss_phase2_enabled": "Rival Phase 2 at 50% HP",
	"seinen_hud_enabled": "Dark Seinen Combat HUD",
	"sfx_enabled": "Sound effects (OFF = silent; the music has its own slider)",
	"thermal_guard_enabled": "Sustained Low-FPS Thermal Guard",
	# V8 Task 4: Z-Chase vanish pursuit on a launched rival
	"vanish_pursuit_enabled": "Z-Chase Vanish Pursuit (dash onto a launched rival)",
	"perfect_dodge_enabled": "Perfect Dodge (SHADOW STEP) on DASH evade",
	# V9 Wave 1: quality authority + A/B platform switches
	"quality_user_locked": "Lock My Quality Tier (ignore auto + thermal)",
	"default_quality_high": "Default Fresh Boot To HIGH",
	"ab_hud_lock_clustered": "A/B: Cluster HUD Above Lock-On",
	"ab_jump_air_step": "A/B: Air-Step Double Jump",
	"ab_superdash_dedicated_btn": "A/B: Dedicated Superdash Button",
	"ab_art_split_buttons": "A/B: Split Art Buttons",
	# V9 Wave 1: gameplay / HUD switches
	"free_roam_enabled": "Free Roam (rival passive)",
	"hud_minimap_enabled": "HUD Minimap",
	"hud_dev": "Dev HUD (debug text, nameplates, minimap)",
	"ai_anti_spam_enabled": "Rival Anti-Spam Attack Gate",
	"tap_auto_combo_enabled": "Tap Auto-Combo Assist",
	# V9 Wave 1: 9 independent VFX switches
	"vfx_comic_impact": "VFX: Comic Impact Burst",
	"vfx_low_hp_break": "VFX: Low-HP BREAK Lines",
	"vfx_slash_arcs": "VFX: Slash Arcs",
	"vfx_cel_smoke": "VFX: 2-Tone Cel Smoke",
	"vfx_afterimages": "VFX: Dash Afterimages",
	"vfx_sigil_rings": "VFX: Step Sigil Rings",
	"vfx_water_floor": "VFX: Anime Water Floor",
	"vfx_pillar_debris": "VFX: Pillar Debris",
	"vfx_hitstop_shake": "VFX: Hitstop Camera Shake",
	"anim_stepped_12fps":         "12-FPS Stepped Anime Pose (Tab 8)",
	"strive_cel":                 "Strive cel: threshold + bias map (OFF = legacy cut)",
	"fighter_key_enabled":        "Per-fighter key light (OFF = every fighter uses the arena key)",
	"tone_ramp_enabled":          "Tone ramp cel (OFF = hard cut)",
	"pendulum_enabled":           "Pendulum timing on attack clips",
	"auto_update":                "OTA auto update on boot (OFF = ask first)",
	"a4_lock_shadow":             "A4: key shadow + head basis stay locked while a drawing holds",
	"tonemap_linear":             "Linear tonemap (OFF = ACES, the shipped look)",
	"ai_habit_adapt_enabled":     "Rival Habit Adaptation (Tab 8)",
	# V10 Wave 4 (Tab 8): device feedback + colour grading switches.
	"haptics_enabled":           "Haptics (Vibration Feedback)",
	"reduce_flash":              "Reduce flashing (no full-screen hit pictures, weaker white flashes)",
	"lut_grading_enabled":       "LUT Colour Grading",
	"trailer_minimal_hud":       "Trailer Mode: Hide All HUD (H)",
	# Block 2A: Void Wanderer loadout.
	"perf_overlay":              "Performance Overlay (also 3-finger tap)",
	"perf_governor_enabled":     "Adapt To Phone + Heat (scale, shading, cap)",
	"tuner_pauses_combat":       "Live Tuner: pause the duel while it is open (OFF = it docks left and the duel runs)",
	"perf_auto_bench":           "Auto benchmark a new build once the phone is idle (saves to Documents/ssz_bench)",
	"use_demo_fighter":          "Player model: ON = demo_fighter.glb, OFF = hero.glb",
	"demo_maskless_head":        "Void Wanderer: Maskless Head",
	"demo_unarmed_gauntlets":    "Unarmed: punches and fists (OFF = sword)",
	"npr_terminator_enabled":    "Anime Terminator Line",
	"fx_lights_enabled":         "VFX Fake Lights (spells, clashes, parries)",
	"fx_hit_flash_enabled":      "Hit Flash (2-3 frame flat colour)",
	"fx_blob_shadow_enabled":    "Blob Shadows",
	"ic2_cast_shadow":           "Ink v2: a drawn black figure as the shadow",
	"fx_beat_grades":            "Beat Grades (colour cuts on big moments)",
	"fx_blood_crimson":          "Blood: crimson (OFF = ink black)",
	"fx_speed_lines":            "Speed Tunnel (streaks when dashing and flying)",
	"hud_hide_tune":             "HUD: hide the [ TUNE ] pill while a fight is on (MENU still opens the tuner)",
	"display_request_max":       "Ask Android for the highest screen refresh rate (fps cap unchanged)",
	"low_scale_055":             "LOW tier: render scale 0.55 in Gothic Eclipse, the slowest arena (softer, cheaper)",
	"model_on_ground":           "Third person: the player stands on the floor (OFF = the old floating height)",
	"own_moves":                 "Roster fighters use their own movement clips (OFF = the shared set)",
	"menu_at_start":             "Start in the main menu (OFF = straight into a fight)",
	"teach_seen":                "Teaching fight: has been offered (OFF = offer it again at the next start)",
	"menu_rival_random":         "Menu: random rival",
	"pc_fullscreen":             "PC: full screen (F11)",
	"fighter_stats":             "Fighters fight with their own numbers and trait (data/fighter_stats.json; OFF = all the same)",
	"menu_show_bosses":          "Fighter select: also show the bosses Ink-Vein Oni and Eclipse Sovereign",
	"perf_vsync_only":           "At full screen rate let the screen alone pace frames (no second limiter)",
	"perf_low_occluder_fade":    "LOW tier: walls in front of you fade (OFF = cheaper, walls can hide the fight)",
	"perf_low_arena":            "LOW tier: cheaper arena shader (same look, no film grain on walls and floor)",
	"perf_low_simple_cel":       "LOW tier: simple fighter shading (no painted folds, tone ramp, gloss; cheaper)",
}

const TUNING_DEFAULTS: Dictionary = {
	"trailer_minimal_hud": false,
	"lut_strength": 0.45, "ink_cut_duration_ms": 720.0,
	"fpp_show_torso": false, "fpp_arms_always": true, "low_fighter_ink": true, "vrm_low_full_mesh": true, "fighter_back_blades": true, "fighter_back_blades_low": true, "face_lit_bias": 0.3, "fpp_orb_scale": 0.18, "fpp_orb_drop_m": 0.05, "cam_view_lock": 1.0, "fpp_cast_forward_m": 0.66, "fpp_cast_drop_m": 0.14, "magic_release_fwd_m": 0.9, "fx_word_floor_px": 96.0, "fx_dome_max_scale": 2.0, "fx_flame_aura_width": 0.8, "ui_victory_s": 1.6, "cam_whip_s": 0.12, "cam_whip_fov": 9.0, "cam_btn_hold_s": 0.45,
	"cam_zone_hysteresis": 0.4, "cam_zone_default_size": 8.0, "cam_zone_default_blend": 0.22,
	"cam_fpp_enter_radius": 3.5, "cam_fpp_exit_radius": 6.5, "cam_fpp_min_hold": 2.0, "cam_fpp_after_s": 1.0, "cam_fpp_lock_dwell_s": 0.75, "cam_fpp_max_height_diff": 3.0,
	"cam_show_fpp_ring": true, "cam_fpp_face_rival": true,
	"world_arena_radius_0": 92.0, "world_arena_radius_1": 92.0, "world_arena_radius_2": 92.0, "ai_leash_radius": 40.0,
	"anime_step_fps": 12.0, "hitstop_light_f": 6.0, "hitstop_heavy_f": 12.0, "hitstop_parry_f": 15.0, "shake_px_light": 12.0, "shake_px_heavy": 24.0, "shake_px_parry": 34.0, "shake_f_light": 5.0, "shake_f_heavy": 6.0, "shake_f_parry": 8.0, "fx_onebit_heavy_f": 2.0, "fx_onebit_parry_f": 4.0, "fx_hud_shards": 7.0, "beat_parry_dist": 1.85, "beat_parry_fov": 40.0, "beat_parry_dutch": 6.0, "beat_parry_f": 13.0, "beat_parry_side": 0.6, "beat_guard_dist": 2.0, "beat_guard_fov": 42.0, "beat_guard_f": 10.0, "beat_return_s": 0.165, "beat_cooldown_s": 1.3, "cel_shadow_cut": 0.42, "ink_outline_width": 0.018, "test_time_scale": 1.0,
	"enemy_damage": 55.0, "player_damage_mult": 1.0, "posture_damage_mult": 1.0,
	"hitstop_scale": 1.0, "shake_scale": 1.0,
	"parry_window": 0.24, "super_parry_window": 0.09, "combo_grace": 1.4,
	"ko_slowmo_scale": 0.28, "ko_slowmo_time": 0.55, "hurt_vignette": 0.55,
	"dmg_number_size": 1.0,
	"quality_tier": 1, "render_scale": 0.85,
	"sdf_face_softness": 0.06, "vertex_shadow_bias": 1.0, "outline_dist_scale": 1.0,
	"wall_run_speed": 26.0, "wall_run_gravity_scale": 0.15, "wall_kick_force": 18.0,
	"move_run_speed": 16.0, "move_near_share": 0.7, "move_near_m": 14.0, "hit_step_light_m": 1.4, "hit_step_swipe_m": 1.9, "hit_step_heavy_m": 2.3, "hit_back_m": 0.35, "hit_slack_m": 0.22, "hit_turn_deg": 50.0, "hit_arm_m": 0.6, "hit_react": 1.0, "new_hits": true, "face_bend": 1.0, "face_whip": 1.0, "face_arm_m": 0.75, "feint_out_px": 24.0, "feint_back_px": 24.0, "feint_fake_f": 5.0, "feint_spin_f": 15.0, "feint_fooled_s": 0.5, "feint_jab_f": 8.0, "parry_touch_f": 6.0, "parry_answer_f": 12.0, "rival_kick_every": 4.0, "rival_kick_damage": 1.2, "stop_light_f": 4.0, "stop_heavy_f": 10.0, "stop_parry_f": 8.0, "stop_tremble_cm": 2.0, "fx_sparkle": 0.35, "motion_fps": 60.0, "close_fight": true, "grab_reach_m": 1.6, "grab_step_m": 1.5, "grab_reach_f": 10.0, "grab_rest_s": 0.2, "grab_pull_px": 56.0, "grab_catch_f": 5.0, "grab_hold_s": 1.1, "grab_damage": 1.0, "grab_throw_ms": 17.0, "grab_slip": 0.12, "grab_cooldown_s": 0.6, "rival_grab": 0.16, "rival_grab_every_s": 6.0, "rival_grab_warn_s": 0.42, "rival_grab_damage": 1.7, "grab_escape_s": 0.5, "big_hold_s": 0.1, "trick_director": true, "trick_gap_s": 8.0, "trick_rest_s": 16.0, "trick_quiet_s": 20.0, "trick_comeback": 0.3, "trick_ink": 1.0, "trick_one_bit": 1.0, "trick_grade": 1.0, "trick_slash": 1.0, "trick_word": 1.0, "trick_shot": 1.0, "swipe_steps": true, "swipe_run_on": true, "step_back_m": 1.9, "step_back_s": 0.16, "step_gap_s": 0.42, "leap_back_ms": 9.0, "leap_up_ms": 9.0, "run_on_gap_m": 3.4, "turn_s": 0.26, "moves_for_all": true, "level_fakes": true, "level_fake_f": 8.0, "level_blow_f": 11.0, "level_wait_s": 0.14, "sweep_dmg": 0.8, "air_fight": true, "air_blows": 4.0, "air_wind_f": 7.0, "air_end_f": 14.0, "air_gap_f": 5.0, "air_dmg": 0.7, "air_end_dmg": 1.15, "air_spike_ms": 27.0, "air_side_ms": 19.0, "air_up_ms": 7.0, "air_reach_m": 3.6, "air_chase_m": 7.0, "air_chase_s": 0.26, "dive_ms": 21.0, "dive_reach_m": 7.5, "dive_from_m": 1.1, "dive_dmg": 1.0, "dash_preset": 0.0, "dash_a_m": 6.0, "dash_a_s": 0.22, "dash_b_m": 8.0, "dash_b_s": 0.30, "dash_c_m": 10.0, "dash_c_s": 0.40, "dash_cd_s": 0.25, "dash_brake_from": 0.45, "dash_gap_m": 1.5, "dash_evade_s": 0.20, "superdash_m": 14.0, "superdash_s": 0.42, "pc_mouse_look_sens": 0.18, "hand_signs": true, "sign_flick_dp": 26.0, "sign_pair_s": 0.3, "sign_gap_s": 0.2, "sign_wait_s": 4.0, "sign_damage": 1.0, "sign_mana_burst": 14.0, "sign_burst_m": 5.0, "sign_mana_fang": 16.0, "sign_fang_m": 18.0, "sign_fang_s": 0.34, "sign_mana_edge": 25.0, "sign_edge_s": 12.0, "sign_edge_mult": 1.35, "sign_mana_toll": 45.0, "sign_call_s": 0.7, "sign_call_push": 11.0, "sign_toll_s": 10.0, "sign_toll_rest_s": 20.0, "sign_toll_dmg": 75.0, "sign_toll_warn_s": 0.85, "sign_toll_gap_s": 0.9, "sign_toll_stay_s": 0.45, "sign_toll_wide_m": 1.35, "sign_toll_speed": 4.0,
	"water_wave_height": 0.12,
	"immortal_mode": false, "show_damage_numbers": true,
	"show_combo_counter": true, "auto_lock_on": true,
	"auto_quality": true, "wall_run_enabled": true, "water_floor_enabled": false,
	"unlock_all_shortcuts": false,
	"boss_phase2_enabled": true, "boss_phase2_speed_mult": 1.22,
	"seinen_hud_enabled": true,
	"sfx_enabled": true, "sfx_volume": 0.75, "music_volume": 0.75, "music_duck_heavy_db": 7.0, "music_duck_ko_db": 20.0,
	# V9 Wave 1: the guard is OFF by default so a fresh boot is never dragged to LOW.
	"thermal_guard_enabled": false, "thermal_fps_floor": 75.0,
	"quality_user_locked": false, "default_quality_high": false,
	"vanish_pursuit_enabled": true,
	"perfect_dodge_enabled": true,
	# A/B platform switches (all A = off)
	"ab_hud_lock_clustered": false, "ab_jump_air_step": false,
	"ab_superdash_dedicated_btn": false, "ab_art_split_buttons": false,
	# Gameplay / HUD
	"free_roam_enabled": false, "hud_minimap_enabled": true, "hud_dev": false,
	"ai_anti_spam_enabled": true, "tap_auto_combo_enabled": true,
	# 9 independent VFX switches (all on by default)
	"vfx_comic_impact": true, "vfx_low_hp_break": true, "vfx_slash_arcs": true,
	"vfx_cel_smoke": true, "vfx_afterimages": true, "vfx_sigil_rings": true,
	"vfx_water_floor": true, "vfx_pillar_debris": true, "vfx_hitstop_shake": true,
	"impact_slash_enabled": true, "impact_slash_intensity": 1.0,
	"water_ripple_strength": 1.0,
	"cel_smoke_enabled": true, "cel_smoke_density": 1.0,
	"anim_stepped_12fps": true, "strive_cel": true, "fighter_key_enabled": true, "tone_ramp_enabled": true, "pendulum_enabled": true, "tonemap_linear": false, "auto_update": true, "a4_lock_shadow": true, "a4_hold_jab_l": 2.0, "a4_hold_cross_r": 2.0, "a4_hold_hook_heavy": 3.0, "a4_hold_cleave_arc": 3.0, "a4_key_pose": 1.0, "a4_smear": 0.5, "a4_smear_life": 0.04, "a4_smear_width": 0.14, "a4_impact_frames": 2.0,
	"ai_habit_adapt_enabled": true,
	# V10 Wave 4 (Tab 8) defaults
	"pc_fullscreen": true, "haptics_enabled": true, "haptic_light_ms": 18.0, "haptic_heavy_ms": 32.0, "haptic_parry_ms": 24.0, "haptic_ko_ms": 90.0, "haptic_strength": 2.0,
	"lut_grading_enabled": true,
	"buffer_window_ms": 240.0, "atk_swipe_px": 24.0, "atk_tap_ms": 220.0, "atk_bend_deg": 100.0,
	"touch_min_dp": 48.0, "touch_edge_dp": 16.0, "touch_gap_dp": 8.0, "touch_max_scale": 2.0, "touch_min_alpha": 0.2, "touch_step": 0.1,
	"teach_start_m": 11.0, "teach_windup_s": 0.9, "teach_slow": 0.05, "teach_hold_s": 0.35, "teach_pause_s": 0.9, "teach_end_s": 2.8, "teach_text_px": 32.0, "teach_ko_share": 0.12, "teach_seen": false,
	# Block 2A
	"perf_overlay": false,
	"fx_beat_grades": true, "display_request_max": true, "menu_show_bosses": false, "fighter_stats": true, "rival_hp_mult": 1.5, "run_hp_easy": 0.9, "run_hp_normal": 1.0, "run_hp_hard": 1.2, "run_dmg_easy": 40.0, "run_dmg_normal": 45.0, "run_dmg_hard": 55.0,
	"run_heal_easy": 0.5, "run_heal_normal": 0.45, "run_heal_hard": 0.3, "run_warn_easy": 1.3, "run_warn_normal": 1.18, "run_warn_hard": 1.05, "run_grow": 0.06, "rival_counter_mult": 1.5, "contact_light_f": 5.0, "contact_heavy_f": 10.0, "own_moves": true, "model_on_ground": true, "moves_walk_share": 0.45, "menu_btn_h": 64.0, "menu_btn_gap": 10.0, "menu_pad": 28.0, "menu_text_scale": 1.0, "menu_ink_px": 5.0, "menu_shade": 0.9, "menu_grid_share": 0.58, "menu_cam_dist": 3.6, "menu_select_dist": 4.6, "menu_cam_yaw": 16.0, "menu_fade_s": 0.18, "menu_swap_s": 0.12, "menu_arena": 0.0, "menu_at_start": true, "menu_rival_random": true,
	"low_scale_055": true, "perf_fps_cap": 0.0, "perf_vsync_only": false, "perf_low_layers": 1.0, "perf_low_occluder_fade": true, "perf_low_simple_cel": false, "perf_low_arena": true,
	"fx_speed_lines": true, "fx_speed_strength": 0.7, "fx_speed_line_ms": 14.0, "fx_speed_flash_s": 0.15, "fx_speed_width": 0.5, "fx_speed_margin": 0.18, "fx_puff_scale": 0.0, "fx_hit_shards": 5.0, "c1_floor": 1.0, "hud_atk_ring_px": 96.0, "c1_occlude": 1.0, "c1_occlude_radius": 0.2, "c1_occlude_max": 0.9,
	"fighter_model": 1.0, "vrm_model": 0.0, "vrm_rival_model": 15.0, "fighter_blade_thick_cm": 4.0, "roster_face_rim": 0.15, "strive_threshold": 0.08, "strive_bias_strength": 0.3, "fighter_key_yaw": 0.0, "fighter_key_pitch": 0.0, "rival_key_yaw": 0.0, "rival_key_pitch": 0.0, "anime_hit_fps": 12.0, "vrm_face_mode": 0.0, "matcap_strength": 0.6, "fighter_ramp_set": 0.0, "rival_ramp_set": 0.0, "phase2_ramp_set": 1.0, "vrm_look_strength": 1.0, "ink_push_m": 0.04, "pendulum_hold": 0.42, "pendulum_burst_s": 0.12, "pendulum_strength": 0.8, "cam_cinematic_fov": 40.0, "vrm_hair_rim": 1.0, "vrm_black_floor": 0.07, "a5_blush": 0.9, "a5_under_eye": 0.7, "a5_forehead_shadow": 0.9, "a5_eye_pin": 1.0, "a5_lash_w": 0.004, "a5_core_shadow": 0.0, "a5_rim_shadow": 1.0, "a5_sil_width": 1.4, "sketch_boil_amp": 0.004, "sketch_boil_fps": 8.0, "sketch_line_noise": 0.6, "sketch_grain": 0.5, "sketch_lines": 0.5, "sketch_sat": 0.7, "a5_aura": 1.0, "a5_charge_lines": 0.6, "a5_ground_cracks": 1.0, "a5_cutin_fov": 40.0, "a5_cutin_roll": 9.0, "a5_cutin_hold": 5.0, "a5_motes": 0.8, "a5_mote_count": 110.0, "a5_mote_glow": 0.7, "a5_wind": 1.0, "a5_debris": 0.6, "a5_sky_paint": 1.0, "a5_world_desat": 0.35, "a5_flat_shadow": 0.6, "vrm_expr_strength": 1.0, "vrm_blink_s": 3.4, "vrm_hull_cull": 0.4, "vrm_spring_joints": 24.0, "vrm_albedo": 0.0, "vrm_fist_curl": 1.0, "vrm_hand_outline": 1.4, "vrm_fpp_hand_scale": 2.2, "vrm_fpp_arm_drop": 28.0, "vrm_fpp_arm_spread": 14.0, "magic_mode": 1.0, "magic_hold_s": 1.6, "magic_curve": 1.0, "magic_th1": 0.3, "magic_th2": 0.65, "magic_th3": 0.95, "magic_dmg_growth": 1.4,
	"magic_mana_growth": 1.6, "magic_blast_radius": 3.2, "magic_fire_burn_s": 3.0, "magic_water_slow_s": 3.0, "magic_fire_size": 0.8,
	"magic_fire_size_max": 2.8, "magic_fire_speed": 42.0, "magic_fire_speed_max": 62.0, "magic_fire_dmg": 120.0, "magic_fire_mana": 16.0,
	"magic_water_size": 1.0, "magic_water_size_max": 2.6, "magic_water_speed": 34.0, "magic_water_speed_max": 52.0, "magic_water_dmg": 90.0,
	"magic_water_mana": 12.0, "magic_air_size": 0.7, "magic_air_size_max": 1.8, "magic_air_speed": 64.0, "magic_air_speed_max": 100.0,
	"magic_air_dmg": 80.0, "magic_air_mana": 10.0, "magic_stone_size": 1.0, "magic_stone_size_max": 3.2, "magic_stone_speed": 28.0,
	"magic_stone_speed_max": 46.0, "magic_stone_dmg": 140.0, "magic_stone_mana": 18.0,
	"gore": 0.35, "gore_bone_s": 1.2, "studio_me": 1.0, "studio_eyes": 0.0, "studio_lips": 0.0, "studio_mood": 1.0, "studio_rival": 2.0, "look4": false, "look4_land": true, "look4_timing": 1.0, "look4_hold": 0.0, "look4_flat": 1.0, "look4_hair": 1.0, "look4_tufts": 1.0, "look4_favour": 1.0, "look4_fit": 1.0, "look4_flex": 1.0, "look4_tear": 1.0, "look4_shapes": 1.0,
	"fx_blood_level": 1.0, "fx_blood_crimson": false, "fx_blood_pool_s": 14.0,
	"fx_slam_speed": 7.0, "fx_slam_hold": 0.4, "fx_slam_crack_s": 10.0, "fx_slam_crack_size": 4.0, "fx_slam_chunks": 8.0,
	"cam_drama": 0.8, "cam_shot_gap": 2.0, "punch_dash_ghosts": 2.0,
	"ink_sketch": false, "ink_comic": false, "ink_v2": false, "menu_compare_flip": false, "pvp_online": true,
	"menu_compare_gap": 1.7, "menu_compare_dist": 5.0, "menu_compare_flip_s": 1.6, "ic2_front": 1.1, "ic2_black": 0.3, "ic2_cloth_min": 0.012, "ic2_dark_gain": 4.0, "ic2_rim_side": 1.0, "ic2_shadow": 0.22, "ic2_brush": 0.12, "ic2_brush_n": 9.0, "ic2_contour": 0.45, "ic2_mute": 0.42, "ic2_shade": 0.52, "ic2_steps": 0.9, "ic2_detail": 0.0,
	"ic2_rim_px": 3.0, "ic2_rim_break": 0.25, "ic2_line_px": 4.2, "ic2_uneven": 0.45, "ic2_line_dark": 0.8, "ic2_crack_m": 3.4, "ic2_crack_w": 0.05, "ic2_crack_split": 0.6,
	"ic2_wall_foot": 1.1, "ic2_strokes": 5.0, "ic2_stroke_lit": 0.16, "ic2_stroke_dark": 0.5, "ic2_pool_m": 7.5, "ic2_pool_out_m": 17.0, "ic2_haze_m": 38.0, "ic2_haze": 0.55, "target_glow": 0.8, "target_mirror": 0.6, "target_haze": 0.5, "target_shafts": 0.0, "target_beams": 0.4, "target_grade": 0.6, "target_halo": 0.35, "target_grain": 0.05, "target_vignette": 0.35, "target_rush": 1.0, "target_heartbeat": 1.0, "target_key": 1.8, "target_rim": 2.2, "target_rim_w": 0.40,
	"target_edge": 1.0, "target_edge_px": 2.8, "target_pool": 1.0, "target_uncover": 0.95, "target_throw_rest": 0.4, "target_part_0": 0.55, "target_part_1": 0.85, "target_part_2": 0.5, "target_life": 1.0, "target_wind": 1.0, "target_metal": 1.0, "target_metal_dark": 0.5, "target_scratch": 0.8, "target_dent": 0.6, "target_worn": 1.0, "target_cam_dist": 2.35, "target_cam_min": 2.1, "target_cam_far": 2.6, "target_cam_height": 1.0, "target_cam_side": 0.9, "target_push": 7.0, "target_hud": 0.25, "target_smear": 1.0, "target_smear_life": 0.09, "target_smear_width": 0.26, "target_face_asym": 1.0, "target_face_lines": 1.0, "target_face_far": 0.075, "target_face_shapes": 1.0, "target_face_fit": 1.0, "cam_fight": true, "weapon_size": 1.25, "weapon_tilt": 52.0, "wall_run_new": true, "wall_speed": 18.0, "wall_time_s": 2.2, "wall_hop": 5.5, "wall_gravity": 7.5, "wall_press_s": 0.10, "wall_climb_s": 0.9, "wall_climb_speed": 9.0, "wall_lean_deg": 50.0, "wall_cam_deg": 12.0, "wall_kick": 13.0, "wall_kick_up": 9.5, "wall_strike_m": 12.0, "world_court": true, "target_comic": true, "target_lines": 1440.0, "borrowed_cloth": 0.72, "eyes_carry": 1.0, "eyes_level_deg": -14.0, "eyes_long_arm": 3.0, "target_blend": 1.0, "target_feet": 1.0, "target_step_lift": 0.09, "target_face_rival": 1.0, "target_guard_wait_s": 0.11, "target_taunt_s": 7.0, "target_restless_s": 2.6, "target_throw": 24.0, "target_ko_s": 1.5, "target_cam_charge": 76.0, "target_impact_frames": 2.0, "target_impact_s": 0.05, "target_impact_lines": 1.0, "target_impact_lines_s": 0.32, "target_dust": 1.0, "target_burst_light": 0.6, "target_burst_heavy": 1.3, "reduce_flash": false, "guard_push": 5.0, "target_tired_share": 0.25, "target_blast_shake": 0.012, "target_updraft": 34.0, "target_fpp_cut": 0.16, "target_fpp_hands": 1.0, "target_face_cut": 0.14, "target_aura": 0.0, "target_dash": 1.0, "target_cloth_step": 1.0, "target_cloth_whip": 1.0, "target_cloth_pull": 1.0, "target_float": 0.0, "target_finish": 0.0, "target_debris": 1.0,
	"ic2_skyline": true, "ic2_brush_m": 3.0, "ic2_light": 0.14, "ic2_light_m": 5.0, "ic2_edge_w": 2.2,
	 "ic_outline_px": 2.6, "ic_rim_px": 1.5, "ic_dark_luma": 0.18, "ic_accent_sat": 0.3, "ic_accent_shade": 0.55, "ic_other_shade": 0.45,
	"ic_hatch_density": 26.0, "ic_hatch_width": 0.22, "ic_hatch_angle": 45.0, "ic_hatch_skin": 0.0, "ic_arena_hatch": 0.6, "ic_tile_m": 2.0, "ic_seam_m": 0.026, "ic_cracks": 0.35, "ic_pillar_w": 2.6, "ic_pillar_shade": 0.62,
	"hud_hide_tune": true, "perf_governor_enabled": true, "perf_auto_bench": true, "tuner_pauses_combat": true, "perf_scale_min": 0.6, "perf_scale_max": 1.0,
	"perf_remote_seconds": 5.0, "perf_remote_start_s": 6.0, "perf_remote_seed": 7000.0,
	"fpp_feel": 1.0, "cam_fight_dist": 2.7, "cam_wall_mid": 0.6, "cam_fight_far": 12.0, "cam_fight_across_near": 40.0, "cam_fight_across_far": 10.0, "cam_fight_charge": 62.0, "cam_fight_pitch": -5.0, "cam_fight_quick": 9.0, "cam_fight_wide": 0.86, "cam_fight_top": 0.84, "cam_fight_low": 0.94, "cam_fight_shoulder": 0.55, "cam_fight_open": 14.0, "cam_win_dist": 3.2, "cam_win_low": 0.16, "cam_shake_share": 0.45, "cam_roll_share": 0.3, "cam_shot_share": 0.5, "cam_tpp_dist": 3.0, "cam_tpp_height": 1.05, "cam_ground_follow": 1.0, "cam_tpp_fov": 54.0, "cam_shoulder_x": 1.0, "cam_pitch_down": 16.0, "cam_pitch_up": 12.0, "cam_pitch_down_air": 45.0, "cam_lock_min": 2.5, "cam_lock_far": 3.1, "cam_lock_cap": 4.2, "cam_air_pullout": 1.25, "cam_air_dist_max": 4.4, "cam_air_fov": 58.0, "cam_air_follow": 0.65, "cam_dash_fov": 62.0, "cam_fpp_fov": 82.0, "cam_kick_fov": 14.0, "cam_kick_in_s": 0.1, "cam_kick_out_s": 0.167, "cam_fov_max": 85.0, "cam_fpp_hide_m": 0.45, "cam_fpp_show_m": 0.55, "jump_apex_m": 2.6, "jump_launcher_m": 4.6, "player_gravity": 30.0, "fast_fall_mult": 1.35, "cam_lock_spread": 0.12,
	"cam_juggle_max_m": 12.0, "cam_juggle_from_m": 2.5, "cam_juggle_fov": 62.0, "cam_juggle_turn": 240.0, "cam_juggle_top": 0.66, "cam_juggle_edge": 0.86, "cam_juggle_low_m": 0.5, "cam_juggle_lead_s": 0.4, "cam_juggle_quick": 15.0, "cam_juggle_back": 4.0, "head_slide_s": 0.2,
	"use_demo_fighter": false, "demo_maskless_head": false, "demo_unarmed_gauntlets": true,
	"morph_shoulder_width": 0.0, "morph_torso_build": 0.0, "morph_jaw_sharpness": 0.0,
	"morph_chest_depth": 0.0, "morph_limb_bulk": 0.0, "morph_collar_flare": 0.0,
	"dent_light_depth": 0.055, "dent_heavy_depth": 0.14, "dent_radius": 0.35, "dent_rebound_ms": 180.0,
	"dual_cast_hold_ms": 180.0, "dual_cast_charge_rate": 0.85,
	"dual_cast_ik_spread_m": 0.42, "dual_cast_tremor_amp": 0.018,
	"deflect_riposte_mult": 1.35,
	# Anime key light
	"light_cam_follow": 0.7, "light_key_yaw_offset": 35.0, "light_key_pitch": 40.0,
	"light_key_smooth": 12.0, "light_backlit_boost": 0.5,
	"npr_shadow_floor": 0.04, "npr_band_softness": 0.01,
	"npr_terminator_enabled": true, "npr_terminator_width": 0.05,
	"npr_rim_width": 0.3, "npr_rim_strength": 1.4, "npr_mid_tone": 0.0, "npr_rim_flat_guard": 1.0, "npr_hair_ring_width": 0.07, "npr_hair_ring_strength": 0.45, "npr_hair_ring_pos": 0.55, "ref_saturation": 1.0, "ref_shadow_flat": 0.0, "ref_shadow_tone": 0.08, "ref_shadow_blue": 0.35, "ref_arena_bright": 0.4, "ref_shaft_strength": 0.55, "ref_fold_strength": 0.0, "ref_fold_thr": 0.85,
	"npr_outline_px": 1.4, "npr_outline_min_px": 0.75, "npr_outline_max_px": 3.0,
	"npr_outline_tint": 0.03, "fx_max_screen": 0.3, "fx_step_fps": 12.0, "arena_bake_ms": 4.0,
	"punch_smear_frames": 1.0, "punch_smear_len": 0.8, "fpp_smear_len": 0.12, "cam_clear_m": 0.2, "fx_lens_clear_m": 1.0, "cam_lock_center": 0.6, "punch_boil": 0.008,
	"punch_ghosts": 3.0, "punch_ghost_size": 1.0, "punch_ghost_fade": 0.14, "punch_chain_s": 0.45,
	"punch_burst_size": 1.4, "punch_smoke_size": 0.25, "punch_light_mult": 0.15, "punch_line_mult": 1.0, "fpp_punch_kick": 1.0, "fpp_near_cut": 0.47, "fpp_outline_mult": 1.5, "fpp_sleeve_cap_m": 0.14, "fpp_outline_taper_m": 0.30, "fpp_outline_taper_min": 0.4,
	"cloak_max_lift": 48.0, "cloak_snap_m": 1.5,
	"fx_lights_enabled": true, "fx_light_strength": 1.0, "fx_light_radius": 8.0,
	"fx_light_attack_ms": 60.0, "fx_light_decay_ms": 420.0,
	"fx_hit_flash_enabled": true, "fx_hit_flash_strength": 0.85,
	"ic2_cast_shadow": true, "fx_blob_shadow_enabled": true, "fx_blob_shadow_alpha": 0.55, "fx_blob_shadow_size": 1.0,
	# Last tier whose look defaults were applied (hidden; no Tab 8 row).
	"tier_stamp_npr": -1,
}

# =============================================================================
#  FEEL EVENTS (V10 Wave 4)
#  Canonical FeelDirector payloads. Key set is HARD LOCKED by
#  data/wave4_contract.md §3 - every entry carries all 13 keys, in this order,
#  with flash_kind enum-locked to "none"|"white"|"inverted"|"cyan_edge"|
#  "red_white"|"crimson_vignette". Read with get_feel_event().
# =============================================================================
# Hitstop hierarchy (GPT Roast lock): normal heavies stay crisp at 5f so the
# rhythm is never bogged down. Strong silhouette freezes are reserved for
# climax beats only - perfect_dodge 8f < finisher 16f < ko 24f - while the 4f
# parry clang is Phase A and leads straight into the Ink Cut.
# "ink_cut_crack" is the 3f / 50 ms razor anticipation freeze that opens it.
const FEEL_EVENTS: Dictionary = {
	"light_hit": {
		"hitstop_f": 3, "shake_frac": 0.004, "shake_f": 6, "flash_f": 1, "flash_kind": "white", "burst": 1.0, "lines": 8, "kick_deg": 0.9,
		"cam_zoom": 0.0, "zoom_f": 0, "slow_scale": 1.0, "slow_ms": 0,
		"sfx_cue": "hit_light", "sfx_slow_variant": "hit_light_slow",
		"haptic_ms": 18, "haptic_strength": 0.25,
	},
	"heavy_hit": {
		"hitstop_f": 5, "shake_frac": 0.010, "shake_f": 10, "flash_f": 2, "flash_kind": "white", "burst": 1.45, "lines": 12, "kick_deg": 2.0,
		"cam_zoom": 0.02, "zoom_f": 6, "slow_scale": 1.0, "slow_ms": 0,
		"sfx_cue": "hit_heavy", "sfx_slow_variant": "hit_heavy_slow",
		"haptic_ms": 32, "haptic_strength": 0.45,
	},
	"parry": {
		"hitstop_f": 4, "shake_frac": 0.016, "shake_f": 14, "flash_f": 1, "flash_kind": "inverted",
		"cam_zoom": 0.03, "zoom_f": 8, "slow_scale": 0.35, "slow_ms": 90,
		"sfx_cue": "parry_ring", "sfx_slow_variant": "parry_ring_slow",
		"haptic_ms": 24, "haptic_strength": 0.55,
	},
	"perfect_dodge": {
		"hitstop_f": 8, "shake_frac": 0.0, "shake_f": 0, "flash_f": 2, "flash_kind": "cyan_edge",
		"cam_zoom": 0.04, "zoom_f": 10, "slow_scale": 0.25, "slow_ms": 140,
		"sfx_cue": "dodge_shadow", "sfx_slow_variant": "dodge_shadow_slow",
		"haptic_ms": 26, "haptic_strength": 0.60,
	},
	"finisher": {
		"hitstop_f": 16, "shake_frac": 0.024, "shake_f": 20, "flash_f": 3, "flash_kind": "red_white",
		"cam_zoom": 0.06, "zoom_f": 14, "slow_scale": 0.20, "slow_ms": 260,
		"sfx_cue": "finisher_cut", "sfx_slow_variant": "finisher_cut_slow",
		"haptic_ms": 60, "haptic_strength": 0.85,
	},
	"ko": {
		"hitstop_f": 24, "shake_frac": 0.032, "shake_f": 30, "flash_f": 4, "flash_kind": "white",
		"cam_zoom": 0.08, "zoom_f": 18, "slow_scale": 0.28, "slow_ms": 550,
		"sfx_cue": "ko_gong", "sfx_slow_variant": "ko_gong_slow",
		"haptic_ms": 90, "haptic_strength": 1.00,
	},
	"ink_cut_crack": {
		"hitstop_f": 3, "shake_frac": 0.018, "shake_f": 12, "flash_f": 1, "flash_kind": "white",
		"cam_zoom": 0.08, "zoom_f": 16, "slow_scale": 0.5, "slow_ms": 50,
		"sfx_cue": "ink_cut_crack", "sfx_slow_variant": "ink_cut_crack_slow",
		"haptic_ms": 28, "haptic_strength": 0.85,
	},
}

# =============================================================================
#  DIFFICULTY PRESETS (V10 Wave 4)
#  WARRIOR is the 1.0x baseline: damage_taken_mult 1.0, telegraph_scale 1.2,
#  ink_cut_ms 810. Every other rung is measured against it. Keys are locked by
#  data/wave4_contract.md; read the live one with get_active_preset().
# =============================================================================
const DIFFICULTY_PRESETS: Dictionary = {
	"APPRENTICE": {
		"id": "APPRENTICE", "reaction_ms": 400, "decision_noise": 0.30,
		"feint_resistance": 0.0, "aggression": 0.30, "pattern_memory": 0,
		"telegraph_scale": 1.4, "ink_cut_ms": 900.0, "damage_taken_mult": 0.75,
		"parry_window_ms": 220.0, "input_assist": true,
	},
	"WARRIOR": {
		"id": "WARRIOR", "reaction_ms": 200, "decision_noise": 0.15,
		"feint_resistance": 0.3, "aggression": 0.50, "pattern_memory": 2,
		"telegraph_scale": 1.2, "ink_cut_ms": 810.0, "damage_taken_mult": 1.0,
		"parry_window_ms": 190.0, "input_assist": true,
	},
	"MASTER": {
		"id": "MASTER", "reaction_ms": 120, "decision_noise": 0.05,
		"feint_resistance": 0.6, "aggression": 0.70, "pattern_memory": 4,
		"telegraph_scale": 1.0, "ink_cut_ms": 720.0, "damage_taken_mult": 1.25,
		"parry_window_ms": 165.0, "input_assist": false,
	},
	"SEINEN": {
		"id": "SEINEN", "reaction_ms": 60, "decision_noise": 0.00,
		"feint_resistance": 0.9, "aggression": 0.85, "pattern_memory": 6,
		"telegraph_scale": 0.85, "ink_cut_ms": 600.0, "damage_taken_mult": 1.5,
		"parry_window_ms": 140.0, "input_assist": false,
	},
}

# The live rung. WARRIOR is the 1.0x default so a fresh save is never silently
# harder or softer than the authored baseline.
var active_difficulty_preset: String = "WARRIOR"

func set_active_preset(preset_id: String) -> bool:
	var wanted: String = preset_id.strip_edges().to_upper()
	if not DIFFICULTY_PRESETS.has(wanted):
		return false
	active_difficulty_preset = wanted
	return true

func get_active_preset() -> Dictionary:
	var key: String = active_difficulty_preset
	if not DIFFICULTY_PRESETS.has(key):
		key = "WARRIOR"
	return (DIFFICULTY_PRESETS[key] as Dictionary).duplicate(true)

static func get_feel_event(event_id: String) -> Dictionary:
	if not FEEL_EVENTS.has(event_id):
		return {}
	return (FEEL_EVENTS[event_id] as Dictionary).duplicate(true)

# =============================================================================
#  DEVICE QUALITY TIERS
#  The panel can be 120 Hz and the GPU still cannot feed it. Each tier is a
#  complete preset; render_scale is what the tier stamps and what the viewport
#  actually uses, so a user can pick a tier and then fine-tune the one number
#  that matters. msaa: 0 = off, 1 = 2x. debris = simultaneous rubble chunks.
#  cheap = one cloud band, flat floor half-tone, no lit edge lip (painted floor
#  and ink outlines stay). Provisional until the phone A/B runs are in.
# =============================================================================
const QUALITY_TIERS: Array = [
	{"label": "LOW",   "scale": 0.65, "msaa": 0, "shadow": false, "fog": false, "outline": false,  "afterimage": false, "debris": 8,  "cheap": true},
	{"label": "MID",   "scale": 0.85, "msaa": 0, "shadow": false, "fog": true,  "outline": true,  "afterimage": false, "debris": 16, "cheap": false},
	{"label": "HIGH",  "scale": 0.92, "msaa": 1, "shadow": false, "fog": true,  "outline": true,  "afterimage": true,  "debris": 28, "cheap": false},
	{"label": "ULTRA", "scale": 1.00, "msaa": 1, "shadow": false, "fog": true,  "outline": true,  "afterimage": true,  "debris": 28, "cheap": false},
	# How the game should look, without a budget (target_look.gd). Only ever chosen by hand; wears Ink v2 whatever the switch says.
	{"label": "TARGET", "scale": 1.00, "msaa": 2, "shadow": false, "fog": true, "outline": true,  "afterimage": true,  "debris": 28, "cheap": false},
]

const TARGET_TIER: int = 4

func tier_profile(tier: int) -> Dictionary:
	return QUALITY_TIERS[clampi(tier, 0, QUALITY_TIERS.size() - 1)]

func tier_label(tier: int) -> String:
	return str(tier_profile(tier).get("label", "MID"))

# Pick a tier from the actual GPU, not from the panel refresh rate.
# Adreno 618 (Redmi Note 10 Pro) is a LOW device even though its panel is 120 Hz.
func detect_quality_tier() -> int:
	var adapter: String = RenderingServer.get_video_adapter_name().to_lower()
	var os_name: String = OS.get_name()

	if os_name == "iOS" or adapter.contains("apple m"):
		return 3
	for frag in ["adreno (tm) 7", "adreno (tm) 8", "mali-g7", "mali-g9", "xclipse", "immortalis", "rtx", "radeon rx"]:
		if adapter.contains(frag):
			return 2
	if os_name in ["Linux", "Windows", "macOS"]:
		return 1
	for frag in ["adreno", "mali-g5", "mali-g6", "powervr", "img gpu"]:
		if adapter.contains(frag):
			return 0
	return 1

# A save written by any earlier build can be missing keys, or hold a value of the
# wrong type (a string, a nested dict). Every read and write path funnels through
# here first, because the V4 phone crash was exactly this: load_from_disk() read
# parsed["tuning"] straight out of a pre-V3 profile and aborted PlayerController
# ._ready() mid-way, leaving the camera inside the mesh.
func ensure_tuning(src: Dictionary = {}) -> void:
	if typeof(tuning) != TYPE_DICTIONARY:
		tuning = {}
	for k in TUNING_DEFAULTS.keys():
		if not tuning.has(k):
			tuning[k] = TUNING_DEFAULTS[k]
	for k in src.keys():
		if TUNING_DEFAULTS.has(k) and typeof(src[k]) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
			tuning[k] = src[k]

# Share of the full-screen art layers (motes, debris, shafts, painted sky) this tier draws: Tab 8 perf_low_layers on LOW, else all.
func low_layer_share() -> float:
	return clampf(tuning_get("perf_low_layers", 1.0), 0.0, 1.0) if quality_tier_index() == 0 else 1.0

func quality_tier_index() -> int:
	var v = tuning.get("quality_tier", 2)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
		return clampi(int(round(float(v))), 0, QUALITY_TIERS.size() - 1)
	return 2

# True once this profile has chosen a tier (auto-detect, user lock or the once-only
# manual fallback). A fresh profile still needs a sane starting rung.
var _quality_stamped: bool = false

# A/B fresh-boot fallback: MID unless the HIGH-on-boot switch is on.
func auto_quality_fallback_tier() -> int:
	return 2 if tuning_bool("default_quality_high", false) else 1

# Auto mode stamps the detected tier at boot. Turning the box off keeps whatever
# the user picked, which is the whole point of having the box. A user-locked tier
# is never overwritten by anything: not boot detection, not a save/load round-trip.
func refresh_auto_quality(stamp_scale: bool = true) -> void:
	ensure_tuning()
	if tuning_bool("quality_user_locked", false):
		_quality_stamped = true
		return
	if not tuning_bool("auto_quality", true):
		# Manual mode on a fresh profile: stamp the A/B fallback exactly once,
		# then leave every later user choice alone.
		if not _quality_stamped:
			var fallback: int = auto_quality_fallback_tier()
			tuning["quality_tier"] = fallback
			if stamp_scale:
				tuning["render_scale"] = float(tier_profile(fallback)["scale"])
			_quality_stamped = true
		return
	tuning["quality_tier"] = detect_quality_tier()
	_quality_stamped = true
	if stamp_scale:
		tuning["render_scale"] = float(tier_profile(quality_tier_index())["scale"])

func _ready() -> void:
	refresh_auto_quality()

var tuning: Dictionary = TUNING_DEFAULTS.duplicate(true)

# On the TARGET tier these values come from sliders of its own; the other tiers never see them.
const TARGET_OWN: Dictionary = {"cam_tpp_dist": "target_cam_dist", "cam_lock_min": "target_cam_min", "cam_lock_far": "target_cam_far", "cam_tpp_height": "target_cam_height", "cam_shoulder_x": "target_cam_side",
	"a4_smear": "target_smear", "a4_smear_life": "target_smear_life", "a4_smear_width": "target_smear_width", "a5_debris": "target_float", "a5_aura": "target_aura", "fpp_near_cut": "target_fpp_cut", "vrm_fpp_hand_scale": "target_fpp_hands"}

func tuning_get(key: String, fallback: float = 0.0) -> float:
	if TARGET_OWN.has(key) and quality_tier_index() == TARGET_TIER:
		key = TARGET_OWN[key]
	var v = tuning.get(key, TUNING_DEFAULTS.get(key, fallback))
	if typeof(v) == TYPE_BOOL:
		return 1.0 if v else 0.0
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return float(v)
	return fallback

func tuning_bool(key: String, fallback: bool = false) -> bool:
	if key == "ink_v2" and quality_tier_index() == TARGET_TIER:
		return true
	var v = tuning.get(key, TUNING_DEFAULTS.get(key, fallback))
	if typeof(v) == TYPE_BOOL:
		return v
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return float(v) > 0.5
	return fallback

func reset_tuning() -> void:
	tuning = TUNING_DEFAULTS.duplicate(true)

# Rules that hold only for now (training, the teaching fight). They work like any slider, but a save stores the player's own value.
var _borrowed: Dictionary = {}

func borrow(values: Dictionary) -> void:
	for key in values:
		if not _borrowed.has(key):
			_borrowed[key] = tuning.get(key, TUNING_DEFAULTS.get(key))
		tuning[key] = values[key]

func give_back() -> void:
	for key in _borrowed:
		tuning[key] = _borrowed[key]
	_borrowed.clear()

var profiles: Dictionary = {
	"Profile_1": {
		"max_hp": 1000.0, "hp_regen": 15.0, "max_mana": 100.0, "mana_regen": 14.0,
		"physical_strength": 1.0, "base_power": 1.0, "step_mult": 1.15,
		"dash_style": 0, "afterimage_on": false, "aura_color": [0.95, 0.12, 0.18],
		"model_path": "res://models/hero.glb", "char_height": 1.0, "char_width": 1.0, "weapon_scale": 1.0, "slot_head": "HERO", "slot_veil": "HERO", "slot_upper": "HERO", "slot_lower": "HERO", "slot_weapon": "HERO"
	},
	"Profile_2": {
		"max_hp": 1350.0, "hp_regen": 20.0, "max_mana": 90.0, "mana_regen": 10.0,
		"physical_strength": 1.3, "base_power": 1.0, "step_mult": 1.0,
		"dash_style": 4, "afterimage_on": false, "aura_color": [0.85, 0.15, 0.25],
		"model_path": "res://models/boss_veil.glb", "char_height": 1.08, "char_width": 0.95, "weapon_scale": 1.15, "slot_head": "VEIL", "slot_veil": "VEIL", "slot_upper": "VEIL", "slot_lower": "VEIL", "slot_weapon": "VEIL"
	},
	"Profile_3": {
		"max_hp": 1100.0, "hp_regen": 16.0, "max_mana": 120.0, "mana_regen": 15.0,
		"physical_strength": 1.15, "base_power": 1.15, "step_mult": 1.35,
		"dash_style": 2, "afterimage_on": true, "aura_color": [1.0, 0.78, 0.15],
		"model_path": "res://models/hero.glb", "char_height": 0.94, "char_width": 1.05, "weapon_scale": 1.25, "slot_head": "VEIL", "slot_veil": "HERO", "slot_upper": "HERO", "slot_lower": "VEIL", "slot_weapon": "HERO"
	},
	"Profile_4": {
		"max_hp": 900.0, "hp_regen": 12.0, "max_mana": 160.0, "mana_regen": 20.0,
		"physical_strength": 0.95, "base_power": 1.45, "step_mult": 1.2,
		"dash_style": 5, "afterimage_on": false, "aura_color": [0.2, 0.9, 0.75],
		"model_path": "res://models/boss_veil.glb", "char_height": 1.04, "char_width": 0.92, "weapon_scale": 1.0, "slot_head": "HERO", "slot_veil": "VEIL", "slot_upper": "VEIL", "slot_lower": "HERO", "slot_weapon": "VEIL"
	}
}

var move_slots: Dictionary = {
	"Slot_1_Up": {"dir": "UP", "step_force": 14.0, "lunge_force": 18.0, "vertical_lift": 13.5, "dmg": 95.0, "posture": 45.0, "knockback": 6.0, "launch_y": 13.5, "roll_deg": 90.0},
	"Slot_2_Down": {"dir": "DOWN", "step_force": 12.0, "lunge_force": 22.0, "vertical_lift": -16.0, "dmg": 130.0, "posture": 65.0, "knockback": 10.0, "launch_y": -14.0, "roll_deg": -90.0},
	"Slot_3_Left": {"dir": "LEFT", "step_force": 16.0, "lunge_force": 16.0, "vertical_lift": 1.5, "dmg": 85.0, "posture": 35.0, "knockback": 5.0, "launch_y": 1.5, "roll_deg": 180.0},
	"Slot_4_Right": {"dir": "RIGHT", "step_force": 16.0, "lunge_force": 16.0, "vertical_lift": 1.5, "dmg": 85.0, "posture": 35.0, "knockback": 5.0, "launch_y": 1.5, "roll_deg": 0.0},
	"Slot_5_Diag_UL": {"dir": "DIAG_UL", "step_force": 15.0, "lunge_force": 20.0, "vertical_lift": 6.0, "dmg": 105.0, "posture": 50.0, "knockback": 8.0, "launch_y": 6.0, "roll_deg": 135.0},
	"Slot_6_Diag_UR": {"dir": "DIAG_UR", "step_force": 15.0, "lunge_force": 20.0, "vertical_lift": 6.0, "dmg": 105.0, "posture": 50.0, "knockback": 8.0, "launch_y": 6.0, "roll_deg": 45.0},
	"Slot_7_Burst": {"dir": "DIAG_DL", "step_force": 18.0, "lunge_force": 26.0, "vertical_lift": 0.0, "dmg": 140.0, "posture": 80.0, "knockback": 22.0, "launch_y": 4.0, "roll_deg": -35.0},
	"Slot_8_Counter": {"dir": "COUNTER", "step_force": 0.0, "lunge_force": 14.0, "vertical_lift": 2.0, "dmg": 190.0, "posture": 120.0, "knockback": 16.0, "launch_y": 5.0, "roll_deg": 20.0}
}

var spell_slots: Dictionary = {
	"Spell_Slot_1": {"sequence": "UP,UP", "step_force": 20.0, "vertical_hop": 4.5, "dmg": 145.0, "posture": 60.0, "proj_speed": 48.0, "color": [0.95, 0.15, 0.2]},
	"Spell_Slot_2": {"sequence": "LEFT,RIGHT,UP", "step_force": 24.0, "vertical_hop": 6.0, "dmg": 185.0, "posture": 85.0, "proj_speed": 56.0, "color": [1.0, 0.78, 0.15]},
	"Spell_Slot_3": {"sequence": "DOWN,UP", "step_force": 18.0, "vertical_hop": 14.0, "dmg": 165.0, "posture": 95.0, "proj_speed": 40.0, "color": [0.9, 0.1, 0.35]},
	"Spell_Slot_4": {"sequence": "LEFT,LEFT", "step_force": 28.0, "vertical_hop": 3.0, "dmg": 120.0, "posture": 50.0, "proj_speed": 62.0, "color": [0.25, 0.85, 1.0]},
	"Spell_Slot_5": {"sequence": "RIGHT,RIGHT", "step_force": 28.0, "vertical_hop": 3.0, "dmg": 120.0, "posture": 50.0, "proj_speed": 62.0, "color": [0.25, 0.85, 1.0]},
	"Spell_Slot_6": {"sequence": "DOWN,LEFT,UP", "step_force": 22.0, "vertical_hop": 9.0, "dmg": 220.0, "posture": 110.0, "proj_speed": 52.0, "color": [0.95, 0.92, 0.88]}
}

var placed_blocks: Array = []
# Where the player put the buttons: {id: {x, y, s, a}}, only what was changed (touch_layout.gd).
const StallLog := preload("res://stall_log.gd")
const TouchLayout := preload("res://touch_layout.gd")
var touch_layout: Dictionary = {}
# Which keys the player changed: {action: physical key} (keys.gd).
const Keys := preload("res://keys.gd")
var key_binds: Dictionary = {}

# =============================================================================
#  Crash-safe profile IO
#  A phone can kill the app mid-write, so the profile is never opened for write
#  directly: new bytes go to .tmp, the last good file is copied to .bak, and one
#  rename swaps the .tmp in. Readers try the file, then .bak, then defaults.
# =============================================================================
static func read_json_dict(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	# JSON.new().parse() reports a bad file by return code; parse_string() logs an
	# engine ERROR, which would turn a recoverable torn write into a gate failure.
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return null
	return json.data

static func read_profile(path: String = SAVE_PATH) -> Variant:
	var doc: Variant = read_json_dict(path)
	if doc == null:
		doc = read_json_dict(path + ".bak")
	return doc

static func write_profile_atomic(payload: Dictionary, path: String = SAVE_PATH) -> bool:
	var tmp_path := path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.flush()
	var write_err := f.get_error()
	f.close()
	if write_err != OK:
		DirAccess.remove_absolute(tmp_path)
		return false
	# Only a file that still parses may replace the backup.
	if read_json_dict(path) != null:
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp_path, path) == OK

const LOW_ONCE_DEVICE: String = "M2101K6P"

static func migrate_profile(doc: Dictionary, device: String = OS.get_model_name()) -> Dictionary:
	var raw: Variant = doc.get("schema_version", 1)
	var from_version: int = int(raw) if typeof(raw) in [TYPE_INT, TYPE_FLOAT] else 1
	var out: Dictionary = doc.duplicate(true)
	var saved: Variant = out.get("tuning", null)
	for version in DEFAULT_MIGRATIONS:
		if from_version >= int(version) or not (saved is Dictionary):
			continue
		for key in DEFAULT_MIGRATIONS[version]:
			var change: Array = DEFAULT_MIGRATIONS[version][key]
			var value: Variant = (saved as Dictionary).get(key, null)
			var still_default: bool = typeof(value) == TYPE_BOOL and typeof(change[0]) == TYPE_BOOL and value == change[0]
			if typeof(value) in [TYPE_INT, TYPE_FLOAT] and typeof(change[0]) != TYPE_BOOL:
				still_default = is_equal_approx(float(value), float(change[0]))
			if still_default:
				(saved as Dictionary)[key] = change[1]
	# Schema 4: AUTO now means proximity. A view locked by an old tap would hide it.
	if from_version < 4 and saved is Dictionary:
		(saved as Dictionary)["cam_view_lock"] = 1
	# A4-fix: a profile saved before `a4_smear_life` existed still holds the old full-length smear default.
	if saved is Dictionary and (saved as Dictionary).has("a4_smear") and not (saved as Dictionary).has("a4_smear_life") and is_equal_approx(float((saved as Dictionary)["a4_smear"]), 1.0):
		(saved as Dictionary)["a4_smear"] = 0.5
	# Schema 12: the Redmi Note 10 Pro of the test bench stood on ULTRA (its GPU is a LOW one). Once, on that phone only.
	if from_version < 12 and saved is Dictionary and device == LOW_ONCE_DEVICE:
		(saved as Dictionary)["quality_tier"] = 0
		(saved as Dictionary)["render_scale"] = float(QUALITY_TIERS[0]["scale"])
	out["schema_version"] = maxi(from_version, PROFILE_SCHEMA_VERSION)
	return out

func save_to_disk(player: Node, combat: Node = null) -> bool:
	StallLog.note("save to disk")
	ensure_tuning()
	# Read the old file first: world_story.gd writes its own "story_state" section
	# into the same profile, and a blind overwrite would delete every saved choice.
	var payload: Dictionary = {}
	var old: Variant = read_profile()
	if old != null:
		payload = (old as Dictionary).duplicate(true)
	payload["profiles"] = profiles
	payload["move_slots"] = move_slots
	payload["spell_slots"] = spell_slots
	payload["placed_blocks"] = placed_blocks
	payload["touch_layout"] = touch_layout
	payload["key_binds"] = key_binds
	payload["tuning"] = tuning
	if not _borrowed.is_empty():
		payload["tuning"] = tuning.duplicate()
		(payload["tuning"] as Dictionary).merge(_borrowed, true)
	payload["schema_version"] = PROFILE_SCHEMA_VERSION
	payload["player_tunables"] = {}
	payload["combat_tunables"] = {}
	if combat:
		for prop in ["ai_telegraph_time", "ai_attack_cooldown", "ai_adaptation_rate", "auto_lock_enabled"]:
			payload["combat_tunables"][prop] = combat.get(prop)
	if player:
		for prop in [
			"run_speed", "sprint_speed",
			"jump_velocity", "air_combo_gravity_scale", "camera_distance", "camera_offset_x",
			"camera_offset_y", "camera_pitch_bias", "base_fov", "anim_step_fps",
			"cel_cut_threshold", "hatch_width", "outline_width", "rim_strength",
			"afterimage_enabled", "char_height", "char_width", "weapon_scale", "jiggle_stiffness", "jiggle_damping", "jiggle_gravity", "slot_head", "slot_veil", "slot_upper", "slot_lower", "slot_weapon", "eye_shape", "eye_hue", "eye_pupil_scale", "eye_glow_strength", "ragdoll_bouncy"
		]:
			payload["player_tunables"][prop] = player.get(prop)
	return write_profile_atomic(payload)

func load_from_disk(player: Node, combat: Node = null) -> void:
	var parsed: Variant = read_profile()
	if parsed == null: return
	var doc: Dictionary = migrate_profile(parsed)
	# Every branch below is type-checked. A hand-edited or pre-V3 profile must
	# degrade to defaults, never abort _ready() with a key/type error.
	if typeof(doc.get("profiles", null)) == TYPE_DICTIONARY and not (doc["profiles"] as Dictionary).is_empty():
		profiles = doc["profiles"]
	if typeof(doc.get("move_slots", null)) == TYPE_DICTIONARY and not (doc["move_slots"] as Dictionary).is_empty():
		move_slots = doc["move_slots"]
	if typeof(doc.get("spell_slots", null)) == TYPE_DICTIONARY and not (doc["spell_slots"] as Dictionary).is_empty():
		spell_slots = doc["spell_slots"]
	if typeof(doc.get("placed_blocks", null)) == TYPE_ARRAY:
		placed_blocks = doc["placed_blocks"]
	touch_layout = TouchLayout.clean(doc.get("touch_layout"))
	key_binds = Keys.clean(doc.get("key_binds"))
	# Build the tuning dict from defaults, then overlay only keys this build knows
	# and only values whose type we can actually use.
	var saved_tuning: Dictionary = {}
	if typeof(doc.get("tuning", null)) == TYPE_DICTIONARY:
		saved_tuning = doc["tuning"]
	tuning = TUNING_DEFAULTS.duplicate(true)
	_borrowed.clear()
	ensure_tuning(saved_tuning)
	# Auto quality: re-detect the GPU, but never throw away a render scale the
	# user set by hand in an earlier session.
	refresh_auto_quality(not saved_tuning.has("render_scale"))
	if combat and typeof(doc.get("combat_tunables", null)) == TYPE_DICTIONARY:
		var ct: Dictionary = doc["combat_tunables"]
		for k in ct.keys():
			combat.set(k, ct[k])
	if player and typeof(doc.get("player_tunables", null)) == TYPE_DICTIONARY:
		var pt: Dictionary = doc["player_tunables"]
		for k in pt.keys():
			player.set(k, pt[k])
