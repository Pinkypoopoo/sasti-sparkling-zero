extends RefCounted

# Which clip a fighter with a movement library of his own shows when he is not striking: standing, prowling, running, braking, each dash, jump and
# landing, guard, hurt, down, up again, the end of a round. The game decides what he does; this only draws it. Blows come through play_combat_clip.
const RUN_FROM: float = 7.2     # m/s
const STANDING: Array[String] = ["idle", "idle_b", "idle_tired", "taunt", "walk", "walk_b", "walk_l", "walk_r", "stop"]
const HURT_HEAVY: float = 9.0   # a push of at least this many metres per second folds him
var _air_fall: float = 0.0
var _was_air: bool = false
var _loose: String = ""         # a clip that may finish on its own as long as nobody asks for anything
var _guard_s: float = 0.0
var _down: int = 0              # 0 on his feet, 1 in the air, 2 on the floor, 3 after the bounce
var _still_s: float = 0.0
var _side: int = 0
var _dashed: String = ""
var hurt_clip: String = "hurt"
var flight: String = "fly"      # how he goes through the air when he is thrown: a throw out of somebody's hands has its own (close_fight.gd)
const BOUNCED: float = 5.9 / 24.0 # in the clip "down": he comes to the floor again
const SLIDE_S: float = 0.42     # a blocked blow slides him this long
var _block: String = "guard_hit"
var _told: String = ""
var _stood: int = 0             # which of the standing clips comes next
var _snap_s: float = 0.0

static func body_of(p: Node) -> SkeletonModifier3D:
	var skel: Skeleton3D = p.active_skeleton
	return skel.get_node_or_null("TargetBody") as SkeletonModifier3D if skel != null and is_instance_valid(skel) else null

# apply_hitstun / trigger_ragdoll_ko tell how hard it was.
func struck(p: Node, push: Vector3, thrown: bool) -> void:
	_loose = ""
	if thrown:
		_down = 1
		_show(p, flight, true)
		return
	hurt_clip = _told if _told != "" else ("hurt_heavy" if push.length() >= HURT_HEAVY else _next_side())
	_told = ""
	_show(p, hurt_clip, true)

# The fight tells before a light blow hurts him where it landed (world): the head goes away from that side, a blow under the chest folds him. How far it
# throws him says nothing about how hard it was.
func light_at(p: Node, at: Vector3) -> void:
	var skel: Skeleton3D = p.active_skeleton
	if skel == null or not is_instance_valid(skel):
		return
	var place: Transform3D = skel.global_transform
	var chest: Vector3 = place * skel.get_bone_global_pose(skel.find_bone("Chest")).origin
	var aside: float = (at - chest).dot(p.visual_root.global_basis.x.normalized())
	if at.y < chest.y - 0.06:
		_told = "hurt_c"
	elif absf(aside) > 0.05:
		_told = "hurt" if aside > 0.0 else "hurt_b"
	else:
		_told = _next_side()

func _next_side() -> String:
	_side = 1 - _side
	return "hurt" if _side == 0 else "hurt_b"

# A blow that stopped against his guard: the arms give, he is driven back and his feet plough the floor. Which shoulder takes it changes every time.
func blocked(p: Node, push: Vector3) -> void:
	_side = 1 - _side
	_block = "guard_hit" if _side == 0 or p.weapon_armed() else "guard_hit_b"
	_guard_s = 9.0 # the guard is up by now, also on the first tick of a press
	_show(p, _block, true)
	_loose = _block
	p.trigger_hitstop(0.0, 0.3)
	p.vibrate("light")
	var speed: float = p.tune_f("guard_push", 5.0)
	var flat := Vector3(push.x, 0.0, push.z)
	if speed > 0.0 and flat.length() > 0.01 and p.is_on_floor():
		p.velocity = flat.normalized() * speed
		p.slide_s = SLIDE_S
		_plough(p, SLIDE_S)

func reset() -> void:
	flight = "fly"
	_down = 0
	_loose = ""
	_still_s = 0.0
	_was_air = false
	_dashed = ""
	_stood = 0

func _show(p: Node, clip: String, again: bool = false, speed: float = 1.0) -> void:
	var ap: AnimationPlayer = p.active_anim_player
	var wanted: String = "w_" + clip if p.weapon_armed() and ap.has_animation("w_" + clip) else clip
	if p.fpp_view_active and ap.has_animation(wanted + "_fpp"):
		wanted += "_fpp"
	if not ap.has_animation(wanted):
		return
	if p.current_anim_clip == wanted and ap.assigned_animation == wanted and not again:
		ap.speed_scale = speed
		return
	ap.play(wanted, 0.0, speed)
	ap.speed_scale = speed
	ap.seek(0.0, true)
	p.current_anim_clip = wanted

