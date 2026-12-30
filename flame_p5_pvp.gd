class_name FlameP5PvPModule
extends Node

# --- 1. Pure Flame Awakening + 2-Layer Flame Explosion Dome ---
var is_flame_awakened: bool = false
var flame_aura_mesh: MeshInstance3D = null
var flame_embers: Array[MeshInstance3D] = []
var dome_outer: MeshInstance3D = null
var dome_inner: MeshInstance3D = null
var shock_ring: MeshInstance3D = null
var dome_timer: float = 0.0

# --- 2. Anchored 1-Tap Persona 5 Pause Menu ---
var p5_pause_active: bool = false
var p5_selected_idx: int = 0
var p5_pose_idx: int = 0
var p5_anim_t: float = 0.0
# Gameplay camera yaw (degrees) held across the pause; NAN while not paused.
var _p5_resume_yaw: float = NAN
const P5_CAM_RATE: float = 14.0
# 40 degrees per frame, the same ceiling the gameplay camera uses.
const P5_MAX_YAW_STEP: float = 0.698

const MENU_ITEMS: Array[String] = [
	"01 // FLAME AWAKEN",
	"02 // LOCK-ON",
	"03 // SWITCH TARGET",
	"04 // CAMERA POSE",
	"05 // PVP ROOM",
	"06 // BUILD MODE",
	"07 // REGION",
	"08 // AI MODE",
	"09 // FPS CAP",
	"10 // SAVE LOADOUT",
	"11 // DEV STUDIO",
	"12 // WORLD & CHAR (TAB 6)",
	"13 // STORY & RIVALS (TAB 7)",
	"14 // COMBAT FEEL (TAB 8)",
	"15 // QUALITY TIER",
	"16 // RENDER SCALE",
	"17 // SANDBOX IMMORTAL",
	"18 // REMATCH DUEL",
	"19 // BOSS RUSH",
	"20 // RESUME COMBAT"
]
const POSE_NAMES: Array[String] = [
	"CRIMSON IGNITION", "RITUAL BLADE POINT", "OVER-SHOULDER ECLIPSE", "SOVEREIGN LEAN", "ASH VANGUARD"
]
const POSE_PRESETS: Array = [
	[2.4, -0.55, 1.45, -6.0, 155.0, -8.0],
	[2.6, -0.65, 1.50, -4.0, 135.0, 9.0],
	[2.2, -0.50, 1.55, -10.0, 165.0, -6.0],
	[2.7, -0.60, 1.38, 2.0, 145.0, 10.0],
	[2.3, -0.58, 1.48, -8.0, 172.0, -9.0]
]

# --- 2b. V8 Task 5: 20-row blade layout authority (draw + tap share ONE source) ---
# A blade must never be painted where it cannot be tapped, so every rectangle
# the P5 menu paints or hit-tests is derived here and nowhere else. The layout
# auto-fits the live viewport: every row is as high as a thumb needs (48 dp), so
# a phone held sideways gets as many columns as that takes (four of five rows),
# with all 20 rows, including 19 // BOSS RUSH and 20 // RESUME COMBAT, on screen.
const BLADE_GAP_RATIO: float = 0.09
const BLADE_COL_GAP: float = 14.0
const BLADE_SECTION_TITLES: Dictionary = {2: ["COMBAT & GAUNTLET", "STUDIO & SYSTEM"], 4: ["FIGHT", "WORLD", "STUDIO", "SYSTEM"]}
const BLADE_PRIORITY_ROWS: Array[int] = [18, 19]

# Shares of the screen's height, from touch_layout.gd: 48 dp and the distance from the edge on this phone (first the test phone's).
var thumb_share: float = 0.1222
var edge_share: float = 0.0407
var side_px: float = 0.0        # camera hole
var _blade_rects_cache: Array[Rect2] = []
var _blade_cache_vp: Vector2 = Vector2.ZERO

# The HUD calls it when the screen or the smallest button size is new.
func fit_thumbs(layout: RefCounted) -> void:
	var view: Vector2 = layout.view
	thumb_share = layout.thumb() / view.y
	edge_share = float(layout.edge_dp) * float(layout.dp) / view.y
	side_px = maxf(layout.inset.x, layout.inset.z)
	_blade_rects_cache.clear()
	if pvp_modal != null:
		for n in pvp_modal.find_children("*", "", true, false):
			if n is Button or n is LineEdit:
				(n as Control).custom_minimum_size.y = layout.thumb()

func _blade_margin(vp_size: Vector2) -> Vector2:
	return Vector2(side_px + vp_size.y * edge_share, vp_size.y * edge_share)

# Room above the blades: the title with MAIN MENU and LOOK beside it, then the section names.
func blade_header_h(vp_size: Vector2) -> float:
	return vp_size.y * (edge_share + thumb_share + 0.045)

func _blade_avail_h(vp_size: Vector2) -> float:
	return maxf(vp_size.y - blade_header_h(vp_size) - _blade_margin(vp_size).y, 1.0)

func _blade_fit_columns(vp_size: Vector2) -> int:
	var count: int = MENU_ITEMS.size()
	if count <= 1 or vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return 1
	var fits: int = maxi(1, int(_blade_avail_h(vp_size) / (vp_size.y * thumb_share * (1.0 + BLADE_GAP_RATIO))))
	for cols in [1, 2, 4]:
		if ceili(float(count) / float(cols)) <= fits:
			return cols
	return 4

func _compute_blade_rects(vp_size: Vector2, force_count: int = -1) -> Array[Rect2]:
	# Cached by viewport + row count, so a paused menu repaints with zero extra
	# per-frame allocation. Treat the returned array as read-only.
	var count: int = MENU_ITEMS.size() if force_count < 0 else force_count
	if count != _blade_rects_cache.size() or not vp_size.is_equal_approx(_blade_cache_vp):
		_blade_rects_cache.clear()
		_blade_cache_vp = vp_size
		if count > 0:
			_build_blade_rects(vp_size, count)
			_build_blade_quads(vp_size, count)
			_build_blade_labels(vp_size, count)
	return _blade_rects_cache

func _build_blade_rects(vp_size: Vector2, count: int) -> void:
	var cols: int = _blade_fit_columns(vp_size)
	var rows: int = int(ceil(float(count) / float(cols)))
	var band: Vector2 = _blade_margin(vp_size)
	var avail_w: float = maxf(vp_size.x - band.x * 2.0, 1.0)
	var avail_h: float = _blade_avail_h(vp_size)
	var slot: float = avail_h / float(rows)
	var gap: float = clampf(slot * BLADE_GAP_RATIO, 2.0, 9.0)
	var blade_h: float = minf(maxf(slot - gap, 1.0), vp_size.y * thumb_share * 1.15)
	var pitch: float = blade_h + gap
	# Centre the block when the cap on the height leaves room on very tall viewports.
	var top_y: float = blade_header_h(vp_size) + maxf((avail_h - pitch * float(rows)) * 0.5, 0.0)
	var col_w: float = maxf((avail_w - BLADE_COL_GAP * float(cols - 1)) / float(cols), 1.0)
	_blade_rects_cache.resize(count)
	for i in range(count):
		var col: int = int(float(i) / float(rows))
		var cell_y: float = top_y + float(i - col * rows) * pitch
		var cell_x: float = band.x + float(col) * (col_w + BLADE_COL_GAP)
		_blade_rects_cache[i] = Rect2(cell_x, cell_y, col_w, blade_h)

func blade_columns(vp_size: Vector2) -> int:
	return _blade_fit_columns(vp_size)

func blade_rect_at(vp_size: Vector2, idx: int) -> Rect2:
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if idx < 0 or idx >= rects.size():
		return Rect2()
	return rects[idx]

func blade_hit_index(tap_pos: Vector2, vp_size: Vector2) -> int:
	# Exact inverse of the paint pass: no offset slop, no dead zone between what
	# is drawn and what is tappable.
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	for i in range(rects.size()):
		if rects[i].has_point(tap_pos):
			return i
	return -1

func is_priority_blade(idx: int) -> bool:
	return BLADE_PRIORITY_ROWS.has(idx)

func blade_priority_band(vp_size: Vector2) -> Rect2:
	# One glow band behind 19 // BOSS RUSH and 20 // RESUME COMBAT so the two
	# high-priority action blades read as a single highlighted cluster.
	var head: Rect2 = blade_rect_at(vp_size, BLADE_PRIORITY_ROWS[0])
	var tail: Rect2 = blade_rect_at(vp_size, BLADE_PRIORITY_ROWS[1])
	if head.size == Vector2.ZERO:
		return tail
	if tail.size == Vector2.ZERO:
		return head
	return head.merge(tail)

func blade_skew_px(vp_size: Vector2) -> float:
	# The skewed quad's bounding box is exactly the rect above, so the P5 lean
	# can never push a blade outside its own tap target.
	return clampf(vp_size.y * 0.024, 3.0, 12.0)

# Block U: the way out of a fight, in the header band right of the title (the 20 rows keep their places).
func main_menu_rect(vp_size: Vector2) -> Rect2:
	var band: Vector2 = _blade_margin(vp_size)
	var w: float = clampf(vp_size.x * 0.2, 130.0, 260.0)
	return Rect2(vp_size.x - band.x - w, band.y, w, vp_size.y * thumb_share)

# The LOOK switch (Current / Ink v2), left of MAIN MENU in the same band.
func look_rect(vp_size: Vector2) -> Rect2:
	var out: Rect2 = main_menu_rect(vp_size)
	return Rect2(out.position.x - out.size.x - 12.0, out.position.y, out.size.x, out.size.y)

func blade_font_px(vp_size: Vector2) -> int:
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if rects.is_empty():
		return 12
	return int(clampf(rects[0].size.y * 0.42, 9.0, 18.0))

func blades_fit(vp_size: Vector2) -> bool:
	# CI/desktop guard: all MENU_ITEMS rows inside the viewport, none below the
	# touch floor, nothing clipped off the bottom edge.
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if rects.is_empty() or rects.size() != MENU_ITEMS.size():
		return false
	for cell in rects:
		if cell.position.x < 0.0 or cell.position.y < 0.0:
			return false
		if cell.end.x > vp_size.x + 0.01 or cell.end.y > vp_size.y + 0.01:
			return false
		if cell.size.y < vp_size.y * thumb_share - 0.01:
			return false
	return true

# A row high enough for two lines has its name above and its value below; a low one has them side by side.
func blade_is_tall(vp_size: Vector2) -> bool:
	return _blade_fit_columns(vp_size) == 4

