extends Node

# Cross-device LAN PvP check (laptop <-> phone). Nothing happens unless this launch carries the words
#   ssz_pvp role=host|join ip=192.168.0.225 port=7778 code=TEST1 pass=pw seconds=60 ai=live|bag [via=broadcast] [lport=7779]
# either after "--" on a desktop command line, or in user://remote_pvp.args (pushed with adb run-as; read once, then deleted).
# The host opens a custom room, the joiner joins by IP. Once linked both fighters stand on their marks 3 m apart and swing on a
# fixed beat; every second a line is printed (SSZ_PVP ...) and appended to user://remote_pvp.log, and a summary lands in
# user://remote_pvp.json. Hits are counted from both sides so a double-counted hit shows up as hits taken > swings thrown by the
# peer. Damage that did not come from the peer's swings (rival AI strikes) is counted separately. Screenshots go to user://.
# This is test tooling: it only drives the existing module (flame_p5_pvp.gd) and never changes netcode behaviour.
#
# With relay=... it is a real match in an online room instead, to the KO and on into rematches:
#   ssz_pvp role=host|join relay=ws://127.0.0.1:8787 code=TWOBOTS play=bot|human [slot=3] [rounds=2] [hp=0.4] [seconds=300] [wait=1]
# play=bot fights by itself (pvp_bot.gd) and hears no touch, with wait=1 it stands still in every round until the other one moves or
# strikes (for a match against a person). play=human leaves the fighter to the player and only writes the log. Ten times
# a second a line SSZ_MATCH says where both fighters are here, their health, the round, ping and packet counts; tools/match_compare.py lays
# the lines of both sides over each other. The relay may only be an encrypted one or this device itself (relay_link.gd), which over a USB
# cable is the laptop: tools/bot_match.sh. Nothing of it reaches the save.

const ARGS_PATH: String = "user://remote_pvp.args"
const LOG_PATH: String = "user://remote_pvp.log"
const RESULT_PATH: String = "user://remote_pvp.json"
const BOOT_S: float = 6.0
const LINK_TIMEOUT_S: float = 30.0
const PvpBot := preload("res://pvp_bot.gd")
const AtkTrace := preload("res://atk_trace.gd")
# All in real time: a KO slows the game down, not the network.
const ROOM_TIMEOUT_MS: int = 180000  # both phones start in their own time
const ROOM_RETRY_MS: int = 4000      # the relay lets one address knock 20 times a minute
const LOG_EVERY_MS: int = 100
const FLUSH_EVERY_MS: int = 1000
const REMATCH_AFTER_MS: int = 4000
const LAST_WORDS_MS: int = 1500      # after the last KO, so that both logs hold the end
const GONE_FOR_GOOD_MS: int = 20000
const BOT_WAIT_S: float = 3.0        # a person gets this long to pick up the phone, in every round

var studio: Control = null
var cfg: Dictionary = {}
var phase: String = "boot"
var t_boot: float = 0.0
var t_start_ms: int = 0
var t_link_ms: int = -1
var link_s: float = -1.0
var t_run: float = 0.0
var next_tick: float = 1.0
var next_swing: float = 0.0
var swings: int = 0
var last_hits: int = 0
var last_pulses: int = 0
var last_in: int = 0
var last_out: int = 0
var pvp_dmg_total: float = 0.0
var extra_dmg_total: float = 0.0
var max_err: float = 0.0
var err_sum: float = 0.0
var err_n: int = 0
var gap_seen_in: int = 0     # longest silence from the peer: the count at the last packet, when it came, the worst gap
var gap_since_ms: int = 0
var max_gap_ms: int = 0
var max_hp_before: float = 1000.0
var ai_mode_before: int = 0
var min_in_rate: float = 999.0
var shots: int = 0
var lines: PackedStringArray = PackedStringArray()
var pin_at: Vector3 = Vector3.ZERO
var peer_mark: Vector3 = Vector3.ZERO
# The match in an online room.
var bot: PvpBot = null
var bot_wait: float = BOT_WAIT_S
var foe_stood := Vector3.INF           # wait=1: the bot fights once the person has left this place or struck
var foe_ready: bool = false
var trap: ErrorTrap = null
var rounds: Array[Dictionary] = []     # one per KO
var round_state: String = ""
var ko_at_ms: int = 0
var asked_at_ms: int = 0
var logged_at_ms: int = 0
var flushed_at_ms: int = 0
var unwritten: PackedStringArray = PackedStringArray()
var pings: PackedInt32Array = PackedInt32Array()
var frames_low: int = 9999
var line_cuts: int = 0
var links_lost: int = 0                # up to the last KO: the goodbye after it is no fault
var gone_since_ms: int = 0
var online_before: bool = false
var relay_before: String = ""

