class_name DashVFX
extends Node3D

var afterimages: Array[MeshInstance3D] = []
var afterimage_alphas: Array[float] = [0.0, 0.0, 0.0]
var afterimage_mats: Array[StandardMaterial3D] = []
var afterimage_idx: int = 0
var afterimage_timer: float = 0.0
var echo_color_idx: int = 0

var dash_fx_mesh: MeshInstance3D = null
var dash_fx_mat: StandardMaterial3D = null
var dash_fx_timer: float = 0.0
var dash_fx_life: float = 0.25
var dash_fx_alpha: float = 0.9

# One hollow torus, flattened on Y: a solid alpha-hashed disc z-fights and
# stipples against the floor and the raised water plane as it expands.
const SIGIL_FLATTEN: float = 0.08
const SIGIL_ALPHA: float = 0.45
const SIGIL_FLOOR_CLEARANCE: float = 0.18
# V8 Task 6: the pool IS the hard mobile cap. Ten rings is the most a Z-Chase /
# SHADOW STEP chain can leave alive at once; the eleventh recycles the oldest
# instead of growing the transparent draw-call count on an Adreno 618.
const SIGIL_POOL_SIZE: int = 10
const SIGIL_LIFE: float = 0.42
const SIGIL_GROWTH: float = 1.9
var sigil_rings: Array[MeshInstance3D] = []
var sigil_mats: Array[StandardMaterial3D] = []
var sigil_timers: Array[float] = []
var sigil_bases: Array[float] = []
var sigil_base_cols: Array[Color] = []
var sigil_idx: int = 0

const SLASH_ARC_POOL_SIZE: int = 4
const SLASH_ARC_LIFE: float = 0.18
var slash_arcs: Array[Node3D] = []
var slash_core_mats: Array[StandardMaterial3D] = []
var slash_core_cols: Array[Color] = []
var slash_timers: Array[float] = [0.0, 0.0, 0.0, 0.0]
var slash_idx: int = 0

var destructible_pillars: Array[Dictionary] = []
var debris_pool: Array[Dictionary] = []
var lens_dropped: int = 0 # debris / craters dropped for being on the lens (read by the tests)
# Quality tiers shrink this: simultaneous rubble chunks are fill-rate, not logic.
var debris_cap: int = 28
const MAX_ACTIVE_SHARDS: int = 12
var crater_pool: Array[MeshInstance3D] = []
var crater_idx: int = 0
var stone_mat: StandardMaterial3D = null
var dark_stone_mat: StandardMaterial3D = null
const DashBrush := preload("res://dash_brush.gd")
var dash_brush: DashBrush = null
var body_stays: bool = false
var dash_accent: Color = Color(0.9, 0.3, 0.15) # the fighter's own accent (character_body_3d.gd)
var flora_mat: ShaderMaterial = null

# --- V5 stylized anime water floor + 2-tone cel smoke ----------------------
var water_enabled: bool = false
var water_boss_pos: Vector3 = Vector3(9999.0, 0.0, 9999.0)
var _water_height_applied: float = -1.0
var _water_ripple_applied: float = -1.0
var _water_player_applied: Vector3 = Vector3(1e9, 1e9, 1e9)
var _water_boss_applied: Vector3 = Vector3(1e9, 1e9, 1e9)
var cel_smoke_pool: Array[Dictionary] = []
var cel_smoke_idx: int = 0

# --- Screen-space 2D impact slash (CanvasLayer) ----------------------------
# A 0.16 s diagonal ink slash + expanding singularity ring. Drawn with plain 2D
# canvas vectors inside a CanvasLayer: no second viewport, no full-screen
# post-process shader, no 3D fill-rate. Sits above both the 3D world and the HUD.
const SCREEN_SLASH_TIME: float = 0.16
var slash_layer: CanvasLayer = null
var screen_slash: ScreenSlash = null
var slash_enabled: bool = true
var slash_intensity: float = 1.0
var smoke_enabled: bool = true
var smoke_density: float = 1.0
var low_tier: bool = false

# --- V8 Task 6: mobile transient caps, tier budget, Dark Seinen impact ------
# Every transient is preallocated, so a ceiling costs nothing to enforce. What
# used to cost frames was the opposite: a full pool silently DROPPED the newest
# burst while stale instances kept drawing, so a fast chain read as nothing
# happening. Caps: 14 smoke puffs, 10 step sigils, 16 impact bursts.
const QUALITY_LOW: int = 0
const QUALITY_MID: int = 1
const QUALITY_HIGH: int = 2
const QUALITY_ULTRA: int = 3
# 14 puffs is the hard mobile ceiling (and the pool the gate asserts); a chain
# beyond it recycles the oldest puff instead of growing the pool.
const CEL_SMOKE_POOL_SIZE: int = 14
# --- V10 Ink Blotch single-draw-call MultiMesh pool ----------------------
# One flat-octagram MultiMeshInstance3D draws all 36 blotches in a single
# draw call, so an ink-heavy screen is one RR slideshow instead of 36.
const INK_BLOTCH_POOL_SIZE: int = 36
const INK_SUBSTANCE_NONE: int = -1
const INK_SUBSTANCE_OWN: int = 0
const INK_SUBSTANCE_RIVAL: int = 1
const INK_SUBSTANCE_GOLD_CRATER: int = 2
# Active-slot ring buffer. Inactive slots are parked at a hidden sink so the
# active ones can sit on the floor with a real scale and never z-fight.
var _ink_slots: Array[Dictionary] = []
var _ink_cursor: int = 0
var _ink_blotch_mm: MultiMeshInstance3D = null
var _ink_blotch_mat: StandardMaterial3D = null
var _ink_blotch_mesh: ArrayMesh = null

const MAX_ACTIVE_SMOKE: int = 14
# F1.5 clarity rules: never more than two rings on screen (the HUD telegraph ring
# counts as one), thin with an ink border, the player's own dimmed, and no ring
# taller than about 60% of the screen (~35% of its area).
const MAX_ACTIVE_SIGILS: int = 2
const OWN_RING_ALPHA: float = 0.4
const OWN_RING_RADIUS: float = 1.6
const RING_SCREEN_CAP: float = 0.35 # ring scale per metre of camera distance
var ring_reserved: int = 0
var sigil_alpha_mul: Array[float] = []
const MAX_ACTIVE_BURSTS: int = 16
# Bone-white leading edge + ink-crimson under-stroke: the two accents that keep a
# hit legible on the pale nave, the black monoliths and the flooded eclipse floor.
const IMPACT_BONE: Color = Color(0.96, 0.94, 0.88)
const IMPACT_INK: Color = Color(0.40, 0.03, 0.06)
const IMPACT_CRIMSON: Color = Color(0.88, 0.11, 0.15)
var quality_tier: int = QUALITY_HIGH
# Cap on simultaneous cel-smoke puffs; set from the active 4-tier profile.
var fx_cap: int = MAX_ACTIVE_SMOKE

# =============================================================================
#  V8 ACCOUNT 2 - DARK SEINEN COMIC PUNCH
#  Four stepped impact frames, a low-HP shattered-glass "BREAK" fracture and
#  parry shockwave rings. All of it is 2D canvas vector work inside the
#  CanvasLayer that already exists: no new shader, no new CanvasLayer, no
#  viewport, no full-screen fill. Every polygon is baked once in _ready(), so
#  _draw() builds nothing and the pools never allocate after boot.
# =============================================================================
const COMIC_FRAME_STEPS: int = 4
const COMIC_FRAME_STEP_TIME: float = 0.035
const COMIC_BURST_SLOTS: int = 2
const COMIC_RING_SLOTS: int = 3
const COMIC_RING_LIFE: float = 0.16
const COMIC_CRACK_COUNT: int = 16
# Below this HP ratio the glass damage ramps in; strength hits 1.0 at zero HP.
const COMIC_BREAK_HP_RATIO: float = 0.30
var comic_layer: ComicImpactLayer = null
var comic_enabled: bool = true
# Result card / pause menu up: no impact VFX may paint over it.
var result_suppressed: bool = false
var comic_burst_count: int = 0
var parry_count: int = 0
var hp_ratio_applied: float = 1.0
var hp_host: Node = null

class ScreenSlash extends Control:
	var timer: float = 0.0
	var total: float = 0.16
	var angle: float = -0.35
	var strength: float = 1.0
	var centre: Vector2 = Vector2.ZERO
	var reduced: bool = false
	var enabled: bool = true
	# Dark Seinen accents, pushed in from the host so the 2D slash and the 3D
	# impact materials can never drift apart.
	var bone: Color = Color(0.96, 0.94, 0.88)
	var ink: Color = Color(0.40, 0.03, 0.06)
	var crimson: Color = Color(0.88, 0.11, 0.15)
	var shard_count: int = 0 # C1 stage 3: angular ink shards thrown off a heavy hit / parry (set by the host)
	var shards: Array = [] # [dir angle, start, length, width] per shard

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		visible = false

	func fire(at: Vector2, tilt: float, power: float) -> void:
		if not enabled:
			return
		shards.clear()
		if power >= 1.0:
			for i in range(shard_count):
				shards.append([tilt + randf_range(-1.5, 1.5), randf_range(0.03, 0.09), randf_range(0.08, 0.26), randf_range(0.012, 0.03)])
		centre = at
		angle = tilt
		strength = clampf(power, 0.4, 1.6)
		timer = total
		visible = true
		queue_redraw()

	func _process(delta: float) -> void:
		if timer <= 0.0:
			return
		timer = maxf(0.0, timer - delta)
		queue_redraw()
		if timer <= 0.0:
			visible = false

	func _draw() -> void:
		if timer <= 0.0:
			return
		var vp: Vector2 = get_viewport_rect().size
		var age: float = clampf(1.0 - timer / maxf(0.01, total), 0.0, 1.0)
		# Ease-out alpha: the flash holds for the first frames, then snaps away, so
		# a parry reads as a hard cut instead of a soft lavender wash.
		var fade: float = pow(1.0 - age, 1.45)
		var dir := Vector2(cos(angle), sin(angle))
		var perp := Vector2(-dir.y, dir.x)
		var reach: float = vp.y * 0.24 * minf(strength, 1.2)
		var a := centre - dir * reach
		var b := centre + dir * reach
		# A tapered ink ribbon with a bone core, local to the hit point.
		var wide: float = 9.0 * strength
		if not reduced:
			draw_colored_polygon(PackedVector2Array([a, centre + perp * wide, b, centre - perp * wide * 0.6]), Color(ink.r, ink.g, ink.b, 0.72 * fade))
			draw_line(a.lerp(centre, 0.4), b.lerp(centre, 0.4), Color(crimson.r, crimson.g, crimson.b, 0.7 * fade), 4.0 * strength)
		draw_line(a, b, Color(bone.r, bone.g, bone.b, fade), 2.0 * strength)
		# Angular ink shards: hard black blades with a bone edge, thrown out of the hit and cut away in steps.
		if not shards.is_empty() and age < 0.85:
			var grow: float = 1.0 + age * 0.6
			for sh in shards:
				var d := Vector2(cos(float(sh[0])), sin(float(sh[0])))
				var pp := Vector2(-d.y, d.x)
				var p0: Vector2 = centre + d * vp.y * float(sh[1]) * grow
				var p1: Vector2 = centre + d * vp.y * (float(sh[1]) + float(sh[2])) * grow
				var w: float = vp.y * float(sh[3])
				var poly := PackedVector2Array([p0 + pp * w, p1, p0 - pp * w * 0.5])
				draw_colored_polygon(poly, Color(0.02, 0.02, 0.03, 0.95))
				draw_line(p0 + pp * w, p1, Color(bone.r, bone.g, bone.b, 0.9), 1.5)

