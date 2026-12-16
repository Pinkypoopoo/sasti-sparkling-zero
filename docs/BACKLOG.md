# Backlog (work-loop queue)

Rules for working it: `.claude/rules/work-loop.md`. Top item = next. One block per commit, then APK.
Status: TODO / DOING / DONE / BLOCKED / PENDING PHONE (built and verified on PC, needs the phone).

## Queue

1. **P2 performance** (PENDING PHONE: steps 1-6 built, verified on PC; see the phone rows; original report: user priority override 2026-12-16; phone results of apk-64b5e0d: Redmi LOW avg 54/43/39, 1% low 16-19,
   worst 62-105 ms, GPU 13-19 ms, HUD draws 80-90 vs 3D 22-29, card "outline 8" on LOW; iQOO Gothic worst frame 6725.9 ms on
   "HYPER-ARMOR SWING!!", spikes 102-105 ms on flame awakening closing / HEAVY DEFLECT). Steps, each measured:
   (1) the 6.7 s freeze: reproduce on PC, root-cause, regression test worst frame < 50 ms; (2) HUD draws <= 20;
   (3) LOW: outlines truly off, cheapest sky/floor/hatch, no full-screen transparent quads; (4) rank top 5 GPU costs on LOW
   with the A/B tool, cut them, try render scale 0.55 as a LOW option; (5) request highest refresh rate, report if the Redmi
   switches; (6) toggleable Compatibility (GLES3) renderer experiment, not default.
   Targets: Redmi LOW avg >= 55 @60Hz, 1% low >= 40, worst < 70 ms; iQOO worst frame < 50 ms everywhere.
2. **Block M "Local multiplayer regression"** (TODO, inserted by the user right after P2, before X2). Local multiplayer used to work and now does not.
   Fix (A) LAN PvP between two phones on one Wi-Fi (Custom Room PvP lobby, room code/password, ENet port 7778, `PvpMatchState` rounds/rematch)
   and (B) any same-device mode that existed (split/shared screen) if present in the repo.
   1. Find the last commit where each mode worked (git log on the PvP/lobby/net files + `git bisect` with a headless 2-instance localhost test); report breaking commit(s) + root cause.
   2. Fix the root cause without reverting good later work (suspects: Block A arena bounds/teleport, camera/FPP view state, pause/modal changes, auto-benchmark/tooling hooks,
      Android export permissions INTERNET/ACCESS_NETWORK_STATE/CHANGE_WIFI_MULTICAST_STATE, APK build missing network permissions).
   3. verify.sh gate: two headless instances host + join on localhost, scripted round (hit, damage sync, KO, round end, rematch), 0 errors, 0 leaks.
   4. The lobby pauses/unpauses combat correctly; clear on-phone error text when joining fails (wrong code, host not found, timeout, blocked firewall/permissions).
   5. Phone checklist, two phones (iQOO host, Redmi join): exact steps, how to find the host IP, what to do if they do not see each other
      (same Wi-Fi band, router AP/client isolation off, hotspot fallback).
   Commit, push, publish APK, update PROJECT_STATE.md.
3. **Block N1 "Local multiplayer (LAN + hotspot)"** (PLAN FIRST, shown to the user before building; inserted by the user after X2 item 2, to run after Block M).
   2 players, 1v1, two Android phones (or PC + phone) on one Wi-Fi or one phone's hotspot; no internet, no accounts. Rules: Godot high-level multiplayer +
   ENetMultiplayerPeer, host-authoritative (clients send tick-stamped input frames, host sends snapshots; client prediction for own movement, interpolation for the remote;
   rates/buffers/interp delay are Tab 8 sliders, no 9th tab). Discovery: host UDP beacon on the LAN, join list + manual IP field, Android MulticastLock, only
   INTERNET/ACCESS_WIFI_STATE/CHANGE_WIFI_MULTICAST_STATE permissions. Scale-ready: player count, team ids, spawn sets are data (nothing assumes exactly 2; document how 5v5 and
   5-player co-op labyrinth plug in; do not build them). Lobby UI reuses existing layers (no new CanvasLayers), no post-processing, pooled net objects/projectiles, every number a slider.
   Report bytes/s per peer and net script ms/frame (PC) for Redmi Note 10 Pro LOW. Tests: headless arena_test case with 2 local peers in one process (loopback), scripted inputs,
   hit/damage parity and no desync over 60 s, plus a simulated 80 ms latency + 2% loss run; wired into verify.sh. Must reuse/extend the existing PvP lobby + `PvpMatchState` (see Block M).
   Out of scope (logged below): Wi-Fi Direct, online, ranked, matchmaking, 5v5 content.
