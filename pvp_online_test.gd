extends SceneTree

# Gate [28]: an online match between two processes over a local relay (relay/local.mjs) with 100 ms delay, jitter and one cut line.
# `tools/pvp_online_test.sh` starts the relay, a host and a client. Env: PVP_ROLE=host|client, PVP_RELAY=ws://127.0.0.1:port.

const FighterStats := preload("res://fighter_stats.gd")
const CODE: String = "GATE28"

var role: String = "host"
var failures: PackedStringArray = PackedStringArray()
var player: Node3D = null
var mod: Node = null
var combat: Node = null
var pin_at: Vector3 = Vector3.ZERO

func check(cond: bool, label: String) -> void:
	print("  %s %s: %s" % ["ok  " if cond else "FAIL", role, label])
	if not cond:
		failures.append(label)

func _initialize() -> void:
	role = "client" if OS.get_environment("PVP_ROLE") == "client" else "host"
	root.add_child((load("res://character_movement_test.tscn") as PackedScene).instantiate())
	_main.call_deferred()

func _until(cond: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		_pin()
		await process_frame
	return bool(cond.call())

func _pin() -> void:
	player.global_position = pin_at
	player.velocity = Vector3.ZERO

func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)

func _main() -> void:
	for _i in range(90):
		await process_frame
	var studio: Control = root.find_child("DevStudio", true, false)
	player = root.find_child("Player", true, false)
	mod = studio.fp_mod
	combat = studio.combat
	combat.ai_mode = combat.AIMode.STATIC_BAG
	combat.reset_duel()
	pin_at = Vector3(0.0, 1.6, 0.0) if role == "host" else Vector3(0.0, 1.6, 2.2)
	player.hp_regen = 0.0
	player.data_store.tuning["fighter_model"] = 1.0
	player.data_store.tuning["vrm_model"] = 4.0 if role == "host" else 8.0

	# --- 1. The room screen -----------------------------------------------------------------------------------------
	var shipped: String = mod.relay_url
	check(shipped == "" or shipped.begins_with("wss://"), "the shipped relay address is empty or encrypted ('%s')" % shipped)
	mod.relay_url = "ws://example.com"
	check(not mod.can_play_online(), "an unencrypted address is refused")
	mod.relay_url = ""
	mod.set_online(true)
	mod.host_custom_room("ABCD", "")
	check(not mod.is_p2p_host and "not switched on" in mod.p2p_status, "without a relay ONLINE says so (%s)" % mod.p2p_status)
	mod.relay_url = OS.get_environment("PVP_RELAY")
	check(mod.online_btn.text == "ONLINE" and mod.lan_btn.text == "SAME WI-FI", "the screen offers Online and Same Wi-Fi")
	var code: String = mod.RelayLink.new_code()
	check(code.length() == 6 and code == mod.RelayLink.clean_code(code) and code != mod.RelayLink.new_code(), "a fresh room code (%s)" % code)
	check(mod.RelayLink.clean_code(" ab-1/2?x ") == "AB12X", "a typed code is cleaned")

	# --- 2. Wrong code, wrong password, link --------------------------------------------------------------------------
	if role == "host":
		mod.host_custom_room(CODE, "pw")
		check(await _until(func() -> bool: return mod.relay != null and mod.relay.is_open, 8.0), "the room opens on the relay")
		check(await _until(func() -> bool: return mod.is_p2p_connected, 40.0), "the client linked in")
	else:
		await _wait(1.5)
		mod.join_custom_room("NOSUCH", "")
		check(await _until(func() -> bool: return mod.relay == null, 6.0) and "WRONG CODE" in mod.p2p_status, "a wrong code is refused (%s)" % mod.p2p_status)
		mod.join_custom_room(CODE, "bad")
		check(await _until(func() -> bool: return not mod.is_joining, 8.0) and "WRONG PASSWORD" in mod.p2p_status, "a wrong password is refused by the host (%s)" % mod.p2p_status)
		mod.join_custom_room(CODE, "pw")
		check(await _until(func() -> bool: return mod.is_p2p_connected, 14.0), "linked (%s)" % mod.p2p_status)
	if not mod.is_p2p_connected:
		return _end()
	check(mod.peer_slot == (8 if role == "host" else 4) and mod.match_state.round_state == "ACTIVE", "the peer's fighter arrived (slot %d)" % mod.peer_slot)
	await _wait(2.0)
	var before: int = mod.sync_packets_in
	await _wait(2.0)
	check(mod.sync_packets_in - before >= 45, "positions flow through 100 ms and jitter (%d packets in 2 s)" % (mod.sync_packets_in - before))
	check(mod.ping_ms > 170.0 and mod.ping_ms < 400.0, "the ping is measured (%d ms over a line that takes 2 x 100)" % mod.ping_ms)
	var other: Node3D = combat.target_stats.keys()[0]
	check(other.global_position.distance_to(Vector3(0.0, 1.6, 2.2 if role == "host" else 0.0)) < 1.0, "the other fighter stands where he stands there")

	# --- 3. Blows, with the line cut in between (the relay cuts the client's line once) --------------------------------------
	var moves: Array[int] = [1, 2, 3, 4, 1]
	var expected: float = player.max_hp
	if role == "client":
		for m in moves:
			combat._note_move(m)
			await _wait(1.6)
		check(mod.relay.reconnects == 1, "the line was cut once and came back by itself (%d)" % mod.relay.reconnects)
	else:
		for m in moves:
			expected -= FighterStats.damage(FighterStats.of(8), m)
		await _until(func() -> bool: return mod.pvp_hits_taken >= moves.size(), 14.0)
		await _wait(1.0)
		check(mod.pvp_hits_taken == moves.size(), "five swings are five hits, through the cut (%d)" % mod.pvp_hits_taken)
		check(absf(player.hp - expected) < 0.5, "and hurt what the file says (%.0f, want %.0f)" % [player.hp, expected])
	check(mod.link_losses == 0, "the match went on through the cut (losses %d)" % mod.link_losses)

	# --- 4. KO, rematch, goodbye ----------------------------------------------------------------------------------------------
	if role == "host":
		player.hp = 30.0
		await _wait(1.0)
	else:
		await _wait(1.8)
		combat._note_move(4)
	check(await _until(func() -> bool: return mod.match_state.round_state in ["KO", "REMATCH_READY"], 8.0), "the round ends")
	check(mod.match_state.local_wins + mod.match_state.remote_wins == 1, "the KO counts once")
	await _wait(1.0)
	player.dash_vfx.flash_impact_word("CLANNG!", player.global_position)
	check(studio.result_visible and player.dash_vfx.result_suppressed and player.dash_vfx.comic_layer.word_t <= 0.0, "no hit word over the end card of a linked match")
	mod.request_rematch()
	check(await _until(func() -> bool: return mod.match_state.round_state == "ACTIVE", 8.0) and is_equal_approx(player.hp, player.max_hp), "rematch with full health")
	await _wait(2.0)
	check(mod.relay.over_cap <= 12 and mod.p2p_send_accum < 1.0, "the game itself keeps to the cap (%d held back)" % mod.relay.over_cap)
	if role == "client":
		mod.disconnect_p2p()
		check(mod.relay == null and not mod.is_p2p_connected, "leaving closes the line")
	else:
		check(await _until(func() -> bool: return not mod.is_p2p_connected, 5.0) and "LEFT" in mod.p2p_status and mod.is_p2p_host, "the host hears the goodbye and keeps the room (%s)" % mod.p2p_status)
		mod.disconnect_p2p()
	mod.set_online(false)
	check(mod.net() == mod.udp_beacon, "Same Wi-Fi is back on the UDP socket")
	_end()

func _end() -> void:
	if mod.relay != null:
		mod.disconnect_p2p()
	await process_frame
	print("PVP_ONLINE_PASS %s" % role if failures.is_empty() else "PVP_ONLINE_FAIL %s: %d" % [role, failures.size()])
	quit(0 if failures.is_empty() else 1)
