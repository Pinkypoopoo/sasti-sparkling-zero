extends Node

# Cross-device LAN PvP check (laptop <-> phone). Nothing happens unless this launch carries the words
#   ssz_pvp role=host|join ip=192.168.0.225 port=7778 code=TEST1 pass=pw seconds=60 ai=live|bag [via=broadcast] [lport=7779]
# either after "--" on a desktop command line, or in user://remote_pvp.args (pushed with adb run-as; read once, then deleted).
# The host opens a custom room, the joiner joins by IP. Once linked both fighters stand on their marks 3 m apart and swing on a
# fixed beat; every second a line is printed (SSZ_PVP ...) and appended to user://remote_pvp.log, and a summary lands in
# user://remote_pvp.json. Hits are counted from both sides so a double-counted hit shows up as hits taken > swings thrown by the
# peer. Damage that did not come from the peer's swings (rival AI strikes) is counted separately. Screenshots go to user://.
# This is test tooling: it only drives the existing module (flame_p5_pvp.gd) and never changes netcode behaviour.

const ARGS_PATH: String = "user://remote_pvp.args"
const LOG_PATH: String = "user://remote_pvp.log"
const RESULT_PATH: String = "user://remote_pvp.json"
const BOOT_S: float = 6.0
const LINK_TIMEOUT_S: float = 30.0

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

func setup(p_studio: Control) -> void:
	studio = p_studio
	name = "AutoPvp"
	process_mode = Node.PROCESS_MODE_ALWAYS
	cfg = _read_cfg()

func _ready() -> void:
	set_process(not cfg.is_empty()) # a node with _process is switched on when it enters the tree; stay idle without launch words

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
	found["seconds"] = float(str(found.get("seconds", "60")))
	found["ai"] = str(found.get("ai", "live"))
	found["via"] = str(found.get("via", "direct")) # broadcast: for routers that isolate Wi-Fi clients
	found["lport"] = int(str(found.get("lport", "0"))) # two copies on one machine: the second binds its own port
	return found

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
			if t_boot >= BOOT_S:
				_start()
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
	phase = "done"
	set_process(false)
	if OS.get_name() != "Android":
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()
