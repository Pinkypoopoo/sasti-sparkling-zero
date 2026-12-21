extends SceneTree

# Gate [21]: LAN PvP between two processes over loopback (Block M).
# `tools/pvp_net_test.sh` starts one host and one client; each runs this script and checks
# its own side of a scripted round: link, 30 Hz position sync, a hit that lands, damage that
# both sides agree on, KO and round end, rematch with fresh HP.
# Env: PVP_ROLE=host|client, PVP_PORT=<my port>, PVP_PEER_PORT=<other port>.
# Run by hand: PVP_ROLE=host PVP_PORT=7778 godot --headless --path . --script res://pvp_net_test.gd

const START_HP: float = 200.0
const HIT: float = 65.0
const WAIT_S: float = 25.0

var role: String = "host"
var scene_node: Node = null
var failures: Array[String] = []
var studio: Control = null
var player: Node3D = null
var mod: Node = null
var combat: Node = null

func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok   %s: %s" % [role, label])
	else:
		print("  FAIL %s: %s" % [role, label])
		failures.append(label)

func _initialize() -> void:
	role = OS.get_environment("PVP_ROLE") if OS.get_environment("PVP_ROLE") != "" else "host"
	scene_node = (load("res://character_movement_test.tscn") as PackedScene).instantiate()
	root.add_child(scene_node)
	_main.call_deferred()

func _until(cond: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())

var pin_at: Vector3 = Vector3.INF

# Hold the fighter on its mark (a hit knocks it back; the test wants every hit in range).
func _wait(seconds: float) -> void:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if pin_at != Vector3.INF:
			player.global_position = pin_at
			player.velocity = Vector3.ZERO
		await process_frame

# Diagnostics for the host HP check: what the proxy fighter was doing when HP came out wrong.
func _proxy_ai_state() -> String:
	var ts: Variant = combat.get("target_stats") if combat != null else null
	if not (ts is Dictionary) or (ts as Dictionary).is_empty():
		return "none"
	var st: Dictionary = (ts as Dictionary).values()[0]
	return "%s/telegraph %s" % [str(st.get("ai_state", "?")), str(st.get("telegraph_kind", "?"))]

func _rival_proxy() -> Node3D:
	var stats: Dictionary = combat.get("target_stats")
	return stats.keys()[0] as Node3D if not stats.is_empty() else null

