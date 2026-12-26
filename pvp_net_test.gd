extends SceneTree

# Gate [21]: LAN PvP between two processes over loopback (Block M).
# `tools/pvp_net_test.sh` starts one host and one client; each runs this script and checks
# its own side of a scripted round: link, 30 Hz position sync, a hit that lands, damage that
# both sides agree on, KO and round end, rematch with fresh HP.
# Env: PVP_ROLE=host|client, PVP_PORT=<my port>, PVP_PEER_PORT=<other port>.
# Run by hand: PVP_ROLE=host PVP_PORT=7778 godot --headless --path . --script res://pvp_net_test.gd

const START_HP: float = 400.0
const FighterStats := preload("res://fighter_stats.gd")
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

# For how long (s) one of the two is on top of the other one's head, watched for `seconds`.
func _over_head(seconds: float, proxy: Node3D) -> float:
	var on: float = 0.0
	var last: int = Time.get_ticks_msec()
	var end: int = last + int(seconds * 1000.0)
	while last < end:
		await _wait(0.0)
		await process_frame
		if pin_at != Vector3.INF:
			player.global_position = pin_at
			player.velocity = Vector3.ZERO
		var gap: Vector3 = proxy.global_position - player.global_position
		var now: int = Time.get_ticks_msec()
		if Vector2(gap.x, gap.z).length() < 0.95 and absf(gap.y) > 0.95 and absf(gap.y) < 1.95:
			on += float(now - last) / 1000.0
		last = now
	return on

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

