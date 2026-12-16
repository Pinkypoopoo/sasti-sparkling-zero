# Block N1 plan: extend the existing PvP (plan only, nothing built; waiting for approval)

Existing system (searched 2026-12-16, repo HEAD f4a8c31): `flame_p5_pvp.gd` (`FlameP5PvPModule`), raw `PacketPeerUDP` on port 7778, room code + password,
LAN broadcast beacon (255.255.255.255:7778 every 0.4 s), `PvpMatchState` inner class, 30 Hz sync, 2 players, peer-authoritative (each phone owns its own movement and HP;
an attack is a 1-bit pulse and the receiver applies 65 damage if the sender is within 5.2 m). No ENet, no SubViewport. No second netcode stack will be added.

## 1. N-player / team-aware (data, not 2)
- `PvpMatchState` gets `players: Array[Dictionary]` (`id`, `team`, `name`, `hp_ratio`, `wins`, `rematch_ready`, `round_seen`, `ip`, `port`) plus `team_wins`. The old
  `local_*` / `remote_*` fields stay as thin accessors for the 1v1 case, so `combat_test.gd` and the HUD dict keep working.
- `data/pvp_modes.json` (new): `{"duel": {"max_players": 2, "teams": [[0],[1]], "spawns": "pairs"}}`; a mode names its team layout and a spawn set per arena
  (a list of positions + facing, sized to max_players). Nothing in the code says 2; `max_players` comes from the mode.
- Wire format: `P2PSYNC` gains `player_id` and a protocol version; the host (the room's owner) forwards each peer's sync to the others as `P2PWORLD` (one packet per tick
  with all players, 24 bytes each). For 2 players this equals today's direct stream. A 3rd peer is the proof of "N": the loopback test gets a host + 2 clients variant.
- Rival proxies: today `target_stats.keys()[0]` is the one remote fighter; N-aware = one pooled proxy per remote player id (pool size = max_players - 1, created once).
- How later modes plug in (documented, not built): **5v5** = a mode with `max_players 10`, `teams [[0..4],[5..9]]`, a 5-spawn set per team, plus a host-authoritative hit/HP
  pass (N3; peer-authoritative damage does not scale to 10, the host would resolve hits from the pulses it already receives). **5-player co-op labyrinth** = a mode with
  one team of 5 against AI rivals owned by the host; clients receive AI snapshots through the same `P2PWORLD` packet (an entity list, not just players).

## 2. Hotspot join path + UDP discovery
- Discovery already exists (beacon + discovered rooms). Added: the lobby lists discovered rooms (tap to join), shows the host's `IP:port` (done in Block M), a manual IP field
  using the existing `join_by_ip()`, remembers the last host IP, and a "JOIN HOTSPOT HOST" button that tries the usual hotspot gateways (192.168.43.1, 192.168.49.1, 172.20.10.1).
- Android MulticastLock: broadcast does not need it, multicast does. Only if the phone test shows broadcast drops, acquire it through `AndroidRuntime` (WifiManager
  `createMulticastLock`) behind a Tab 8 toggle; permissions are already in the preset (Block M).
- UI stays on the existing lobby panel (no new CanvasLayer, no 9th tab). Sliders in Tab 8 (`combat_data.gd`): `pvp_send_hz` (30), `pvp_join_timeout_s` (5),
  `pvp_interp_ms` (remote smoothing, replaces the fixed 0.65 lerp), `pvp_max_players` (mode default).

## 3. Decision for you
The first N1 message asked for host-authoritative simulation with prediction. The existing stack is peer-authoritative and passes the new loopback test. Recommendation: keep it
for 1v1 and co-op (it works, it is cheap on the Redmi), and move hit resolution to the host only in N3 (5v5), where it is needed. Say if you want host-authoritative sooner.

## 4. Budget / tests
Report bytes/s per peer and net script ms/frame on PC (counters `sync_packets_in/out` already exist; add bytes). Tests: `pvp_net_test.gd` host + 2 clients over loopback (3 peers),
plus an 80 ms latency / 2% loss run (a small UDP shim in the test driver); both wired into gate [21].

# Split-screen / shared screen (same device) - plan only

State: absent (no SubViewport, no second player controller, no split code; searched 2026-12-16). Not built until you approve.

Plan: two `SubViewportContainer`s side by side, each with a `SubViewport` using the main `World3D` (`world_3d` shared, so one arena, one set of materials), each with its
own `Camera3D`. A second `PlayerController` instance fed by a second input source (gamepad or a second touch half). Per-viewport render scale slider in Tab 8.
HUD: `DevStudio` is one monolithic full-screen Control (`_draw_all`), so each player needs a slim HUD instance (HP, mana, combo) drawn into its own viewport container,
on the existing UI layers (no new CanvasLayer).

Cost estimate (Redmi Note 10 Pro, LOW): 3D draws and GPU work roughly double (3D draws 22-29 -> ~50, GPU 13-19 ms -> ~26-38 ms at the same scale). Even at 0.45 render scale per
viewport it would sit near 30 fps, and touch controls for two players on one 6.5-inch screen do not fit. Recommendation: PC/tablet with gamepads only (HIGH/ULTRA tier), no phone
split-screen. Work: a second player controller (the codebase assumes one `player`; ~40 call sites), the slim HUD, input routing, a combat pairing mode, and tests.