# Lying or getting up: his head and his feet are far from where he stands, the camera needs both. Empty while he is on his feet.
func lying(p: Node) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var skel: Skeleton3D = p.active_skeleton
	if skel == null or not is_instance_valid(skel) or not (_down > 0 or _now(p) in ["down", "getup"]):
		return out
	for bone: String in ["Head", "Foot_L", "Foot_R"]:
		var b: int = skel.find_bone(bone)
		if b >= 0:
			out.append(skel.global_transform * skel.get_bone_global_pose(b).origin)
	return out

# First person: what the body goes through reaches the eyes. x = metres lower, y = roll, z = tilt (radians). A hit is there at once and fades.
var eyes := Vector3.ZERO
var _air_s: float = 0.0 # off the floor for so long: only who leaves it crouches first

func _feel(p: Node, delta: float) -> void:
	var goal := Vector3.ZERO
	var clip: String = _now(p)
	var t: float = p.active_anim_player.current_animation_position if p.active_anim_player.is_playing() else 9.0
	match clip:
		"hurt", "hurt_b", "hurt_c":
			if t < 0.14:
				goal = Vector3(0.05, 0.15 if clip == "hurt" else -0.15, 0.09) if clip != "hurt_c" else Vector3(0.16, 0.0, -0.12)
		"hurt_heavy":
			if t < 0.45:
				goal = Vector3(0.22, -0.06, -0.13) if t < 0.22 else Vector3(0.30, 0.10, 0.03)
		"fly", "thrown_side", "thrown_side_b", "thrown_down":
			goal = Vector3(0.25, 0.10, 0.20)
		"down":
			goal = Vector3(1.05, 0.30, 0.10)
		"getup":
			goal = Vector3(1.05, 0.30, 0.10).lerp(Vector3(0.42, -0.07, -0.05), smoothstep(0.15, 0.6, t)) * (1.0 - smoothstep(0.75, 1.25, t))
		"land":
			if t < 0.14:
				goal = Vector3(0.20, 0.0, -0.04)
		"idle_tired":
			goal = Vector3(0.10, 0.02, 0.0)
	goal *= p.tune_f("fpp_feel", 1.0)
	eyes = eyes.lerp(goal, 1.0 - exp(-(30.0 if goal.length() > eyes.length() else 9.0) * delta))

func _done(p: Node) -> bool:
	var ap: AnimationPlayer = p.active_anim_player
	return not ap.is_playing() or ap.current_animation_position >= ap.current_animation_length - 0.02

func _now(p: Node) -> String:
	return str(p.current_anim_clip).trim_suffix("_fpp").trim_prefix("w_")