# =============================================================================
#  V8 ACCOUNT 2 - STEPPED COMIC IMPACT FRAMES + "BREAK" FRACTURE + SHOCKWAVES
#  A comic hit is not a gradient: it is four hard cuts in a row. Each frame is a
#  baked PackedVector2Array list (crimson splinter, bone spikes, eclipse disc),
#  drawn under draw_set_transform() so the same geometry is reused at any hit
#  point and any power. The fracture and the parry rings are baked the same way.
#  Nothing here allocates per frame, so a 60 Hz chain costs scalar math only.
# =============================================================================
class ComicImpactLayer extends Control:
	const STEPS: int = 4
	const STEP_TIME: float = 0.035
	const BURST_SLOTS: int = 2
	const RING_SLOTS: int = 3
	const RING_LIFE: float = 0.16
	const CRACK_COUNT: int = 16
	const BREAK_TEXT: String = "BREAK"
	const WORD_TIME: float = 0.16
	# Burst geometry is authored with a half-length of BURST_UNIT pixels, then
	# scaled so that half-length is BURST_REACH of the viewport height.
	const BURST_UNIT: float = 200.0
	const BURST_REACH: float = 0.26
	const BURST_MAX_POWER: float = 1.15
	const RIBBON_ANGLE: float = -0.61
	const P5_GOLD: Color = Color(1.0, 0.86, 0.42)
	const P5_BONE: Color = Color(0.96, 0.94, 0.88)
	const P5_INK: Color = Color(0.34, 0.02, 0.05)
	const P5_CRIMSON: Color = Color(0.88, 0.11, 0.15)
	const P5_ECLIPSE: Color = Color(0.02, 0.01, 0.03)

	var enabled: bool = true
	var reduced: bool = false

	var burst_t: PackedFloat32Array = PackedFloat32Array()
	var burst_p: PackedFloat32Array = PackedFloat32Array()
	var burst_step: PackedInt32Array = PackedInt32Array()
	var burst_centre: Array[Vector2] = []
	var burst_idx: int = 0

	var ring_t: PackedFloat32Array = PackedFloat32Array()
	var ring_p: PackedFloat32Array = PackedFloat32Array()
	var ring_centre: Array[Vector2] = []
	var ring_idx: int = 0

	var word_t: float = 0.0
	var word_text: String = ""
	var word_centre: Vector2 = Vector2.ZERO
	# Text baseline stays this far above the bottom edge, so a callout never sits on the ART bar.
	var word_floor_px: float = 96.0

	var break_target: float = 0.0
	var break_heat: float = 0.0

	# Baked once: frame_polys[step] is a list of [PackedVector2Array, Color].
	var frame_polys: Array = []
	# Box of the unscaled burst, and the share of the screen both slots may cover.
	var unit_box: Vector2 = Vector2.ZERO
	var max_share: float = 0.3
	var cracks: Array[PackedVector2Array] = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)
		visible = false
		burst_t.resize(BURST_SLOTS)
		burst_p.resize(BURST_SLOTS)
		burst_step.resize(BURST_SLOTS)
		burst_centre.resize(BURST_SLOTS)
		ring_t.resize(RING_SLOTS)
		ring_p.resize(RING_SLOTS)
		ring_centre.resize(RING_SLOTS)
		_bake_frames()
		_bake_cracks()

	# --- baked geometry (build-time only) ----------------------------------
	# A tapered blade through the origin, bulging off-centre so it reads as a
	# brush stroke and not a lozenge.
	static func _ribbon_poly(half_len: float, half_w: float) -> PackedVector2Array:
		var pts := PackedVector2Array([
			Vector2(-half_len, 0.0), Vector2(-half_len * 0.18, -half_w),
			Vector2(half_len, 0.0), Vector2(half_len * 0.12, half_w * 0.55),
		])
		for i in range(pts.size()):
			pts[i] = pts[i].rotated(RIBBON_ANGLE)
		return pts

	static func _spark_poly(ang: float, r0: float, r1: float, half_w: float) -> PackedVector2Array:
		var d := Vector2.from_angle(ang)
		var n := d.orthogonal() * half_w
		return PackedVector2Array([d * r0 + n, d * r1, d * r0 - n])

	# Four hard cuts: ink slash lands, sparks fan out, ribbon thins, afterimage.
	func _bake_frames() -> void:
		frame_polys.resize(STEPS)
		# [ribbon half-length, ribbon half-width, spark inner, spark outer, alpha]
		var cuts: Array = [
			[200.0, 20.0, 16.0, 90.0, 1.0],
			[196.0, 13.0, 34.0, 135.0, 0.95],
			[180.0, 7.0, 70.0, 155.0, 0.75],
			[150.0, 3.0, 110.0, 165.0, 0.45],
		]
		for step in range(STEPS):
			var cut: Array = cuts[step]
			var alpha: float = float(cut[4])
			var list: Array = []
			list.append([_ribbon_poly(float(cut[0]), float(cut[1])), Color(P5_INK.r, P5_INK.g, P5_INK.b, 0.9 * alpha)])
			list.append([_ribbon_poly(float(cut[0]) * 0.92, float(cut[1]) * 0.42), Color(P5_BONE.r, P5_BONE.g, P5_BONE.b, alpha)])
			# One tight fan off the upper side of the blade, gold with white tips.
			for i in range(7):
				var ang: float = RIBBON_ANGLE - 0.75 + float(i) * 0.17
				var reach: float = float(cut[3]) * (1.0 if i % 2 == 0 else 0.72)
				var col: Color = P5_GOLD if i % 2 == 0 else P5_BONE
				list.append([_spark_poly(ang, float(cut[2]), reach, 4.0), Color(col.r, col.g, col.b, alpha)])
			frame_polys[step] = list
		var lo := Vector2.ZERO
		var hi := Vector2.ZERO
		for step_polys in frame_polys:
			for entry in step_polys:
				for pt in (entry[0] as PackedVector2Array):
					lo = lo.min(pt)
					hi = hi.max(pt)
		unit_box = hi - lo

	func burst_scale(vp: Vector2, power: float) -> float:
		var s: float = vp.y * BURST_REACH / BURST_UNIT * power
		var share: float = unit_box.x * unit_box.y * s * s / maxf(1.0, vp.x * vp.y)
		var limit: float = max_share / float(BURST_SLOTS)
		return s * sqrt(limit / share) if share > limit else s

	# Share of the screen covered by the bounding box of the largest burst.
	func burst_area_ratio(vp: Vector2) -> float:
		var box: Vector2 = unit_box * burst_scale(vp, BURST_MAX_POWER)
		return box.x * box.y / maxf(1.0, vp.x * vp.y)

	# Deterministic (seeded) so headless and phone bake the identical fracture.
	func _bake_cracks() -> void:
		cracks.resize(CRACK_COUNT)
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x5E1A3
		for i in range(CRACK_COUNT):
			var ang: float = (float(i) / float(CRACK_COUNT)) * TAU + rng.randf_range(-0.07, 0.07)
			var r_out: float = rng.randf_range(1.06, 1.22)
			var r_in: float = rng.randf_range(0.34, 0.58)
			var drift: float = rng.randf_range(-0.16, 0.16)
			var pts := PackedVector2Array()
			pts.resize(4)
			for k in range(4):
				var f: float = float(k) / 3.0
				var rr: float = lerpf(r_out, r_in, f)
				var aa: float = ang + drift * f * f + rng.randf_range(-0.02, 0.02)
				pts[k] = Vector2(cos(aa) * rr, sin(aa) * rr)
			cracks[i] = pts

	# --- public triggers ---------------------------------------------------
	func fire(at: Vector2, power: float) -> void:
		if not enabled:
			return
		var slot: int = burst_idx
		burst_centre[slot] = at
		burst_p[slot] = clampf(power, 0.45, BURST_MAX_POWER) * (0.6 if reduced else 1.0)
		burst_t[slot] = STEP_TIME * float(STEPS)
		burst_step[slot] = 0
		burst_idx = (slot + 1) % BURST_SLOTS
		visible = true
		queue_redraw()

	func fire_parry(at: Vector2, power: float) -> void:
		if not enabled:
			return
		var slot: int = ring_idx
		ring_centre[slot] = at
		ring_p[slot] = clampf(power, 0.5, 1.6)
		ring_t[slot] = RING_LIFE
		ring_idx = (slot + 1) % RING_SLOTS
		visible = true
		queue_redraw()

	# Short deflect / Ink Cut callout ("CLANNG!", "BREAK!") above the hit point.
	func flash_word(text: String, at: Vector2) -> void:
		StallLog.used("hit word", text)
		word_text = text
		word_centre = at
		word_t = WORD_TIME
		visible = true
		queue_redraw()

	func clear_transients() -> void:
		burst_t.fill(0.0)
		ring_t.fill(0.0)
		word_t = 0.0
		queue_redraw()

	# strength 0..1: how far into the shatter the fighter is.
	func set_break(strength: float) -> void:
		break_target = clampf(strength, 0.0, 1.0)
		if break_target > 0.0:
			visible = true
			queue_redraw()

	func active_bursts() -> int:
		var n := 0
		for slot in range(burst_t.size()):
			if burst_t[slot] > 0.0:
				n += 1
		return n

	func break_active() -> bool:
		return break_heat > 0.001

	func _process(delta: float) -> void:
		var busy: bool = false
		if word_t > 0.0:
			word_t = maxf(0.0, word_t - delta)
			busy = word_t > 0.0
			queue_redraw()
		if enabled:
			for slot in range(burst_t.size()):
				if burst_t[slot] <= 0.0:
					continue
				burst_t[slot] = maxf(0.0, burst_t[slot] - delta)
				var elapsed: float = STEP_TIME * float(STEPS) - burst_t[slot]
				burst_step[slot] = clampi(int(elapsed / STEP_TIME), 0, STEPS - 1)
				if burst_t[slot] > 0.0:
					busy = true
			for slot in range(ring_t.size()):
				if ring_t[slot] <= 0.0:
					continue
				ring_t[slot] = maxf(0.0, ring_t[slot] - delta)
				if ring_t[slot] > 0.0:
					busy = true
		if break_target > 0.0 or break_heat > 0.0:
			break_heat = move_toward(break_heat, break_target, delta * 2.5)
			if break_heat > 0.001:
				busy = true
		visible = busy
		if busy:
			queue_redraw()

	func _draw() -> void:
		if break_heat > 0.001:
			_draw_break()
		for slot in range(burst_t.size()):
			if burst_t[slot] <= 0.0:
				continue
			_draw_burst(slot)
		for slot in range(ring_t.size()):
			if ring_t[slot] <= 0.0:
				continue
			_draw_ring(slot)
		if word_t > 0.0:
			_draw_word()

	func _draw_burst(slot: int) -> void:
		var step: int = burst_step[slot]
		if step < 0 or step >= frame_polys.size():
			return
		var step_polys: Array = frame_polys[step]
		var scale_v: float = burst_scale(get_viewport_rect().size, burst_p[slot])
		draw_set_transform(burst_centre[slot], 0.0, Vector2(scale_v, scale_v))
		for entry in step_polys:
			draw_colored_polygon(entry[0], entry[1])
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_ring(slot: int) -> void:
		var k: float = 1.0 - ring_t[slot] / RING_LIFE
		var radius: float = lerpf(14.0, get_viewport_rect().size.y * 0.14 * ring_p[slot], sqrt(clampf(k, 0.0, 1.0)))
		var fade: float = 1.0 - k
		draw_arc(ring_centre[slot], radius, 0.0, TAU, 48, Color(P5_BONE.r, P5_BONE.g, P5_BONE.b, 0.7 * fade), 2.0)

	func _draw_word() -> void:
		var vp: Vector2 = get_viewport_rect().size
		var font: Font = ThemeDB.fallback_font
		var font_px: int = int(clampf(vp.y * 0.075, 24.0, 72.0))
		var width: float = font.get_string_size(word_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		var at := Vector2(
			clampf(word_centre.x - width * 0.5, 12.0, maxf(12.0, vp.x - width - 12.0)),
			clampf(word_centre.y - vp.y * 0.14, float(font_px) + 12.0, maxf(float(font_px) + 12.0, vp.y - word_floor_px)))
		var alpha: float = clampf(word_t / WORD_TIME * 2.0, 0.0, 1.0)
		draw_string_outline(font, at, word_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, 10, Color(P5_ECLIPSE.r, P5_ECLIPSE.g, P5_ECLIPSE.b, alpha))
		draw_string(font, at, word_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, Color(P5_GOLD.r, P5_GOLD.g, P5_GOLD.b, alpha))

	func _draw_break() -> void:
		var vp: Vector2 = get_viewport_rect().size
		var heat: float = clampf(break_heat, 0.0, 1.0)
		var centre: Vector2 = vp * 0.5
		# Normalised cracks: one transform, no per-frame point math.
		draw_set_transform(centre, 0.0, centre)
		var bone_col: Color = Color(P5_BONE.r, P5_BONE.g, P5_BONE.b, 0.26 * heat)
		var ink_col: Color = Color(P5_CRIMSON.r, P5_CRIMSON.g, P5_CRIMSON.b, 0.52 * heat)
		for crack in cracks:
			draw_polyline(crack, bone_col, 0.0038)
			draw_polyline(crack, ink_col, 0.0014)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# The word lands only once the glass is properly broken.
		if heat <= 0.45:
			return
		var pulse: float = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.011)
		var font_px: int = int(clampf(vp.x * 0.085, 30.0, 96.0))
		var word_alpha: float = clampf((heat - 0.45) / 0.55, 0.0, 1.0) * pulse
		var word_y: float = centre.y + float(font_px) * 0.34
		draw_string(ThemeDB.fallback_font, Vector2(0.0, word_y) + Vector2(3.0, 3.0), BREAK_TEXT, HORIZONTAL_ALIGNMENT_CENTER, vp.x, font_px, Color(P5_ECLIPSE.r, P5_ECLIPSE.g, P5_ECLIPSE.b, 0.75 * word_alpha))
		draw_string(ThemeDB.fallback_font, Vector2(0.0, word_y), BREAK_TEXT, HORIZONTAL_ALIGNMENT_CENTER, vp.x, font_px, Color(P5_CRIMSON.r, P5_CRIMSON.g, P5_CRIMSON.b, word_alpha))

# --- Minecraft-Style Custom Arena Blocks & MultiMesh Flora ---
var custom_block_nodes: Array[Dictionary] = []

# --- Sound ---
# play_sfx() is the one door for effects. sound_bank.gd plays them: blows, steel, whooshes and taps are CC0 recordings
# (docs/AUDIO_LICENCES.md); the cues in SYNTH_CUES are tones baked here once, with a fixed seed, at load.
const StallLog := preload("res://stall_log.gd")
const SoundBank := preload("res://sound_bank.gd")
var sounds: Node = null
const SFX_MIX_RATE: float = 22050.0
const SFX_HISTORY_MAX: int = 8
const SFX_BOSS_AWAKEN: String = "boss_awaken"
const SFX_UNBLOCKABLE_WARN: String = "unblockable_warn"
const SFX_STAGGER_BREAK: String = "stagger_break"
const SFX_STAGGER_FINISHER: String = "stagger_finisher"
const SFX_GATE_TRAVEL: String = "gate_travel"
const SFX_GATE_SEALED: String = "gate_sealed"
const SFX_WALL_KICK: String = "wall_kick"
const SFX_PARRY: String = "parry"
const SFX_PUNCH_LIGHT: String = "punch_light"
const SFX_PUNCH_HEAVY: String = "punch_heavy"
const SFX_FACE_LIGHT: String = "punch_face_light" # new hits: on the face, and a heavy one on the body
const SFX_FACE_HEAVY: String = "punch_face_heavy"
const SFX_BODY_HEAVY: String = "punch_body_heavy"
const SFX_DEFLECT_CLANG: String = "deflect_clang"
const SFX_DUAL_CAST_HUM: String = "dual_cast_hum"
const SFX_DUAL_CAST_FIRE: String = "dual_cast_fire"
const SFX_INK_CUT_CRACK: String = "ink_cut_crack"
const SFX_SWING: String = "slash"
const SFX_SWING_HEAVY: String = "slash_heavy"
const SFX_GUARD: String = "guard"
const SFX_KO: String = "ko"
const SFX_MENU_TAP: String = "menu_tap"

# cue -> [duration_s, [[start_hz, end_hz, gain, noise_mix, partial], ...], swell?]
# Warnings, gates and stings without a recording: noise over tight inharmonic partials (2.76 / 3.41 read as a struck plate).
# Block 6: the Aura Flex chime, a clean rising bell.
const SFX_AURA_CHIME: String = "aura_chime"
const SYNTH_CUES: Dictionary = {
	SFX_AURA_CHIME: [0.55, [[1320.0, 1320.0, 0.30, 0.02, 2.0], [1980.0, 1985.0, 0.20, 0.02, 1.5], [660.0, 660.0, 0.14, 0.0, 2.76]]],
	"build": [0.06, [[320.0, 480.0, 0.30, 0.30, 2.0]]],
	SFX_BOSS_AWAKEN: [0.55, [[42.0, 30.0, 0.62, 0.12, 2.0], [1240.0, 1520.0, 0.14, 0.35, 3.41], [2180.0, 2610.0, 0.08, 0.40, 2.76]]],
	SFX_UNBLOCKABLE_WARN: [0.32, [[196.0, 188.0, 0.32, 0.25, 2.76], [233.0, 222.0, 0.26, 0.35, 3.41], [392.0, 370.0, 0.10, 0.40, 2.76]]],
	SFX_STAGGER_BREAK: [0.16, [[240.0, 74.0, 0.40, 0.65, 2.2], [1980.0, 1180.0, 0.20, 0.50, 2.76], [3020.0, 2400.0, 0.10, 0.45, 3.41]]],
	SFX_STAGGER_FINISHER: [0.30, [[62.0, 34.0, 0.58, 0.30, 2.0], [74.0, 40.0, 0.42, 0.45, 2.2], [640.0, 180.0, 0.18, 0.55, 3.41]]],
	SFX_GATE_TRAVEL: [0.60, [[110.0, 132.0, 0.34, 0.08, 2.0], [165.0, 198.0, 0.20, 0.12, 2.76], [330.0, 396.0, 0.10, 0.10, 3.41]]],
	SFX_GATE_SEALED: [0.22, [[55.0, 36.0, 0.44, 0.50, 2.0], [880.0, 640.0, 0.10, 0.45, 2.76]]],
	SFX_WALL_KICK: [0.12, [[180.0, 92.0, 0.40, 0.65, 2.3], [1760.0, 1320.0, 0.16, 0.50, 3.41]]],
	SFX_DUAL_CAST_HUM: [0.80, [[180.0, 360.0, 0.26, 0.04, 2.0], [540.0, 1080.0, 0.18, 0.06, 1.5], [905.0, 1790.0, 0.08, 0.10, 2.76]], true],
	"sign_rise": [0.16, [[210.0, 330.0, 0.34, 0.35, 2.3], [1240.0, 1560.0, 0.10, 0.45, 2.76]]], # wood on wood, each sign its own height
	"sign_root": [0.20, [[120.0, 78.0, 0.44, 0.30, 2.3], [620.0, 470.0, 0.10, 0.45, 2.76]]],
	"sign_open": [0.18, [[260.0, 250.0, 0.30, 0.50, 2.3], [1750.0, 1500.0, 0.10, 0.50, 3.41]]],
	"sign_close": [0.12, [[180.0, 165.0, 0.42, 0.40, 2.3], [940.0, 860.0, 0.14, 0.40, 2.76]]],
	"sign_turn": [0.18, [[230.0, 160.0, 0.32, 0.40, 2.3], [860.0, 1300.0, 0.10, 0.45, 3.41]]],
	"toll": [1.60, [[98.0, 97.0, 0.46, 0.02, 2.0], [196.0, 194.5, 0.26, 0.02, 1.2], [233.0, 232.0, 0.22, 0.02, 1.5], [489.0, 488.0, 0.12, 0.03, 2.67], [62.0, 48.0, 0.30, 0.35, 2.0]]], # the cracked bell
	SFX_INK_CUT_CRACK: [0.45, [[70.0, 32.0, 0.50, 0.15, 2.0], [2480.0, 1900.0, 0.27, 0.45, 2.76], [860.0, 400.0, 0.24, 0.65, 3.41]]],
}

# The baked tones, as plain data: a device-less run still proves every one is valid and non-silent.
var synth_frames: Dictionary = {}
# Ink Cut silence drop: while set, only the parry clang that opened it may sound.
var ink_duck_active: bool = false
var last_sfx_cue: String = ""
var sfx_play_count: int = 0
var sfx_history: Array[String] = []
var sfx_enabled_flag: bool = true
var sfx_volume_linear: float = 0.75

# Hard cap on player-placed blocks: each one allocates fresh meshes, so an
# unbounded build session could tank a phone.
const MAX_USER_BLOCKS: int = 120