func setup(p_studio: Control) -> void:
	studio = p_studio
	name = "AutoPvp"
	process_mode = Node.PROCESS_MODE_ALWAYS
	cfg = _read_cfg()

func _ready() -> void:
	set_process(not cfg.is_empty()) # a node with _process is switched on when it enters the tree; stay idle without launch words
	set_physics_process(not cfg.is_empty())
	set_process_input(not cfg.is_empty())

# "ssz_pvp role=host ip=1.2.3.4" -> {role: "host", ip: "1.2.3.4"}; {} without the "ssz_pvp" word.
static func parse_words(raw_args: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	var seen: bool = false
	for raw in raw_args:
		for word in raw.strip_edges().split(" ", false):
			var w: String = word.strip_edges()
			if w == "ssz_pvp":
				seen = true
			elif "=" in w:
				out[w.get_slice("=", 0)] = w.get_slice("=", 1)
	return out if seen else {}

func _read_cfg() -> Dictionary:
	var found: Dictionary = parse_words(OS.get_cmdline_user_args())
	if found.is_empty() and FileAccess.file_exists(ARGS_PATH):
		var f := FileAccess.open(ARGS_PATH, FileAccess.READ)
		if f != null:
			found = parse_words(PackedStringArray([f.get_as_text()]))
			f.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARGS_PATH))
	if found.is_empty():
		return {}
	found["role"] = str(found.get("role", "host"))
	found["ip"] = str(found.get("ip", ""))
	found["port"] = int(str(found.get("port", "7778")))
	found["code"] = str(found.get("code", "TEST1"))
	found["pass"] = str(found.get("pass", "pw"))
	found["seconds"] = float(str(found.get("seconds", "60" if str(found.get("relay", "")) == "" else "300")))
	found["ai"] = str(found.get("ai", "live"))
	found["via"] = str(found.get("via", "direct")) # broadcast: for routers that isolate Wi-Fi clients
	found["lport"] = int(str(found.get("lport", "0"))) # two copies on one machine: the second binds its own port
	found["relay"] = str(found.get("relay", ""))
	found["play"] = str(found.get("play", "bot"))
	found["slot"] = int(str(found.get("slot", "0")))
	found["rounds"] = maxi(1, int(str(found.get("rounds", "1"))))
	found["hp"] = clampf(float(str(found.get("hp", "1"))), 0.05, 1.0)
	found["wait"] = str(found.get("wait", "0")) == "1"
	return found

# Nothing else may start a fight of its own while a test match is asked for (auto_bench.gd).
func busy() -> bool:
	return not cfg.is_empty() and phase != "done"

func _emit(line: String) -> void:
	print(line)
	lines.append(line)
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE if FileAccess.file_exists(LOG_PATH) else FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line(line)
		f.close()

func _mod() -> Node:
	return studio.fp_mod

func _proxy() -> Node3D:
	var stats: Dictionary = studio.combat.get("target_stats")
	return stats.keys()[0] as Node3D if not stats.is_empty() else null

func _proxy_state() -> String:
	var stats: Dictionary = studio.combat.get("target_stats")
	if stats.is_empty():
		return "none"
	var st: Dictionary = stats.values()[0]
	return str(st.get("ai_state", "?"))