# Roster slot of the model the peer's stand-in wears.
func _worn_slot() -> int:
	var rival: Node3D = _rival_proxy()
	var worn: Node = rival.get_node_or_null("BossVeilModel") if rival != null else null
	return player.VrmFighter.slider_value(str(worn.get_meta("v10_model_path", ""))) if worn != null else -1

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
	pin_at = Vector3(7.0, 1.6, 0.0) if role == "host" else Vector3(7.0, 1.6, 2.2)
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

	# --- 0b. Block U: each side picks its own fighter (roster slots); garbage and older packets carry none.
	var my_slot: int = 4 if role == "host" else 8
	var their_slot: int = 8 if role == "host" else 4
	player.data_store.tuning["fighter_model"] = 1.0
	player.data_store.tuning["vrm_model"] = float(my_slot)
	player.data_store.tuning["vrm_rival_model"] = 1.0
	check(mod._read_slot(PackedStringArray(["P2PACCEPT", "X"]), 2) == -1 and mod._read_slot(PackedStringArray(["a", "99"]), 1) == -1 and mod._read_slot(PackedStringArray(["a", "x"]), 1) == -1 and mod._read_slot(PackedStringArray(["a", "8"]), 1) == 8, "a missing, broken or unknown slot is refused")

	# --- 0c. The host picks the arena; junk and older packets carry none.
	check(mod._read_region(PackedStringArray(["P2PACCEPT", "X", "4"]), 3) == -1 and mod._read_region(PackedStringArray(["9"]), 0) == -1 and mod._read_region(PackedStringArray(["x"]), 0) == -1 and mod._read_region(PackedStringArray(["2"]), 0) == 2, "a missing, broken or unknown arena is refused")
	mod.host_region = -1
	check(mod.match_region() == 0, "an older host that names no arena means the first one")
	mod.pick_room_region(2 if role == "host" else 1) # the joiner's own pick must not matter
	check(role != "host" or mod.room_arena_btn.text.ends_with("GOTHIC ECLIPSE"), "the room shows the host's arena (%s)" % mod.room_arena_btn.text)

	# --- 0d. Blows on the wire: repeats count once, a lost packet loses nothing, junk does nothing.
	var out = mod.PvpBlows.new()
	var inn = mod.PvpBlows.new()
	for m in [1, 2, 3]:
		out.add(m)
	check(inn.take(out.text()) == [1, 2, 3] and inn.take(out.text()).is_empty(), "three blows arrive once, the repeat counts for nothing")
	out.add(4) # this packet is lost
	out.add(5)
	check(inn.take(out.text()) == [4, 5] and inn.take("3.1,x.y,,9,99999.1").is_empty(), "the next packet brings the lost blow too; old, broken and far-off numbers are refused")
	for m in range(40):
		out.add(1)
	check(out.text().length() < 90, "the list stays short (%d characters)" % out.text().length())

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
		# Another version of the fighter numbers: turned away with words, not with a dead room.
		var sum: String = mod.stats_sum
		mod.stats_sum = "0ld0ld0ld0"
		mod.join_by_ip("127.0.0.1", peer_port, "TEST1", "pw")
		await _until(func() -> bool: return not mod.is_joining, 6.0)
		check(not mod.is_p2p_connected and "UPDATE BOTH PHONES" in mod.p2p_status, "client: other fighter numbers are refused with a clear text (%s)" % mod.p2p_status.left(60))
		mod.stats_sum = sum
		# The first two ACCEPTs are lost on purpose: the handshake must retry past them.
		mod.drop_accepts = 2
		mod.join_by_ip("127.0.0.1", peer_port, "TEST1", "pw")
		var linked_c: bool = await _until(func() -> bool: return mod.is_p2p_connected, WAIT_S)
		check(linked_c, "client: linked with the right password")
		check(mod.accepts_dropped == 2, "client: the handshake retried past %d lost ACCEPTs" % mod.accepts_dropped)
	check(mod.match_state.active and mod.match_state.round_state == "ACTIVE", "match state is ACTIVE on the link")
	check(mod.peer_slot == their_slot and _worn_slot() == their_slot, "the handshake brought the peer's fighter: slot %d stands there (%d), mine is %d" % [their_slot, _worn_slot(), my_slot])
	check(int(studio.region_idx) == 2, "both sides stand in the host's arena (region %d here)" % int(studio.region_idx))
	# A link starts a fresh match (full HP); the test then drops to START_HP so four hits end the round.
	check(is_equal_approx(player.hp, player.max_hp), "the link starts the match with full HP (%.0f, was %.0f solo)" % [player.hp, START_HP])
	player.hp = START_HP
	check(mod.NET_AI_MODE == combat.AIMode.STATIC_BAG, "the network stand-in mode is STATIC_BAG")
	# --- 1b. The stand-in never runs AI: a real match boots ADAPTIVE_RIVAL (outside headless). Switching it on
	# mid-match must be undone within a frame, and that mode is what the solo game gets back after the match.
	combat.ai_mode = combat.AIMode.ADAPTIVE_RIVAL
	await _wait(0.1)
	check(combat.ai_mode == combat.AIMode.STATIC_BAG, "linked: the stand-in runs no AI (the rival AI switched on mid-match was undone)")
	mod.pvp_modal.visible = true
	await process_frame
	check(not tree.paused, "linked: opening the lobby never pauses a live match")
	mod.pvp_modal.visible = false

	# --- 2. Position sync both ways ---------------------------------------------------
	await _wait(1.5)
	check(mod.sync_packets_in > 20 and mod.sync_packets_out > 20, "30 Hz sync flows both ways (in %d, out %d)" % [mod.sync_packets_in, mod.sync_packets_out])
	var proxy: Node3D = _rival_proxy()
	var want: Vector3 = Vector3(7.0, 1.6, 2.2) if role == "host" else Vector3(7.0, 1.6, 0.0)
	check(proxy != null and proxy.global_position.distance_to(want) < 0.3, "the remote fighter shows up where the peer stands (%.2f m off: %s, he %s)" % [proxy.global_position.distance_to(want) if proxy != null else -1.0, str(proxy.global_position.snappedf(0.01)) if proxy != null else "gone", str(player.global_position.snappedf(0.01))])
	check(is_equal_approx(player.hp, START_HP) and mod.pvp_hits_taken == 0, "no damage before the peer swings (HP %.0f, hits %d)" % [player.hp, mod.pvp_hits_taken])

	check(str(combat.target_stats[proxy]["boss_name"]).begins_with(mod.RosterInfo.full_name(their_slot)), "the peer's bar carries the fighter's name (%s)" % str(combat.target_stats[proxy]["boss_name"]))

	# --- 2b. Nobody stands on a head: the client's fighter falls onto the host's; both screens must show him off it at once. ---
	if role == "client":
		await _wait(0.6) # the host looks at this place a moment later when the laptop is busy
	var marks: Vector3 = pin_at
	pin_at = Vector3(7.0, 0.95, 0.0) if role == "host" else Vector3(7.0, 0.95, 4.0)
	await _wait(0.8)
	if role == "client":
		pin_at = Vector3.INF
		player.global_position = proxy.global_position + Vector3(0.1, 3.4, 0.0)
		player.velocity = Vector3.ZERO
	# Down after about 0.8 s. Judged at 1.4 s, and both stay there for another second: the two copies do not run in step.
	var over_head: float = await _over_head(1.4, proxy)
	var apart: float = Vector2(proxy.global_position.x - player.global_position.x, proxy.global_position.z - player.global_position.z).length()
	check(over_head > 0.0 and over_head <= (0.3 if role == "client" else 0.45), "%s head: %.2f s until he is off it" % ["I fall on the peer's" if role == "client" else "the peer falls on my", over_head])
	check(apart > 0.95 and absf(proxy.global_position.y - player.global_position.y) < 0.4, "... and both stand side by side (%.2f m apart, %.2f m higher)" % [apart, proxy.global_position.y - player.global_position.y])
	await _wait(1.2)
	pin_at = marks
	await _wait(0.8)

	# --- 3. Hits and damage parity -----------------------------------------------------
	# The client swings; the host takes the hit. Both sides must show the same HP ratio.
	# The host paces itself on the hits it receives, not on its own clock: two free-running 0.9 s timers drifted
	# 20-40 ms apart under load, and the client's NEXT swing then landed before the host's check ("host HP is 5 (is 0)").
	# It waits for the hit, then 0.5 s more (the client swings every 1.2 s), so a hit that counts twice still fails here.
	var expected: float = START_HP
	var hits_before: int = mod.pvp_hits_taken
	# The host links one SYNC after the client (its handshake completes on the client's first SYNC), so the client
	# runs a few frames ahead: it waits before the first swing so the host is counting by then.
	if role == "client":
		await _wait(0.5)
	for hit in range(3):
		if role == "client":
			combat._note_move([1, 2, 4][hit]) # a tap, the second tap, the heavy: each with its own damage
		else:
			mod.drop_syncs = 3 if hit == 1 else 0 # the packets round the second blow are lost
			mod.double_syncs = hit == 2           # and every packet of the third is handled twice
		expected -= FighterStats.damage(FighterStats.of(8), [1, 2, 4][hit])
		if role == "host":
			var give_up: int = Time.get_ticks_msec() + 4000
			while mod.pvp_hits_taken < hits_before + hit + 1 and Time.get_ticks_msec() < give_up:
				await _wait(0.01)
			await _wait(0.5)
		else:
			await _wait(1.2)
		var ratio: float = expected / float(FighterStats.of(4)["health"])
		if role == "host":
			check(mod.pvp_hits_taken == hits_before + hit + 1, "hit %d: one swing is one hit (hits taken %d)" % [hit + 1, mod.pvp_hits_taken - hits_before])
			check(is_equal_approx(player.hp, expected),"hit %d: host HP is %.0f (is %.0f; pulses in %d, hits taken %d, proxy AI state %s)" % [hit + 1, expected, player.hp, mod.attack_pulses_in, mod.pvp_hits_taken, _proxy_ai_state()])
		else:
			var seen: float = float(mod.match_state.remote_hp_ratio)
			check(absf(seen - ratio) < 0.002, "hit %d: client sees the host at %.3f (expected %.3f)" % [hit + 1, seen, ratio])
	# --- 4. KO and round end -----------------------------------------------------------
	if role == "client":
		await _wait(0.4)
		combat._note_move(4)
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

	# Between rounds the client changes fighter; the next SYNC tells the host.
	if role == "client":
		player.data_store.tuning["vrm_model"] = 3.0
	else:
		check(await _until(func() -> bool: return _worn_slot() == 3, 3.0), "a changed fighter reaches the other screen (slot %d)" % _worn_slot())

	# --- 5b. A silent host: the client drops the link after P2P_LINK_TIMEOUT_S and rejoins (marked), the host
	# restarts its handshake on that JOIN, and both sides link again.
	var losses_before: int = mod.link_losses
	var links_before: int = mod.links_made
	player.hp = 400.0  # mid-round damage: the relinked match must not keep it
	if role == "host":
		# Mute only once the client is in the new round too (it starts it on our rematch SYNC). Muting earlier
		# left the client in REMATCH_READY; its watchdog relink then looked like the round start (run of 2026-12-22).
		var in_round: bool = await _until(func() -> bool: return mod.match_state.peer_round_seen >= mod.match_state.round_no, 3.0)
		check(in_round, "host: the client is in round %d before the host goes silent" % mod.match_state.round_no)
		await _wait(0.3)
		mod.mute_sync = true
		var relinked: bool = await _until(func() -> bool: return mod.links_made > links_before, mod.P2P_LINK_TIMEOUT_S + 4.0)
		mod.mute_sync = false
		check(relinked and mod.is_p2p_connected, "host: the client's rejoin restarted the handshake and linked again (links %d -> %d)" % [links_before, mod.links_made])
	else:
		var t0: int = Time.get_ticks_msec()
		var lost: bool = await _until(func() -> bool: return mod.link_losses > losses_before, mod.P2P_LINK_TIMEOUT_S + 2.0)
		var lost_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
		check(lost and lost_s >= mod.P2P_LINK_TIMEOUT_S - 1.0, "client: a silent host drops the link after %.1f s (limit %.0f s)" % [lost_s, mod.P2P_LINK_TIMEOUT_S])
		var back: bool = await _until(func() -> bool: return mod.is_p2p_connected, mod.P2P_HANDSHAKE_TIMEOUT_S)
		check(back, "client: the handshake retried and the link came back")
	check(is_equal_approx(player.hp, player.max_hp) and mod.match_state.round_state == "ACTIVE", "the relinked match starts fresh (HP %.0f, %s)" % [player.hp, mod.match_state.round_state])
	var flow_before: int = mod.sync_packets_in
	await _wait(1.0)
	check(mod.sync_packets_in > flow_before + 15 and mod.match_state.active, "sync flows again after the rejoin (%d packets in 1 s)" % (mod.sync_packets_in - flow_before))

	# --- 6. Leave -----------------------------------------------------------------------
	await _wait(1.0)
	mod.disconnect_p2p()
	check(not mod.is_p2p_connected and not mod.match_state.active, "disconnect returns to solo")
	check(mod.peer_slot == -1 and _worn_slot() == 1, "disconnect gives the solo rival back (slot %d)" % _worn_slot())
	check(combat.ai_mode == combat.AIMode.ADAPTIVE_RIVAL, "disconnect gives the solo AI back (%d)" % combat.ai_mode)
	combat.ai_mode = combat.AIMode.STATIC_BAG

	# --- 7. Host: a joiner that never answers. ACCEPT is retried, the half-open handshake times out, the room stays open.
	if role == "host":
		mod.host_custom_room("TEST2", "")
		var ghost := PacketPeerUDP.new()
		check(ghost.bind(7790, "127.0.0.1") == OK, "host: a second socket stands in for a joiner that goes silent")
		ghost.set_dest_address("127.0.0.1", int(OS.get_environment("PVP_PORT")))
		ghost.put_packet(("P2PJOIN:TEST2:::1:" + mod.stats_sum).to_utf8_buffer())
		await _wait(1.2)
		var accepts: int = 0
		while ghost.get_available_packet_count() > 0:
			if ghost.get_packet().get_string_from_utf8().begins_with("P2PACCEPT:"):
				accepts += 1
		check(mod.host_pending and not mod.is_p2p_connected, "host: a JOIN alone opens the handshake but does not link")
		check(accepts >= 3, "host: ACCEPT is retried while the joiner is silent (%d in 1.2 s)" % accepts)
		var gave_up: bool = await _until(func() -> bool: return not mod.host_pending, mod.P2P_HANDSHAKE_TIMEOUT_S + 1.0)
		check(gave_up and not mod.is_p2p_connected and mod.is_p2p_host and mod.handshakes_timed_out >= 1, "host: the half-open handshake timed out and the room stays open (%s)" % mod.p2p_status)
		ghost.close()
		mod.disconnect_p2p()
	if failures.is_empty():
		print("PVP_NET_PASS %s" % role)
		quit(0)
	else:
		print("PVP_NET_FAIL %s: %d" % [role, failures.size()])
		quit(1)