# =============================================================================
#  V6 TASK 2A - CURATED 3-REGION ARENA LAYOUTS
#  Deterministic per-region prop tables, built through spawn_arena_block() so
#  every curated piece stays solid, destructible and painted by stone_mat (the
#  region palette). Spec order is [kind, x, y, z, rot_y_deg]; positions are
#  snapped to the 2 m grid like Tab 6 blocks. Plain data on purpose, so the gate
#  can assert an exact prop count per region.
# =============================================================================
const CURATED_REGION_LAYOUTS: Dictionary = {
	# 0 INK_CATHEDRAL - symmetrical nave: wall-runnable pillars, ruined arches.
	0: [
		["GOTHIC_PILLAR", -12.0, 0.0, -10.0, 0.0],
		["GOTHIC_PILLAR", 12.0, 0.0, -10.0, 0.0],
		["GOTHIC_PILLAR", -22.0, 0.0, -14.0, 0.0],
		["GOTHIC_PILLAR", 22.0, 0.0, -14.0, 0.0],
		["GOTHIC_PILLAR", -16.0, 0.0, -24.0, 0.0],
		["GOTHIC_PILLAR", 16.0, 0.0, -24.0, 0.0],
		["GOTHIC_PILLAR", -8.0, 0.0, -32.0, 0.0],
		["GOTHIC_PILLAR", 8.0, 0.0, -32.0, 0.0],
		["RUINED_ARCH", -32.0, 0.0, -40.0, 90.0],
		["RUINED_ARCH", 32.0, 0.0, -40.0, 90.0],
		["RUINED_ARCH", -32.0, 0.0, 6.0, 90.0],
		["RUINED_ARCH", 32.0, 0.0, 6.0, 90.0],
	],
	# 1 BLAME_MEGASTRUC - staggered monoliths + raised ledges for wall-run kick-offs.
	1: [
		["BLAME_MONOLITH", -24.0, 0.0, -16.0, 0.0],
		["BLAME_MONOLITH", -8.0, 0.0, -32.0, 0.0],
		["BLAME_MONOLITH", 8.0, 4.0, -16.0, 0.0],
		["BLAME_MONOLITH", 24.0, 0.0, -32.0, 0.0],
		["RUINED_ARCH", 0.0, 8.0, -46.0, 0.0],
		["ANIME_FLORA_PATCH", -30.0, 0.0, -6.0, 0.0],
		["ANIME_FLORA_PATCH", 30.0, 0.0, -6.0, 0.0],
	],
	# 2 GOTHIC_ECLIPSE - obsidian ruined-arch sanctum built for the flooded floor.
	2: [
		["RUINED_ARCH", -18.0, 0.0, -22.0, 0.0],
		["RUINED_ARCH", 18.0, 0.0, -22.0, 0.0],
		["RUINED_ARCH", 0.0, 0.0, -6.0, 90.0],
		["GOTHIC_PILLAR", -26.0, 0.0, -4.0, 0.0],
		["GOTHIC_PILLAR", 26.0, 0.0, -4.0, 0.0],
		["ANIME_FLORA_PATCH", -12.0, 0.0, 10.0, 0.0],
		["ANIME_FLORA_PATCH", 12.0, 0.0, 10.0, 0.0],
	],
}

# Curated props live apart from Tab 6's custom_block_nodes: a region switch must
# never eat the player's build, and a saved build must never eat the region.
var curated_region_props: Array[Dictionary] = []
var curated_region_idx: int = 0
# Counts every change to the arena's meshes; arena_batch.gd re-reads on a change.
var arena_revision: int = 0
const ArenaBounds := preload("res://arena_bounds.gd")
const ArenaCel := preload("res://arena_cel.gd")
# Wall radius: curated props spread outward to it and gates stand against it.
var arena_radius: float = ArenaBounds.DEFAULT_RADIUS
const GATE_WALL_INSET: float = 4.0

# =============================================================================
#  V6 TASK 2B - PHYSICAL SHORTCUT GATES
#  One low-poly arch + emissive beacon per gate, spawned by the same call that
#  builds the region's curated props, so a switch can never strand a gate from
#  the layout that just left. Specs are [target_region, flag, x, z, rot_y_deg];
#  an empty flag is a permanent return gate. Deliberately body-less: a visual
#  marker needs no StaticBody3D, so a region switch cannot leak a Jolt RID.
# =============================================================================
const SHORTCUT_GATE_LAYOUTS: Dictionary = {
	# 0 INK_CATHEDRAL hub: both edge gates are sealed until their rival falls.
	0: [
		[1, "shortcut_blame_unlocked", -36.0, -2.0, 90.0],
		[2, "shortcut_eclipse_unlocked", 36.0, -2.0, 90.0],
	],
	# 1 BLAME_MEGASTRUC: the way back is always open, the eclipse shortcut is not.
	1: [
		[0, "", 0.0, 14.0, 0.0],
		[2, "shortcut_eclipse_unlocked", -36.0, 2.0, 90.0],
	],
	# 2 GOTHIC_ECLIPSE: only the return gate.
	2: [
		[0, "", 0.0, 14.0, 0.0],
	],
}
const SHORTCUT_GATE_LOCKED_COLOR: Color = Color(0.42, 0.05, 0.09)
const SHORTCUT_GATE_OPEN_COLOR: Color = Color(1.0, 0.82, 0.24)

var shortcut_gates: Array[Dictionary] = []

func _ready() -> void:
	_setup_sounds()
	_setup_afterimage_pool()
	_setup_slash_arc_pool()
	_setup_cel_smoke_pool()
	_setup_screen_slash()
	ArenaCel.set_water(&"water_on", 0.0)
	_setup_destructible_arena()
	_setup_ink_blotch_pool()

# V8 Task 6: one deterministic teardown pass. Every pooled transient is detached
# and free()d here rather than queue_free()d: a deferred free is still alive when
# the tree finishes collapsing, which is exactly what the gate reads as a leaked
# node / RID. Nothing is allocated in here — a Node.new() during _exit_tree is the
# orphan the sweep is looking for.
func _exit_tree() -> void:
	set_process(false)
	set_physics_process(false)
	teardown_transients()

func teardown_transients() -> void:
	for i in range(sigil_timers.size()):
		sigil_timers[i] = 0.0
	for i in range(slash_timers.size()):
		slash_timers[i] = 0.0
	for i in range(afterimage_alphas.size()):
		afterimage_alphas[i] = 0.0
	dash_fx_timer = 0.0
	for p in cel_smoke_pool:
		p["timer"] = 0.0
	# Ink Blotch pool: wipe every slot so active_ink_blotch_count() == 0.
	for i in range(_ink_slots.size()):
		_ink_slots[i]["active"] = false
		_ink_slots[i]["pos"] = Vector3(0.0, -50.0, 0.0)
		_ink_slots[i]["substance"] = INK_SUBSTANCE_NONE
		_ink_slots[i]["radius"] = 0.0
		_ink_slots[i]["spawn_tick"] = 0
		_ink_slots[i]["base_scale"] = 1.0
		_ink_slots[i]["ttl"] = -1.0
	_update_ink_multimesh()
	for d in debris_pool:
		d["timer"] = 0.0
	for mi in sigil_rings:
		_free_transient(mi)
	for arc in slash_arcs:
		_free_transient(arc)
	for mi in afterimages:
		_free_transient(mi)
	for p in cel_smoke_pool:
		_free_transient(p.get("mi", null))
	for d in debris_pool:
		_free_transient(d.get("mesh", null))
	for c in crater_pool:
		_free_transient(c)
	_free_transient(dash_fx_mesh)
	_free_transient(comic_layer)
	_free_transient(screen_slash)
	_free_transient(slash_layer)
	if sounds != null and is_instance_valid(sounds):
		sounds.stop_all()
	sigil_rings.clear()
	sigil_mats.clear()
	sigil_timers.clear()
	sigil_bases.clear()
	sigil_base_cols.clear()
	slash_arcs.clear()
	slash_core_mats.clear()
	slash_core_cols.clear()
	slash_timers.clear()
	afterimages.clear()
	afterimage_mats.clear()
	afterimage_alphas.clear()
	cel_smoke_pool.clear()
	debris_pool.clear()
	crater_pool.clear()
	dash_fx_mesh = null
	dash_fx_mat = null
	comic_layer = null
	screen_slash = null
	slash_layer = null

# Safe on null, and on a node the engine already took away.
func _free_transient(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() == self:
		remove_child(node)
	if not node.is_queued_for_deletion():
		node.free()

func _setup_sounds() -> void:
	sounds = SoundBank.new()
	sounds.name = "SoundBank"
	add_child(sounds)
	for cue in SYNTH_CUES:
		var frames: PackedVector2Array = _synth_frames_for(str(cue))
		var bytes := PackedByteArray()
		bytes.resize(frames.size() * 2)
		for i in range(frames.size()):
			bytes.encode_s16(i * 2, int(frames[i].x * 32767.0))
		var tone := AudioStreamWAV.new()
		tone.format = AudioStreamWAV.FORMAT_16_BITS
		tone.mix_rate = int(SFX_MIX_RATE)
		tone.data = bytes
		sounds.add_tone(str(cue), tone)

# "AURA +20 / INVITATION" anime callout. One reused billboard, so repeated
# flexes allocate nothing.
var aura_callout: Label3D = null
var _aura_callout_tween: Tween = null

func spawn_aura_callout(world_pos: Vector3) -> void:
	if aura_callout == null:
		aura_callout = Label3D.new()
		aura_callout.name = "AuraCallout"
		aura_callout.text = "AURA +20\nINVITATION"
		aura_callout.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		aura_callout.no_depth_test = true
		aura_callout.fixed_size = true
		aura_callout.pixel_size = 0.0011
		aura_callout.font_size = 44
		aura_callout.outline_size = 14
		aura_callout.modulate = Color(1.0, 0.84, 0.36)
		aura_callout.outline_modulate = Color(0.03, 0.0, 0.03)
		aura_callout.top_level = true
		aura_callout.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(aura_callout)
	if _aura_callout_tween:
		_aura_callout_tween.kill()
	aura_callout.global_position = world_pos + Vector3(0.0, 2.7, 0.0)
	aura_callout.transparency = 0.0
	aura_callout.visible = true
	_aura_callout_tween = aura_callout.create_tween()
	_aura_callout_tween.tween_property(aura_callout, "global_position:y", world_pos.y + 3.1, 0.7)
	_aura_callout_tween.tween_property(aura_callout, "transparency", 1.0, 0.25)
	_aura_callout_tween.tween_callback(aura_callout.hide)
	spawn_step_sigil(world_pos + Vector3(0.0, 1.9, 0.0), Color(1.0, 0.8, 0.25), 1.2)

func play_sfx(kind: String) -> void:
	# Muted in Tab 8: no sound AND no bookkeeping, so a test can prove silence.
	if not sfx_enabled_flag:
		return
	if sounds == null or not sounds.has_cue(kind):
		return
	if ink_duck_active and kind != SFX_DEFLECT_CLANG:
		return
	last_sfx_cue = kind
	sfx_play_count += 1
	if sfx_history.size() >= SFX_HISTORY_MAX:
		sfx_history.remove_at(0)
	sfx_history.append(kind)
	sounds.play(kind)
	if kind == SFX_PUNCH_HEAVY or kind == SFX_FACE_HEAVY or kind == SFX_BODY_HEAVY:
		sounds.duck(duck_heavy_db, 0.12, 0.5)
	elif kind == SFX_KO:
		sounds.duck(duck_ko_db, 0.9, 1.8)

# Fires the clang, then holds every other cue until end_ink_duck(); what still rings, music included, fades into true silence.
func begin_ink_duck() -> void:
	ink_duck_active = false
	play_sfx(SFX_DEFLECT_CLANG)
	ink_duck_active = true
	sounds.hush(true)

# `completed` is a landed or timed-out cut; pause and abort restore gain silently.
func end_ink_duck(completed: bool) -> void:
	ink_duck_active = false
	sounds.hush(false)
	if completed:
		play_sfx(SFX_INK_CUT_CRACK)

func _update_ink_multimesh() -> void:
	if _ink_blotch_mm == null or _ink_blotch_mm.multimesh == null:
		return
	var mm := _ink_blotch_mm.multimesh
	var colors := PackedColorArray()
	colors.resize(INK_BLOTCH_POOL_SIZE)
	for i in range(INK_BLOTCH_POOL_SIZE):
		var slot: Dictionary = _ink_slots[i]
		var blotch_scale: float = 1.0 if slot["active"] else 0.0
		var t := Transform3D().scaled(Vector3(blotch_scale, blotch_scale, blotch_scale))
		t.origin = slot["pos"]
		mm.set_instance_transform(i, t)
		if slot["active"]:
			var sub: int = int(slot["substance"])
			colors[i] = Color(float(sub), 1.0, 0.0, 0.0)
		else:
			colors[i] = Color(0.0, 0.0, 0.0, 0.0)
		mm.set_instance_color(i, colors[i])

func _process(delta: float) -> void:
	if not StallLog.on:
		_do_process(delta)
		return
	var t0: int = Time.get_ticks_usec()
	_do_process(delta)
	StallLog.add("effects", t0)

func _do_process(delta: float) -> void:
	# Ink Blotch pool: gentle 4 Hz pulse on armed Gold Crater slots so detonation
	# targets stay readable before the shotgun/feel cue lands.
	var t := Time.get_ticks_msec() * 0.001
	for i in range(INK_BLOTCH_POOL_SIZE):
		var slot: Dictionary = _ink_slots[i]
		if not slot["active"]:
			continue
		if int(slot["substance"]) == INK_SUBSTANCE_GOLD_CRATER:
			# B fix: Gold Crater TTL — each frame, burn down the 8.0 s lifetime; when it
			# expires the slot is deactivated and hidden at the sink so the MultiMesh is
			# refreshed without leaving a lingering visible crater.
			var ttl: float = float(slot["ttl"])
			if ttl > 0.0:
				ttl -= delta
				slot["ttl"] = ttl
				if ttl <= 0.0:
					slot["active"] = false
					slot["pos"] = Vector3(0.0, -50.0, 0.0)
					slot["substance"] = INK_SUBSTANCE_NONE
					slot["ttl"] = -1.0
					_update_ink_multimesh()
					continue
			var pulse: float = 1.0 + 0.10 * sin(t * 25.13)
			var mm := _ink_blotch_mm.multimesh
			var sc: float = slot["base_scale"] * pulse
			var tt: Transform3D = Transform3D().scaled(Vector3(sc, sc, sc))
			tt.origin = slot["pos"]
			mm.set_instance_transform(i, tt)
	# The fracture only needs to know how hurt the fighter is, and this node is a
	# child of that fighter: one cached property read per frame, no allocation.
	_follow_host_hp()

# The player pushes Tab 8 in once per physics tick.
var duck_heavy_db: float = 7.0
var duck_ko_db: float = 20.0

func set_sfx_tuning(enabled: bool, linear_volume: float, music_volume: float = 0.75, heavy_db: float = 7.0, ko_db: float = 20.0) -> void:
	sfx_enabled_flag = enabled
	sfx_volume_linear = clampf(linear_volume, 0.0, 1.0)
	duck_heavy_db = heavy_db
	duck_ko_db = ko_db
	if sounds != null:
		sounds.set_volumes(sfx_volume_linear, music_volume)

# One dB conversion for both the setter and every shot, clamped so a 0.0 slider
# is silence rather than a -inf volume.
func synth_volume_db() -> float:
	return linear_to_db(maxf(0.001, clampf(sfx_volume_linear, 0.0, 1.0)))

func has_synth_cue(cue: String) -> bool:
	return SYNTH_CUES.has(cue)

func synth_frame_count(cue: String) -> int:
	return _synth_frames_for(cue).size()

func synth_peak(cue: String) -> float:
	var peak: float = 0.0
	for fr in _synth_frames_for(cue):
		peak = maxf(peak, absf(fr.x))
	return peak

func _synth_frames_for(cue: String) -> PackedVector2Array:
	if synth_frames.has(cue):
		var cached: PackedVector2Array = synth_frames[cue]
		return cached
	return _bake_synth_cue(cue)

# Bakes one cue at 22.05 kHz. Deterministic (seeded noise) so a headless run and
# a phone hear the same buffer, and so a test can compare peaks across runs.
func _bake_synth_cue(cue: String) -> PackedVector2Array:
	var spec: Array = SYNTH_CUES.get(cue, [])
	if spec.size() < 2:
		return PackedVector2Array()
	var dur: float = maxf(0.02, float(spec[0]))
	var layers: Array = spec[1]
	var swell: bool = spec.size() > 2 and bool(spec[2])
	var frames := PackedVector2Array()
	frames.resize(int(round(dur * SFX_MIX_RATE)))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cue)
	var count: int = frames.size()
	for i in range(count):
		var t: float = float(i) / SFX_MIX_RATE
		var prog: float = clampf(t / dur, 0.0, 1.0)
		# 2 ms attack + exponential decay: percussive, never a click.
		var env: float = minf(1.0, t / 0.002) * pow(1.0 - prog, 1.7)
		if swell:
			env = pow(prog, 0.8) * minf(1.0, (1.0 - prog) * 8.0)
		var samp: float = 0.0
		for layer in layers:
			var f0: float = float(layer[0])
			var f1: float = float(layer[1])
			var gain: float = float(layer[2])
			var noise: float = float(layer[3])
			var partial: float = float(layer[4])
			# Integrate the sweep so the phase never jumps mid-cue.
			var phase: float = f0 * t + (f1 - f0) * t * prog * 0.5
			var tone: float = sin(phase * TAU) + 0.35 * sin(phase * TAU * partial)
			samp += lerpf(tone, rng.randf_range(-1.0, 1.0), noise) * gain
		samp = clampf(samp * env, -1.0, 1.0)
		frames[i] = Vector2(samp, samp)
	synth_frames[cue] = frames
	return frames