func _process(delta: float) -> void:
	var player: PlayerController = studio.player
	if player == null or _mod() == null:
		return
	match phase:
		"boot":
			t_boot += delta
			if t_boot >= BOOT_S and str(cfg["relay"]) == "":
				_start()
			elif t_boot >= BOOT_S and not studio.perf_hud.calib_pending and not studio.perf_hud.bench_running and not studio.arena_loading():
				_enter_room()
		"room":
			_in_room()
		"match":
			_in_match()
		"link":
			_hold(player)
			if _mod().is_p2p_connected:
				t_link_ms = Time.get_ticks_msec()
				link_s = float(t_link_ms - t_start_ms) / 1000.0
				_emit("SSZ_PVP linked role=%s in %.2f s" % [cfg["role"], link_s])
				phase = "run"
				t_run = 0.0
				next_tick = 1.0
				next_swing = 0.5 if cfg["role"] == "host" else 1.5
				last_hits = int(_mod().pvp_hits_taken)
				last_pulses = int(_mod().attack_pulses_in)
				last_in = int(_mod().sync_packets_in)
				last_out = int(_mod().sync_packets_out)
				player.hp = player.max_hp
			elif float(Time.get_ticks_msec() - t_start_ms) / 1000.0 > LINK_TIMEOUT_S:
				_emit("SSZ_PVP link_failed role=%s status=%s" % [cfg["role"], str(_mod().p2p_status)])
				_finish(false)
		"run":
			_hold(player)
			t_run += delta
			var now_ms: int = Time.get_ticks_msec()
			if gap_since_ms == 0 or int(_mod().sync_packets_in) != gap_seen_in:
				gap_seen_in = int(_mod().sync_packets_in)
				gap_since_ms = now_ms
			max_gap_ms = maxi(max_gap_ms, now_ms - gap_since_ms)
			if not _mod().is_p2p_connected:
				_emit("SSZ_PVP link_lost at %.1f s" % t_run)
				_finish(false)
				return
			if t_run >= next_swing:
				next_swing += 3.0
				swings += 1
				studio.combat._note_move(1) # the same trigger the gate uses: one first tap per beat
			if t_run >= next_tick:
				next_tick += 1.0
				_tick(player)
			if t_run >= float(cfg["seconds"]):
				_finish(true)

func _start() -> void:
	var player: PlayerController = studio.player
	var combat: Node = studio.combat
	ai_mode_before = int(combat.ai_mode)
	max_hp_before = player.max_hp
	if str(cfg["ai"]) == "bag":
		combat.ai_mode = combat.AIMode.STATIC_BAG
	player.max_hp = 1000.0
	player.hp = 1000.0
	# Hosts stand on z=0, joiners on z=3: 3 m apart, inside the 5.2 m strike range.
	pin_at = Vector3(0.0, 1.6, 0.0) if cfg["role"] == "host" else Vector3(0.0, 1.6, 3.0)
	peer_mark = Vector3(0.0, 1.6, 3.0) if cfg["role"] == "host" else Vector3(0.0, 1.6, 0.0)
	player.global_position = pin_at
	t_start_ms = Time.get_ticks_msec()
	_emit("SSZ_PVP start role=%s ip=%s port=%d code=%s ai=%s seconds=%.0f os=%s" % [cfg["role"], cfg["ip"], cfg["port"], cfg["code"], cfg["ai"], cfg["seconds"], OS.get_name()])
	_mod().send_via_broadcast = str(cfg["via"]) == "broadcast"
	# Laptop loopback check (lport=7779 ip=127.0.0.1): the second copy cannot share port 7778 with the first.
	if int(cfg["lport"]) > 0 and int(cfg["lport"]) != int(_mod().p2p_port):
		_mod().open_socket(int(cfg["lport"]))
	_mod().allow_loopback = str(cfg["ip"]) == "127.0.0.1"
	if cfg["role"] == "host":
		_mod().host_custom_room(cfg["code"], cfg["pass"])
	else:
		_mod().join_by_ip(cfg["ip"], cfg["port"], cfg["code"], cfg["pass"])
	phase = "link"

func _hold(player: PlayerController) -> void:
	player.global_position = pin_at
	player.velocity = Vector3.ZERO