# =============================================================================
#  V8 TASK 10 - SEINEN BLADE FINISH
#  Task 5 made the 20 rows land on screen and defined the tap rects. This closes
#  the three gaps that were left:
#    1. a 640x360 two-column spread leaves ~290 px per blade, so each label is
#       auto-fitted (shrink to a legible floor, then elide) instead of running
#       under its own right-aligned value;
#    2. the blades get Dark Seinen P5 styles (obsidian field / bone type / one
#       crimson accent, priority rows ringed in bone) built once and cached;
#    3. the P5 lean is baked into one PackedVector2Array per blade, so a paused
#       menu repaint reuses geometry instead of allocating four Vector2s a row.
#  Everything is derived from _compute_blade_rects(), so paint and tap share one
#  authority and a blade can never be drawn outside its own touch target.
# =============================================================================
const BLADE_LABEL_MIN_PX: int = 8
const BLADE_LABEL_PAD: float = 12.0
const BLADE_LABEL_ELLIPSIS: String = "..."
# 70/20/10 discipline: obsidian field, bone type, a single crimson accent.
const P5_INK: Color = Color(0.05, 0.03, 0.05, 0.96)
const P5_BONE: Color = Color(0.96, 0.94, 0.88)
const P5_CRIMSON: Color = Color(0.88, 0.09, 0.13)
const P5_ECLIPSE: Color = Color(0.02, 0.01, 0.03, 0.94)
const P5_BONE_DIM: Color = Color(0.66, 0.63, 0.59)

var _blade_quad_cache: Array[PackedVector2Array] = []
var _blade_label_cache: PackedStringArray = PackedStringArray()
var _blade_font_cache: PackedInt32Array = PackedInt32Array()
var _blade_room_cache: PackedFloat32Array = PackedFloat32Array()
var _blade_style_cache: Dictionary = {}

func _build_blade_quads(vp_size: Vector2, count: int) -> void:
	# The lean is a parallelogram that stays INSIDE the tap rect: the skew is
	# taken off the top-left and bottom-right corners, never added outside.
	var skew: float = blade_skew_px(vp_size)
	_blade_quad_cache.resize(count)
	for i in range(count):
		var cell: Rect2 = _blade_rects_cache[i]
		var quad := PackedVector2Array()
		quad.resize(4)
		quad[0] = Vector2(cell.position.x + skew, cell.position.y)
		quad[1] = Vector2(cell.end.x, cell.position.y)
		quad[2] = Vector2(cell.end.x - skew, cell.end.y)
		quad[3] = Vector2(cell.position.x, cell.end.y)
		_blade_quad_cache[i] = quad

func _build_blade_labels(vp_size: Vector2, count: int) -> void:
	var cols: int = _blade_fit_columns(vp_size)
	# Two columns halve the blade width, so the label must reserve a real value
	# zone instead of colliding with the right-aligned chip.
	var value_share: float = 0.04 if blade_is_tall(vp_size) else (0.42 if cols > 1 else 0.34)
	var font: Font = ThemeDB.fallback_font
	_blade_label_cache.resize(count)
	_blade_font_cache.resize(count)
	_blade_room_cache.resize(count)
	for i in range(count):
		var cell: Rect2 = _blade_rects_cache[i]
		var room: float = maxf(cell.size.x * (1.0 - value_share) - BLADE_LABEL_PAD, 24.0)
		var px: int = int(clampf(cell.size.y * 0.42, float(BLADE_LABEL_MIN_PX), 18.0))
		var label: String = str(MENU_ITEMS[i]) if i < MENU_ITEMS.size() else ""
		# Shrink to the legible floor before eliding a single glyph.
		while px > BLADE_LABEL_MIN_PX and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			px -= 1
		if font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			label = _elide_blade_label(font, label, px, room)
		_blade_font_cache[i] = px
		_blade_label_cache[i] = label
		_blade_room_cache[i] = room