func _setup_afterimage_pool() -> void:
	var cyl_cap := CapsuleMesh.new()
	cyl_cap.radius = 0.45
	cyl_cap.height = 1.75
	for i in range(3):
		var mi := MeshInstance3D.new()
		mi.mesh = cyl_cap
		mi.top_level = true
		mi.visible = false
		var mat := StandardMaterial3D.new()
		mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
		mat.albedo_color = Color(0.95, 0.12, 0.18, 0.0)
		mi.material_override = mat
		add_child(mi)
		afterimages.append(mi)
		afterimage_mats.append(mat)

	dash_fx_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.4
	cyl.bottom_radius = 0.4
	cyl.height = 2.6
	dash_fx_mesh.mesh = cyl
	dash_fx_mesh.top_level = true
	dash_fx_mesh.visible = false
	dash_fx_mat = StandardMaterial3D.new()
	dash_fx_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	dash_fx_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	dash_fx_mat.albedo_color = Color(0.95, 0.15, 0.2, 0.85)
	dash_fx_mesh.material_override = dash_fx_mat
	add_child(dash_fx_mesh)

	# V8 Task 1A: hollow flattened torus. A solid disc with ALPHA_HASH stippled and
	# flickered against the floor, and it could not read as a ring at all.
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.33
	ring_mesh.outer_radius = 1.38
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 8
	sigil_timers.resize(SIGIL_POOL_SIZE)
	sigil_bases.resize(SIGIL_POOL_SIZE)
	sigil_base_cols.resize(SIGIL_POOL_SIZE)
	sigil_alpha_mul.resize(SIGIL_POOL_SIZE)
	sigil_alpha_mul.fill(1.0)
	for i in range(SIGIL_POOL_SIZE):
		var sm := MeshInstance3D.new()
		sm.mesh = ring_mesh
		sm.top_level = true
		sm.visible = false
		sm.scale = Vector3(1.0, SIGIL_FLATTEN, 1.0)
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmat.albedo_color = Color(0.95, 0.15, 0.2, 0.0)
		var edge := StandardMaterial3D.new()
		edge.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		edge.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		edge.cull_mode = BaseMaterial3D.CULL_FRONT
		edge.grow = true
		edge.grow_amount = 0.035
		edge.albedo_color = Color(0.015, 0.01, 0.025, 0.0)
		rmat.next_pass = edge
		sm.material_override = rmat
		add_child(sm)
		sigil_rings.append(sm)
		sigil_mats.append(rmat)

func _setup_slash_arc_pool() -> void:
	var outer_mesh := TorusMesh.new()
	outer_mesh.inner_radius = 1.95
	outer_mesh.outer_radius = 2.07
	outer_mesh.rings = 24
	outer_mesh.ring_segments = 8

	var inner_mesh := TorusMesh.new()
	inner_mesh.inner_radius = 1.99
	inner_mesh.outer_radius = 2.03
	inner_mesh.rings = 24
	inner_mesh.ring_segments = 8

	var black_ink_mat := StandardMaterial3D.new()
	black_ink_mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	black_ink_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	black_ink_mat.albedo_color = Color(0.01, 0.01, 0.02, 0.5)

	slash_core_cols.resize(SLASH_ARC_POOL_SIZE)
	for i in range(SLASH_ARC_POOL_SIZE):
		var root_arc := Node3D.new()
		root_arc.top_level = true
		root_arc.visible = false

		var outer_mi := MeshInstance3D.new()
		outer_mi.mesh = outer_mesh
		outer_mi.scale = Vector3(1.0, 0.18, 0.55)
		outer_mi.material_override = black_ink_mat
		root_arc.add_child(outer_mi)

		var core_mi := MeshInstance3D.new()
		core_mi.mesh = inner_mesh
		core_mi.scale = Vector3(1.02, 0.26, 0.56)
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
		cmat.albedo_color = Color(0.98, 0.96, 0.92, 1.0)
		core_mi.material_override = cmat
		root_arc.add_child(core_mi)

		add_child(root_arc)
		slash_arcs.append(root_arc)
		slash_core_mats.append(cmat)

# Silent: the swing is heard when the arm sets off (gesture_combat), the arc is drawn on contact.
func spawn_slash_arc(origin: Vector3, forward_dir: Vector3, roll_deg: float, core_col: Color = Color(0.98, 0.96, 0.92)) -> void:
	var much: float = _sparkle()
	if slash_arcs.is_empty() or much <= 0.0:
		return
	if active_burst_count() >= MAX_ACTIVE_BURSTS:
		_evict_oldest_burst()
	var arc := slash_arcs[slash_idx]
	var cmat := slash_core_mats[slash_idx]
	arc.global_position = origin
	var f := forward_dir.normalized()
	if f.length_squared() < 0.01: f = Vector3.FORWARD
	var up_v := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
	arc.look_at(origin + f, up_v)
	arc.rotate_object_local(Vector3.FORWARD, deg_to_rad(roll_deg))
	arc.scale = Vector3.ONE * 0.75 * (lerpf(0.3, 1.0, much) if much < 1.0 else much)
	# Dark Seinen impact: the core lands bone-white and settles into the caller's
	# tone, so a heavy hit pops as hard on the pale nave as on a black monolith.
	slash_core_cols[slash_idx] = core_col
	cmat.albedo_color = IMPACT_BONE
	arc.visible = true
	slash_timers[slash_idx] = SLASH_ARC_LIFE
	slash_idx = (slash_idx + 1) % slash_arcs.size()

func _setup_destructible_arena() -> void:
	stone_mat = StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.76, 0.75, 0.73)
	stone_mat.roughness = 0.92
	stone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH

	dark_stone_mat = StandardMaterial3D.new()
	dark_stone_mat.albedo_color = Color(0.12, 0.12, 0.15)
	dark_stone_mat.roughness = 0.95
	dark_stone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH

	flora_mat = ShaderMaterial.new()
	flora_mat.shader = Shader.new()
	flora_mat.shader.code = """
shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec4 top_col : source_color = vec4(0.235, 0.267, 0.239, 1.0); // #3C443D (was neon mint)
uniform vec4 bot_col : source_color = vec4(0.145, 0.169, 0.149, 1.0); // #252B26
#include "res://grade.gdshaderinc"
void vertex() {
	float sway = sin(TIME * 3.2 + NODE_POSITION_WORLD.x * 0.8 + VERTEX.x * 2.0) * 0.18;
	VERTEX.x += sway * max(0.0, VERTEX.y);
}
void fragment() {
	ALBEDO = GRADE_VIEW(mix(bot_col.rgb, top_col.rgb, clamp(VERTEX.y, 0.0, 1.0)));
}
"""

	# V6 Task 2A: the INK_CATHEDRAL nave moved into CURATED_REGION_LAYOUTS, so boot
	# and the region cycler build the arena through one code path.
	load_curated_region(0)

	var chunk_mesh := PrismMesh.new()
	chunk_mesh.size = Vector3(0.26, 0.38, 0.12)
	chunk_mesh.left_to_right = 0.2
	for i in range(28):
		var d_mi := MeshInstance3D.new()
		d_mi.mesh = chunk_mesh
		d_mi.top_level = true
		d_mi.visible = false
		d_mi.material_override = stone_mat if (i % 2 == 0) else dark_stone_mat
		d_mi.add_to_group("fx_mesh")
		add_child(d_mi)
		debris_pool.append({
			"mesh": d_mi, "vel": Vector3.ZERO, "rot_vel": Vector3.ZERO, "timer": 0.0
		})

	dash_brush = DashBrush.new() # in the tree from the start: the shader warm-up only knows what is there
	add_child(dash_brush)
	var crater_mesh := _ink_burst_mesh()
	var crater_ink := StandardMaterial3D.new()
	crater_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crater_ink.albedo_color = Color(0.035, 0.03, 0.04)
	crater_ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in range(6):
		var c_mi := MeshInstance3D.new()
		c_mi.mesh = crater_mesh
		c_mi.top_level = true
		c_mi.visible = false
		c_mi.material_override = crater_ink
		c_mi.add_to_group("fx_mesh")
		add_child(c_mi)
		crater_pool.append(c_mi)