func _tick(player: PlayerController) -> void:
	var m: Node = _mod()
	var hits: int = int(m.pvp_hits_taken)
	var pulses: int = int(m.attack_pulses_in)
	var p_in: int = int(m.sync_packets_in)
	var p_out: int = int(m.sync_packets_out)
	var hit_d: int = hits - last_hits
	var dmg: float = player.max_hp - player.hp
	var expect: float = float(hit_d) * _mod().FighterStats.damage(_mod().FighterStats.of(_mod().peer_slot), 1)
	var extra: float = maxf(0.0, dmg - expect)
	pvp_dmg_total += expect
	extra_dmg_total += extra
	var prox: Node3D = _proxy()
	var err: float = prox.global_position.distance_to(peer_mark) if prox != null else -1.0
	if err >= 0.0:
		max_err = maxf(max_err, err)
		err_sum += err
		err_n += 1
	var rhp: float = float(m.match_state.remote_hp_ratio)
	var rate_in: int = p_in - last_in
	min_in_rate = minf(min_in_rate, float(rate_in))
	_emit("SSZ_PVP t=%.0f in/s=%d out/s=%d hits_taken=%d (+%d) pulses_in=%d (+%d) swings=%d dmg=%.0f expected=%.0f extra=%.0f proxy_err=%.2f remote_hp=%.3f proxy_ai=%s" % [t_run, rate_in, p_out - last_out, hits, hit_d, pulses, pulses - last_pulses, swings, dmg, expect, extra, err, rhp, _proxy_state()])
	last_hits = hits
	last_pulses = pulses
	last_in = p_in
	last_out = p_out
	player.hp = player.max_hp
	player.hitstun_timer = 0.0
	if int(t_run) == 20 or int(t_run) == int(float(cfg["seconds"])) - 1:
		_shot()

func _shot() -> void:
	shots += 1
	var img: Image = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("user://pvp_%s_%d.png" % [cfg["role"], shots])

func _finish(ok: bool) -> void:
	var m: Node = _mod()
	var summary: Dictionary = {
		"role": cfg["role"], "ok": ok, "link_s": link_s, "seconds": t_run, "ai": cfg["ai"],
		"swings_thrown": swings, "hits_taken": int(m.pvp_hits_taken), "pulses_in": int(m.attack_pulses_in),
		"sync_in": int(m.sync_packets_in), "sync_out": int(m.sync_packets_out),
		"pvp_damage": pvp_dmg_total, "other_damage": extra_dmg_total,
		"proxy_err_max": max_err, "proxy_err_avg": err_sum / float(maxi(1, err_n)), "min_sync_in_per_s": min_in_rate, "max_gap_ms": max_gap_ms,
		"os": OS.get_name(),
	}
	_emit("SSZ_PVP_DONE " + JSON.stringify(summary))
	var f := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary))
		f.close()
	if t_link_ms >= 0:
		_shot()
	_mod().disconnect_p2p()
	_mod().send_via_broadcast = false
	_mod().allow_loopback = false
	studio.player.max_hp = max_hp_before
	studio.player.hp = max_hp_before
	studio.combat.set("ai_mode", ai_mode_before)
	_rest()

func _rest() -> void:
	phase = "done"
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	if OS.get_name() != "Android":
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()

# --- A real match in an online room (relay=...) ----------------------------------------------------------------------------

# What goes wrong in the game meanwhile: not every phone shows an app's own log over USB.
class ErrorTrap extends Logger:
	const KEEP: int = 8
	var count: int = 0
	var hits: Array[String] = []
	var _lock := Mutex.new() # the engine reports from any thread

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			return
		_lock.lock()
		count += 1
		if hits.size() < KEEP:
			hits.append("%s:%d %s() %s %s" % [file, line, function, code, rationale])
		_lock.unlock()

func _enter_room() -> void:
	var m: Node = _mod()
	var player: PlayerController = studio.player
	trap = ErrorTrap.new()
	OS.add_logger(trap)
	ai_mode_before = int(studio.combat.ai_mode)
	studio.combat.ai_mode = studio.combat.AIMode.STATIC_BAG # nobody is hit while the room is empty
	online_before = m.online
	relay_before = m.relay_url
	player.data_store.borrow({"pvp_online": online_before})
	if int(cfg["slot"]) > 0:
		player.data_store.borrow({"fighter_model": 1.0, "vrm_model": float(cfg["slot"])})
		_wear_own()
	m.relay_url = cfg["relay"]
	m.set_online(true)
	if cfg["play"] == "bot":
		bot = PvpBot.new()
		bot.setup(player, studio.combat, hash(cfg["role"]))
		foe_ready = not bool(cfg["wait"])
	if bool(cfg["wait"]) or cfg["play"] == "human": # a person plays: every press is followed to its hit
		AtkTrace.start()
	t_start_ms = Time.get_ticks_msec()
	_emit("SSZ_MATCH_START role=%s play=%s code=%s rounds=%d hp=%.2f os=%s model=%s" % [cfg["role"], cfg["play"], cfg["code"], cfg["rounds"], cfg["hp"], OS.get_name(), OS.get_model_name().replace(" ", "_")])
	phase = "room"
	_knock()