# Build-time only (once per layout change), never per frame.
func _elide_blade_label(font: Font, label: String, px: int, room: float) -> String:
	var cut: String = label
	while cut.length() > 4 and font.get_string_size(cut + BLADE_LABEL_ELLIPSIS, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		cut = cut.substr(0, cut.length() - 1)
	return cut.strip_edges() + BLADE_LABEL_ELLIPSIS

func blade_quad_at(vp_size: Vector2, idx: int) -> PackedVector2Array:
	# Treat as read-only: this is the cached geometry, not a copy.
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if idx < 0 or idx >= rects.size() or _blade_quad_cache.size() != rects.size():
		return PackedVector2Array()
	return _blade_quad_cache[idx]

func blade_label_text(vp_size: Vector2, idx: int) -> String:
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if idx < 0 or idx >= rects.size() or _blade_label_cache.size() != rects.size():
		return ""
	return _blade_label_cache[idx]

func blade_label_font_px(vp_size: Vector2, idx: int) -> int:
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if idx < 0 or idx >= rects.size() or _blade_font_cache.size() != rects.size():
		return 12
	return _blade_font_cache[idx]

func blade_label_room(vp_size: Vector2, idx: int) -> float:
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if idx < 0 or idx >= rects.size() or _blade_room_cache.size() != rects.size():
		return 0.0
	return _blade_room_cache[idx]

# Whether every label actually fits the room it was given at its baked size.
func blade_labels_fit(vp_size: Vector2) -> bool:
	var rects: Array[Rect2] = _compute_blade_rects(vp_size)
	if rects.is_empty() or _blade_label_cache.size() != rects.size():
		return false
	var font: Font = ThemeDB.fallback_font
	for i in range(rects.size()):
		var px: int = _blade_font_cache[i]
		if px < BLADE_LABEL_MIN_PX:
			return false
		if font.get_string_size(_blade_label_cache[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _blade_room_cache[i] + 0.5:
			return false
	return true

# Built once per (selected, priority) pair and then reused, so painting the menu
# allocates no StyleBox at all.
func p5_blade_style(selected: bool, priority: bool) -> StyleBoxFlat:
	var key: int = (1 if selected else 0) | (2 if priority else 0)
	var hit: Variant = _blade_style_cache.get(key)
	if hit is StyleBoxFlat:
		return hit
	# Fill colours only: the menu paints skewed quads, never boxed borders.
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_corner_radius_all(0)
	sb.set_content_margin_all(0.0)
	sb.anti_aliasing = false
	if selected:
		sb.bg_color = P5_CRIMSON
	elif priority:
		sb.bg_color = Color(0.22, 0.07, 0.08, 0.82)
	else:
		sb.bg_color = Color(P5_BONE.r, P5_BONE.g, P5_BONE.b, 0.07)
	_blade_style_cache[key] = sb
	return sb

func p5_blade_text_color(selected: bool, _priority: bool) -> Color:
	return P5_BONE if selected else P5_BONE_DIM

func p5_blade_value_color(selected: bool) -> Color:
	return P5_BONE if selected else P5_CRIMSON.lerp(P5_BONE, 0.45)

# --- 3. Direct UDP Port 7778 Custom Room + Password Lock PvP ---
var udp_beacon: PacketPeerUDP = null
# --- Online rooms: the same packets over the relay (relay_link.gd, relay/). null = Same Wi-Fi.
const RelayLink := preload("res://relay_link.gd")
const ONLINE_FILE: String = "res://data/online.json"
const ONLINE_LINK_TIMEOUT_S: float = 10.0     # the internet stalls longer than a Wi-Fi; a line that comes back sooner just goes on
const ONLINE_HANDSHAKE_TIMEOUT_S: float = 12.0
var relay: RelayLink = null
var relay_url: String = ""                    # wss address of the deployed relay; no secret, empty = not set up yet
var _relay_done: bool = false
var _join_no: int = 0 # which try this is; a refusal carries it back
var _relay_said: int = -1
var online: bool = false                      # the room screen's choice
var online_btn: Button = null
var lan_btn: Button = null

func net() -> Object:
	if relay != null:
		return relay
	return udp_beacon

# Online a hair under the cap of 30 a second, so the cap never eats a packet.
func send_hz() -> float:
	return 29.0 if relay != null else P2P_SEND_HZ

func link_timeout() -> float:
	return ONLINE_LINK_TIMEOUT_S if relay != null else P2P_LINK_TIMEOUT_S

func handshake_timeout() -> float:
	return ONLINE_HANDSHAKE_TIMEOUT_S if relay != null else P2P_HANDSHAKE_TIMEOUT_S

func can_play_online() -> bool:
	return RelayLink.good_address(relay_url)

func set_online(on: bool) -> void:
	online = on
	if room_code_edit != null and (on == room_code_edit.text.begins_with("SZ") or room_code_edit.text.is_empty()):
		room_code_edit.text = RelayLink.new_code() if on else default_room_code
	for pair in [[online_btn, on], [lan_btn, not on]]:
		if pair[0] != null and studio_ref != null and studio_ref.has_method("_style_result_button"):
			studio_ref.call("_style_result_button", pair[0], pair[1])
	if player_ref != null and player_ref.get("data_store") != null:
		player_ref.get("data_store").tuning["pvp_online"] = on
	if not (is_p2p_host or is_joining or is_p2p_connected):
		p2p_status = "ONLINE: create a room and tell your friend the code, or type theirs." if on else "SAME WI-FI: both phones on one Wi-Fi or hotspot."
		if on and not can_play_online():
			p2p_status = "Online rooms are not switched on yet: the relay has no address (data/online.json)."

func _open_relay(code: String, host: bool) -> bool:
	if not can_play_online():
		p2p_status = "Online rooms are not switched on yet: the relay has no address (data/online.json)."
		return false
	if code.length() < 4:
		p2p_status = "An online room code has 4 to 16 letters and numbers."
		return false
	relay = RelayLink.new()
	_relay_done = false
	_relay_said = -1
	relay.open(relay_url, code, host)
	return true

# The relay's side of one frame: a finished line ends the room with its reason, a goodbye ends the match at once.
func _tick_relay(net_dt: float) -> void:
	if _relay_done: # turned away by the host: the seat goes back, the text stays
		relay.leave()
		relay = null
		return
	relay.poll(net_dt)
	if relay.dead:
		var why: String = relay.text
		disconnect_p2p()
		p2p_status = why
		pvp_net_error = why
		return
	if is_p2p_host and not is_p2p_connected and not host_pending and _relay_said != int(relay.is_open):
		_relay_said = int(relay.is_open) # said once, so it does not wipe "your opponent left"
		p2p_status = "ROOM '%s' IS OPEN ONLINE. Tell your friend this code. Waiting..." % active_room_code if relay.is_open else "OPENING ROOM '%s' ONLINE..." % active_room_code
	if relay.peer_left:
		relay.peer_left = false
		if host_pending or is_p2p_connected:
			_on_link_lost()
			p2p_status = "YOUR OPPONENT LEFT. Room '%s' is still open." % active_room_code
var is_p2p_connected: bool = false
var is_p2p_host: bool = false
var is_joining: bool = false
var join_retry_timer: float = 0.0
var join_timeout_timer: float = 0.0
var local_ip: String = "127.0.0.1"
var peer_ip: String = ""
var default_room_code: String = "SZ100"
var active_room_code: String = "SZ100"
var active_room_pass: String = ""
var pending_join_code: String = ""
var pending_join_pass: String = ""
var discovered_rooms: Dictionary = {}
var p2p_status: String = "Enter a Room Code to Create or Join"
var beacon_timer: float = 0.0
# State sync is throttled: it used to send a formatted UDP string every rendered
# frame (up to 165/s). 30 Hz is smooth for a background rival and 5x cheaper.
const P2P_PORT: int = 7778
const P2P_SEND_HZ: float = 30.0
const P2P_MAX_PACKETS_PER_FRAME: int = 64
const P2P_MAX_DISCOVERED_ROOMS: int = 16
const P2P_MAX_ROOM_CODE: int = 16
const P2P_MAX_PACKET_CHARS: int = 512
const P2P_MAX_SYNC_COORD: float = 5000.0
var p2p_send_accum: float = 0.0
# The port this device listens on (7778 on phones; the loopback test gives each instance its own)
# and the port the peer answered from (learned from its packets, so replies reach the right socket).
var p2p_port: int = P2P_PORT
var peer_port: int = P2P_PORT
var allow_loopback: bool = false
var socket_error: int = OK
var pvp_net_error: String = ""
var sync_packets_in: int = 0
var sync_packets_out: int = 0
var attack_pulses_in: int = 0
var pvp_hits_taken: int = 0

# --- Handshake + link watchdog (2026-12-22) -------------------------------------
# A link only counts once packets flow both ways: the host waits for the client's first SYNC after its ACCEPT
# (before this the host called itself linked on a JOIN alone and waited forever when its ACCEPT never arrived).
const P2P_HANDSHAKE_RETRY_S: float = 0.25   # JOIN (client) and ACCEPT (host) are resent this often while a handshake is open
const P2P_HANDSHAKE_TIMEOUT_S: float = 5.0  # an open handshake gives up after this long
const P2P_LINK_TIMEOUT_S: float = 4.0       # a linked peer that sends nothing for this long is gone (both sides)
# While linked the remote stand-in runs no AI: it moves and strikes only from the peer's packets.
const NET_AI_MODE: int = 0                  # GestureCombat.AIMode.STATIC_BAG (gate [21] checks the value)
var host_pending: bool = false              # host: ACCEPT sent, waiting for the client's first SYNC
var handshake_timer: float = 0.0
var accept_retry_timer: float = 0.0
var rejoining: bool = false                 # client: retrying the handshake after the link dropped
var peer_silence: float = 0.0               # seconds since the last packet from the linked peer
var _ai_mode_saved: int = -1                # the solo AI mode to give back when the match is over
var _net_clock_us: int = 0                  # real-time clock for the network timers (see _process)
# The way there and back, in ms, without the time a packet waits on the other side for its turn. Fields 15 and 16 of a SYNC: my clock,
# and the peer's last clock moved on by as long as it lay here. An older game sends neither and reads neither. -1 = not known yet.
const CLOCK_WRAP_MS: int = 1000000
var ping_ms: float = -1.0                   # smoothed
var ping_last_ms: int = -1
var _peer_clock: int = -1
var _peer_clock_at: int = 0
# Diagnostics, read by gate [21] and the cross-device hook.
var links_made: int = 0
var link_losses: int = 0
var accepts_sent: int = 0
var handshakes_timed_out: int = 0
# Test hooks (gate [21] only): the client ignores this many ACCEPTs; the side sends no SYNC while muted.
var drop_accepts: int = 0
var accepts_dropped: int = 0
var mute_sync: bool = false

# --- Block U: whose fighter is whose. The roster slot rides JOIN (client -> host) and ACCEPT (host -> client), so both screens
# show the right fighters from the first frame, and SYNC repeats it for a change between two rounds. -1 = an older build that
# sends none: the rival keeps the profile's own pick. A slot this build has no model for shows the base model.
const RosterInfo := preload("res://roster_info.gd")
var peer_slot: int = -1

func local_slot() -> int:
	return clampi(int(round(player_ref.get("data_store").tuning_get("vrm_model", 0.0))), 0, RosterInfo.SLOTS) if player_ref != null else 0

func _read_slot(fields: PackedStringArray, at: int) -> int:
	if fields.size() <= at or not fields[at].is_valid_int():
		return -1
	var slot: int = int(fields[at])
	return slot if slot >= 0 and slot <= RosterInfo.SLOTS else -1

func _seat_peer(slot: int) -> void:
	if slot == peer_slot and combat_ref.get("rival_slot_forced") == slot:
		return
	peer_slot = slot
	if combat_ref != null and combat_ref.has_method("seat_rival_slot"):
		combat_ref.call("seat_rival_slot", slot)

# --- The room's arena. The host picks it in the room; it rides ACCEPT and every SYNC of the host, and the joiner travels to it.
# -1 = nothing heard (an older host, whose matches always stand in the first arena).
var room_region: int = 0       # the host's pick
var host_region: int = -1      # joiner: what the host said
var room_arena_btn: Button = null

# --- Same numbers on both phones (docs/STATS_PLAN.md): JOIN and ACCEPT carry the checksum of data/fighter_stats.json. Different or
# missing = no link and a text that says what to do. Blows travel as move numbers, each repeated in several packets.
const FighterStats := preload("res://fighter_stats.gd")
const PvpBlows := preload("res://pvp_blows.gd")
const AtkTrace := preload("res://atk_trace.gd")
const UPDATE_TEXT: String = "UPDATE BOTH PHONES: the two games have different fighter numbers. Open the game on each phone with internet on, let it update and restart, then join again."
var blows := PvpBlows.new()
var blow_results: Array[String] = [] # what the peer's last blows did here, for the test and the log
var stats_sum: String = FighterStats.checksum() # the gate changes it to play an older phone
# Test hooks (gate [21]): this many incoming SYNCs are lost / every SYNC is handled twice.
var drop_syncs: int = 0
var double_syncs: bool = false

func _set_pvp_rules(on: bool) -> void:
	if player_ref == null or bool(player_ref.get("pvp_rules")) == on:
		return
	player_ref.set("pvp_rules", on)
	player_ref.call("refresh_stats")
	if combat_ref != null:
		var landed: Callable = _on_own_blow
		if on and not combat_ref.is_connected("blow_landed", landed):
			combat_ref.connect("blow_landed", landed)
		elif not on and combat_ref.is_connected("blow_landed", landed):
			combat_ref.disconnect("blow_landed", landed)

var peer_armed: bool = false # the other phone's fighter has his weapon in his hands

func _on_own_blow(move: int) -> void:
	if is_p2p_connected and (move == FighterStats.Move.DRAW or move == FighterStats.Move.SHEATH):
		blows.add(move) # also between two rounds: the next one is fought with what he holds
	elif is_p2p_connected and match_state.round_state == "ACTIVE":
		blows.add(move)
		AtkTrace.say("sent", AtkTrace.acting, "blow=%d move=%d" % [blows.count(), move])
	else:
		AtkTrace.say("dropped", AtkTrace.acting, "landed when no round was running")

func _take_blows(txt: String, td: Node3D, from: Vector3, yaw: float, live: bool) -> void:
	var fresh: Array[int] = blows.take(txt)
	var no: int = blows.seen() - fresh.size()
	for move in fresh:
		no += 1
		if move == FighterStats.Move.DRAW or move == FighterStats.Move.SHEATH:
			peer_armed = move == FighterStats.Move.DRAW
			combat_ref.call("show_net_weapon", td, peer_armed)
			continue
		if not live or match_state.round_state != "ACTIVE":
			AtkTrace.say("verdict", 0, "blow=%d late: the round was over" % no)
			continue # thrown in a round that is over: seen, but it hurts nobody
		attack_pulses_in += 1
		if move > FighterStats.CAGE:
			combat_ref.call("take_net_cage", move - FighterStats.CAGE)
			blow_results.append("cage")
			continue
		var did: String = combat_ref.call("take_net_blow", td, FighterStats.armed(FighterStats.of(peer_slot)) if peer_armed else FighterStats.of(peer_slot), move, from, yaw)
		blow_results.append(did)
		if AtkTrace.on:
			AtkTrace.say("verdict", 0, "blow=%d %s, %.1f m away, fighter %s" % [no, did, player_ref.global_position.distance_to(from), "stunned" if float(player_ref.get("hitstun_timer")) > 0.0 else "free"])
		if did == "hit" or did == "block":
			pvp_hits_taken += 1
		elif did == "parry" and bool(player_ref.call("has_trait", "aureate_cage")):
			blows.add(FighterStats.CAGE + move)

func _region_count() -> int:
	return (studio_ref.get("REGION_NAMES") as Array).size() if studio_ref != null else 1

func _read_region(fields: PackedStringArray, at: int) -> int:
	if fields.size() <= at or not fields[at].is_valid_int():
		return -1
	var idx: int = int(fields[at])
	return idx if idx >= 0 and idx < _region_count() else -1

# Where this link is fought, on either phone.
func match_region() -> int:
	return room_region if is_p2p_host else maxi(0, host_region)

func _go_to_match_region() -> void:
	if studio_ref != null and int(studio_ref.get("region_idx")) != match_region():
		studio_ref.call("travel_to_region", match_region())

func pick_room_region(idx: int) -> void:
	room_region = posmod(idx, _region_count())
	_sync_room_arena_btn()

func _sync_room_arena_btn() -> void:
	if room_arena_btn == null:
		return
	var menu_script: Script = load("res://main_menu.gd")
	room_arena_btn.text = "ARENA: %s" % str(menu_script.ARENAS[room_region][0]) if not is_joining else "ARENA: THE HOST PICKS"
	room_arena_btn.disabled = is_joining or is_p2p_connected

func peer_name() -> String:
	var fighter: String = RosterInfo.full_name(peer_slot)
	return "PVP CHALLENGER [%s]" % active_room_code if fighter == "" else "%s [%s]" % [fighter, active_room_code]

# --- V7 Task 2: pure, decoupled match state ---------------------------------
# Telemetry and round bookkeeping live here and never touch a fighting
# character: the module feeds ratios/booleans in and reads a HUD dict out.
class PvpMatchState extends RefCounted:
	var active: bool = false
	var room_code: String = ""
	var round_state: String = "IDLE"
	var local_wins: int = 0
	var remote_wins: int = 0
	var local_hp_ratio: float = 1.0
	var remote_hp_ratio: float = 1.0
	var remote_name: String = "CHALLENGER"
	var local_rematch_ready: bool = false
	var remote_rematch_ready: bool = false
	# Counts started rounds. Packets carry it so a late packet from the previous round (its KO, its
	# zero HP) can never decide the new one, and a rematch flag survives the peer starting first.
	var round_no: int = 0
	var peer_round_seen: int = 0

	func reset_round() -> void:
		round_state = "ACTIVE" if active else "IDLE"
		local_hp_ratio = 1.0
		remote_hp_ratio = 1.0
		local_rematch_ready = false
		remote_rematch_ready = false

	func reset_match() -> void:
		active = false
		room_code = ""
		round_state = "IDLE"
		local_wins = 0
		remote_wins = 0
		local_hp_ratio = 1.0
		remote_hp_ratio = 1.0
		remote_name = "CHALLENGER"
		local_rematch_ready = false
		remote_rematch_ready = false
		round_no = 0
		peer_round_seen = 0

	# Idempotent by construction: only an ACTIVE round can be decided, so a
	# repeated or replayed KO packet can never double-count the same round.
	func record_ko(local_won: bool) -> bool:
		if not active or round_state != "ACTIVE":
			return false
		if local_won:
			local_wins += 1
			remote_hp_ratio = 0.0
		else:
			remote_wins += 1
			local_hp_ratio = 0.0
		round_state = "KO"
		return true

	func to_hud_dict() -> Dictionary:
		return {
			"active": active, "room_code": room_code, "round_state": round_state,
			"local_wins": local_wins, "remote_wins": remote_wins,
			"local_hp_ratio": local_hp_ratio, "remote_hp_ratio": remote_hp_ratio,
			"remote_name": remote_name,
			"local_rematch_ready": local_rematch_ready,
			"remote_rematch_ready": remote_rematch_ready,
		}

var match_state: PvpMatchState = PvpMatchState.new()

var player_ref: Node3D = null
var combat_ref: Node = null
var studio_ref: Control = null
var pvp_modal: PanelContainer = null
var pvp_status_lbl: Label = null
var room_code_edit: LineEdit = null
var pass_lock_chk: CheckBox = null
var room_pass_edit: LineEdit = null

func setup_module(p: Node3D, c: Node, s: Control) -> void:
	player_ref = p
	combat_ref = c
	studio_ref = s
	_detect_local_ip()
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ONLINE_FILE)) if FileAccess.file_exists(ONLINE_FILE) else null
	relay_url = str((doc as Dictionary).get("relay", "")) if doc is Dictionary else ""
	if DisplayServer.get_name() != "headless":
		open_socket()
	_build_flame_and_explosion_nodes()
	_build_custom_room_pvp_modal()

# Opens the one UDP socket. A failure is kept as text for the lobby: on a phone it is
# nearly always the missing INTERNET permission, a port another app holds, or no network.
func open_socket(port: int = P2P_PORT) -> int:
	p2p_port = port
	peer_port = P2P_PORT
	if udp_beacon != null:
		udp_beacon.close()
	udp_beacon = PacketPeerUDP.new()
	udp_beacon.set_broadcast_enabled(true)
	socket_error = udp_beacon.bind(p2p_port)
	if socket_error != OK:
		udp_beacon = null
		pvp_net_error = "Network socket failed (error %d). Check the app's Network permission, that no other app uses port %d, and that Wi-Fi or hotspot is on." % [socket_error, p2p_port]
		p2p_status = pvp_net_error
	else:
		pvp_net_error = ""
	return socket_error

func _detect_local_ip() -> void:
	# Prefer standard Wi-Fi / Hotspot / USB-tether subnets (192.168.x.x or 172.20.10.x) over cellular
	var best_ip: String = "127.0.0.1"
	for a in IP.get_local_addresses():
		var ip_s: String = str(a)
		if ip_s.begins_with("192.168.42.") or ip_s.begins_with("192.168.43.") or ip_s.begins_with("172.20.10."):
			best_ip = ip_s
			break
		elif ip_s.begins_with("192.168."):
			best_ip = ip_s
		elif ip_s.begins_with("10.") and best_ip == "127.0.0.1":
			best_ip = ip_s
	local_ip = best_ip
	var parts: PackedStringArray = local_ip.split(".")
	if parts.size() == 4:
		default_room_code = "SZ" + parts[3]
		active_room_code = default_room_code

func _cel_fx(core: Color, edge: Color, hollow: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://cel_fx.gdshader")
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("edge_color", edge)
	mat.set_shader_parameter("hollow", hollow)
	return mat

func _fx_tune(key: String, fallback: float) -> float:
	if player_ref != null and player_ref.get("data_store") != null:
		return float(player_ref.get("data_store").tuning_get(key, fallback))
	return fallback

func fx_meshes() -> Array[MeshInstance3D]:
	return [dome_outer, dome_inner, flame_aura_mesh]

# The awakening shells wrap the player and the first-person camera sits inside them: seen from
# in there, the additive flame and the pale dome fill the screen with flat yellow (Q1 item 1).
# Render layer 3 is the one first person culls (head 2, torso/cloak 3); third person still draws it.
const FPP_CULLED_LAYER: int = 1 << 2

func _hide_from_first_person(meshes: Array) -> void:
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi != null:
			mi.layers = FPP_CULLED_LAYER
			mi.add_to_group("fx_mesh")

const FEET_M: float = 0.9     # the floor under the middle of the player's body
const FLAMES_M: float = 2.3   # how high the flames round him may reach
const DOME_S: float = 0.48

func _burst(core: Color, edge: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://flame_burst.gdshader")
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("edge_color", edge)
	return mat

func _build_flame_and_explosion_nodes() -> void:
	if not player_ref: return
	var vis: Node3D = player_ref.get("visual_root") as Node3D
	if not vis: return

	flame_aura_mesh = MeshInstance3D.new()
	var fcyl: CylinderMesh = CylinderMesh.new()
	fcyl.top_radius = 1.45; fcyl.bottom_radius = 1.05; fcyl.height = FLAMES_M; fcyl.rings = 1; fcyl.radial_segments = 20; fcyl.cap_top = false; fcyl.cap_bottom = false
	flame_aura_mesh.mesh = fcyl
	flame_aura_mesh.position = Vector3(0.0, FLAMES_M * 0.5 - FEET_M, 0.0)
	flame_aura_mesh.visible = false

	var fmat: ShaderMaterial = ShaderMaterial.new()
	fmat.shader = preload("res://flame_aura.gdshader")
	fmat.set_shader_parameter("height_m", FLAMES_M)
	flame_aura_mesh.material_override = fmat
	vis.add_child(flame_aura_mesh)

	var emat: StandardMaterial3D = StandardMaterial3D.new()
	emat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	emat.albedo_color = Color(1.0, 0.68, 0.12)
	var ebox: BoxMesh = BoxMesh.new(); ebox.size = Vector3(0.025, 0.10, 0.025)
	for i in range(8):
		var em: MeshInstance3D = MeshInstance3D.new()
		em.mesh = ebox; em.visible = false; em.material_override = emat
		vis.add_child(em)
		flame_embers.append(em)

	var mat_outer := _burst(Color(1.0, 0.75, 0.3), Color(1.0, 0.32, 0.02))
	var mat_inner := _cel_fx(Color(1.0, 0.96, 0.75), Color(1.0, 0.75, 0.2), 1.0)

	dome_outer = MeshInstance3D.new()
	var s1: SphereMesh = SphereMesh.new(); s1.radius = 1.0; s1.height = 1.0; s1.is_hemisphere = true
	dome_outer.mesh = s1; dome_outer.top_level = true; dome_outer.visible = false; dome_outer.material_override = mat_outer
	player_ref.add_child(dome_outer)

	var mat_shell := _burst(Color(1.0, 0.96, 0.75), Color(1.0, 0.75, 0.2))
	dome_inner = MeshInstance3D.new()
	var s2: SphereMesh = SphereMesh.new(); s2.radius = 0.68; s2.height = 0.68; s2.is_hemisphere = true
	dome_inner.mesh = s2; dome_inner.top_level = true; dome_inner.visible = false; dome_inner.material_override = mat_shell
	player_ref.add_child(dome_inner)

	shock_ring = MeshInstance3D.new()
	var ring_mesh: TorusMesh = TorusMesh.new(); ring_mesh.inner_radius = 1.28; ring_mesh.outer_radius = 1.35
	shock_ring.mesh = ring_mesh; shock_ring.top_level = true; shock_ring.visible = false; shock_ring.material_override = mat_inner
	player_ref.add_child(shock_ring)
	dome_outer.name = "FlameDomeOuter"; dome_inner.name = "FlameDomeInner"; shock_ring.name = "FlameShockRing"; flame_aura_mesh.name = "FlameAura"
	_hide_from_first_person([dome_outer, dome_inner, shock_ring, flame_aura_mesh] + flame_embers)

func toggle_flame_awakening() -> void:
	is_flame_awakened = not is_flame_awakened
	if flame_aura_mesh: flame_aura_mesh.visible = is_flame_awakened
	for em in flame_embers: em.visible = is_flame_awakened
	if player_ref:
		player_ref.call("trigger_hitstop", 0.05, 0.65)
		if is_flame_awakened:
			trigger_flame_explosion(player_ref.global_position)
			player_ref.call("moment", "flame")
			player_ref.call("fx_light_pulse", player_ref.global_position + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.42, 0.05), 1.5, 0.25)
			player_ref.call("update_cel_shader", float(player_ref.get("cel_cut_threshold")), float(player_ref.get("outline_width")), 1.6, Color(1.0, 0.42, 0.05))
			player_ref.set("eye_awaken_boost", 2.4)
		else:
			player_ref.call("update_cel_shader", float(player_ref.get("cel_cut_threshold")), float(player_ref.get("outline_width")), float(player_ref.get("rim_strength")), Color(0.95, 0.12, 0.18))
			player_ref.set("eye_awaken_boost", 1.0)
		player_ref.call("update_eye_shader")
	if combat_ref:
		combat_ref.set("last_combat_action", "FLAME AWAKENING IGNITED!!" if is_flame_awakened else "BASE FORM")

func trigger_flame_explosion(pos: Vector3) -> void:
	var g_pos: Vector3 = pos - Vector3(0.0, FEET_M, 0.0)
	flame_aura_mesh.scale = Vector3(_fx_tune("fx_flame_aura_width", 0.8), 1.0, _fx_tune("fx_flame_aura_width", 0.8))
	dome_outer.global_position = g_pos; dome_outer.scale = Vector3.ONE * minf(1.2, _fx_tune("fx_dome_max_scale", 2.0)); dome_outer.visible = true
	dome_inner.global_position = g_pos; dome_inner.scale = Vector3.ONE * 1.0; dome_inner.visible = true
	shock_ring.global_position = g_pos + Vector3(0.0, 0.06, 0.0); shock_ring.scale = Vector3(1.4, 0.2, 1.4); shock_ring.visible = true
	dome_timer = DOME_S
	if player_ref and player_ref.get("dash_vfx"):
		player_ref.get("dash_vfx").call("play_sfx", "shatter")
		player_ref.get("dash_vfx").call("check_destruction", Vector3(pos.x, 0.5, pos.z), 6.0, Vector3.UP, true)

func toggle_p5_pause() -> bool:
	p5_pause_active = not p5_pause_active
	if pvp_modal: pvp_modal.visible = false
	if player_ref:
		player_ref.set("p5_camera_override", p5_pause_active)
	if p5_pause_active:
		if player_ref:
			_p5_resume_yaw = float(player_ref.get("cam_rot_y"))
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		roll_next_pose()
	else:
		if player_ref:
			# A finger still dragging behind the menu must not move the resume view.
			if is_finite(_p5_resume_yaw):
				player_ref.set("cam_rot_y", _p5_resume_yaw)
			_p5_resume_yaw = NAN
			if player_ref.get("camera"):
				(player_ref.get("camera") as Camera3D).rotation_degrees.z = 0.0
			player_ref.call("play_character_anim", "idle")
		if not DisplayServer.is_touchscreen_available():
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	return p5_pause_active

# One frame of pause orbit, in radians: shortest arc across the +-PI seam,
# capped so a long frame can never read as a whip.
static func p5_yaw_step(current: float, target: float, weight: float) -> float:
	var step: float = angle_difference(current, target) * clampf(weight, 0.0, 1.0)
	return wrapf(current + clampf(step, -P5_MAX_YAW_STEP, P5_MAX_YAW_STEP), -PI, PI)

func roll_next_pose() -> void:
	p5_pose_idx = (p5_pose_idx + 1) % POSE_PRESETS.size()
	p5_anim_t = 0.0
	if player_ref:
		var anims: Array[String] = ["guard_sway", "slash_side", "slash_up", "idle", "slash_down"]
		player_ref.call("play_character_anim", anims[p5_pose_idx % anims.size()])
		if player_ref.get("dash_vfx"):
			player_ref.get("dash_vfx").call("play_sfx", "slash")

func _build_custom_room_pvp_modal() -> void:
	if not studio_ref: return
	pvp_modal = PanelContainer.new()
	pvp_modal.anchor_left = 0.5; pvp_modal.anchor_top = 0.5; pvp_modal.anchor_right = 0.5; pvp_modal.anchor_bottom = 0.5
	pvp_modal.offset_left = -450; pvp_modal.offset_top = -220; pvp_modal.offset_right = 450; pvp_modal.offset_bottom = 220
	pvp_modal.grow_vertical = Control.GROW_DIRECTION_BOTH # thumb-high rows (fit_thumbs) make it higher than that on a phone
	pvp_modal.visible = false

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.07, 0.97)
	sb.border_color = Color(0.95, 0.15, 0.22, 0.95)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(14)
	pvp_modal.add_theme_stylebox_override("panel", sb)
	studio_ref.add_child(pvp_modal)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pvp_modal.add_child(vb)

	var t_lbl: Label = Label.new()
	t_lbl.text = "CUSTOM ROOM"
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.add_theme_color_override("font_color", P5_BONE)
	t_lbl.add_theme_font_size_override("font_size", 24)
	vb.add_child(t_lbl)

	pvp_status_lbl = Label.new()
	pvp_status_lbl.text = "Status: " + p2p_status
	pvp_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pvp_status_lbl.add_theme_color_override("font_color", P5_BONE_DIM)
	pvp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(pvp_status_lbl)

	var mode_row: HBoxContainer = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	vb.add_child(mode_row)
	online_btn = Button.new()
	online_btn.text = "ONLINE"
	online_btn.pressed.connect(set_online.bind(true))
	lan_btn = Button.new()
	lan_btn.text = "SAME WI-FI"
	lan_btn.pressed.connect(set_online.bind(false))
	# The host's arena: a tap goes to the next one. The joiner gets the host's.
	room_arena_btn = Button.new()
	room_arena_btn.pressed.connect(func() -> void: pick_room_region(room_region + 1))
	for b in [online_btn, lan_btn, room_arena_btn]:
		(b as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mode_row.add_child(b)

	var code_row: HBoxContainer = HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	vb.add_child(code_row)
	var code_lbl: Label = Label.new()
	code_lbl.text = "Room Code:"
	code_lbl.custom_minimum_size = Vector2(115, 0)
	code_row.add_child(code_lbl)

	room_code_edit = LineEdit.new()
	room_code_edit.text = default_room_code
	room_code_edit.placeholder_text = "Enter Room Code (e.g. SZ148 or KUSH)"
	room_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(room_code_edit)

	pass_lock_chk = CheckBox.new()
	pass_lock_chk.text = "Password Lock"
	pass_lock_chk.button_pressed = false
	code_row.add_child(pass_lock_chk)

	room_pass_edit = LineEdit.new()
	room_pass_edit.placeholder_text = "No Password (Open Room)"
	room_pass_edit.secret = true
	room_pass_edit.editable = false
	room_pass_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(room_pass_edit)

	pass_lock_chk.toggled.connect(func(on: bool):
		room_pass_edit.editable = on
		if not on:
			room_pass_edit.text = ""
			room_pass_edit.placeholder_text = "No Password (Open Room)"
		else:
			room_pass_edit.placeholder_text = "Enter Room Password..."
			room_pass_edit.grab_focus()
	)

	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	vb.add_child(act_row)

	var b_host: Button = Button.new()
	b_host.text = "[ CREATE ROOM ]"
	b_host.custom_minimum_size = Vector2(0, 60)
	b_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_host.pressed.connect(func():
		var r_code: String = room_code_edit.text.strip_edges().to_upper()
		if r_code.is_empty(): r_code = default_room_code
		var r_pass: String = room_pass_edit.text.strip_edges() if pass_lock_chk.button_pressed else ""
		host_custom_room(r_code, r_pass)
	)
	act_row.add_child(b_host)

	var b_join: Button = Button.new()
	b_join.text = "[ JOIN ]"
	b_join.custom_minimum_size = Vector2(0, 60)
	b_join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_join.pressed.connect(func():
		var r_code: String = room_code_edit.text.strip_edges().to_upper()
		var r_pass: String = room_pass_edit.text.strip_edges() if pass_lock_chk.button_pressed else ""
		join_custom_room(r_code, r_pass)
	)
	act_row.add_child(b_join)

	pvp_modal.visibility_changed.connect(_on_lobby_visibility)
	var h_bot: HBoxContainer = HBoxContainer.new()
	vb.add_child(h_bot)
	var b_disc: Button = Button.new(); b_disc.text = "[ Disconnect ]"; b_disc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_disc.pressed.connect(disconnect_p2p); h_bot.add_child(b_disc)
	var b_close: Button = Button.new(); b_close.text = "[ Close ]"; b_close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_close.pressed.connect(func(): pvp_modal.visible = false); h_bot.add_child(b_close)
	# Block U: the menu's look and finger-sized rows.
	h_bot.add_theme_constant_override("separation", 10)
	for b in [b_host, b_join, b_disc, b_close, room_arena_btn]:
		if studio_ref.has_method("_style_result_button"):
			studio_ref.call("_style_result_button", b, b == b_host)
	set_online(can_play_online() and bool(player_ref.get("data_store").tuning_bool("pvp_online", true)) if player_ref != null and player_ref.get("data_store") != null else false)

# The lobby pauses a solo fight while it is open and gives the fight back when it closes.
# Linked to a live challenger it never pauses: the other player is still fighting.
var lobby_paused_tree: bool = false

func _on_lobby_visibility() -> void:
	var tree: SceneTree = get_tree()
	if tree == null or pvp_modal == null:
		return
	_sync_room_arena_btn()
	if pvp_modal.visible:
		var in_menu: bool = studio_ref != null and studio_ref.has_method("in_menu") and bool(studio_ref.call("in_menu")) # nothing to pause
		if not is_p2p_connected and not tree.paused and not in_menu:
			lobby_paused_tree = true
			if studio_ref != null and studio_ref.has_method("_set_paused"):
				studio_ref.call("_set_paused", true)
			else:
				tree.paused = true
	elif lobby_paused_tree:
		lobby_paused_tree = false
		if studio_ref != null and studio_ref.has_method("_set_paused"):
			studio_ref.call("_set_paused", false)
		else:
			tree.paused = false

func host_custom_room(r_code: String, r_pass: String) -> void:
	disconnect_p2p()
	_detect_local_ip()
	if online:
		r_code = RelayLink.clean_code(r_code)
	active_room_code = r_code
	active_room_pass = r_pass
	room_code_edit.text = active_room_code
	is_p2p_host = true
	is_joining = false
	is_p2p_connected = false
	var lock_tag: String = " [LOCKED]" if not active_room_pass.is_empty() else " [OPEN]"
	if online:
		is_p2p_host = _open_relay(r_code, true)
		return
	if udp_beacon == null:
		is_p2p_host = false
		p2p_status = pvp_net_error if not pvp_net_error.is_empty() else "Network is not ready. Restart the game and allow network access."
		return
	if local_ip == "127.0.0.1":
		p2p_status = "HOSTING ROOM '%s'%s, but no Wi-Fi or hotspot address was found. Turn Wi-Fi (or your hotspot) on, then host again." % [active_room_code, lock_tag]
		return
	p2p_status = "HOSTING ROOM '%s'%s at %s:%d. Waiting for Challenger... (they can join with the code, or the address)" % [active_room_code, lock_tag, local_ip, p2p_port]

func join_custom_room(r_code: String, r_pass: String) -> void:
	var clean_code: String = r_code.strip_edges().to_upper()
	if clean_code.is_empty() and not discovered_rooms.is_empty():
		clean_code = str(discovered_rooms.keys()[0])
		if room_code_edit: room_code_edit.text = clean_code

	if clean_code.is_empty():
		p2p_status = "Please enter a Room Code first!"
		return
	disconnect_p2p()
	if online:
		clean_code = RelayLink.clean_code(clean_code)
		if not _open_relay(clean_code, false):
			return
		_begin_join(clean_code, r_pass, RelayLink.PEER_IP)
		peer_port = 0
		return

	if udp_beacon == null:
		p2p_status = pvp_net_error if not pvp_net_error.is_empty() else "Network is not ready. Restart the game and allow network access."
		return
	var target_ip: String = ""
	if discovered_rooms.has(clean_code):
		var info: Dictionary = discovered_rooms[clean_code]
		target_ip = str(info.get("ip", ""))
		var needs_pass: bool = bool(info.get("locked", false))
		if needs_pass and r_pass.is_empty():
			if pass_lock_chk and not pass_lock_chk.button_pressed:
				pass_lock_chk.button_pressed = true
			p2p_status = "Room '%s' is Password Locked! Enter password & tap [ JOIN ]." % clean_code
			return
	else:
		# Subnet Octet Fallback (e.g. SZ148 -> 192.168.0.148)
		var digits: String = ""
		for i in range(clean_code.length()):
			var ch: String = clean_code.substr(i, 1)
			if ch in ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]:
				digits += ch
		var oct_val: int = int(digits) if not digits.is_empty() else -1
		var my_parts: PackedStringArray = local_ip.split(".")
		if oct_val >= 1 and oct_val <= 254 and my_parts.size() == 4:
			target_ip = "%s.%s.%s.%d" % [my_parts[0], my_parts[1], my_parts[2], oct_val]

	peer_port = P2P_PORT
	_begin_join(clean_code, r_pass, target_ip)

func _begin_join(clean_code: String, r_pass: String, target_ip: String) -> void:
	is_p2p_host = false
	is_p2p_connected = false
	is_joining = true
	_join_no += 1
	rejoining = false
	join_retry_timer = 0.0
	join_timeout_timer = handshake_timeout()
	pending_join_code = clean_code
	pending_join_pass = r_pass
	peer_ip = target_ip
	active_room_code = clean_code
	p2p_status = "CONNECTING TO ROOM '%s'..." % clean_code
	_send_join_packet()

# Join a host by its IP (the room code still names the room). This is the hotspot / router-with-
# client-isolation-off path: no broadcast needed, just the host's address from its lobby.
func join_by_ip(ip: String, port: int, r_code: String, r_pass: String) -> void:
	if udp_beacon == null:
		p2p_status = pvp_net_error if not pvp_net_error.is_empty() else "Network is not ready. Restart the game and allow network access."
		return
	var clean_ip: String = ip.strip_edges()
	if not clean_ip.is_valid_ip_address():
		p2p_status = "'%s' is not a valid IP address (example 192.168.43.1)." % clean_ip
		return
	is_p2p_host = false
	is_p2p_connected = false
	is_joining = true
	_join_no += 1
	rejoining = false
	join_retry_timer = 0.0
	join_timeout_timer = P2P_HANDSHAKE_TIMEOUT_S
	pending_join_code = r_code.strip_edges().to_upper()
	pending_join_pass = r_pass
	peer_ip = clean_ip
	peer_port = port
	active_room_code = pending_join_code
	p2p_status = "CONNECTING TO %s ROOM '%s'..." % [clean_ip, pending_join_code]
	_send_join_packet()

# Routers with client isolation drop direct packets between two Wi-Fi clients but still pass broadcasts (measured 2026-12-22).
# Only the test hook (auto_pvp.gd, via=broadcast) turns this on; a normal match always sends straight to the peer.
var send_via_broadcast: bool = false

func _dest_for(ip: String) -> String:
	return "255.255.255.255" if send_via_broadcast else ip

func _send_join_packet() -> void:
	if net() == null: return
	# "R" marks a rejoin after a lost link, so the host restarts its side too; then our roster slot. An old host ignores both.
	var pkt: PackedByteArray = ("P2PJOIN:%s:%s:%s:%d:%s:%d" % [pending_join_code, pending_join_pass, "R" if rejoining else "", local_slot(), stats_sum, _join_no]).to_utf8_buffer()
	if not peer_ip.is_empty() and (peer_ip != "127.0.0.1" or allow_loopback):
		net().set_dest_address(peer_ip, peer_port)
		net().put_packet(pkt)
	if relay != null:
		return
	# Also send via broadcast so it reaches the Host even across multi-interface subnets
	net().set_dest_address("255.255.255.255", P2P_PORT)
	net().put_packet(pkt)

# Why a join got no answer, in words a player can act on.
func _join_timeout_text() -> String:
	if relay != null:
		return "The host of room '%s' does not answer. Ask whether their game is open, then tap [ JOIN ] again." % pending_join_code
	var seen: bool = discovered_rooms.has(pending_join_code)
	var where: String = peer_ip if not peer_ip.is_empty() else "this network"
	if local_ip == "127.0.0.1":
		return "No network address on this phone. Turn Wi-Fi on (or join the host's hotspot), then tap [ JOIN ]."
	if seen:
		return "Room '%s' was seen but did not answer. Check the host still has its lobby open, then tap [ JOIN ] again." % pending_join_code
	return "No answer from room '%s' (%s). Both phones need the same Wi-Fi (or the host's hotspot), the router's client isolation OFF, and the same code. Tap [ JOIN ] to retry." % [pending_join_code, where]

func disconnect_p2p() -> void:
	if relay != null:
		relay.leave()
		relay = null
	is_p2p_host = false
	is_p2p_connected = false
	is_joining = false
	host_pending = false
	rejoining = false
	host_region = -1
	_set_pvp_rules(false)
	_sync_room_arena_btn()
	peer_ip = ""
	match_state.reset_match()
	_restore_ai()
	if peer_slot != -1:
		_seat_peer(-1) # the rival is the profile's own pick again
	p2p_status = "SOLO MODE (Disconnected)"

func _send_accept(ip: String, port: int) -> void:
	net().set_dest_address(_dest_for(ip), port)
	net().put_packet(("P2PACCEPT:%s:%d:%d:%s" % [active_room_code, local_slot(), room_region, stats_sum]).to_utf8_buffer())
	accepts_sent += 1

# While a match (or its handshake) is live, the stand-in for the peer runs no AI. Anything that switches the AI back on
# mid-match (a duel reset, a Tab 8 pick) is undone on the next frame, and that mode is what the solo game gets back.
func _enforce_net_puppet() -> void:
	if combat_ref == null:
		return
	var current: int = int(combat_ref.get("ai_mode"))
	if current != NET_AI_MODE:
		_ai_mode_saved = current
		combat_ref.set("ai_mode", NET_AI_MODE)

func _restore_ai() -> void:
	if combat_ref != null and _ai_mode_saved >= 0:
		combat_ref.set("ai_mode", _ai_mode_saved)
	_ai_mode_saved = -1

# The link is gone (silence, or the peer rejoining): out of the match, fresh match on the next link.
func _drop_link() -> void:
	is_p2p_connected = false
	host_pending = false
	link_losses += 1
	_set_pvp_rules(false)
	match_state.reset_match()

# What the peer's clock shows now, late by the way here; -1 before the peer has said anything.
func peer_clock_now() -> int:
	return -1 if _peer_clock < 0 else (_peer_clock + Time.get_ticks_msec() - _peer_clock_at) % CLOCK_WRAP_MS

func _clocks() -> String:
	return "%d:%d" % [Time.get_ticks_msec() % CLOCK_WRAP_MS, peer_clock_now()]

func _read_clocks(peer_clock: String, mine: String) -> void:
	if not peer_clock.is_valid_int() or not mine.is_valid_int() or int(peer_clock) < 0 or int(peer_clock) >= CLOCK_WRAP_MS:
		return
	var now: int = Time.get_ticks_msec()
	_peer_clock = int(peer_clock)
	_peer_clock_at = now
	var round_trip: int = posmod(now % CLOCK_WRAP_MS - int(mine), CLOCK_WRAP_MS)
	if int(mine) >= 0 and round_trip < 10000: # more than that is no ping but a clock that started again
		ping_last_ms = round_trip
		ping_ms = float(round_trip) if ping_ms < 0.0 else lerpf(ping_ms, float(round_trip), 0.1)

# Watchdog: nothing from the linked peer for P2P_LINK_TIMEOUT_S. The host keeps its room open; the client retries the
# handshake with the same host (marked as a rejoin) for P2P_HANDSHAKE_TIMEOUT_S, then gives up with the join-timeout text.
func _on_link_lost() -> void:
	var lost_ip: String = peer_ip
	_drop_link()
	if is_p2p_host:
		peer_ip = ""
		p2p_status = "CHALLENGER LOST (nothing for %.0f s). Still hosting room '%s'." % [link_timeout(), active_room_code]
		return
	peer_ip = lost_ip
	is_joining = true
	rejoining = true
	join_retry_timer = 0.0
	join_timeout_timer = handshake_timeout()
	p2p_status = "LINK LOST, REJOINING ROOM '%s'..." % pending_join_code
	_send_join_packet()

func _on_link_established(remote_ip: String, r_code: String) -> void:
	peer_ip = remote_ip
	active_room_code = r_code
	is_joining = false
	rejoining = false
	host_pending = false
	peer_silence = 0.0
	ping_ms = -1.0
	ping_last_ms = -1
	_peer_clock = -1
	links_made += 1
	is_p2p_connected = true
	blows.reset()
	blow_results.clear()
	peer_armed = false
	player_ref.call("put_weapon_away")
	_set_pvp_rules(true)
	_go_to_match_region()
	if studio_ref != null and studio_ref.get("menu") != null:
		studio_ref.get("menu").call("on_pvp_linked")
	_sync_room_arena_btn()
	match_state.active = true
	match_state.room_code = active_room_code
	match_state.reset_round()
	# Every link starts a fresh match: before this a relink kept the HP of the round that dropped,
	# and a first link kept whatever HP the solo fight had left.
	_refill_fighters()
	_enforce_net_puppet()
	p2p_status = "CONNECTED TO ROOM '%s'! LIVE PVP ACTIVE (30Hz SYNC)" % active_room_code
	if lobby_paused_tree:
		lobby_paused_tree = false
		if studio_ref != null and studio_ref.has_method("_set_paused"):
			studio_ref.call("_set_paused", false)
		else:
			get_tree().paused = false
	if player_ref:
		if not bool(player_ref.get("is_locked_on")):
			player_ref.call("toggle_lock_on")
		if player_ref.get("dash_vfx"):
			player_ref.get("dash_vfx").call("play_sfx", "clash")
	if combat_ref:
		combat_ref.set("last_combat_action", "PVP ROOM '%s' LINKED!" % active_room_code)
	# Auto-close modal after 0.6s so both players can fight immediately
	get_tree().create_timer(0.6).timeout.connect(func():
		if is_p2p_connected and pvp_modal:
			pvp_modal.visible = false
	)

# The other phone owns its own health, so its KO is never seen by hit_feel() here: the winner feels and hears it from the packet.
func _peer_ko() -> void:
	if match_state.record_ko(true) and player_ref != null:
		player_ref.call("vibrate", "ko")
		if player_ref.get("dash_vfx") != null:
			player_ref.get("dash_vfx").call("play_sfx", "ko")

# --- V7 Task 2: round / rematch handshake -----------------------------------
# Local tap. The flag rides the next throttled sync packet; the round only
# restarts once both sides ask for it.
func request_rematch() -> bool:
	if not match_state.active or match_state.round_state == "ACTIVE":
		return false
	match_state.local_rematch_ready = true
	if match_state.round_state == "KO":
		match_state.round_state = "REMATCH_READY"
	_try_start_next_round()
	return true

# Solo / offline test helper: stand in for a cooperative peer.
func begin_next_round() -> bool:
	if not match_state.active:
		return false
	match_state.local_rematch_ready = true
	match_state.remote_rematch_ready = true
	return _start_next_round()

func _try_start_next_round() -> void:
	if match_state.round_state == "ACTIVE":
		return
	if match_state.local_rematch_ready and match_state.remote_rematch_ready:
		_start_next_round()

# Both sides agreed: fresh HP, fresh duel, fresh 7.5 m separation.
func _start_next_round() -> bool:
	if not match_state.active:
		return false
	match_state.reset_round()
	match_state.round_no += 1
	_refill_fighters()
	if player_ref:
		var td = combat_ref.call("primary_rival") if combat_ref else null
		if td is Node3D and is_instance_valid(td):
			var fwd: Vector3 = -player_ref.global_transform.basis.z
			var vis: Node3D = player_ref.get("visual_root") as Node3D
			if vis:
				fwd = -vis.global_transform.basis.z
			var rival: Node3D = td
			rival.global_position = player_ref.keep_inside_arena(player_ref.global_position + Vector3(fwd.x, 0.0, fwd.z).normalized() * 7.5)
			rival.global_position.y = 1.0
		if player_ref.get("dash_vfx"):
			player_ref.get("dash_vfx").call("play_sfx", "clash")
	return true

# A new round or a new link (first link or a relink after a drop): fresh duel state, full HP, no hitstun.
# Each side refills its own fighter; the peer sees it in the next SYNC.
func _refill_fighters() -> void:
	if combat_ref and combat_ref.has_method("reset_duel"):
		combat_ref.call("reset_duel")
	if player_ref:
		player_ref.call("refresh_stats") # a fighter changed between rounds brings his own health
		player_ref.set("hp", float(player_ref.get("max_hp")))
		player_ref.set("hitstun_timer", 0.0)
		if player_ref.get("is_defeated") != null:
			player_ref.set("is_defeated", false)

# Join decision, extracted so the password lock can be unit-tested without a socket.
# "IGNORE" = not our room, "DENY" = wrong password, "ACCEPT" = link.
func _join_verdict(req_code: String, req_pass: String) -> String:
	if req_code.to_upper() != active_room_code.to_upper():
		return "IGNORE"
	if not active_room_pass.is_empty() and req_pass != active_room_pass:
		return "DENY"
	return "ACCEPT"

# to_float() on garbage yields 0.0, but nan/inf can survive; reject them explicitly.
func _safe_float(txt: String) -> float:
	var v: float = txt.to_float()
	if is_nan(v) or is_inf(v):
		return 0.0
	return v

# One packet, fully guarded. Malformed, truncated, wrong-room and wrong-password
# datagrams can only fail to do something - they can never throw mid-match.
func _handle_udp_packet(m: String, sender_ip: String, sender_port: int = P2P_PORT) -> void:
	if net() == null:
		return
	if m.is_empty() or m.length() > P2P_MAX_PACKET_CHARS:
		return

	if m.begins_with("P2PROOM:"):
		var sp: PackedStringArray = m.split(":")
		if sp.size() < 4:
			return
		var r_code: String = sp[1].strip_edges()
		if r_code.is_empty() or r_code.length() > P2P_MAX_ROOM_CODE:
			return
		var is_lck: bool = (sp[2] == "1")
		var r_ip: String = sender_ip if not sender_ip.is_empty() else sp[3]
		if r_ip == local_ip or r_ip == "127.0.0.1":
			return
		if is_p2p_host and r_code == active_room_code:
			return
		# A spoofer must not be able to grow this dict without bound.
		if not discovered_rooms.has(r_code) and discovered_rooms.size() >= P2P_MAX_DISCOVERED_ROOMS:
			return
		discovered_rooms[r_code] = {"ip": r_ip, "locked": is_lck}
		if is_joining and r_code.to_upper() == pending_join_code.to_upper():
			peer_ip = r_ip
			_send_join_packet()
		elif not is_p2p_host and not is_p2p_connected and not is_joining:
			if room_code_edit and (room_code_edit.text == default_room_code or room_code_edit.text.is_empty()):
				room_code_edit.text = r_code
			var l_txt: String = " [PASSWORD LOCKED]" if is_lck else " [OPEN]"
			p2p_status = "FOUND ROOM '%s'%s! Tap [ JOIN ]" % [r_code, l_txt]

	elif m.begins_with("P2PJOIN:") and is_p2p_host:
		var sp_j: PackedStringArray = m.split(":")
		if sp_j.size() < 3:
			return
		var req_code: String = sp_j[1].strip_edges()
		var req_pass: String = sp_j[2]
		if req_code.length() > P2P_MAX_ROOM_CODE or req_pass.length() > 64:
			return
		# One challenger at a time: while a handshake is open or a match is live, other addresses are ignored.
		if (host_pending or is_p2p_connected) and sender_ip != peer_ip:
			return
		var rejoin: bool = sp_j.size() > 3 and sp_j[3] == "R"
		var attempt: String = ":" + sp_j[6].left(6) if sp_j.size() > 6 else ""
		match _join_verdict(req_code, req_pass):
			"ACCEPT":
				if sp_j.size() < 6 or sp_j[5] != stats_sum:
					p2p_status = "A challenger was turned away. " + UPDATE_TEXT
					net().set_dest_address(_dest_for(sender_ip), sender_port)
					net().put_packet(("P2PDENY:" + active_room_code + ":" + UPDATE_TEXT.replace(":", ",") + attempt).to_utf8_buffer())
					return
				peer_port = sender_port
				_seat_peer(_read_slot(sp_j, 4))
				_send_accept(sender_ip, sender_port)
				if is_p2p_connected and rejoin:
					# The linked peer lost the link and joins again: both sides start a fresh handshake and a fresh match.
					# (A late JOIN without the mark is a stale retry from the first handshake: it only gets the ACCEPT again.)
					_drop_link()
				if not is_p2p_connected and not host_pending:
					host_pending = true
					peer_ip = sender_ip
					handshake_timer = handshake_timeout()
					accept_retry_timer = 0.0
					p2p_status = "CHALLENGER AT %s IS JOINING ROOM '%s'..." % [sender_ip, active_room_code]
			"DENY":
				net().set_dest_address(_dest_for(sender_ip), sender_port)
				net().put_packet(("P2PDENY:" + active_room_code + ":ACCESS DENIED — WRONG PASSWORD!" + attempt).to_utf8_buffer())

	elif m.begins_with("P2PACCEPT:") and (is_joining or not is_p2p_connected) and not is_p2p_host:
		var sp_a: PackedStringArray = m.split(":")
		if sp_a.size() < 2:
			return
		var acc_code: String = sp_a[1]
		if acc_code.to_upper() == pending_join_code.to_upper():
			if drop_accepts > 0:
				drop_accepts -= 1
				accepts_dropped += 1
				return
			if sp_a.size() < 5 or sp_a[4] != stats_sum:
				is_joining = false
				_relay_done = relay != null
				p2p_status = UPDATE_TEXT
				pvp_net_error = UPDATE_TEXT
				return
			peer_port = sender_port
			_seat_peer(_read_slot(sp_a, 2))
			host_region = _read_region(sp_a, 3)
			_on_link_established(sender_ip, acc_code)

	elif m.begins_with("P2PDENY:") and is_joining and not is_p2p_host:
		var sp_d: PackedStringArray = m.split(":")
		if sp_d.size() < 3 or sp_d[1].to_upper() != pending_join_code.to_upper():
			return
		if sp_d.size() > 3 and int(sp_d[3]) != _join_no:
			return # the answer to an earlier try, still on its way when this one began
		is_joining = false
		_relay_done = relay != null
		is_p2p_connected = false
		p2p_status = sp_d[2].left(240)
		pvp_net_error = p2p_status

	elif m.begins_with("P2PSYNC:") and (is_p2p_connected or host_pending) and sender_ip == peer_ip and sender_port == peer_port:
		var sp_s: PackedStringArray = m.split(":")
		if sp_s.size() < 7 or not combat_ref:
			return
		if host_pending:
			# The client's first SYNC answers our ACCEPT: now packets flow both ways, so the link is real.
			_on_link_established(peer_ip, active_room_code)
		if drop_syncs > 0:
			drop_syncs -= 1
			return
		peer_silence = 0.0
		sync_packets_in += 1
		if sp_s.size() > 16:
			_read_clocks(sp_s[15], sp_s[16])
		# Clamped: a hostile or garbled packet must not teleport the rival to infinity.
		var rx: float = clampf(_safe_float(sp_s[1]), -P2P_MAX_SYNC_COORD, P2P_MAX_SYNC_COORD)
		var ry: float = clampf(_safe_float(sp_s[2]), -P2P_MAX_SYNC_COORD, P2P_MAX_SYNC_COORD)
		var rz: float = clampf(_safe_float(sp_s[3]), -P2P_MAX_SYNC_COORD, P2P_MAX_SYNC_COORD)
		var ryaw: float = _safe_float(sp_s[4])
		var rhp: float = clampf(_safe_float(sp_s[5]), 0.0, 99999.0)
		# V7 Task 2 trailing fields are optional: an older peer stops at index 6
		# and every extra field is range-clamped before it is trusted.
		var r_ratio: float = 1.0
		var r_ko: bool = false
		var r_rematch: bool = false
		if sp_s.size() > 7:
			r_ratio = clampf(_safe_float(sp_s[7]), 0.0, 1.0)
		if sp_s.size() > 8:
			r_ko = _safe_float(sp_s[8]) >= 0.5
		if sp_s.size() > 9:
			r_rematch = _safe_float(sp_s[9]) >= 0.5
		var r_round: int = match_state.round_no
		if sp_s.size() > 10:
			r_round = clampi(int(_safe_float(sp_s[10])), 0, 1000000)
		if sp_s.size() > 11:
			_seat_peer(_read_slot(sp_s, 11))
		# The host's arena again: a joiner that missed it (or stands elsewhere) follows.
		if not is_p2p_host and _read_region(sp_s, 12) != -1:
			host_region = _read_region(sp_s, 12)
			_go_to_match_region()
		var behind: bool = r_round < match_state.round_no
		var ahead: bool = r_round > match_state.round_no
		match_state.peer_round_seen = r_round
		if ahead:
			# The peer already started the next round, so it had asked for it.
			r_rematch = true
		var ts: Dictionary = combat_ref.get("target_stats")
		if ts.is_empty():
			return
		var td: Node3D = ts.keys()[0] as Node3D
		if not is_instance_valid(td):
			return
		var td_max_hp: float = maxf(1.0, float(ts[td].get("max_hp", 1500.0)))
		td.global_position = td.global_position.lerp(Vector3(rx, ry, rz), 0.65)
		td.rotation.y = ryaw
		# The ratio is authoritative when present; raw HP is the legacy fallback.
		ts[td]["hp"] = r_ratio * td_max_hp if sp_s.size() > 7 else clampf(rhp, 0.0, td_max_hp)
		ts[td]["boss_name"] = peer_name()
		match_state.remote_name = str(ts[td]["boss_name"])
		if sp_s.size() > 7 and not behind and not ahead:
			match_state.remote_hp_ratio = r_ratio
			if r_ratio <= 0.0:
				_peer_ko()
			elif r_ko:
				match_state.record_ko(false)
		if sp_s.size() > 7 and not behind:
			if r_rematch != match_state.remote_rematch_ready:
				match_state.remote_rematch_ready = r_rematch
				if r_rematch:
					_try_start_next_round()
		if player_ref == null:
			return
		if sp_s.size() > 14:
			combat_ref.call("show_net_windup", td, sp_s[14])
		if sp_s.size() > 13:
			for _again in range(2 if double_syncs else 1):
				_take_blows(sp_s[13], td, Vector3(rx, ry, rz), ryaw, not behind and not ahead)

func _process(delta: float) -> void:
	if pvp_status_lbl and pvp_modal.visible:
		pvp_status_lbl.text = p2p_status
		var rematch: Node = pvp_modal.get_child(0).get_node_or_null("PvpRematchButton")
		if rematch != null:
			(rematch as Control).visible = match_state.active and match_state.round_state != "ACTIVE"
	if dome_timer > 0.0:
		dome_timer -= delta
		# F1.5: capped so the awakening burst never swallows the screen.
		var dome_cap: float = _fx_tune("fx_dome_max_scale", 2.0)
		dome_outer.scale = (dome_outer.scale + Vector3.ONE * (delta * 8.0)).minf(dome_cap)
		dome_inner.scale = (dome_inner.scale + Vector3.ONE * (delta * 6.0)).minf(dome_cap * 0.85)
		shock_ring.scale = Vector3(minf(shock_ring.scale.x + delta * 10.0, 3.0), shock_ring.scale.y, minf(shock_ring.scale.z + delta * 10.0, 3.0))
		if player_ref != null: # it goes along with him, it does not stay behind empty
			var feet: Vector3 = player_ref.global_position - Vector3(0.0, FEET_M, 0.0)
			dome_outer.global_position = feet
			dome_inner.global_position = feet
		for shell: MeshInstance3D in [dome_outer, dome_inner]:
			(shell.material_override as ShaderMaterial).set_shader_parameter("left", clampf(dome_timer / DOME_S, 0.0, 1.0))
		if dome_timer <= 0.0:
			dome_outer.visible = false; dome_inner.visible = false; shock_ring.visible = false

	if is_flame_awakened:
		var t_sec: float = Time.get_ticks_msec() * 0.004
		for i in range(flame_embers.size()):
			var ang: float = t_sec * 2.2 + float(i) * (TAU / 8.0)
			var y_c: float = fmod(t_sec * 1.8 + float(i) * 0.35, 2.2) - FEET_M
			var rad: float = 0.55 + sin(t_sec + float(i)) * 0.2
			flame_embers[i].position = Vector3(cos(ang) * rad, y_c, sin(ang) * rad)

	if net() != null:
		# Network clocks run on real time. `delta` is scaled by KO slow-mo and hitstop: a side in slow-mo sent SYNC a few
		# times a second and the other side's watchdog dropped the link mid-rematch (gate [21], 2026-12-22).
		var now_us: int = Time.get_ticks_usec()
		var net_dt: float = 0.0 if _net_clock_us == 0 else clampf(float(now_us - _net_clock_us) / 1000000.0, 0.0, 0.5)
		_net_clock_us = now_us
		if relay != null:
			_tick_relay(net_dt)
			if net() == null:
				return
		# 1. Host broadcasts room availability
		beacon_timer += net_dt
		if relay == null and is_p2p_host and not is_p2p_connected and beacon_timer >= 0.40:
			beacon_timer = 0.0
			var lock_flag: String = "1" if not active_room_pass.is_empty() else "0"
			var payload: String = "P2PROOM:%s:%s:%s" % [active_room_code, lock_flag, local_ip]
			net().set_dest_address("255.255.255.255", P2P_PORT)
			net().put_packet(payload.to_utf8_buffer())

		# 2. Client retries join handshake every 0.25s while connecting
		if is_joining and not is_p2p_connected:
			join_retry_timer += net_dt
			join_timeout_timer -= net_dt
			if join_retry_timer >= P2P_HANDSHAKE_RETRY_S:
				join_retry_timer = 0.0
				_send_join_packet()
			if join_timeout_timer <= 0.0:
				is_joining = false
				rejoining = false
				var why: String = _join_timeout_text()
				if relay != null:
					disconnect_p2p() # gives the seat back
				p2p_status = why

		# 2b. Host: ACCEPT is resent while the joiner has not answered; a half-open handshake gives up, the room stays open.
		if host_pending:
			handshake_timer -= net_dt
			accept_retry_timer += net_dt
			if handshake_timer <= 0.0:
				host_pending = false
				handshakes_timed_out += 1
				p2p_status = "CHALLENGER AT %s NEVER ANSWERED (%.0f s). Still hosting room '%s'." % [peer_ip, handshake_timeout(), active_room_code]
				peer_ip = ""
			elif accept_retry_timer >= P2P_HANDSHAKE_RETRY_S:
				accept_retry_timer = 0.0
				_send_accept(peer_ip, peer_port)

		# 3. Poll incoming UDP packets on Port 7778. Bounded per frame: a flood or a
		# burst of retransmits must never stall the frame; leftovers drain next tick.
		var budget: int = P2P_MAX_PACKETS_PER_FRAME
		while budget > 0 and net().get_available_packet_count() > 0:
			budget -= 1
			var raw_pkt: PackedByteArray = net().get_packet()
			var sender_ip: String = net().get_packet_ip()
			_handle_udp_packet(raw_pkt.get_string_from_utf8(), sender_ip, net().get_packet_port())

		# 3b. Link watchdog (both sides): a linked peer that sends nothing for P2P_LINK_TIMEOUT_S is gone.
		if is_p2p_connected:
			peer_silence += net_dt
			if peer_silence >= link_timeout():
				_on_link_lost()
		# 3c. The stand-in runs no AI while a match or its handshake is live; the solo AI comes back after.
		if is_p2p_connected or host_pending or (is_joining and rejoining):
			_enforce_net_puppet()
		elif _ai_mode_saved >= 0:
			_restore_ai()

		# 4. Send throttled 30Hz Direct UDP State + Attack Sync to Connected Challenger
		# The accumulator keeps its remainder: resetting it to 0 sent on every THIRD frame at 60 fps (2 x 16.666 ms is a hair
		# under 33.333 ms), so the "30 Hz" sync ran at 20 Hz (measured 20-23 packets/s, 2026-12-22).
		p2p_send_accum += net_dt
		if is_p2p_connected and not mute_sync and not peer_ip.is_empty() and player_ref and p2p_send_accum >= (1.0 / send_hz()) - 0.0005:
			p2p_send_accum = minf(p2p_send_accum - 1.0 / send_hz(), 1.0 / send_hz())
			var vis: Node3D = player_ref.get("visual_root") as Node3D
			var yaw: float = vis.rotation.y if vis else 0.0
			var pos: Vector3 = player_ref.global_position
			# V7 Task 2: own HP ratio, KO signal and rematch flag ride the packet.
			var l_ratio: float = clampf(float(player_ref.get("hp")) / maxf(1.0, float(player_ref.get("max_hp"))), 0.0, 1.0)
			match_state.local_hp_ratio = l_ratio
			var ko_sig: int = 1 if match_state.round_state in ["KO", "REMATCH_READY"] else 0
			# Keep the rematch flag up until the peer has caught up with the round we started.
			var rm_sig: int = 1 if (match_state.local_rematch_ready or match_state.peer_round_seen < match_state.round_no) else 0
			var sync_str: String = "P2PSYNC:%.2f:%.2f:%.2f:%.2f:%.0f:%d:%.3f:%d:%d:%d:%d:%d:%s:%s:%s" % [pos.x, pos.y, pos.z, yaw, float(player_ref.get("hp")), 0, l_ratio, ko_sig, rm_sig, match_state.round_no, local_slot(), room_region if is_p2p_host else -1, blows.text(), str(combat_ref.call("net_windup")), _clocks()]
			net().set_dest_address(_dest_for(peer_ip), peer_port)
			net().put_packet(sync_str.to_utf8_buffer())
			sync_packets_out += 1

	# --- V7 Task 2: one-shot round KO ---------------------------------------
	# Both fighters' HP are authoritative and record_ko() only fires from
	# ACTIVE, so a burst of repeated packets cannot double-count a round.
	if match_state.active:
		if player_ref:
			match_state.local_hp_ratio = clampf(float(player_ref.get("hp")) / maxf(1.0, float(player_ref.get("max_hp"))), 0.0, 1.0)
		if match_state.round_state == "ACTIVE":
			if match_state.local_hp_ratio <= 0.0:
				match_state.record_ko(false)
			elif match_state.remote_hp_ratio <= 0.0:
				_peer_ko()

	if p5_pause_active and player_ref:
		p5_anim_t += delta
		var pr: Array = POSE_PRESETS[p5_pose_idx]
		var vis: Node3D = player_ref.get("visual_root") as Node3D
		var cp: Node3D = player_ref.get("camera_pivot") as Node3D
		var sa: SpringArm3D = player_ref.get("spring_arm") as SpringArm3D
		var cm: Camera3D = player_ref.get("camera") as Camera3D
		if cp and sa and cm:
			var base_yaw: float = vis.rotation.y if vis else 0.0
			var orbit_yaw: float = base_yaw + deg_to_rad(float(pr[4]) + sin(p5_anim_t * 2.0) * 2.0)
			var k: float = clampf(P5_CAM_RATE * delta, 0.0, 1.0)
			cp.position = cp.position.lerp(Vector3(0.0, float(pr[2]) * float(player_ref.get("char_height")), 0.0), k)
			sa.position = sa.position.lerp(Vector3(float(pr[1]), 0.0, 0.0), k)
			sa.spring_length = lerpf(sa.spring_length, float(pr[0]), k)
			cp.rotation.y = p5_yaw_step(cp.rotation.y, orbit_yaw, k)
			cp.rotation_degrees.x = lerpf(cp.rotation_degrees.x, float(pr[3]), k)
			cm.rotation_degrees.z = lerpf(cm.rotation_degrees.z, float(pr[5]), k)
			cm.fov = lerpf(cm.fov, 60.0, k)

# --- Dark Seinen Style Rank grader ------------------------------------------
# Pure function: identical metrics always yield an identical rank, so the
# result screen, the HUD and any P2P packet can all re-derive it locally.
# No typed player-class hint here on purpose: this module is attached at
# runtime and a hard type would close a cyclic script dependency.
static func compute_style_grade(metrics: Dictionary) -> Dictionary:
	var feint_breaks: int = int(metrics.get("feint_breaks", 0))
	var perfect_parries: int = int(metrics.get("perfect_parries", 0))
	var air_slams: int = int(metrics.get("air_slams", 0))
	var void_finishers: int = int(metrics.get("void_finishers", 0))
	var flow_chains: int = int(metrics.get("flow_chains", 0))
	var max_combo: int = int(metrics.get("max_combo", 0))
	var hits_taken: int = int(metrics.get("hits_taken", 0))
	var score: int = maxi(0, feint_breaks * 110 + perfect_parries * 120 + air_slams * 100 + void_finishers * 75 + flow_chains * 60 + max_combo * 18 - hits_taken * 90)
	var rank: String = "ASH"
	var col: Color = Color(0.55, 0.55, 0.58)
	if score >= 900:
		rank = "ECLIPSE"
		col = Color(1.0, 0.84, 0.28)
	elif score >= 600:
		rank = "ABYSS"
		col = Color(0.85, 0.14, 0.24)
	elif score >= 350:
		rank = "CRIMSON"
		col = Color(0.95, 0.26, 0.22)
	elif score >= 150:
		rank = "IRON"
		col = Color(0.78, 0.80, 0.84)
	return {"rank": rank, "score": score, "color": col}