4. **Block X2 "FPP & UI fixes"** (IN PROGRESS: items 1-2 DONE on PC, 3-9 TODO, directly after P2; from Gemini QA of iQOO gameplay footage, Ink Cathedral, apk-64b5e0d):
   1. DONE (PC; feel PENDING PHONE) Proximity FPP thrash (flipped ~11x in 50 s, even mid-clash). New defaults, all sliders: enter <= 3.5 m, exit >= 6.5 m,
      min hold 2.0 s, never switch during an attack/combo/parry/hitstop or within 1 s after; while locked on, switch only after the
      rival stayed inside/outside the radius 0.75 s. Test: replay the footage pattern (rival oscillating 3-7 m in melee), <= 2 switches / 30 s.
   2. DONE (PC; GPU playtest, feel PENDING PHONE) FPP body occlusion: a black torso/cloak covers 35-55% of the lower screen in close combat (procedural hero). Near-cut must hide
      torso, cloak and hood in FPP; only forearms + fists may enter the lower third. Extend the lens-coverage gate to the procedural hero
      during punch spam and dashes (<= 20% everywhere, not only at guard).
   3. Stretched yellow triangles tearing across FPP (01:23-01:26): find the cause (smear vertex stretch, near-cut + skinning, ghost fists),
      clamp stretch; test fails on any vertex > 3 m from its bone in FPP.
   4. Camera inside pillars (solid grey screen): FPP and TPP camera collision vs arena pillars; push out or fade the occluder, never render from inside geometry.
   5. FPP loses the rival while LOCK is on: keep the rival inside the central 60% of the screen (soft-follow yaw/pitch); the off-screen chevron only when not locked.
   6. FPP sleeves: cap open sleeve ends (no hollow tubes), slim forearms slightly, fix the wrist kink on punches.
   7. Eyelid transition edges jagged: antialias the eyelid curves (more points + feathered edge in the HUD draw).
   8. UI: VICTORY never covers the rank card (sequential). Opening the PvP lobby, any modal or the benchmark pauses combat. Close the lobby before the
      benchmark card. Keep CLANNG! and other callouts inside the screen bounds.
   9. Rival "Katana Warden": stray black triangular shard on shoulder/weapon during close impacts (00:07); limbs splay stiffly on knockback (01:41).
   Report stills/sequences: FPP punch spam, FPP near a pillar, a lock-on walk-around, the victory screen.
5. **Gemini QA items** (TODO, after P2, from apk-64b5e0d):
   - Replace the FPP 7-point cartoon hit-star with a directional ink slash/flash (G grammar).
   - Remove the noisy diagonal wall hatching on arenas; push arenas darker (~80% dark, characters carved by rim light) via look presets.
   - Void Wanderer: dotted white outline crawl on cloak/leg seams (outline colour/depth bias) and a stray black bar behind the right shoulder.
   - VRM face: head-locked face shading so no shadow line cuts across the nose.
   - UI: auto-close the PvP lobby when the benchmark opens, wrap card text so it never clips, lock the defeat state at VITAL 0%.
   - Low priority (test model only): VRM collar z-fighting, waist gap, arm-in-skirt clipping.
6. **G-d** (TODO): road-tunnel arena (Style Match grammar only, never shot-for-shot). Must replace an arena's cost, not add to it;
   needs a short design pass (no spec in the repo), a bake entry in `data/baked`, a look, gate [14] green.
7. **Phone numbers** (waiting on the user): iQOO + Redmi runs from `docs/PHONE_CHECKLIST_2026-12-15.md`. Nothing here closes from the PC.
8. **VRM as default fighter** (BLOCKED on phone numbers).
9. **G-perf** (DONE as measurement, 2026-12-15): same-session A/B, effects on vs `fx_beat_grades` off, GPU ms
   2.78/2.31/2.62 -> 2.83/2.47/2.76 = +1.6/+6.7/+5.6% (mean +4.6%); the earlier +7/+11/+9% was against Block O numbers
   from another session (drift). No code change.

10. **G-art** (BACKLOG ONLY, do not build yet): hero pipeline = VRoid base + Blender cloth sculpt, <= 6000 tris, <= 24 bones,
   6-8 stepped expression shape keys, UV-swapped eye/mouth sprites, SDF face via Col.a, proxy normal transfer, 0 facial bones.
   Original designs only. Replaces the Python-primitive heroes. Prerequisite: a 1-character spike benchmarked on Redmi LOW
   before any roster work.

- **N2** (optional, TODO later): Wi-Fi Direct plugin for phone-to-phone play without a router or hotspot.
- **N3** (TODO later): 5v5 + 5-player co-op labyrinth on top of N1's data-driven players/teams/spawns.
- **N4** (TODO later): online play / ranked, dedicated server, anti-cheat.

## PENDING PHONE (built, verified on PC)

- Block O: acceptance numbers (iQOO ULTRA avg >= 110 / 1% low >= 50, 15 min stable), Redmi pending.
- Block G: beat grades, speed tunnel, blood + wall slams, camera shots feel, `fx_slam_speed` tuning.
- Block D: elemental WEAVE feel and cost.
- Block V/V2/V3: VRM colour mode, fists, FPP hands, outline, face at 512 on LOW, spring cost.

## DONE (see AGENT_HANDOFF.md for details)

X, O, G-a (Style Match, grades), G-b (camera, tunnel), G-c (slams, blood), D, Tooling, F6 lane scope, V stops 0-3, V2, V3.