func tick(p: Node, delta: float) -> void:
	var body: SkeletonModifier3D = body_of(p)
	var flat := Vector2(p.velocity.x, p.velocity.z)
	var speed: float = flat.length()
	var floor_now: bool = p.is_on_floor() or (p.velocity.y < 1.0 and p.global_position.y - p._floor_y < 0.35) # a dash or a slope is no jump
	var clip: String = _now(p)
	var legs: float = 0.0
	if body != null:
		body.host = p
		body.wall = p.wall.plane() if p.is_wall_running and p.WallRun.mine(p) else null
		body.eyes = p.fpp_lens_active()
		p.show_own_legs(body.eyes and body.kicks())
		var rival: Node3D = p.combat.primary_rival() if p.combat != null else null
		body.aim = null
		if rival != null and is_instance_valid(rival):
			body.aim = rival.global_position + Vector3(0.0, 0.55, 0.0)
	if body != null and body.sink > 0.0:
		body.sink = 0.0
		body.tremble = 0.0
	_feel(p, delta)
	# A parry freezes the picture in the very tick it happens: the freeze has to hold the finished pose, not the swing towards it.
	_snap_s = _snap_s + delta if clip.begins_with("parry_deflect") and p.hitstop_timer > 0.0 else 0.0
	if _snap_s > 0.03 and p.active_anim_player.current_animation_position < 0.04:
		p.active_anim_player.seek(1.0 / 24.0, true)
	_fall(p, floor_now)
	clip = _now(p) # he may have landed just now
	if _down > 0 or p.is_defeated:
		_floored(p, floor_now)
	elif p.posing_win():
		_show(p, "win")
	elif p.combat != null and p.combat.magic != null and p.combat.magic.charging() and p.state != p.MoveState.HITSTUN:
		_gather(p, clip, body)
	elif p.slash_anim_lock > 0.0 and not (clip in ["idle", "idle_b", "walk", "walk_b", "walk_l", "walk_r", "run", "run_in"]):
		_loose = clip # a blow, a parry, a cast: it is shown by whoever started it
	elif p.state == p.MoveState.HITSTUN:
		_show(p, hurt_clip)
		_loose = hurt_clip
	elif p.state == p.MoveState.DASH or p.superdash_pierce_timer > 0.0:
		_dashed = "step_b" if p.dash.short else ("brake_" if p.dash.braking() else "dash_") + p.dash.way
		_show(p, _dashed)
		if p.dash.short: # the hop has its own end
			_dashed = ""
			_loose = "step_b"
	elif p.is_wall_running:
		if p.wall.climbing:
			_show(p, "wall_climb", false, 1.0)
		else:
			_show(p, "run", false, clampf(speed / float(p.active_anim_player.get_animation("run").get_meta("speed", 14.0)), 0.75, 1.35))
		_loose = ""
	elif p.state == p.MoveState.GUARD and _guard_s > p.tune_f("target_guard_wait_s", 0.11):
		_show(p, "guard" if not clip.begins_with("guard_hit") or _done(p) else _block)
	elif p.steps.leaping:
		_show(p, "leap_b")
		_dashed = ""
	elif not floor_now:
		if _loose != "" and clip == _loose and clip != "land" and not _done(p):
			pass # a blow in the air plays out
		elif p.velocity.y > 1.5 and (_air_s < 0.1 or clip == "jump"):
			_show(p, "jump")
		elif clip != "fall":
			_show(p, "fall")
	else:
		legs = _on_the_floor(p, clip, speed, delta)
	_air_s = _air_s + delta if not floor_now else 0.0
	_guard_s = _guard_s + delta if p.state == p.MoveState.GUARD else 0.0
	_still_s = _still_s + delta if _now(p) in ["idle", "idle_b", "taunt"] and speed < 0.3 else 0.0
	if body != null:
		body.legs_turn = legs

# What he holds decides how he stands: the start, a hold for each strength, the strain at the limit; the stance sinks and shakes with it.
func _gather(p: Node, clip: String, body: SkeletonModifier3D) -> void:
	var weave: bool = p.combat.is_spell_weaving()
	var word: String = "cast" if weave else "ki"
	var i: float = p.combat.cast_charge if weave else p.combat.magic.held_intensity()
	var stage: int = p.combat.magic.stage_for(i)
	if not clip.begins_with(word + "_") or clip.ends_with("_fire") or clip.ends_with("_tap"):
		_show(p, word + "_gather", true)
	elif not clip.ends_with("_gather") or _done(p):
		_show(p, word + ("_strain" if stage >= 3 else "_hold_%d" % clampi(stage + 1, 1, 3)))
	_loose = ""
	if body != null:
		body.sink = 0.03 * i
		body.tremble = p.tune_f("target_blast_shake", 0.012) * i * i

func _fall(p: Node, floor_now: bool) -> void:
	if not floor_now:
		_air_fall = minf(_air_fall, p.velocity.y)
		_was_air = true
	elif _was_air:
		_was_air = false
		if _air_fall < -4.0 and _down == 0 and p.slash_anim_lock <= 0.0 and p.state != p.MoveState.DASH and p.state != p.MoveState.HITSTUN:
			_show(p, "land", true)
			_loose = "land"
			_thud(p, clampf((-_air_fall - 6.0) / 12.0, 0.15, 0.8))
		_air_fall = 0.0

# The floor under him: dust, a crack when he falls hard, a short jolt of the picture.
func _thud(p: Node, power: float) -> void:
	if p.dash_vfx != null:
		p.dash_vfx.spawn_cel_smoke(p.global_position - Vector3.UP * 0.75, 3 + int(power * 4.0), Vector3.UP, 0.5 + power * 0.6)
	if power > 0.7 and p.fight_director != null:
		p.fight_director.impacts.ground_crack(p.global_position)
	p.cam_shake_trauma = minf(1.0, p.cam_shake_trauma + 0.7 * power)
	p.vibrate("heavy" if power > 0.7 else "light")

# Dust from under him as long as he slides.
func _plough(p: Node, seconds: float) -> void:
	for part in p.get_tree().get_nodes_in_group("target_ki"):
		part.plough(p, seconds)