func _wear_own() -> void:
	var path: String = studio.player.requested_model_path
	studio.player.swap_custom_model(path if path != "" else "res://models/hero.glb")

func _knock() -> void:
	asked_at_ms = Time.get_ticks_msec()
	if cfg["role"] == "host":
		_mod().host_custom_room(cfg["code"], cfg["pass"])
	else:
		_mod().join_custom_room(cfg["code"], cfg["pass"])

func _in_room() -> void:
	var m: Node = _mod()
	var now: int = Time.get_ticks_msec()
	if m.is_p2p_connected:
		t_link_ms = now
		link_s = float(now - t_start_ms) / 1000.0
		gap_since_ms = now
		gap_seen_in = int(m.sync_packets_in)
		phase = "match"
		_emit("SSZ_MATCH_LINKED after %.2f s" % link_s)
	elif now - t_start_ms > ROOM_TIMEOUT_MS:
		_end_match(false, "nobody came: " + str(m.p2p_status))
	elif m.relay == null and now - asked_at_ms > ROOM_RETRY_MS: # turned away (the other phone is not there yet), or no relay
		_knock()

func _in_match() -> void:
	var m: Node = _mod()
	var now: int = Time.get_ticks_msec()
	t_run = float(now - t_link_ms) / 1000.0
	if m.relay != null:
		line_cuts = int(m.relay.reconnects)
	if not _all_rounds():
		links_lost = int(m.link_losses)
	max_gap_ms = maxi(max_gap_ms, now - gap_since_ms)
	if int(m.sync_packets_in) != gap_seen_in:
		gap_seen_in = int(m.sync_packets_in)
		gap_since_ms = now
		if int(m.ping_last_ms) >= 0:
			pings.append(int(m.ping_last_ms))
	if now - logged_at_ms >= LOG_EVERY_MS:
		logged_at_ms = now
		_log_match()
	if now - flushed_at_ms >= FLUSH_EVERY_MS:
		flushed_at_ms = now
		_flush()
		if t_run > 3.0:
			frames_low = mini(frames_low, int(Engine.get_frames_per_second()))
	if not m.is_p2p_connected: # the module comes back by itself, or says that the other one has left
		gone_since_ms = now if gone_since_ms == 0 else gone_since_ms
		if _all_rounds() or now - gone_since_ms > GONE_FOR_GOOD_MS:
			_end_match(_all_rounds(), "the other side is gone: " + str(m.p2p_status))
		return
	gone_since_ms = 0
	_follow_round(m, now)
	if phase == "match" and t_run > float(cfg["seconds"]):
		_end_match(false, "out of time")

func _all_rounds() -> bool:
	return rounds.size() >= int(cfg["rounds"])

func _follow_round(m: Node, now: int) -> void:
	var state: String = m.match_state.round_state
	if state != round_state:
		if state == "ACTIVE":
			studio.player.hp = studio.player.max_hp * float(cfg["hp"])
		elif round_state == "ACTIVE":
			ko_at_ms = now
			rounds.append({"round": int(m.match_state.round_no), "won": float(m.match_state.local_hp_ratio) > float(m.match_state.remote_hp_ratio), "clock": now, "t": t_run, "hp": float(m.match_state.local_hp_ratio), "his": float(m.match_state.remote_hp_ratio)})
			_note("SSZ_MATCH_KO " + JSON.stringify(rounds[-1]))
		round_state = state
	if state == "ACTIVE":
		return
	if _all_rounds():
		if now - ko_at_ms > LAST_WORDS_MS:
			_end_match(true, "")
	elif bot != null and state == "KO" and now - ko_at_ms > REMATCH_AFTER_MS:
		m.request_rematch() # a person taps REMATCH on the card