func _main() -> void:
	for _i in range(90):
		await process_frame
	studio = scene_node.get_node("DevStudio")
	player = scene_node.get_node("Player")
	mod = studio.fp_mod
	combat = studio.combat
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.reset_duel()
	player.hp = START_HP
	player.max_hp = 1000.0
	var my_port: int = int(OS.get_environment("PVP_PORT"))
	var peer_port: int = int(OS.get_environment("PVP_PEER_PORT"))
	mod.allow_loopback = true
	check(mod.open_socket(my_port) == OK, "UDP socket opens on port %d" % my_port)
	# Fighters stand 3 m apart on the same line, inside the 5.2 m strike range.
	pin_at = Vector3(0.0, 1.6, 0.0) if role == "host" else Vector3(0.0, 1.6, 3.0)
	player.global_position = pin_at
	player.velocity = Vector3.ZERO
	player.hp_regen = 0.0

	# --- 0. The lobby pauses a solo fight and gives it back --------------------------
	var tree: SceneTree = root.get_tree()
	mod.pvp_modal.visible = true
	await process_frame
	check(tree.paused and mod.lobby_paused_tree, "solo: opening the lobby pauses combat")
	mod.pvp_modal.visible = false
	await process_frame
	check(not tree.paused and not mod.lobby_paused_tree, "solo: closing the lobby resumes combat")

	# --- 1. Link: room code + password, over a bad password first --------------------
	if role == "host":
		mod.host_custom_room("TEST1", "pw")
		var linked: bool = await _until(func() -> bool: return mod.is_p2p_connected, WAIT_S)
		check(linked, "host: the client linked in")
	else:
		await _wait(1.0)
		mod.join_by_ip("127.0.0.1", peer_port, "TEST1", "wrong")
		var denied: bool = await _until(func() -> bool: return not mod.is_joining, 6.0)
		check(denied and not mod.is_p2p_connected and "WRONG PASSWORD" in mod.p2p_status, "client: a wrong password is refused with a clear text (%s)" % mod.p2p_status)
		mod.join_by_ip("127.0.0.1", peer_port, "TEST1", "pw")
		var linked_c: bool = await _until(func() -> bool: return mod.is_p2p_connected, WAIT_S)
		check(linked_c, "client: linked with the right password")
	check(mod.match_state.active and mod.match_state.round_state == "ACTIVE", "match state is ACTIVE on the link")
	mod.pvp_modal.visible = true
	await process_frame
	check(not tree.paused, "linked: opening the lobby never pauses a live match")
	mod.pvp_modal.visible = false

	# --- 2. Position sync both ways ---------------------------------------------------
	await _wait(1.5)
	check(mod.sync_packets_in > 20 and mod.sync_packets_out > 20, "30 Hz sync flows both ways (in %d, out %d)" % [mod.sync_packets_in, mod.sync_packets_out])
	var proxy: Node3D = _rival_proxy()
	var want: Vector3 = Vector3(0.0, 1.6, 3.0) if role == "host" else Vector3(0.0, 1.6, 0.0)
	check(proxy != null and proxy.global_position.distance_to(want) < 1.0, "the remote fighter shows up where the peer stands (%.2f m off)" % (proxy.global_position.distance_to(want) if proxy != null else -1.0))

	# --- 3. Hits and damage parity -----------------------------------------------------
	# The client swings; the host takes the hit. Both sides must show the same HP ratio.
	# The host paces itself on the hits it receives, not on its own clock: two free-running 0.9 s timers drifted
	# 20-40 ms apart under load, and the client's NEXT swing then landed before the host's check ("host HP is 5 (is 0)").
	# It waits for the hit, then 0.5 s more (the client swings every 1.2 s), so a hit that counts twice still fails here.
	var expected: float = START_HP
	var hits_before: int = mod.pvp_hits_taken
	for hit in range(3):
		if role == "client":
			player.swing_anim_timer = 0.3
		expected -= HIT
		if role == "host":
			var give_up: int = Time.get_ticks_msec() + 4000
			while mod.pvp_hits_taken < hits_before + hit + 1 and Time.get_ticks_msec() < give_up:
				await _wait(0.01)
			await _wait(0.5)
		else:
			await _wait(1.2)
		var ratio: float = expected / 1000.0
		if role == "host":
			check(mod.pvp_hits_taken == hits_before + hit + 1, "hit %d: one swing is one hit (hits taken %d)" % [hit + 1, mod.pvp_hits_taken - hits_before])
			check(is_equal_approx(player.hp, expected),"hit %d: host HP is %.0f (is %.0f; pulses in %d, hits taken %d, proxy AI state %s)" % [hit + 1, expected, player.hp, mod.attack_pulses_in, mod.pvp_hits_taken, _proxy_ai_state()])
		else:
			var seen: float = float(mod.match_state.remote_hp_ratio)
			check(absf(seen - ratio) < 0.002, "hit %d: client sees the host at %.3f (expected %.3f)" % [hit + 1, seen, ratio])
	# --- 4. KO and round end -----------------------------------------------------------
	if role == "client":
		player.swing_anim_timer = 0.3
	var ko_seen: bool = await _until(func() -> bool: return mod.match_state.round_state in ["KO", "REMATCH_READY"], 6.0)
	check(ko_seen, "round ends in KO")
	if role == "host":
		check(mod.match_state.remote_wins == 1 and mod.match_state.local_wins == 0, "host: lost the round (1 remote win)")
	else:
		check(mod.match_state.local_wins == 1 and mod.match_state.remote_wins == 0, "client: won the round (1 local win)")
	await _wait(0.6)
	check(mod.match_state.local_wins + mod.match_state.remote_wins == 1, "the KO was counted once (wins %d/%d)" % [mod.match_state.local_wins, mod.match_state.remote_wins])

	# --- 5. Rematch ---------------------------------------------------------------------
	pin_at = Vector3.INF
	# Either player may tap first; the other taps a beat later (PVP_FIRST says who goes first).
	var first: String = OS.get_environment("PVP_FIRST") if OS.get_environment("PVP_FIRST") != "" else "host"
	if role != first:
		await _wait(1.2)
	mod.request_rematch()
	var again: bool = await _until(func() -> bool: return mod.match_state.round_state == "ACTIVE", 8.0)
	check(again, "both asked for a rematch and the next round started")
	check(is_equal_approx(player.hp, player.max_hp), "rematch: fresh HP (%.0f)" % player.hp)

	# --- 6. Leave -----------------------------------------------------------------------
	await _wait(1.0)
	mod.disconnect_p2p()
	check(not mod.is_p2p_connected and not mod.match_state.active, "disconnect returns to solo")
	if failures.is_empty():
		print("PVP_NET_PASS %s" % role)
		quit(0)
	else:
		print("PVP_NET_FAIL %s: %d" % [role, failures.size()])
		quit(1)