func _floored(p: Node, floor_now: bool) -> void:
	if _down == 0: # beaten without being thrown
		_show(p, "lose")
		return
	if _down == 1:
		_show(p, flight)
		var up_long: bool = p.active_anim_player.current_animation_position > 0.16 or _now(p) != flight
		if floor_now and up_long and p.velocity.y <= 0.5:
			_down = 2
			flight = "fly"
			_thud(p, 1.0)
			_show(p, "down", true)
			_plough(p, 0.5)
		return
	if _down == 2 and _now(p) == "down" and p.active_anim_player.current_animation_position > BOUNCED: # the second, smaller blow of the floor
		_down = 3
		_thud(p, 0.35)
	if p.is_defeated:
		_show(p, "down")
	elif p.state != p.MoveState.HITSTUN:
		_down = 0
		_show(p, "getup", true)
		_loose = "getup"

# f, b, l or r: a direction in the world as he sees it.
func _way(p: Node, dir: Vector3) -> String:
	var turn: Basis = p.visual_root.global_basis.orthonormalized()
	var ahead: float = dir.dot(-turn.z)
	var right: float = dir.dot(turn.x) # Arm_L hangs on his +X side (the rig's own names)
	if absf(ahead) >= absf(right) * 0.9:
		return "f" if ahead > 0.0 else "b"
	return "l" if right > 0.0 else "r"

func _on_the_floor(p: Node, clip: String, speed: float, _delta: float) -> float:
	var still: bool = speed < 0.5
	if _loose != "" and clip == _loose:
		# The end of a blow, a landing, getting up: it finishes, unless he already goes somewhere.
		var asked: bool = p.wants_to_move()
		if not _done(p) and (not asked or (clip == "land" and p.active_anim_player.current_animation_position < 0.09)):
			return 0.0
	_loose = ""
	if _dashed != "" and not p.wants_to_move() and clip.begins_with("brake_"): # the planted end of a dash plays out
		_dashed = ""
		_loose = clip
		return 0.0
	var ahead_now: bool = body_of(p) == null or absf(body_of(p).legs_turn) < 0.5 # he ran the way he looks: only then the front leg can stop him
	if _dashed != "" or (ahead_now and clip in ["run", "run_in"] and (speed < 3.0 or not p.wants_to_move())):
		_dashed = ""
		if not p.wants_to_move() and clip != "stop":
			_show(p, "stop", true)
			_loose = "stop"
			if speed > 4.0:
				_plough(p, 0.34)
			return 0.0
	if still:
		var tired: bool = p.hp < p.max_hp * p.tune_f("target_tired_share", 0.25)
		if clip in ["taunt", "idle_b"] and not tired and not _done(p) and (clip == "idle_b" or _calm(p)):
			return 0.0
		# Left alone he breathes, then he gets restless, then he calls the rival; and again.
		var taunt_s: float = p.tune_f("target_taunt_s", 7.0)
		var wait_s: float = minf(p.tune_f("target_restless_s", 2.6), taunt_s) if _stood == 0 else taunt_s
		if not tired and taunt_s > 0.0 and _still_s > wait_s and (_stood == 0 or _calm(p)):
			_show(p, "taunt" if _stood == 1 or wait_s <= 0.0 else "idle_b", true)
			_stood = 1 - _stood
			_still_s = 0.0 if _stood == 0 else _still_s
			return 0.0
		_show(p, "idle_tired" if tired else "idle")
		return 0.0
	var way: String = _way(p, Vector3(p.velocity.x, 0.0, p.velocity.z).normalized())
	if speed < RUN_FROM or way == "b":
		var name: String = "walk" if way == "f" else "walk_" + way
		_show(p, name, false, clampf(speed / float(p.active_anim_player.get_animation(name).get_meta("speed", 4.0)), 0.55, 2.4))
		return 0.0
	if clip in STANDING: # out of standing: he throws himself into it
		_show(p, "run_in", true)
		if p.dash_vfx != null:
			p.dash_vfx.spawn_cel_smoke(p.global_position - Vector3.UP * 0.75, 3, -p.velocity.normalized(), 0.6)
	elif clip != "run_in" or _done(p):
		_show(p, "run", false, clampf(speed / float(p.active_anim_player.get_animation("run").get_meta("speed", 14.0)), 0.75, 1.35))
		if clip == "run_in": # he threw the Arm_R side's leg ahead: the run goes on from there
			p.active_anim_player.seek(p.active_anim_player.current_animation_length * 0.5, true)
	var turn: Basis = p.visual_root.global_basis.orthonormalized()
	var dir := Vector3(p.velocity.x, 0.0, p.velocity.z).normalized()
	return clampf((-turn.z).signed_angle_to(dir, Vector3.UP), -1.25, 1.25)

func _calm(p: Node) -> bool:
	if p.combat == null or p.combat.primary_rival() == null or not p.combat.result_state.is_empty():
		return false
	return p.global_position.distance_to(p.combat.primary_rival().global_position) > 3.5