# Where everybody is on this screen. clock / peer = this side's clock and the other one's as known here, so two logs can be laid over each other.
func _log_match() -> void:
	var m: Node = _mod()
	var me: Vector3 = studio.player.global_position
	var other: Node3D = _proxy()
	var at: Vector3 = other.global_position if other != null else Vector3.ZERO
	var s: Dictionary = studio.combat.get("target_stats").get(other, {})
	_note("SSZ_MATCH t=%.2f clock=%d peer=%d me=%.2f,%.2f,%.2f rival=%.2f,%.2f,%.2f hp=%.3f his=%.3f round=%d state=%s ping=%d in=%d out=%d cuts=%d fps=%d" % [
		t_run, Time.get_ticks_msec(), m.peer_clock_now(), me.x, me.y, me.z, at.x, at.y, at.z,
		clampf(studio.player.hp / maxf(1.0, studio.player.max_hp), 0.0, 1.0), float(s.get("hp", 0.0)) / maxf(1.0, float(s.get("max_hp", 1.0))),
		m.match_state.round_no, m.match_state.round_state, m.ping_last_ms, m.sync_packets_in, m.sync_packets_out, line_cuts, Engine.get_frames_per_second()])

func _note(line: String) -> void:
	print(line)
	unwritten.append(line)

func _flush() -> void:
	for line in AtkTrace.take():
		_note(line)
	if unwritten.is_empty():
		return
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE if FileAccess.file_exists(LOG_PATH) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_string("\n".join(unwritten) + "\n")
	f.close()
	unwritten.clear()

func _physics_process(delta: float) -> void:
	if bot == null or phase != "match":
		return
	var td: Node3D = _proxy()
	if td == null or get_tree().paused or not _mod().is_p2p_connected or _mod().match_state.round_state != "ACTIVE":
		if bot_wait <= 0.0:
			bot.stop()
		bot_wait = BOT_WAIT_S
		foe_stood = Vector3.INF
		foe_ready = not bool(cfg["wait"])
		return
	bot_wait -= delta
	if bot_wait > 0.0:
		return
	var foe_swings: bool = bool(studio.combat.target_stats[td].get("net_swing", false))
	if not foe_ready: # he may still be picking the phone up
		if foe_stood == Vector3.INF:
			foe_stood = td.global_position
		foe_ready = foe_swings or td.global_position.distance_to(foe_stood) > 1.0
		return
	bot.step(delta, td.global_position, foe_swings)

# The bot's phone answers to nobody: a cracked screen that touches itself must not play along.
func _input(event: InputEvent) -> void:
	if AtkTrace.on and bot == null and event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		var touch := event as InputEventScreenTouch
		AtkTrace.touch += 1
		var off: float = touch.position.distance_to(studio.combat.right_dot_pos) / maxf(1.0, studio.combat.right_dot_collapsed_r)
		AtkTrace.say("touch", AtkTrace.touch, "finger=%d, %.1f pad radii from ATK%s" % [touch.index, off, "" if phase == "match" else ", no match yet"])
	if bot != null and busy() and (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse):
		get_viewport().set_input_as_handled()

func _end_match(ok: bool, why: String) -> void:
	var m: Node = _mod()
	var sorted: PackedInt32Array = pings.duplicate()
	sorted.sort()
	var ping_under := func(share: float) -> int: return sorted[int(share * float(sorted.size() - 1))]
	var summary: Dictionary = {
		"code": cfg["code"], "role": cfg["role"], "play": cfg["play"], "ok": ok, "why": why, "link_s": link_s, "seconds": t_run, "rounds": rounds,
		"ping_ms": {"typical": ping_under.call(0.5), "slow": ping_under.call(0.95), "worst": ping_under.call(1.0)} if not sorted.is_empty() else {},
		"packets_in": int(m.sync_packets_in), "packets_out": int(m.sync_packets_out), "longest_silence_ms": max_gap_ms,
		"line_cuts": line_cuts, "links_lost": links_lost,
		"errors": trap.count if trap != null else -1, "error_texts": trap.hits if trap != null else [],
		"hits_taken": int(m.pvp_hits_taken), "answers": m.blow_results, "bot": bot.did if bot != null else {}, "fps_low": frames_low,
		"os": OS.get_name(), "model": OS.get_model_name(), "fighter": m.local_slot(),
	}
	_note("SSZ_MATCH_DONE " + JSON.stringify(summary))
	_flush()
	var f := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(summary))
		f.close()
	if bot != null:
		bot.stop()
	m.disconnect_p2p()
	m.relay_url = relay_before
	m.set_online(online_before)
	studio.player.data_store.give_back()
	studio.combat.ai_mode = ai_mode_before
	if int(cfg["slot"]) > 0:
		_wear_own()
	AtkTrace.on = false
	if trap != null:
		OS.remove_logger(trap)
	if OS.get_name() == "Android":
		studio.menu.to_main() # as after any match
	_rest()