# What a heavy blow leaves on the floor: ink thrown outward in uneven spikes with a few loose drops, not a disc. Lies flat, about 2.6 m far.
static func _ink_burst_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var pts := PackedVector3Array()
	var spikes: int = 26
	for i in range(spikes):
		var a: float = TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(spikes)
		var half: float = TAU / float(spikes) * rng.randf_range(0.35, 0.62)
		var foot: float = rng.randf_range(0.55, 0.85)
		var tip: float = rng.randf_range(1.0, 1.5) if i % 3 != 0 else rng.randf_range(1.9, 2.8)
		var l := Vector3(cos(a - half) * foot, 0.0, sin(a - half) * foot)
		var r := Vector3(cos(a + half) * foot, 0.0, sin(a + half) * foot)
		pts.append_array(PackedVector3Array([Vector3.ZERO, l, r, l, Vector3(cos(a) * tip, 0.0, sin(a) * tip), r]))
		if i % 4 == 1: # a drop that flew off
			var at := Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(1.8, 3.0)
			var s: float = rng.randf_range(0.05, 0.14)
			var out := Vector3(cos(a), 0.0, sin(a)) * s * 2.6
			var side := Vector3(-sin(a), 0.0, cos(a)) * s
			pts.append_array(PackedVector3Array([at - out * 0.4, at + side, at + out, at - out * 0.4, at + out, at - side]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	var out_mesh := ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out_mesh

# --- V10 Ink Blotch single-draw-call MultiMesh pool ----------------------
func _setup_ink_blotch_pool() -> void:
	# Jagged flat octagram: 8 outer points, 8 inner points at 0.42 radius,
	# with a 4-triangle jagged star cut at each inner vertex so the blotch reads
	# as shattered ink rather than a clean stop-sign.
	var outer_r: float = 1.0
	var inner_r: float = 0.42
	var jag_r: float = 0.28
	var verts := PackedVector3Array()
	var tris := PackedInt32Array()
	# Flat on Y: blotches live on the floor plane.
	for i in range(8):
		var a_out: float = float(i) / 8.0 * TAU - PI / 2.0
		var a_in: float = a_out + TAU / 16.0
		var p_out: Vector3 = Vector3(cos(a_out) * outer_r, 0.0, sin(a_out) * outer_r)
		var p_in: Vector3 = Vector3(cos(a_in) * inner_r, 0.0, sin(a_in) * inner_r)
		# jag tip slightly outside inner, pointing back toward the outer edge.
		var a_jag: float = a_in - 0.18
		var p_jag: Vector3 = Vector3(cos(a_jag) * jag_r, 0.0, sin(a_jag) * jag_r)
		var base: int = verts.size()
		verts.append(p_out)
		verts.append(p_in)
		verts.append(p_jag)
		tris.append(base)
		tris.append(base + 1)
		tris.append(base + 2)
		# Second triangle fans the jag out toward the next outer point so the
		# star edge is a hard shard, not a needle.
		var nxt: int = (i + 1) % 8
		var a_next_out: float = float(nxt) / 8.0 * TAU - PI / 2.0
		var p_next_out: Vector3 = Vector3(cos(a_next_out) * outer_r, 0.0, sin(a_next_out) * outer_r)
		verts.append(p_next_out)
		tris.append(base + 2)
		tris.append(base + 1)
		tris.append(base + 3)
	# centre cap: a single triangle fan so the polygon is not a ring.
	var c0: int = verts.size()
	verts.append(Vector3(0.0, 0.0, 0.0))
	for i in range(8):
		var a_out: float = float(i) / 8.0 * TAU - PI / 2.0
		var p_out: Vector3 = Vector3(cos(a_out) * outer_r, 0.0, sin(a_out) * outer_r)
		verts.append(p_out)
		tris.append(c0)
		tris.append(c0 + 1 + i)
		tris.append(c0 + 2 + i if i < 7 else c0 + 1)
	_ink_blotch_mesh = ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = tris
	_ink_blotch_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	_ink_blotch_mat = StandardMaterial3D.new()
	_ink_blotch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink_blotch_mat.vertex_color_use_as_albedo = true
	_ink_blotch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ink_blotch_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ink_blotch_mat.render_priority = 1

	_ink_blotch_mm = MultiMeshInstance3D.new()
	_ink_blotch_mm.name = "InkBlotchPool"
	_ink_blotch_mm.top_level = true
	_ink_blotch_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink_blotch_mm.multimesh = MultiMesh.new()
	_ink_blotch_mm.multimesh.mesh = _ink_blotch_mesh
	_ink_blotch_mm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_ink_blotch_mm.multimesh.use_colors = true
	_ink_blotch_mm.multimesh.use_custom_data = true
	_ink_blotch_mm.multimesh.instance_count = INK_BLOTCH_POOL_SIZE
	_ink_blotch_mm.material_override = _ink_blotch_mat
	_ink_blotch_mm.visible = true
	add_child(_ink_blotch_mm)

	# Preallocate slot state. Inactive slots are parked at the hidden sink with a
	# zero scale so _process only ever touches active instances.
	var hidden_sink: Vector3 = Vector3(0.0, -50.0, 0.0)
	for i in range(INK_BLOTCH_POOL_SIZE):
		_ink_slots.append({
			"active": false,
			"pos": hidden_sink,
			"substance": INK_SUBSTANCE_NONE,
			"radius": 0.0,
			"ttl": -1.0,
			"spawn_tick": 0,
			"base_scale": 1.0,
		})
	_ink_cursor = 0
	_update_ink_multimesh()

# Region 3's water is drawn by the floor itself (arena_cel.gd): one pass over the
# pixels, where a see-through plane on top paid for the whole screen twice.
func water_shown() -> bool:
	return float(ArenaCel.material(curated_region_idx).get_shader_parameter("water_on")) > 0.5

# Called once per physics tick by the player, so it must be change-driven: a
# blind set_shader_parameter every tick is a RenderingServer dirty-mark per frame.
func set_water_enabled(on: bool, wave_height: float = 0.12, ripple_strength: float = 1.0) -> void:
	var allowed: bool = on and _vfx_enabled("vfx_water_floor")
	if water_enabled != allowed:
		water_enabled = allowed
		ArenaCel.set_water(&"water_on", 1.0 if allowed else 0.0)
	var h := clampf(wave_height, 0.0, 0.65)
	if not is_equal_approx(h, _water_height_applied):
		_water_height_applied = h
		ArenaCel.set_water(&"water_wave", h)
	var r := clampf(ripple_strength, 0.0, 2.0)
	if not is_equal_approx(r, _water_ripple_applied):
		_water_ripple_applied = r
		ArenaCel.set_water(&"water_ripple", r)

# Change-driven, like set_water_enabled(): a blind set_shader_parameter every tick
# is a RenderingServer dirty-mark per frame, and these two only move when a
# fighter actually walks or lands.
func _update_water_floor(player_pos: Vector3) -> void:
	if not water_enabled:
		return
	if player_pos.distance_squared_to(_water_player_applied) > 0.0001:
		_water_player_applied = player_pos
		ArenaCel.set_water(&"water_player", player_pos)
	if water_boss_pos.distance_squared_to(_water_boss_applied) > 0.0001:
		_water_boss_applied = water_boss_pos
		ArenaCel.set_water(&"water_boss", water_boss_pos)

# =============================================================================
#  2-TONE CEL SMOKE  (video_4.mp4 — @NOBI_2D, 00:03–00:05)
#  A camera-facing quad with a hard violet/white boundary: the shadow band is a
#  step, not a gradient, which is the whole look. Pooled, so it allocates nothing.
# =============================================================================
const CEL_SMOKE_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 lit_col : source_color = vec4(0.949, 0.941, 1.0, 1.0);
uniform vec4 shadow_col : source_color = vec4(0.431, 0.353, 0.902, 1.0);
uniform float alpha : hint_range(0.0, 1.0) = 0.95;
#include "res://grade.gdshaderinc"

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) + 0.09 * sin(UV.x * 11.0 + UV.y * 8.0) + 0.05 * sin(UV.y * 17.0);
	// Hard silhouette, redrawn 12 times a second like a painted frame.
	r += 0.05 * sin(floor(TIME * 12.0) * 2.4 + atan(p.y, p.x) * 6.0);
	if (r > 0.88) { discard; }
	// Hard 2-band split, no interpolation between them.
	float lit = step(0.0, dot(p, normalize(vec2(-0.62, 0.78))) + 0.12);
	ALBEDO = GRADE_VIEW(r > 0.74 ? vec3(0.02, 0.01, 0.03) : mix(shadow_col.rgb, lit_col.rgb, lit));
	ALPHA = step(0.3, alpha);
}
"""

# The region look's effect palette.
var fx_core_color: Color = Color(0.949, 0.941, 1.0)
var fx_edge_color: Color = Color(0.431, 0.353, 0.902)

func set_fx_palette(core: Color, edge: Color) -> void:
	fx_core_color = core
	fx_edge_color = edge

func _setup_cel_smoke_pool() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	for i in range(CEL_SMOKE_POOL_SIZE):
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.top_level = true
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = CEL_SMOKE_SHADER
		mi.material_override = mat
		add_child(mi)
		cel_smoke_pool.append({"mi": mi, "mat": mat, "vel": Vector3.ZERO, "timer": 0.0, "life": 0.8})

func _setup_screen_slash() -> void:
	slash_layer = CanvasLayer.new()
	slash_layer.name = "ImpactSlashLayer"
	slash_layer.layer = 20
	add_child(slash_layer)
	screen_slash = ScreenSlash.new()
	screen_slash.name = "ScreenSlash"
	screen_slash.total = SCREEN_SLASH_TIME
	screen_slash.enabled = slash_enabled
	screen_slash.bone = IMPACT_BONE
	screen_slash.ink = IMPACT_INK
	screen_slash.crimson = IMPACT_CRIMSON
	slash_layer.add_child(screen_slash)
	# Same CanvasLayer, second Control child: the comic frames ride above the
	# ink slash without adding a layer, a viewport or a shader.
	comic_layer = ComicImpactLayer.new()
	comic_layer.name = "ComicImpactLayer"
	comic_layer.enabled = comic_enabled and not low_tier
	comic_layer.reduced = low_tier
	slash_layer.add_child(comic_layer)

# Project the 3D hit point to the screen and fire the CanvasLayer effect. With no
# camera (headless tests) it still fires at screen centre rather than going silent.
func trigger_screen_slash(world_pos: Vector3, angle_deg: float = -35.0, power: float = 1.0) -> void:
	if result_suppressed:
		return
	if not (_vfx_enabled("vfx_slash_arcs") or _vfx_enabled("vfx_comic_impact")):
		return
	var at: Vector2 = _screen_point(world_pos)
	if _vfx_enabled("vfx_slash_arcs") and slash_enabled and screen_slash != null:
		screen_slash.enabled = slash_enabled
		screen_slash.reduced = low_tier
		screen_slash.total = SCREEN_SLASH_TIME
		var ds_s: Variant = get_parent().get("data_store") if get_parent() != null else null
		screen_slash.shard_count = int(ds_s.tuning_get("fx_hud_shards", 7.0)) if ds_s != null else 0
		screen_slash.fire(at, deg_to_rad(angle_deg + randf_range(-7.0, 7.0)), power * slash_intensity)
	# V8 Account 2: the hit that the ink slash bisects also punches the stepped
	# crimson/bone/eclipse comic frames, so a crit never reads as a soft wash.
	if _vfx_enabled("vfx_comic_impact") and comic_layer != null:
		comic_layer.fire(at, power * slash_intensity)
		comic_burst_count += 1

func flash_impact_word(text: String, world_pos: Vector3) -> void:
	if result_suppressed or comic_layer == null or not _vfx_enabled("vfx_comic_impact"):
		return
	var ds: Variant = get_parent().get("data_store") if get_parent() != null else null
	if ds != null:
		comic_layer.word_floor_px = float(ds.tuning_get("fx_word_floor_px", 96.0))
	comic_layer.flash_word(text, _screen_point(world_pos))

# Hides the whole impact layer and drops anything still in flight, so a KO burst
# can neither cover the result card nor resume after a retry.
func set_result_suppressed(on: bool) -> void:
	if on == result_suppressed:
		return
	result_suppressed = on
	if slash_layer != null:
		slash_layer.visible = not on
	if on:
		if screen_slash != null:
			screen_slash.timer = 0.0
			screen_slash.visible = false
		if comic_layer != null:
			comic_layer.clear_transients()

# Shared projection so the slash, the comic frames and the parry rings can never
# disagree about where a hit landed. No camera (headless) = screen centre.
func _screen_point(world_pos: Vector3) -> Vector2:
	var at: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var cam := get_viewport().get_camera_3d()
	if cam != null and not cam.is_position_behind(world_pos):
		at = cam.unproject_position(world_pos)
	return at

# =============================================================================
#  PARRY SHOCKWAVE + LOW-HP SHATTER  (V8 Account 2)
#  A parry now answers with a bone sigil on the floor, a hard 2D shockwave ring
#  and a short comic burst. Purely additive: nothing else changes behaviour.
# =============================================================================
func _trick(which: String) -> bool:
	var host: Node = get_parent()
	return _sparkle() > 0.0 and (host.tricks.on(which) if host != null and host.get("tricks") != null else true)

func trigger_parry_shockwave(world_pos: Vector3, power: float = 1.0) -> void:
	parry_count += 1
	var p: float = clampf(power, 0.5, 1.6)
	spawn_step_sigil(world_pos + Vector3(0.0, 0.9, 0.0), IMPACT_BONE, 1.5 + 0.7 * p)
	spawn_cel_smoke(world_pos, 3, Vector3.UP, 0.5)
	play_sfx(SFX_PARRY)
	var host: Node = get_parent()
	if host != null and host.has_method("fx_light_pulse"):
		host.call("fx_light_pulse", world_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.9, 0.55), 0.9 * p, 0.06)
	if result_suppressed or not _vfx_enabled("vfx_comic_impact") or comic_layer == null or not _trick("slash"):
		return
	var at: Vector2 = _screen_point(world_pos)
	comic_layer.fire_parry(at, p)
	comic_layer.fire(at, p * 0.85)

# Change-driven: called by whoever owns the fighter's HP, and mirrored from the
# host body in _process. Redraw only happens when the state actually moves.
func set_hp_ratio(ratio: float) -> void:
	var r: float = clampf(ratio, 0.0, 1.0)
	if is_equal_approx(r, hp_ratio_applied):
		return
	hp_ratio_applied = r
	if not _vfx_enabled("vfx_low_hp_break") or comic_layer == null:
		return
	comic_layer.set_break((COMIC_BREAK_HP_RATIO - r) / COMIC_BREAK_HP_RATIO)

func _follow_host_hp() -> void:
	if comic_layer == null:
		return
	var host: Node = hp_host
	if host == null or not is_instance_valid(host):
		host = get_parent()
		hp_host = host
	if host == null:
		return
	var max_v: Variant = host.get("max_hp")
	if max_v == null:
		return
	var mx: float = float(max_v)
	if mx <= 0.0:
		return
	var hp_v: Variant = host.get("hp")
	if hp_v == null:
		return
	set_hp_ratio(float(hp_v) / mx)

# Everything the 4-tier profile + tab 8 own about VFX, in one setter.
func set_fx_budget(cap: int, low: bool, slash_on: bool, slash_power: float, smoke_on: bool, density: float) -> void:
	var pool_ceiling: int = maxi(1, cel_smoke_pool.size())
	fx_cap = clampi(cap, 0, mini(pool_ceiling, MAX_ACTIVE_SMOKE))
	low_tier = low
	# Keep the tier mirror honest without stomping an explicit HIGH/ULTRA call.
	if low:
		quality_tier = QUALITY_LOW
	elif quality_tier == QUALITY_LOW:
		quality_tier = QUALITY_HIGH
	slash_enabled = slash_on
	slash_intensity = clampf(slash_power, 0.0, 2.0)
	smoke_enabled = smoke_on
	smoke_density = clampf(density, 0.0, 2.0)
	if screen_slash:
		screen_slash.enabled = slash_on
		screen_slash.reduced = low
	comic_enabled = slash_on and not low
	if comic_layer:
		comic_layer.enabled = comic_enabled
		comic_layer.reduced = low

# --- V8 Task 6: transient caps, tier budget & eviction ---------------------
func set_quality_tier(tier: int) -> void:
	quality_tier = clampi(tier, QUALITY_LOW, QUALITY_ULTRA)
	low_tier = quality_tier == QUALITY_LOW
	if screen_slash:
		screen_slash.reduced = low_tier
	if comic_layer:
		comic_layer.reduced = low_tier
		comic_layer.enabled = comic_enabled and not low_tier

# Tier 0 LOW only trims how MANY puffs a burst emits (never below one). The
# readability cues — parry flash, vanish burst, telegraph ring — are alpha and
# scale driven, so they stay legible at 0.65 render scale.
func tier_burst_scale() -> float:
	if quality_tier <= QUALITY_LOW:
		return 0.6
	if quality_tier == QUALITY_MID:
		return 0.85
	return 1.0

func active_smoke_count() -> int:
	var n := 0
	for p in cel_smoke_pool:
		if float(p["timer"]) > 0.0:
			n += 1
	return n

func active_sigil_count() -> int:
	var n := 0
	for t in sigil_timers:
		if t > 0.0:
			n += 1
	return n

func active_burst_count() -> int:
	var n := 0
	for t in slash_timers:
		if t > 0.0:
			n += 1
	if dash_fx_timer > 0.0:
		n += 1
	return n

# Oldest-first eviction. At the cap the longest-running instance is recycled:
# bailing out instead used to drop the freshest impact while stale smoke kept
# drawing, which is why a rapid Z-Chase chain read as if nothing had happened.
func _oldest_smoke_index() -> int:
	var best := -1
	var best_elapsed := -1.0
	for i in range(cel_smoke_pool.size()):
		var p: Dictionary = cel_smoke_pool[i]
		if float(p["timer"]) <= 0.0:
			return i
		var elapsed: float = 1.0 - float(p["timer"]) / maxf(0.01, float(p["life"]))
		if elapsed > best_elapsed:
			best_elapsed = elapsed
			best = i
	return best

func _next_sigil_slot() -> int:
	var count: int = sigil_rings.size()
	var idx: int = sigil_idx
	var budget: int = maxi(1, mini(MAX_ACTIVE_SIGILS - ring_reserved, count))
	if active_sigil_count() >= budget:
		var oldest := -1
		var oldest_left := 1.0e9
		for i in range(sigil_timers.size()):
			if sigil_timers[i] > 0.0 and sigil_timers[i] < oldest_left:
				oldest_left = sigil_timers[i]
				oldest = i
		if oldest >= 0:
			idx = oldest
		# Over budget by more than one (the telegraph just claimed a slot): drop extras.
		var extra: int = active_sigil_count() - budget
		for i in range(sigil_timers.size()):
			if extra <= 0:
				break
			if i != idx and sigil_timers[i] > 0.0:
				sigil_timers[i] = 0.0
				sigil_rings[i].visible = false
				extra -= 1
	sigil_idx = (idx + 1) % count
	return idx

func _evict_oldest_burst() -> void:
	var oldest := -1
	var oldest_left := 1.0e9
	for i in range(slash_timers.size()):
		if slash_timers[i] > 0.0 and slash_timers[i] < oldest_left:
			oldest_left = slash_timers[i]
			oldest = i
	if oldest < 0:
		return
	slash_timers[oldest] = 0.0
	if oldest < slash_arcs.size():
		slash_arcs[oldest].visible = false

func spawn_cel_smoke(pos: Vector3, count: int = 5, dir: Vector3 = Vector3.UP, scale_mult: float = 1.0) -> void:
	if not _vfx_enabled("vfx_cel_smoke") or not smoke_enabled or fx_cap <= 0:
		return
	# Big puffs would bury the fists, so smoke stays small while punching.
	var host: Node = get_parent()
	if host != null and host.get("punch_fx") != null and host.punch_fx.punching():
		scale_mult *= host.data_store.tuning_get("punch_smoke_size", 0.25)
		if scale_mult <= 0.01:
			return
	# C1: round puffs are thinned (`fx_puff_scale`); hits read as angular shards and ink slashes instead.
	var puffs: int = int(round(float(count) * (host.data_store.tuning_get("fx_puff_scale", 0.35) if host != null and host.get("data_store") != null else 1.0)))
	if puffs <= 0:
		return
	_spawn_smoke_slots(pos, puffs, dir, scale_mult, fx_core_color, fx_edge_color)

# V10: pooled Void Ink Aura wisps drifting off the hero's head/collar during
# combat and Eclipse Awakening. Reuses the SAME cel-smoke pool (so there is no
# extra node budget, no second CanvasLayer and no new shader), capped strictly
# at CEL_SMOKE_POOL_SIZE and throttled by the shared fx_cap, with a dark obsidian
# ink tint. The slot loop is shared with spawn_cel_smoke, so there are zero
# per-frame allocations here too.
func spawn_void_ink_wisps(pos: Vector3, count: int = 3) -> void:
	if not _vfx_enabled("vfx_cel_smoke"):
		return
	_spawn_smoke_slots(pos, count, Vector3.UP, 1.0, Color(0.09, 0.06, 0.16), Color(0.03, 0.02, 0.08))

# Shared pooled slot acquisition: caps at min(fx_cap, pool size, MAX_ACTIVE_SMOKE),
# reuses the ring of cel_smoke_pool entries, and never allocates per frame.
func _spawn_smoke_slots(pos: Vector3, count: int, dir: Vector3, scale_mult: float, lit_col: Color, shadow_col: Color) -> void:
	if cel_smoke_pool.is_empty() or fx_cap <= 0:
		return
	var ceiling: int = mini(fx_cap, mini(cel_smoke_pool.size(), MAX_ACTIVE_SMOKE))
	if ceiling <= 0:
		return
	var active: int = active_smoke_count()
	var want: int = clampi(int(round(float(count) * smoke_density * tier_burst_scale())), 1, ceiling)
	var base_dir := dir.normalized() if dir.length_squared() > 0.01 else Vector3.UP
	for i in range(want):
		var idx := -1
		if active >= ceiling:
			idx = _oldest_smoke_index()
			if idx < 0:
				return
		else:
			idx = cel_smoke_idx
			cel_smoke_idx = (cel_smoke_idx + 1) % cel_smoke_pool.size()
			if float(cel_smoke_pool[idx]["timer"]) <= 0.0:
				active += 1
		var p: Dictionary = cel_smoke_pool[idx]
		var mi: MeshInstance3D = p["mi"]
		var mat: ShaderMaterial = p["mat"]
		mat.set_shader_parameter("lit_col", lit_col)
		mat.set_shader_parameter("shadow_col", shadow_col)
		var puff := base_dir * 4.0 + Vector3(randf_range(-1.0, 1.0), randf_range(0.1, 0.9), randf_range(-1.0, 1.0)) * 2.4
		p["vel"] = puff.normalized() * randf_range(2.0, 5.2)
		p["life"] = randf_range(0.55, 0.95)
		p["timer"] = float(p["life"])
		mi.global_position = pos + Vector3(randf_range(-0.5, 0.5), randf_range(0.0, 0.6), randf_range(-0.5, 0.5))
		mi.scale = Vector3.ONE * scale_mult * randf_range(0.7, 1.35)
		mi.rotation.z = randf() * TAU
		mat.set_shader_parameter("alpha", 0.95)
		mi.visible = true

func _update_cel_smoke(delta: float) -> void:
	for p in cel_smoke_pool:
		if float(p["timer"]) <= 0.0:
			continue
		p["timer"] = maxf(0.0, float(p["timer"]) - delta)
		var mi: MeshInstance3D = p["mi"]
		var v: Vector3 = p["vel"]
		mi.global_position += v * delta
		v.y += 1.4 * delta
		v.x = lerpf(v.x, 0.0, 2.4 * delta)
		v.z = lerpf(v.z, 0.0, 2.4 * delta)
		p["vel"] = v
		mi.scale += Vector3.ONE * (delta * 0.8)
		var k: float = float(p["timer"]) / maxf(0.01, float(p["life"]))
		(p["mat"] as ShaderMaterial).set_shader_parameter("alpha", clampf(k, 0.0, 1.0) * 0.95)
		if float(p["timer"]) <= 0.0:
			mi.visible = false

# --- V6 Task 2A: curated region arena load / clear ---------------------------
# Builds one region's curated arena and returns the prop count, so callers (and
# the gate) can assert the layout actually landed. Curated entries are flagged
# and never recorded as user blocks.
func load_curated_region(region_idx: int) -> int:
	arena_revision += 1
	clear_curated_region()
	curated_region_idx = region_idx
	for spec in CURATED_REGION_LAYOUTS.get(region_idx, []):
		var before: int = destructible_pillars.size()
		var pos := Vector3(float(spec[1]), float(spec[2]), float(spec[3]))
		spawn_arena_block(str(spec[0]), ArenaBounds.spread(pos, arena_radius), float(spec[4]), false)
		if destructible_pillars.size() > before:
			destructible_pillars[before]["curated"] = true
			curated_region_props.append(destructible_pillars[before])
	_spawn_shortcut_gates(region_idx)
	return curated_region_props.size()

func curated_prop_count() -> int:
	return curated_region_props.size()

# Detach + free() (not queue_free): a deferred free would leave the outgoing
# region's StaticBody3D RIDs alive at headless exit, which the gate reads as a leak.
func clear_curated_region() -> void:
	arena_revision += 1
	clear_shortcut_gates()
	for i in range(destructible_pillars.size() - 1, -1, -1):
		if not bool(destructible_pillars[i].get("curated", false)):
			continue
		var root: Node = destructible_pillars[i].get("root", null)
		if is_instance_valid(root) and not root.is_queued_for_deletion():
			if root.get_parent() == self:
				remove_child(root)
			root.free()
		destructible_pillars.remove_at(i)
	curated_region_props.clear()

# --- V6 Task 2B: physical shortcut gates -------------------------------------
func _spawn_shortcut_gates(region_idx: int) -> void:
	arena_revision += 1
	for spec in SHORTCUT_GATE_LAYOUTS.get(region_idx, []):
		var flag := str(spec[1])
		var root := Node3D.new()
		root.name = "ShortcutGate"
		root.top_level = true
		add_child(root)
		# The layout gives the bearing; the gate itself stands against the wall.
		var bearing := Vector2(float(spec[2]), float(spec[3])).normalized() * (arena_radius - GATE_WALL_INSET)
		root.global_position = Vector3(bearing.x, 0.0, bearing.y)
		root.rotation_degrees.y = float(spec[4])
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color(0.09, 0.09, 0.11)
		stone.roughness = 0.9
		for side in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pm := BoxMesh.new(); pm.size = Vector3(0.55, 5.6, 0.55)
			post.mesh = pm; post.position = Vector3(side * 1.9, 2.8, 0.0); post.material_override = stone
			root.add_child(post)
		var lintel := MeshInstance3D.new()
		var lm := BoxMesh.new(); lm.size = Vector3(4.4, 0.6, 0.7)
		lintel.mesh = lm; lintel.position = Vector3(0.0, 5.6, 0.0); lintel.material_override = stone
		root.add_child(lintel)
		# Unshaded slab: dim crimson sealed, bright gold open, no post-processing.
		var beacon_mat := StandardMaterial3D.new()
		beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beacon_mat.albedo_color = SHORTCUT_GATE_LOCKED_COLOR
		var beacon := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(3.2, 1.6, 0.18)
		beacon.mesh = bm; beacon.position = Vector3(0.0, 3.2, 0.0); beacon.material_override = beacon_mat
		root.add_child(beacon)
		shortcut_gates.append({
			"target_region": int(spec[0]),
			"required_flag": flag,
			"position": root.global_position,
			"root": root,
			"beacon_mat": beacon_mat,
			"locked": true,
		})
	refresh_shortcut_gate_visuals(false, {})

# Called every physics tick by the player (a colour compare per gate) and
# directly by the story/KO path. Returns how many gates currently read as open.
func refresh_shortcut_gate_visuals(unlock_all: bool, flags: Dictionary) -> int:
	var open_count := 0
	for g in shortcut_gates:
		var flag := str(g.get("required_flag", ""))
		var open: bool = flag.is_empty() or unlock_all or bool(flags.get(flag, false))
		g["locked"] = not open
		if open:
			open_count += 1
		var mat = g.get("beacon_mat", null)
		if mat is StandardMaterial3D:
			var want: Color = SHORTCUT_GATE_OPEN_COLOR if open else SHORTCUT_GATE_LOCKED_COLOR
			if not (mat as StandardMaterial3D).albedo_color.is_equal_approx(want):
				(mat as StandardMaterial3D).albedo_color = want
	return open_count

# Same detach + free() rule as the curated props: a deferred free would leave the
# outgoing gate alive at headless exit (and the gate reads that as an RID leak).
func clear_shortcut_gates() -> void:
	arena_revision += 1
	for i in range(shortcut_gates.size() - 1, -1, -1):
		var root: Node = shortcut_gates[i].get("root", null)
		if is_instance_valid(root) and not root.is_queued_for_deletion():
			if root.get_parent() == self:
				remove_child(root)
			root.free()
	shortcut_gates.clear()

# --- Minecraft-Style Modular Block & MultiMesh Flora Spawner ---
func spawn_arena_block(kind: String, pos: Vector3, rot_y_deg: float = 0.0, record_user: bool = true) -> void:
	arena_revision += 1
	if record_user and custom_block_nodes.size() >= MAX_USER_BLOCKS:
		return
	var snap_pos := Vector3(snappedf(pos.x, 2.0), maxf(0.0, snappedf(pos.y, 2.0)), snappedf(pos.z, 2.0))
	var b_root := Node3D.new()
	b_root.top_level = true
	add_child(b_root)
	b_root.global_position = snap_pos
	b_root.rotation_degrees.y = rot_y_deg

	var upper_holder := Node3D.new()
	b_root.add_child(upper_holder)

	match kind:
		"GOTHIC_PILLAR":
			var base_mi := MeshInstance3D.new()
			var bm := BoxMesh.new(); bm.size = Vector3(2.2, 1.6, 2.2)
			base_mi.mesh = bm; base_mi.position = Vector3(0, 0.8, 0); base_mi.material_override = dark_stone_mat
			b_root.add_child(base_mi)

			var shaft_mi := MeshInstance3D.new()
			var sm := CylinderMesh.new(); sm.top_radius = 0.85; sm.bottom_radius = 0.95; sm.height = 14.0; sm.radial_segments = 10
			shaft_mi.mesh = sm; shaft_mi.position = Vector3(0, 8.6, 0); shaft_mi.material_override = stone_mat
			upper_holder.add_child(shaft_mi)

			var spire_mi := MeshInstance3D.new()
			var spm := CylinderMesh.new(); spm.top_radius = 0.05; spm.bottom_radius = 1.25; spm.height = 4.5; spm.radial_segments = 8
			spire_mi.mesh = spm; spire_mi.position = Vector3(0, 17.8, 0); spire_mi.material_override = dark_stone_mat
			upper_holder.add_child(spire_mi)

		"BLAME_MONOLITH":
			var mono_mi := MeshInstance3D.new()
			var mm := BoxMesh.new(); mm.size = Vector3(4.0, 22.0, 4.0)
			mono_mi.mesh = mm; mono_mi.position = Vector3(0, 11.0, 0); mono_mi.material_override = dark_stone_mat
			upper_holder.add_child(mono_mi)

		"RUINED_ARCH":
			for side in [-1.0, 1.0]:
				var col_mi := MeshInstance3D.new()
				var cm := BoxMesh.new(); cm.size = Vector3(1.4, 8.0, 1.4)
				col_mi.mesh = cm; col_mi.position = Vector3(side * 2.6, 4.0, 0); col_mi.material_override = stone_mat
				upper_holder.add_child(col_mi)
			var lintel := MeshInstance3D.new()
			var lm := BoxMesh.new(); lm.size = Vector3(7.2, 1.6, 1.8)
			lintel.mesh = lm; lintel.position = Vector3(0, 8.6, 0); lintel.material_override = dark_stone_mat
			upper_holder.add_child(lintel)

		"ANIME_FLORA_PATCH":
			var mmi := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			var blade := PrismMesh.new()
			blade.size = Vector3(0.28, 1.45, 0.05)
			mm.mesh = blade
			mm.instance_count = 45
			for i in range(45):
				var t := Transform3D().rotated(Vector3.UP, randf() * TAU)
				t = t.scaled(Vector3.ONE * randf_range(0.65, 1.45))
				t.origin = Vector3(randf_range(-2.2, 2.2), 0.5, randf_range(-2.2, 2.2))
				mm.set_instance_transform(i, t)
			mmi.multimesh = mm
			mmi.material_override = flora_mat
			upper_holder.add_child(mmi)

	# Solid geometry: without a StaticBody the parkour wall-run can never see a
	# pillar (is_on_wall() stays false against a mesh with no collision).
	var solid := StaticBody3D.new()
	solid.name = "SolidBlock"
	var solid_shape := CollisionShape3D.new()
	var has_collision := true
	match kind:
		"GOTHIC_PILLAR":
			# Round, so a runner slides off the pillar instead of catching a corner.
			var bs := CylinderShape3D.new(); bs.radius = 1.15; bs.height = 16.4
			solid_shape.shape = bs; solid_shape.position = Vector3(0, 8.2, 0)
		"BLAME_MONOLITH":
			var bm := BoxShape3D.new(); bm.size = Vector3(4.0, 22.0, 4.0)
			solid_shape.shape = bm; solid_shape.position = Vector3(0, 11.0, 0)
		"RUINED_ARCH":
			var ba := BoxShape3D.new(); ba.size = Vector3(7.2, 8.8, 1.8)
			solid_shape.shape = ba; solid_shape.position = Vector3(0, 4.4, 0)
		_:
			has_collision = false
	if has_collision:
		solid.add_child(solid_shape)
		b_root.add_child(solid)
	else:
		# Never parented, so nothing else would ever free them: a flora patch used
		# to leak one StaticBody3D + shape per spawn at exit.
		solid.free()
		solid_shape.free()

	var entry := {"kind": kind, "pos": snap_pos, "rot": rot_y_deg, "root": b_root, "upper": upper_holder, "intact": true, "user_placed": record_user, "solid": solid if has_collision else null, "solid_shape": solid_shape if has_collision else null}
	destructible_pillars.append(entry)
	if record_user:
		custom_block_nodes.append(entry)
		play_sfx("build")

func remove_nearest_block(pos: Vector3, max_r: float = 4.5) -> bool:
	arena_revision += 1
	var best_idx := -1
	var best_d := max_r
	for i in range(destructible_pillars.size()):
		var p: Dictionary = destructible_pillars[i]
		var d := Vector2(pos.x - p["pos"].x, pos.z - p["pos"].z).length()
		if d < best_d:
			best_d = d
			best_idx = i
	if best_idx != -1:
		var target: Dictionary = destructible_pillars[best_idx]
		if is_instance_valid(target["root"]):
			(target["root"] as Node3D).queue_free()
		destructible_pillars.remove_at(best_idx)
		custom_block_nodes.erase(target)
		play_sfx("rubble")
		return true
	return false

func serialize_user_blocks() -> Array:
	var out: Array = []
	for b in custom_block_nodes:
		if is_instance_valid(b.get("root", null)):
			out.append({"kind": b["kind"], "x": b["pos"].x, "y": b["pos"].y, "z": b["pos"].z, "rot": b["rot"]})
	return out

func load_serialized_blocks(arr: Array) -> void:
	arena_revision += 1
	for b in custom_block_nodes:
		if is_instance_valid(b.get("root", null)):
			(b["root"] as Node3D).queue_free()
		destructible_pillars.erase(b)
	custom_block_nodes.clear()
	for item in arr:
		if typeof(item) == TYPE_DICTIONARY:
			spawn_arena_block(str(item.get("kind", "GOTHIC_PILLAR")), Vector3(float(item.get("x", 0.0)), float(item.get("y", 0.0)), float(item.get("z", 0.0))), float(item.get("rot", 0.0)), true)

func check_destruction(impact_pos: Vector3, radius: float, impulse_dir: Vector3, spawn_crater: bool = false) -> void:
	if spawn_crater:
		var shard_dir: Vector3 = impulse_dir if impulse_dir.length_squared() > 0.01 else Vector3.UP
		spawn_cel_smoke(impact_pos + Vector3(0, 0.3, 0), 5, shard_dir, 0.9)
		var host_ds: Variant = get_parent().get("data_store") if get_parent() != null else null
		if host_ds != null:
			burst_chunks(impact_pos + Vector3(0, 0.3, 0), shard_dir, int(host_ds.tuning_get("fx_hit_shards", 5.0))) # angular shards (C1)
	if spawn_crater and impact_pos.y <= 2.2:
		var cm := crater_pool[crater_idx]
		cm.global_position = Vector3(impact_pos.x, 0.045, impact_pos.z) # on the floor: it hung at knee height (0.54) and cut the legs off
		cm.rotation.y = randf() * TAU
		cm.visible = true
		crater_idx = (crater_idx + 1) % crater_pool.size()
		_burst_debris(Vector3(impact_pos.x, 1.0, impact_pos.z), Vector3.UP, 6)
		play_sfx("rubble")

	for p in destructible_pillars:
		if p["intact"] and p.get("kind", "") != "ANIME_FLORA_PATCH":
			var p_pos: Vector3 = p["pos"]
			var flat_d := Vector2(impact_pos.x - p_pos.x, impact_pos.z - p_pos.z).length()
			if flat_d <= radius:
				p["intact"] = false
				if is_instance_valid(p.get("upper", null)):
					(p["upper"] as Node3D).visible = false
				# A shattered pillar must not stay an invisible wall you can climb.
				if is_instance_valid(p.get("solid_shape", null)):
					(p["solid_shape"] as CollisionShape3D).set_deferred("disabled", true)
				_burst_debris(p_pos + Vector3(0, 4.5, 0), impulse_dir, 12)
				spawn_step_sigil(p_pos + Vector3(0, 2.0, 0), Color(0.95, 0.92, 0.88), 2.4)
				play_sfx("rubble")

# Concrete thrown out of a wall slam: the pillar rubble pool and its caps.
func burst_chunks(origin: Vector3, dir: Vector3, count: int) -> void:
	_burst_debris(origin, dir, count)

func _burst_debris(origin: Vector3, dir: Vector3, count: int) -> void:
	if not _vfx_enabled("vfx_pillar_debris"):
		return
	var spawned := 0
	var active := 0
	for d in debris_pool:
		if d["timer"] > 0.0:
			active += 1
	var room: int = clampi(mini(debris_cap, MAX_ACTIVE_SHARDS) - active, 0, debris_pool.size())
	if room <= 0:
		return
	var base_d := dir.normalized() if dir.length_squared() > 0.01 else Vector3.UP
	for d in debris_pool:
		if d["timer"] <= 0.0:
			var mi: MeshInstance3D = d["mesh"]
			mi.global_position = origin + Vector3(randf_range(-1.1, 1.1), randf_range(0.0, 3.2), randf_range(-1.1, 1.1))
			mi.scale = Vector3(randf_range(0.6, 1.2), randf_range(0.6, 1.3), randf_range(0.6, 1.2))
			d["vel"] = (base_d + Vector3(randf_range(-0.65, 0.65), randf_range(0.35, 1.1), randf_range(-0.65, 0.65))).normalized() * randf_range(12.0, 26.0)
			d["rot_vel"] = Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
			d["timer"] = 1.6
			mi.visible = true
			spawned += 1
			if spawned >= count or spawned >= room:
				break

func reset_destructibles() -> void:
	for p in destructible_pillars:
		p["intact"] = true
		if is_instance_valid(p.get("upper", null)):
			(p["upper"] as Node3D).visible = true
		if is_instance_valid(p.get("solid_shape", null)):
			(p["solid_shape"] as CollisionShape3D).set_deferred("disabled", false)
	for d in debris_pool:
		d["timer"] = 0.0
		(d["mesh"] as MeshInstance3D).visible = false
	for c in crater_pool:
		c.visible = false

func clear_afterimages() -> void:
	for i in range(afterimages.size()):
		afterimage_alphas[i] = 0.0
		afterimages[i].visible = false

func spawn_afterimage(target_xform: Transform3D, col: Color, alpha_val: float = 0.75) -> void:
	if not _vfx_enabled("vfx_afterimages"):
		return
	if afterimages.is_empty():
		return
	var mi := afterimages[afterimage_idx]
	var mat := afterimage_mats[afterimage_idx]
	mi.global_transform = target_xform
	mi.visible = true
	afterimage_alphas[afterimage_idx] = alpha_val
	mat.albedo_color = Color(col.r, col.g, col.b, alpha_val)
	afterimage_idx = (afterimage_idx + 1) % 3

# Where a ring lies. In Ink v2 it is drawn on the floor under the fighter: at chest height it hung round his head like a hoop.
# Same colour, size and moment, so a warning still warns.
func _ring_at(pos: Vector3) -> Vector3:
	var body := get_parent() as CollisionObject3D
	var ds: Node = body.get("data_store") if body != null else null
	if ds == null or not body.is_inside_tree() or not ds.tuning_bool("ink_v2", false):
		return Vector3(pos.x, maxf(pos.y, SIGIL_FLOOR_CLEARANCE), pos.z)
	var skip: Array[RID] = [body.get_rid()]
	var floor_y: float = pos.y - 1.9
	for _i in range(3): # through the fighters down to the ground
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.3, pos + Vector3.DOWN * 12.0, 0xFFFFFFFF, skip)
		var hit: Dictionary = body.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		if hit["collider"] is CharacterBody3D:
			skip.append(hit["rid"])
			continue
		floor_y = (hit["position"] as Vector3).y
		break
	return Vector3(pos.x, maxf(floor_y + SIGIL_FLOOR_CLEARANCE, SIGIL_FLOOR_CLEARANCE), pos.z)

func _sparkle() -> float:
	var host: Node = get_parent()
	return host.sparkle() if host != null and host.has_method("sparkle") else 1.0

func spawn_step_sigil(pos: Vector3, col: Color, scale_mult: float = 1.0) -> void:
	if not _vfx_enabled("vfx_sigil_rings"):
		return
	if sigil_rings.is_empty():
		return
	var much: float = _sparkle()
	if much <= 0.0 or (much < 0.5 and scale_mult < 1.5): # few effects: only the rings of strong blows, and those smaller
		return
	scale_mult *= lerpf(0.3, 1.0, much) if much < 1.0 else much
	var idx: int = _next_sigil_slot()
	var sm := sigil_rings[idx]
	var rmat := sigil_mats[idx]
	# Never on the floor plane: 0.18 m clears both the arena floor and the raised
	# water sheet, so the two alpha surfaces cannot z-fight while the ring expands.
	sm.global_position = _ring_at(pos)
	sm.scale = Vector3(scale_mult, SIGIL_FLATTEN, scale_mult)
	sm.visible = true
	var host := get_parent() as Node3D
	var own: bool = host != null and Vector2(pos.x - host.global_position.x, pos.z - host.global_position.z).length() < OWN_RING_RADIUS
	sigil_alpha_mul[idx] = OWN_RING_ALPHA if own else 1.0
	rmat.albedo_color = Color(col.r, col.g, col.b, SIGIL_ALPHA * sigil_alpha_mul[idx])
	(rmat.next_pass as StandardMaterial3D).albedo_color.a = rmat.albedo_color.a
	sigil_bases[idx] = maxf(0.2, scale_mult)
	sigil_base_cols[idx] = col
	sigil_timers[idx] = SIGIL_LIFE

func trigger_style_fx(style: int, start_pos: Vector3, end_pos: Vector3, visual_root: Node3D, allow_afterimage: bool) -> void:
	play_sfx("vanish")
	spawn_cel_smoke(start_pos + Vector3(0, 0.8, 0), 4, -Vector3(end_pos - start_pos).normalized(), 0.6)
	if not allow_afterimage:
		clear_afterimages()
	match style:
		0:
			if not body_stays: # TARGET draws the way over the whole screen (target_dash.gdshader); the body is seen on every tier
				dash_brush.begin(start_pos, dash_accent)
			spawn_step_sigil(start_pos + Vector3(0, 0.9, 0), Color(0.95, 0.95, 1.0), 1.4)
		1:
			if allow_afterimage and visual_root:
				spawn_afterimage(visual_root.global_transform, Color(0.01, 0.01, 0.02), 0.95)
			spawn_step_sigil(start_pos + Vector3(0, 0.1, 0), Color(0.02, 0.02, 0.04), 1.2)
		2:
			echo_color_idx = 0
			if allow_afterimage and visual_root:
				spawn_afterimage(visual_root.global_transform, Color(0.95, 0.12, 0.18), 0.85)
		3:
			if visual_root:
				visual_root.rotation.x = deg_to_rad(-42.0)
				visual_root.scale = Vector3(0.8, 0.8, 1.45)
			dash_fx_mesh.global_position = start_pos + Vector3(0, 1.0, 0)
			dash_fx_mesh.scale = Vector3(3.2, 0.06, 3.2)
			dash_fx_mat.albedo_color = Color(0.95, 0.95, 1.0, 0.85)
			dash_fx_mesh.visible = true
			dash_fx_life = 0.22
			dash_fx_alpha = 0.85
			dash_fx_timer = 0.22
		4:
			spawn_step_sigil(start_pos + Vector3(0, 0.05, 0), Color(0.02, 0.0, 0.04), 1.6)
		5:
			dash_fx_mesh.global_position = start_pos.lerp(end_pos, 0.5) + Vector3(0, 1.0, 0)
			dash_fx_mesh.scale = Vector3(0.55, 2.2, 0.55)
			dash_fx_mat.albedo_color = Color(0.95, 0.12, 0.18, 0.9)
			dash_fx_mesh.visible = true
			dash_fx_life = 0.25
			dash_fx_alpha = 0.9
			dash_fx_timer = 0.25

func update_vfx(delta: float, is_dashing: bool, style: int, visual_root: Node3D, allow_afterimage: bool, cam_pos: Vector3 = Vector3.ZERO, player_pos: Vector3 = Vector3.ZERO, boss_pos: Vector3 = Vector3.ZERO) -> void:
	water_boss_pos = boss_pos if boss_pos.length_squared() > 0.01 else water_boss_pos
	_update_water_floor(player_pos)
	_update_cel_smoke(delta)
	if dash_brush != null:
		dash_brush.follow(delta, is_dashing, player_pos)
	# Camera-to-Player Wall Occlusion Dithering
	if cam_pos.length_squared() > 0.01:
		var cam_to_p := cam_pos.distance_to(player_pos)
		for p in destructible_pillars:
			if p["intact"] and is_instance_valid(p.get("upper", null)):
				var b_pos: Vector3 = p["pos"]
				var d_cam := Vector2(cam_pos.x - b_pos.x, cam_pos.z - b_pos.z).length()
				var d_pl := Vector2(player_pos.x - b_pos.x, player_pos.z - b_pos.z).length()
				var blocking := (d_cam < cam_to_p and d_pl < cam_to_p and (d_cam + d_pl) < cam_to_p + 2.8)
				(p["upper"] as Node3D).scale.y = lerpf((p["upper"] as Node3D).scale.y, 0.22 if blocking else 1.0, 14.0 * delta)

	if dash_fx_timer > 0.0:
		dash_fx_timer -= delta
		if dash_fx_mesh == null or dash_fx_mat == null:
			dash_fx_timer = 0.0
		else:
			# Crisp ease-out alpha: the cylinder holds its silhouette for the first
			# frames then snaps off, instead of vanishing at full opacity.
			var dk: float = maxf(0.0, dash_fx_timer) / maxf(0.01, dash_fx_life)
			var dcol: Color = dash_fx_mat.albedo_color
			dcol.a = dash_fx_alpha * pow(dk, 1.4)
			dash_fx_mat.albedo_color = dcol
			if dash_fx_timer <= 0.0:
				dash_fx_timer = 0.0
				dash_fx_mesh.visible = false

	# Sigils: bounded by MAX_ACTIVE_SIGILS, ease-out expansion and a bone-white
	# leading flash. All of it is scalar math on preallocated nodes — no new
	# material, no new draw call, no per-frame allocation.
	for i in range(sigil_rings.size()):
		if sigil_timers[i] <= 0.0:
			continue
		sigil_timers[i] = maxf(0.0, sigil_timers[i] - delta)
		var sk: float = sigil_timers[i] / SIGIL_LIFE
		var sring: float = sigil_bases[i] + SIGIL_GROWTH * (1.0 - pow(sk, 2.6))
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			sring = minf(sring, maxf(0.4, cam.global_position.distance_to(sigil_rings[i].global_position) * RING_SCREEN_CAP))
		sigil_rings[i].scale = Vector3(sring, SIGIL_FLATTEN, sring)
		var sflash: float = clampf((sk - 0.72) / 0.28, 0.0, 1.0) * 0.85
		var scol: Color = sigil_base_cols[i].lerp(IMPACT_BONE, sflash)
		scol.a = SIGIL_ALPHA * pow(sk, 1.35) * sigil_alpha_mul[i]
		sigil_mats[i].albedo_color = scol
		(sigil_mats[i].next_pass as StandardMaterial3D).albedo_color.a = scol.a
		if sigil_timers[i] <= 0.0:
			sigil_rings[i].visible = false
	# The telegraph can claim its place after the world rings already spawned.
	var over: int = active_sigil_count() - maxi(1, MAX_ACTIVE_SIGILS - ring_reserved)
	for i in range(sigil_timers.size()):
		if over <= 0:
			break
		if sigil_timers[i] > 0.0:
			sigil_timers[i] = 0.0
			sigil_rings[i].visible = false
			over -= 1

	for i in range(slash_arcs.size()):
		if slash_timers[i] <= 0.0:
			continue
		slash_timers[i] = maxf(0.0, slash_timers[i] - delta)
		var ak: float = slash_timers[i] / SLASH_ARC_LIFE
		var asize: float = 0.75 + 1.05 * (1.0 - pow(ak, 2.4))
		slash_arcs[i].scale = Vector3(asize, asize, asize)
		slash_arcs[i].rotate_object_local(Vector3.UP, delta * 14.0)
		slash_core_mats[i].albedo_color = IMPACT_BONE.lerp(slash_core_cols[i], 1.0 - ak)
		if slash_timers[i] <= 0.0:
			slash_arcs[i].visible = false

	# X2 item 3 / Q1 item 5: a stone chunk or crater disc that ends up within `fx_lens_clear_m` of the lens
	# fills the screen with a huge flat triangle; drop it instead of drawing it.
	var lens_cam: Camera3D = get_viewport().get_camera_3d()
	var lens_clear: float = 0.0
	var ds: Variant = get_parent().get("data_store") if get_parent() != null else null
	if lens_cam != null and ds != null:
		lens_clear = float(ds.tuning_get("fx_lens_clear_m", 1.0))
	if lens_clear > 0.0:
		for d in debris_pool:
			var near_mi: MeshInstance3D = d["mesh"]
			if near_mi.visible and near_mi.global_position.distance_to(lens_cam.global_position) < lens_clear:
				near_mi.visible = false
				d["timer"] = 0.0
				lens_dropped += 1
		for c in crater_pool:
			if c.visible and c.global_position.distance_to(lens_cam.global_position) < lens_clear + 2.6:
				c.visible = false
				lens_dropped += 1

	for d in debris_pool:
		if d["timer"] > 0.0:
			d["timer"] -= delta
			var mi: MeshInstance3D = d["mesh"]
			var v: Vector3 = d["vel"]
			var rv: Vector3 = d["rot_vel"]
			mi.global_position += v * delta
			mi.rotation += rv * delta
			v.y -= 28.0 * delta
			if mi.global_position.y <= 0.65:
				mi.global_position.y = 0.65
				v = Vector3.ZERO
				rv = Vector3.ZERO
				d["timer"] = 0.0
			d["vel"] = v
			d["rot_vel"] = rv

	if allow_afterimage and is_dashing and visual_root:
		afterimage_timer -= delta
		if afterimage_timer <= 0.0:
			afterimage_timer = 0.04
			if style == 2:
				var cols: Array[Color] = [Color(0.95, 0.12, 0.18), Color(1.0, 0.82, 0.15), Color(0.92, 0.92, 0.96)]
				spawn_afterimage(visual_root.global_transform, cols[echo_color_idx % 3], 0.82)
				echo_color_idx += 1
			elif style == 1:
				spawn_afterimage(visual_root.global_transform, Color(0.01, 0.01, 0.02), 0.9)
			else:
				spawn_afterimage(visual_root.global_transform, Color(0.95, 0.12, 0.18), 0.65)

	for i in range(afterimages.size()):
		if afterimage_alphas[i] > 0.0:
			afterimage_alphas[i] = maxf(0.0, afterimage_alphas[i] - delta * 4.0)
			var c := afterimage_mats[i].albedo_color
			c.a = afterimage_alphas[i]
			afterimage_mats[i].albedo_color = c
			if afterimage_alphas[i] <= 0.0:
				afterimages[i].visible = false


func _vfx_enabled(key: String) -> bool:
	var host: Node = get_parent()
	if host == null:
		return true
	var ds: Variant = host.get("data_store")
	if ds == null:
		return true
	if ds.has_method("tuning_bool"):
		return bool(ds.call("tuning_bool", key, true))
	if ds is Dictionary:
		var t: Variant = (ds as Dictionary).get("tuning", null)
		if t is Dictionary:
			var d: Dictionary = t as Dictionary
			if d.has(key):
				return bool(d[key])
	return true

func spawn_water_skim_splash(world_pos: Vector3, dir: Vector3) -> void:
	if not (_vfx_enabled("vfx_water_floor") and _vfx_enabled("vfx_cel_smoke")):
		return
	var d: Vector3 = dir if dir.length_squared() > 0.01 else Vector3.FORWARD
	spawn_cel_smoke(world_pos + Vector3(0.0, 0.15, 0.0), 4, d, 0.7)
	if _vfx_enabled("vfx_sigil_rings"):
		spawn_step_sigil(world_pos + Vector3(0.0, 0.1, 0.0), Color(0.96, 0.94, 0.88), 1.1)

func spawn_superdash_ring(world_pos: Vector3, _dir: Vector3) -> void:
	if not _vfx_enabled("vfx_sigil_rings"):
		return
	for s in [0.9, 1.4, 1.95]:
		spawn_step_sigil(world_pos + Vector3(0.0, 0.12, 0.0), Color(0.96, 0.94, 0.88), float(s))

func shatter_pillars_in_radius(world_pos: Vector3, radius: float = 4.2) -> int:
	var count: int = 0
	for i in range(destructible_pillars.size() - 1, -1, -1):
		var p: Dictionary = destructible_pillars[i]
		if not bool(p.get("intact", true)):
			continue
		if str(p.get("kind", "")) == "ANIME_FLORA_PATCH":
			continue
		var p_pos: Vector3 = p["pos"]
		var flat_d: float = Vector2(world_pos.x - p_pos.x, world_pos.z - p_pos.z).length()
		if flat_d > radius:
			continue
		p["intact"] = false
		if is_instance_valid(p.get("upper", null)):
			(p["upper"] as Node3D).visible = false
		if is_instance_valid(p.get("solid_shape", null)):
			(p["solid_shape"] as CollisionShape3D).set_deferred("disabled", true)
		if _vfx_enabled("vfx_pillar_debris"):
			_burst_debris(p_pos + Vector3(0.0, 4.5, 0.0), Vector3.UP, 12)
		if _vfx_enabled("vfx_sigil_rings"):
			spawn_step_sigil(p_pos + Vector3(0.0, 2.0, 0.0), Color(0.95, 0.92, 0.88), 2.4)
		if _vfx_enabled("vfx_comic_impact") and comic_layer != null:
			var at: Vector2 = _screen_point(p_pos + Vector3(0.0, 2.0, 0.0))
			comic_layer.fire(at, 0.9)
		play_sfx("rubble")
		count += 1
	# Also shatter any floating monolith the world layer marks group
	# "destructible_pillars" (the White Temple / OurSpace monoliths) that lives
	# outside the curated dictionary: detect by XZ distance and clear it cleanly.
	for node in get_tree().get_nodes_in_group("destructible_pillars"):
		if count >= 48:
			break
		if not is_instance_valid(node):
			continue
		var n_pos: Vector3 = node.global_position
		var n_flat_d: float = Vector2(world_pos.x - n_pos.x, world_pos.z - n_pos.z).length()
		if n_flat_d > radius:
			continue
		var is_body: bool = node is StaticBody3D
		var vis: Node3D = node
		if node is MeshInstance3D:
			vis = node
		elif is_body:
			var kids: Array = node.get_children()
			if kids.size() > 0 and kids[0] is MeshInstance3D:
				vis = kids[0]
		if vis is Node3D:
			vis.visible = false
		if is_body:
			node.set_deferred("disabled", true)
		for cs in node.get_children():
			if cs is CollisionShape3D:
				cs.set_deferred("disabled", true)
		if _vfx_enabled("vfx_pillar_debris"):
			_burst_debris(n_pos + Vector3(0.0, 1.5, 0.0), Vector3.UP, 10)
		if _vfx_enabled("vfx_comic_impact") and comic_layer != null:
			comic_layer.fire(_screen_point(n_pos + Vector3(0.0, 1.5, 0.0)), 0.9)
		play_sfx("rubble")
		count += 1
	return count


# --- Wave 3: Rival Counter-Glint Ring & Meteor Impact Burst ------------------
# Both reuse the EXISTING pools (sigil_rings / cel_smoke_pool) and the existing
# ComicImpactLayer: no new CanvasLayer, no new shader, no new node budget. Sigil
# count is hard-capped by MAX_ACTIVE_SIGILS (10) inside _next_sigil_slot(), which
# oldest-first-evicts when the cap is reached, and teardown_transients() zeroes
# every timer and frees every pooled node, so a burst never leaks.
const RIVAL_GLINT_RING_SCALE: float = 1.9
# Wave 5 vein flash constants (reuse the sigil pool, no new allocations).
const VEIN_SEAL_SCALE: float = 1.4
const VEIN_FLASH_LIFE: float = 0.35
const VEIN_SEAL_LIFE: float = 0.50
const RIVAL_GLINT_WARN_COL: Color = Color(1.0, 0.42, 0.24)
const RIVAL_GLINT_SPLIT_COL: Color = Color(1.0, 0.98, 0.86)
const METEOR_CRATER_SCALE: float = 2.5
const METEOR_SMOKE_COUNT: int = 4

# The rival's counter-glint: a sharp crimson-gold warning ring that flashes when
# the AI is about to dodge/parry, or bright bone-crimson when its guard shatters.
# Reuses the sigil pool, so it is capped at MAX_ACTIVE_SIGILS and cleaned by
# teardown_transients() exactly like every other ring.
# Wave 5 hook: a crisp crimson-gold vein flash (sealed == false) or a cool ash-seal
# flash (sealed == true), spawned from the existing sigil pool so there are zero new
# allocations, zero new shaders, and the MAX_ACTIVE_SIGILS (10) cap is respected.
func spawn_vein_flash(world_pos: Vector3, sealed: bool = false) -> void:
	if not _vfx_enabled("vfx_sigil_rings"):
		return
	if sigil_rings.is_empty():
		return
	var idx: int = _next_sigil_slot()
	var sm := sigil_rings[idx]
	var rmat := sigil_mats[idx]
	var pos := world_pos + Vector3(0.0, 1.1, 0.0)
	sm.global_position = _ring_at(pos)
	sm.visible = true
	if sealed:
		# Cool ash seal: muted grey-crimson, collapsed scale so it reads as a sealed
		# vein rather than an open flash.
		rmat.albedo_color = Color(0.42, 0.28, 0.26, SIGIL_ALPHA)
		sm.scale = Vector3(VEIN_SEAL_SCALE, SIGIL_FLATTEN * 0.4, VEIN_SEAL_SCALE)
		sigil_bases[idx] = VEIN_SEAL_SCALE
		sigil_base_cols[idx] = Color(0.42, 0.28, 0.26)
		var seal_col: Color = Color(0.50, 0.34, 0.32, 0.0)
		sigil_base_cols[idx] = seal_col
		sigil_timers[idx] = VEIN_SEAL_LIFE
	else:
		# Crisp crimson-gold vein flash: bright open core that reads as an active vein.
		rmat.albedo_color = Color(1.0, 0.74, 0.28, SIGIL_ALPHA)
		sm.scale = Vector3(RIVAL_GLINT_RING_SCALE, SIGIL_FLATTEN, RIVAL_GLINT_RING_SCALE)
		sigil_bases[idx] = RIVAL_GLINT_RING_SCALE
		sigil_base_cols[idx] = Color(1.0, 0.74, 0.28)
		sigil_timers[idx] = VEIN_FLASH_LIFE
func spawn_rival_glint_ring(world_pos: Vector3, is_guard_shatter: bool = false) -> void:
	if not _vfx_enabled("vfx_sigil_rings"):
		return
	if sigil_rings.is_empty():
		return
	# _next_sigil_slot() evicts the oldest ring first when the cap is full, so a
	# rapid chain of rival glints keeps reading instead of being dropped.
	var idx: int = _next_sigil_slot()
	var sm := sigil_rings[idx]
	var rmat := sigil_mats[idx]
	# Raised by 1.1 m so the ring reads as a warning hover above the rival's
	# chest instead of z-fighting the ground.
	var pos := world_pos + Vector3(0.0, 1.1, 0.0)
	sm.global_position = _ring_at(pos)
	sm.scale = Vector3(RIVAL_GLINT_RING_SCALE, SIGIL_FLATTEN, RIVAL_GLINT_RING_SCALE)
	sm.visible = true
	var base_col: Color = RIVAL_GLINT_SPLIT_COL if is_guard_shatter else RIVAL_GLINT_WARN_COL
	rmat.albedo_color = Color(base_col.r, base_col.g, base_col.b, SIGIL_ALPHA)
	sigil_bases[idx] = RIVAL_GLINT_RING_SCALE
	sigil_base_cols[idx] = base_col
	sigil_timers[idx] = SIGIL_LIFE

# Meteor impact: a pooled ground-crater sigil plus 4 cel-smoke ring puffs and a
# 4-frame comic impact burst, each gated by its own VFX key so turning any one
# off degrades only that layer. All three use existing pools/layers.
func spawn_meteor_impact(world_pos: Vector3) -> void:
	var crater: bool = _vfx_enabled("vfx_sigil_rings")
	var smoke: bool = _vfx_enabled("vfx_cel_smoke")
	var comic: bool = _vfx_enabled("vfx_comic_impact")
	if not crater and not smoke and not comic:
		return
	if crater:
		var idx: int = _next_sigil_slot()
		var sm := sigil_rings[idx]
		var rmat := sigil_mats[idx]
		# A flat crater reads as a wide, low disc that scuffs outward.
		sm.global_position = Vector3(world_pos.x, maxf(world_pos.y, SIGIL_FLOOR_CLEARANCE), world_pos.z)
		sm.scale = Vector3(METEOR_CRATER_SCALE, SIGIL_FLATTEN * 0.55, METEOR_CRATER_SCALE)
		sm.visible = true
		# Hot core -> ash tint as it cools, like the existing sigil lerp but anchored
		# on a deeper ember rather than the bone-white impact flash.
		rmat.albedo_color = Color(1.0, 0.62, 0.24, SIGIL_ALPHA)
		sigil_bases[idx] = METEOR_CRATER_SCALE
		sigil_base_cols[idx] = Color(1.0, 0.55, 0.18)
		sigil_timers[idx] = SIGIL_LIFE
	if smoke:
		# 4 ring puffs ring the blast, faintly lit, no per-frame allocation.
		_spawn_smoke_slots(world_pos + Vector3(0.0, 0.9, 0.0), METEOR_SMOKE_COUNT, Vector3.UP, 0.9, Color(0.86, 0.9, 1.0), Color(0.35, 0.24, 0.5))
	if comic and comic_layer != null:
		comic_layer.fire(_screen_point(world_pos + Vector3(0.0, 1.2, 0.0)), 1.0)
# =============================================================================
#  V10 INK BLOTCH POOL — single-draw-call MultiMesh ink ignition
# =============================================================================

func _next_ink_slot() -> int:
	var count: int = _ink_slots.size()
	var idx: int = _ink_cursor
	_ink_cursor = (idx + 1) % count
	return idx

func _distance_xz_squared(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz

func stamp_ink_blotch(world_pos: Vector3, substance_id: int) -> bool:
	if _ink_blotch_mm == null or _ink_slots.is_empty():
		return false
	if substance_id < INK_SUBSTANCE_NONE or substance_id > INK_SUBSTANCE_GOLD_CRATER:
		return false
	var pos: Vector3 = Vector3(world_pos.x, 0.025, world_pos.z)
	var sub: int = int(substance_id)
	if sub == INK_SUBSTANCE_GOLD_CRATER:
		# B fix: max 1 active Gold Crater at a time — clear any previously active one
		# first so a new crater always replaces the old, never stacks.
		for i in range(_ink_slots.size()):
			if int(_ink_slots[i]["substance"]) == INK_SUBSTANCE_GOLD_CRATER:
				_ink_slots[i]["active"] = false
				_ink_slots[i]["pos"] = Vector3(0.0, -50.0, 0.0)
				_ink_slots[i]["substance"] = INK_SUBSTANCE_NONE
				_ink_slots[i]["ttl"] = -1.0
		var idx: int = _next_ink_slot()
		_ink_slots[idx]["active"] = true
		_ink_slots[idx]["pos"] = pos
		_ink_slots[idx]["substance"] = sub
		_ink_slots[idx]["radius"] = 1.25
		_ink_slots[idx]["spawn_tick"] = Engine.get_physics_frames()
		_ink_slots[idx]["base_scale"] = 1.0
		_ink_slots[idx]["ttl"] = 8.0
		_update_ink_multimesh()
		return true
	var min_dist_sq: float = 1.1 * 1.1
	for i in range(_ink_slots.size()):
		var other: Dictionary = _ink_slots[i]
		if not other["active"]:
			continue
		if int(other["substance"]) != sub:
			continue
		if _distance_xz_squared(pos, other["pos"]) < min_dist_sq:
			return false
	var idx2: int = _next_ink_slot()
	_ink_slots[idx2]["active"] = true
	_ink_slots[idx2]["pos"] = pos
	_ink_slots[idx2]["substance"] = sub
	_ink_slots[idx2]["radius"] = 1.25
	_ink_slots[idx2]["spawn_tick"] = Engine.get_physics_frames()
	_ink_slots[idx2]["base_scale"] = 1.0
	_update_ink_multimesh()
	return true

func get_ink_substance_at(world_pos: Vector3) -> int:
	if _ink_slots.is_empty():
		return INK_SUBSTANCE_NONE
	# H1: only query ink that lives on the ground plane. A fighter standing high on
	# a floating monolith (y ~= 3.5 m) must never read ink at the base and trigger
	# ghost interactions; the blotch grid is always at y = 0.025, so a 0.65 m band
	# around that height is the legitimate query window.
	if absf(world_pos.y - 0.025) > 0.65:
		return INK_SUBSTANCE_NONE
	var pos: Vector3 = Vector3(world_pos.x, 0.0, world_pos.z)
	var best_sub: int = INK_SUBSTANCE_NONE
	var best_dist_sq: float = 1.25 * 1.25
	for i in range(_ink_slots.size()):
		var slot: Dictionary = _ink_slots[i]
		if not slot["active"]:
			continue
		var d_sq: float = _distance_xz_squared(pos, slot["pos"])
		if d_sq > best_dist_sq:
			continue
		var sub: int = int(slot["substance"])
		if sub == INK_SUBSTANCE_GOLD_CRATER:
			return INK_SUBSTANCE_GOLD_CRATER
		if best_sub == INK_SUBSTANCE_NONE:
			best_sub = sub
			best_dist_sq = d_sq
		elif sub == INK_SUBSTANCE_OWN and best_sub == INK_SUBSTANCE_RIVAL:
			best_sub = sub
			best_dist_sq = d_sq
	return best_sub

func detonate_ink_in_radius(world_pos: Vector3, radius: float = 4.5) -> Dictionary:
	var count: int = 0
	var hit_gold: bool = false
	var current_tick: int = Engine.get_physics_frames()
	# H1: detonation only reads ink within the ground band; a striker launched high
	# above the arena must not accidentally clear the floor ink below them.
	if absf(world_pos.y - 0.025) > 0.65:
		return {"count": 0, "posture_bonus": 0, "hit_gold_crater": false}
	var pos: Vector3 = Vector3(world_pos.x, 0.0, world_pos.z)
	var radius_sq: float = radius * radius
	for i in range(_ink_slots.size()):
		var slot: Dictionary = _ink_slots[i]
		if not slot["active"]:
			continue
		if int(slot["spawn_tick"]) == current_tick:
			continue
		var d_sq: float = _distance_xz_squared(pos, slot["pos"])
		if d_sq > radius_sq:
			continue
		if int(slot["substance"]) == INK_SUBSTANCE_GOLD_CRATER:
			hit_gold = true
		slot["active"] = false
		slot["pos"] = Vector3(0.0, -50.0, 0.0)
		count += 1
	_update_ink_multimesh()
	var puffs: int = 0
	if count > 0:
		var r: float = radius * 0.5
		for j in range(4):
			if puffs >= CEL_SMOKE_POOL_SIZE:
				break
			var dir: Vector3 = Vector3(randf_range(-1.0, 1.0), 0.4, randf_range(-1.0, 1.0)).normalized()
			var off: Vector3 = dir * randf_range(0.5, r)
			spawn_cel_smoke(pos + off + Vector3(0.0, 0.3, 0.0), 1, Vector3.UP + dir * 0.6, 1.0)
			puffs += 1
	# B fix: when a Gold Crater was hit, cap detonation consumption at 4 blotches per
	# call so a single multi-beam clear can never strip the whole floor at once; posture
	# bonus is still capped at +32 (max(4, count) * 8 -> 32).
	var capped_count: int = count if not hit_gold else mini(count, 4)
	var posture_bonus: int = mini(32, capped_count * 8)
	return {"count": count, "posture_bonus": posture_bonus, "hit_gold_crater": hit_gold}

func spawn_gold_shotgun_beam(origin: Vector3, dir: Vector3) -> int:
	var d: Vector3 = dir if dir.length_squared() > 0.01 else Vector3.FORWARD
	d.y = 0.0
	d = d.normalized()
	var stamped: int = 0
	var distances := [1.8, 3.6, 5.4, 7.2]
	for dist in distances:
		var pt: Vector3 = origin + d * dist
		if stamp_ink_blotch(pt, INK_SUBSTANCE_OWN):
			stamped += 1
	if stamped > 0 and _vfx_enabled("vfx_sigil_rings"):
		spawn_step_sigil(origin + d * 4.5 + Vector3(0.0, 0.9, 0.0), Color(0.96, 0.94, 0.88), 1.6)
	return stamped

func spawn_aureate_shrapnel(pillar_pos: Vector3, _target_pos: Vector3) -> void:
	var pp: Vector3 = pillar_pos
	for i in range(_ink_slots.size()):
		var slot: Dictionary = _ink_slots[i]
		if not slot["active"]:
			continue
		if int(slot["substance"]) != INK_SUBSTANCE_OWN:
			continue
		if _distance_xz_squared(pp, slot["pos"]) < 3.0 * 3.0:
			slot["active"] = false
			slot["pos"] = Vector3(0.0, -50.0, 0.0)
	_update_ink_multimesh()
	stamp_ink_blotch(pp, INK_SUBSTANCE_GOLD_CRATER)
	if _vfx_enabled("vfx_sigil_rings"):
		spawn_step_sigil(pp + Vector3(0.0, 0.9, 0.0), Color(0.96, 0.78, 0.22), 2.2)
	if _vfx_enabled("vfx_comic_impact") and comic_layer != null:
		comic_layer.fire(_screen_point(pp + Vector3(0.0, 1.4, 0.0)), 1.0)

func trigger_feel_vfx(ev: Dictionary, world_pos: Vector3 = Vector3.ZERO) -> void:
	var burst_power: float = 1.0
	if ev.has("power"):
		burst_power = float(ev["power"])
	if world_pos.length_squared() > 0.001 and _vfx_enabled("vfx_cel_smoke"):
		spawn_cel_smoke(world_pos + Vector3(0.0, 0.2, 0.0), 3, Vector3.UP, burst_power)
	if _vfx_enabled("vfx_sigil_rings"):
		spawn_step_sigil(world_pos + Vector3(0.0, 0.9, 0.0), IMPACT_BONE, 1.4 * burst_power)

func active_ink_blotch_count() -> int:
	var n: int = 0
	for slot in _ink_slots:
		if bool(slot["active"]):
			n += 1
	return n
