# Backlog (work-loop queue)

Rules for working it: `.claude/rules/work-loop.md`. Top item = next. One block per commit, then APK.
Status: TODO / DOING / DONE / BLOCKED / PENDING PHONE (built and verified on PC, needs the phone).

## Queue

000000000000. **Block "FEEL FIRST"** (user order 2026-12-26, after playing the laptop build; goes BEFORE items D to I of "MOVE LIKE ANIME"). No new features until this feels right. First check which problems bd02feb already fixed. One commit + gate per item, before/after clip each, first and third person, also correct in linked matches.
    1 **DONE on PC** (feel PENDING the user: which preset). DASH: 62 m/s for 0.20 s with 0.04 s cooldown is too fast to read. Three presets switchable live in Dev Studio: A short and sharp about 6 m in 0.22 s; B balanced about 8 m in 0.30 s (default); C long and heavy about 10 m in 0.40 s. Each: starts on the frame of the press, fast start, eased brake, planted stop, body visible throughout, cooldown about 0.25 s. Lean, push-off and brake poses for all 4 directions. Stop at hitting range in front of the rival, never through. Check run speed, air speed and superdash against it.
    2 **DONE on PC** (table in docs/MOVES.md; feel PENDING the user). HITS MUST LAND: on the contact frame fist, foot or blade really touches the rival's body. Measure the gap for every attack at near, middle and far range, post the table; target under 10 cm. Small step-in and aim correction, no long teleport slide. The rival reacts on that same frame, in the direction of the blow. An attack out of range must clearly miss.
    3 **DONE on PC** (feel PENDING the user). CAMERA: a third person: whole body and rival in frame, also in the air; limit tilt up and down; no feet or head cut off. b never stuck in or facing a wall (user recording 01-46-27, last 25 s): reproduce, find the cause, test: with lock-on the rival is out of view for at most 0.5 s. c no automatic first/third person switch during a fight; the setting stays. d first person: hands low and at the sides, smaller, never covering the rival; full arms only during own attack. e less shake and roll, smooth lock-on; sliders for all. f the victory shot shows the winner; card centred.
    4 **DONE on PC** (the user's screen PENDING). PERFORMANCE, measure before changing: profile TARGET with nothing else running, one ranked list (cause, ms, expected gain, risk); fix only the top 5, one at a time, same bench before/after, undo if no real gain or the picture is worse. Test first: TARGET drew 4590x2580 at scale 1.00: cap the 3D picture near 1440p, compare 1080p, HUD stays sharp, stills side by side. Find the 407 ms freeze at 1 s in Gothic, 118 ms in Ink Cathedral, 108 ms at boss phase II; prepare those effects during loading. Goal on this laptop: steady 60 fps, 1% low above 45.
    5 **DONE** (669 s -> 208 s). FASTER GATE: time every test in verify.sh, list the slowest, run independent ones in parallel within what the laptop can handle, remove repeated startup or import work. Keep every test, weaken none. Post total time before/after.
    6 **DONE on PC** (sheet with the user). SMALL FACE FIXES: rage must read as fury, not a grin; hair grows from the scalp with no cap edge; clean leftover eyelid lines on the comic faces.
    Then: patch + iPad build, give the dash presets to try, continue with "MOVE LIKE ANIME". Start no more than one item ahead of what the user can play. Tokens: no subagents unless work is truly separate, read only needed files, short progress notes, no repeated full reports.
00000000000. **Block "MOVE LIKE ANIME"** (user order 2026-12-26; TOP). The picture looks like anime now, the movement does not. Varkhen only, TARGET tier look, nothing to other fighters before the user's yes. One commit + gate per item; each item first reports what exists. Before/after clip for every move in first AND third person, both must look good.
    RULES: original characters only; anime clips are reference for timing, pose and impact, never traced; motion files only if free, no account, licensed for a commercial game, each licence listed; every number a slider; timing and damage changes also work in linked matches.
    A **DONE on PC** (docs/MOVES.md; feel PENDING PHONE). MOVEMENT BUGS AND SKELETON. 1 record every move and every change between moves at quarter speed, list each wrong frame (hands, elbows, wrists, popping, sliding feet, odd poses before a dash or attack), cause before fix. 2 fitted skeleton: joint positions, clean weights, limits on shoulders, elbows, wrists, knees, neck; hands fist / open / gripping; feet planted. 3 clean blends, no snapping back to one stance; a test that fails when a joint passes its limit or a hand enters the body. 4 the coat jumps up while he stands still: fix. 5 other fighters' skeletons: list problems only.
    B **DONE on PC** (sheets with the user 2026-12-26; feel PENDING PHONE). FACE (head 2 APPROVED, refine). 1 hand-drawn: sharper planes, stronger brow and eye shapes, thick-to-thin lines, clean shadow shapes per view angle, small shape corrections for front, 3/4, profile, low angle; hair in bold separate clumps, no cap. 2 expressions with shape changes: calm, focused, angry, rage, attack shout, pain, shock, fear, smirk, laugh, disgust, sad, exhausted, knocked out; blinks, eye direction; they switch with the fight. 3 comic faces (dot eyes, blank stare, huge shout) for a whiffed heavy or a taunt, short, never during a serious hit, on/off. 4 EXPRESSION MAKER inside an existing Dev Studio tab: sliders for brows, eyes, pupils, mouth, lines, save with a name, pick the event. 5 one sheet of all expressions.
      ADDED 2026-12-26 (quality target = a drawing the user sent: techniques only, not the character; the picture stays out of the repo): lines thick to hair-thin with small breaks, thickest on jaw, upper lids, mouth corners, fine strokes under the eyes, between the brows, beside the nose; heavy upper lid, smaller iris, one sharp highlight, more white, crease lines under the eye; real open mouths with upper and lower teeth, tongue, dark inside (at least closed, sneer, wide grin, shout, clenched teeth); every strong expression differs left to right, asymmetry slider in the maker; hair in pointed strands in layered clumps, ink lines inside, some over the forehead with a clean shadow on the upper face; warm skin plus one clear shadow shape across the eyes and under the chin, light on the nose. Fine lines fade at fighting distance. SHOW: reference, before, after; front, 3/4, low; calm, wide grin, shout; honest 1-10 scores, biggest remaining difference; up to 4 rounds, keep only clear improvements.
    C **DONE on PC** (docs/MOVES.md; feel PENDING the user). VARKHEN'S MOVES: fast, sharp, hard; clear wind-up, 1-2 smear frames, held hit pose, recovery with weight; holds at 12 fps, fast parts at 24, camera and controls full rate; wind-ups must not make light attacks feel late. 1 idles (breathing, looks at the rival, taunt after a few seconds, tired at low health). 2 walk, run, dash per direction, jump, landing. 3 three-hit light combo, heavy, guard, parry, light and heavy hurt, knockdown, getting up, win, lose. 4 no straight pipe arms; hips and shoulders lead; body and head face the rival.
    D **DONE on PC** (docs/MOVES.md; feel PENDING the user). BLASTS: ki blast and combined magic + attack blast, both rebuilt. 1 start, gather, hold loop, strain, release, recoil, recovery, two hands clearly round the energy. 2 longer hold = more: stance sinks, coat and hair lift, ground cracks, light, sound, vibration, face; more time, mana, damage up to a limit; a tap stays quick and weak. 3 a hit interrupts, no mana forces the release, dodge and guard still work; post the damage and mana table.
    E WEAPON MODE. 1 draw and sheath the blades from his back, they leave it when drawn; propose the button, one tap. 2 armed: own stance, idle, 3-hit combo, heavy; longer reach, slightly slower; synced in linked matches. 3 a system for every fighter; for the others only propose one weapon each.
    F WALL RUN is broken: play it in every arena from many angles, film it, list what is wrong with entry, sticking, speed, pose, camera, exit, jump-off; then fix: easy to enter, body leans, feet hit the wall, gentle camera tilt, clean jump-off, attack from the wall.
    G ARMOUR AND CUFFS. 1 shiny stylised metal plates with procedural scratches, dents, worn edges, old battle marks, sharp highlights; the coat stays moving cloth with worn plated trim. 2 three smaller cuff sizes, hands clearly visible, side by side, use the best, show all 3.
    H LIVING WORLD. 1 Gothic Eclipse first: clouds, birds or ash, flickering windows, swinging chains, cloth in the wind, dust and floor reacting to big hits, distant life; bigger reachable area with sections beyond the current edge. 2 separate fighters clearly from the background, above all in the brass arena. 3 VAST WORLD: one-page plan only.
    I After A-C, after D-F, after G-H: publish a patch and an iPad build, post the clips, continue without waiting. At the end: what is still weak, honest 1-10 scores per move, then stop.
    NOTE: the user mentions an earlier "LET ME PLAY IT" block (patch + iPad build, commit guard); it never reached this session.

0000000000. **Block "TARGET LOOK 2"** (user order 2026-12-25, fifth; goes BEFORE the five-fight run and the phone benches; TARGET tier, look first, no fps target; one commit + gate per item; the arena look of Gothic Eclipse is approved, do not change it).
    PICKS: heavy C (scythe), finish A (blood moon) for Gothic Eclipse; faces A, B, C rejected.
    1 FACE REBUILD Varkhen: shape before shading; two bases compared; layered hair; healed scar; front, 3/4, side, below next to the old one. **HEAD 2 APPROVED by the user 2026-12-26.**
    2 CLOTH AND HAIR BONES: report what moves now; spring chains for coat, belt ends, tail, big clumps; drag on dashes, whip on heavy hits, settle; no clipping through legs or camera; stepped 12 fps and smooth, a clip of each. **DONE on PC**, both clips with the user
    3 DASH: thick orange, white and black streaks plus thin speed lines in the real direction (forward past the camera, backward inward, left / right sideways, diagonals blended); fighter visible; gone within 0.25 s; clip of all directions. (The picture for it did not arrive.) **DONE on PC**
    4 KI BLAST: tap stays fast, hold charges in 3 stages (light gathering, floor glow, debris lifting); bright core, spiky trailing edge, arcs, light on floor and fighter; impact: one white-black frame, burst, sparks, embers, floor shockwave, smoke; the rival flinches by strength; never hide his pose. **DONE on PC**
    5 OTHER TWO ARENAS to the same level: dark mirror floor, glowing shapes behind, separate arena light; Ink Cathedral finish B, Megastructure finish C; each its own architecture. **DONE on PC**
    6 DEBRIS: thicker, darker, rougher slabs, light only on the edges. **DONE on PC**
    END: a new 10-second film with all of it plus a contact sheet, then STOP.
    ALSO (user, 2026-12-25, right after item 1; the finding and the script are DONE, the baseline waits for the phone): why the Redmi was "not connected" while plugged in; scripts find it by USB serial or Wi-Fi address and tell "plugged in but not visible to adb" from "not connected"; Redmi baseline at the next natural break when above 40% and cool.

000000000. **Block "TARGET LOOK"** (user order 2026-12-25, fourth; replaces GOLD FIGHTER; everything else waits behind it, stutter fixes and five-fight run included).
    RULE CHANGE for this work only: post-processing, glow, colour grading, extra lights and layers, higher-poly models, big textures, new shaders, other Godot renderers, Blender and free tools are allowed; no fps target. Still in force: same branch, gate, original characters only, saves kept, no paying, accounts or deploying.
    STATE: 1 laptop DONE, phones not tested. 2 DONE on PC. 3 PICKED (see the block above). 4 DONE (link and page address come from the user).
    1 BASELINE: benchmark on every tier (LOW to ULTRA) in every arena, laptop and each phone that is connected, charged and cool; same view, same fighter; one table (average, 1% low, temperature), one still per tier; missing devices "not tested"; iQOO unattended runs only, a run with ghost touches is discarded.
    2 TARGET MODE: a new tier above ULTRA, off by default, existing tiers unchanged. One fighter, one arena, one 10 s fight moment. a FACE AND BODY: clean anime face shadows from every angle, readable eyes and mouth, hair in big clumps, higher detail where weak. b LIGHT: fighter key + rim apart from arena key + rim, dark floor, one main colour, glowing backdrop. c FINISH: glow, grading, light shafts, depth haze, light film grain; each alone, keep what helps. d MOTION: 8 key poses pushed past realistic, smears, held poses at 12 fps, fast swings at 24, camera and input at full rate. e HERO FEEL: close shoulder camera, less UI in combos, camera push on heavy hits, heartbeat at low health, no loss of control over 0.3 s. f DEBRIS: pre-cut uneven chunks that fall, settle and stay until the round ends, never block fighters, visual only in PvP.
    3 MY PICK: 3 faces, 3 heavy poses, 3 finishes, side by side with his references. STOP there and wait; nothing goes to other fighters or lower tiers before his yes.
    4 TESTER BUILD while waiting: "Send feedback" button that opens a web link stored in data (empty for now), device model, tier, fps and version ready to copy, no personal data, nothing sent by itself; a simple Android download page draft, one big button, 3 steps, not published.

00000000. **Order of 2026-12-25 (third), user resting.** A look first: six shots, up to 6 rounds on Varkhen in Gothic Eclipse: rounds 1-6 DONE on PC, Redmi cost PENDING PHONE, then carry it over. B tool tests, 45 min each: Blender MCP DROPPED, Material Maker KEPT (brush on the walls), Effekseer DROPPED.
    C Redmi over 40 %: look bench, stutter causes. D five-fight run, Easy / Normal / Hard, pick 1 of 3 bonuses, 20 bot runs per difficulty. E new base APK, in place. Then report and STOP.

0000000. **Order of 2026-12-25 (second)**. One commit + gate per item. 1 nothing over an end card: DONE. 2 stutter tool (20 worst frames per arena, with their cause): DONE, `tools/stutter_report.py`. 3 Ink v2: a few light strokes on black walls beside the lens, sliders `ic2_light`, `ic2_light_m`: DONE. 4 iQOO: black strip off when nobody uses it.
    Redmi over 40 %: 5 look bench (Ink v2 the default only at <= 3 fps in EVERY arena), 6 stutter: each arena twice without a restart, top 3 causes with proof BEFORE fixing, target 1% low 40+ with no loss in look, 7 `--human` match with every touch on ATK, its swing and its hit logged: the log is DONE (`tools/atk_report.py`), the match waits.
    With the user's Cloudflare address: 8 test it, ONLINE on, Redmi against iQOO over Wi-Fi and mobile data. LAST: one new base APK with all of it, in place, then STOP and report.

000000. **Phone tests, combined order** (user order 2026-12-25). 1 finish F2: DONE. 2 backup of the iQOO: CANCELLED by the user. 3 Redmi bench `looks`, `pace`, `scale` with rest breaks, Ink v2 the default only if it costs <= 3 fps in EVERY arena, Gothic 0.55 only if it gains fps, coarse wall strokes sized by render scale: game updated in place, benches WAIT for more than 40 % battery. 4 iQOO touch check: DONE (one corner touches itself; usable from the laptop). 5 match between two phones: DONE (Redmi and iQOO agree on health, places and every KO; ping 25 ms, no disconnects, no script errors); a person's own strikes against the bot still to be felt. 6 login steps for the relay: DONE (`relay/README.md`); no deploy without the user's yes. 7 iPad build: DONE.
    With the next APK: the repaired safety net in `ota.gd` (two failed starts drop a patch).

00000. **iPad test build, free, no paid Apple account** (user order 2026-12-25). DONE on PC and GitHub: existing iOS preset completed, hand-started GitHub job for an UNSIGNED IPA, Android-only code quiet on iOS, guide `docs/IPAD.md`. PENDING IPAD: installing with iLoader, look, feel, speed (rows at the end of the phone checklist). Not built on purpose: patches on iOS (would work, see the guide), rooms by name on the same Wi-Fi (Apple gives that permission to paid accounts only).

0000. **Block F2 "Make it playable"** (user order 2026-12-25; F1 accepted, hitstop 6 / 12 / 15 and the 240 ms buffer stay). One commit + gate per item. Phone first whenever it is connected: `bench_looks.sh looks`, `pace`, `scale`; Ink v2 the default only if it costs <= 3 fps in EVERY arena; Gothic stays at 0.55 only if it gains fps; coarse wall strokes on the phone: make their size account for the render scale.
    1 one swipe = one strike: DONE. 2 a) nobody stands on a head, b) locked camera keeps both in the picture (seed 19: 77 -> 100%), c) blows taken vibrate: DONE, feel PENDING PHONE. 3 patch size: new base APK with the fighters and the audio, same key, rehearsed from apk-b2da901: DONE (`apk-bdaa38d`), on the Redmi since 2026-12-25 with its save and settings. 4 touch layout, 48 dp, edit mode: DONE, on the real phone PENDING PHONE. 5 teaching fight: DONE, its length with a real beginner PENDING PHONE. Audio line in combat-feel.md: DONE. STOPPED for the user's review.
    Open questions for the user: may `ui-pvp-perf.md` be corrected (it still puts JUMP on the left half)? Should the developer tabs get 48 dp rows too (only two sliders would fit on the screen)?

000. **Block F1 "Make it felt"** (user order 2026-12-25, ACCEPTED the same day). DONE on PC: 0 markers + permissions, 1 vibration / hitstop / input buffer, 2 sound + music, 3b Ink v2 edge, 4a Gothic 0.55, 4b steady 40.
    PENDING PHONE: 3a look bench, 3c default look (Ink v2 if it costs <= 3 fps, else without wall strokes and again), 4b bench of 40, 4c no arena under 50 fps, 5 Redmi bench.
    Its open questions became block F2; left over: a tap that the full queue drops still gives ink.

00. **2026-12-24 order** (Ink v2 + switch, Ismere, online rooms, counters, 07 05 06 02 09 10, balance table) DONE on PC, all PENDING PHONE (no phone was connected).
    Open: the user's repaint picture for Ink v2 (never arrived), Redmi fps for both looks, relay deployment (user, `relay/README.md`), iQOO check.

1. **P2 performance** (PENDING PHONE: steps 1-6 built, verified on PC; see the phone rows; original report: user priority override 2026-12-16; phone results of apk-64b5e0d: Redmi LOW avg 54/43/39, 1% low 16-19,
   worst 62-105 ms, GPU 13-19 ms, HUD draws 80-90 vs 3D 22-29, card "outline 8" on LOW; iQOO Gothic worst frame 6725.9 ms on
   "HYPER-ARMOR SWING!!", spikes 102-105 ms on flame awakening closing / HEAVY DEFLECT). Steps, each measured:
   (1) the 6.7 s freeze: reproduce on PC, root-cause, regression test worst frame < 50 ms; (2) HUD draws <= 20;
   (3) LOW: outlines truly off, cheapest sky/floor/hatch, no full-screen transparent quads; (4) rank top 5 GPU costs on LOW
   with the A/B tool, cut them, try render scale 0.55 as a LOW option; (5) request highest refresh rate, report if the Redmi
   switches; (6) toggleable Compatibility (GLES3) renderer experiment, not default.
   Targets: Redmi LOW avg >= 55 @60Hz, 1% low >= 40, worst < 70 ms; iQOO worst frame < 50 ms everywhere.
2. **Block M "Local multiplayer regression"** (DONE on PC; two-phone run PENDING PHONE, see the Block M rows in the phone checklist; inserted by the user right after P2, before X2). Local multiplayer used to work and now does not.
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
   2026-12-22 follow-up DONE on PC: stand-in runs no AI while linked, host links only after the client's first SYNC (ACCEPT retried, 5 s timeout),
   4 s link watchdog + rejoin on both sides, real-time 30 Hz SYNC (was 20-23/s), fresh HP on every link; all in gate [21]. Two-device run PENDING PHONE (needs the hotspot: the router isolates Wi-Fi clients).
3. **Block N1 "Extend the existing PvP"** (PLAN FIRST; runs after Block M passes; user correction: NO second netcode stack). The existing stack is
   `flame_p5_pvp.gd` (PacketPeerUDP, port 7778, room code/password, beacon, `PvpMatchState`). Steps: (1) make `PvpMatchState`, the lobby and spawns N-player/team-aware
   (data, not hardcoded 2; no 5v5 content; document how 5v5 and 5-player co-op labyrinth plug in); (2) add a mobile-hotspot join path + UDP LAN discovery next to the room code
   if not present; (3) split-screen (same device): report what exists (nothing: searched), then write a PLAN ONLY (2 SubViewports sharing one World3D, per-player camera/HUD on
   existing UI layers, no new CanvasLayers, per-viewport render scale slider, Redmi LOW cost estimate ~2x draws) and do not build until the user approves; (4) N2-N4 are
   backlog only. Every number a slider, no 9th tab, no post-processing. Plans before code for N1 and split-screen.
3b. **Remote bench over Wi-Fi ADB** (DONE on PC; first phone run PENDING PHONE; user request 2026-12-17, before resuming X2). `tools/remote_bench.sh` + `tools/bench_summary.py`
   + `auto_bench.gd` launch line `ssz_bench tier=LOW mode=ab`; setup in `docs/REMOTE_BENCH.md`; gate [22]. Results land in `bench/<device>/<date>.md`.

0i. **OTA-2 auto update + A4 stepped key-pose animation** (user request 2026-12-19) DONE on PC, phone check PENDING PHONE. See docs/OTA.md, docs/A4_ANIMATION.md.
0h. **Tooling: in-game OTA patch** (user request 2026-12-18) DONE on PC, phone check PENDING PHONE. See docs/OTA.md. After the first OTA APK is sideloaded, `bash tools/export_patch.sh` ships code/data without a new APK.
0g. **Block A3 part 2** (items 8-14 + cinematic FOV; user request 2026-12-17). DONE on PC: tone ramp (3 swappable sets), tonemap check (ACES kept, `tonemap_linear` switch), flat face option (compared: SDF stays default), iris look + highlight layering, ink pushback, MatCap, pendulum timing, cinematic FOV 35-45. PENDING PHONE: ramp/pendulum feel, FPP ink clipping (not reproducible in PC stills). Channel map: `docs/VERTEX_CONTRACT.md`.
0f. **Block A3 "Strive method"** (user request 2026-12-17; technique only). DONE on PC: items 1-6 (see `docs/A1_COST_LOG.md`, A3 section). Item 1 already existed (pooled blob + cast_shadow off) and got a gate; item 5 already existed (stepped pose, `anime_step_fps`) and gained the impact rate `anime_hit_fps` and the FPP/rival hold. Item 7 plan only: `docs/A3_CREASE_LINES_PLAN.md`. PENDING PHONE: feel of the new cel threshold (0.08) and the per-fighter key on iQOO 12 HIGH. Open decisions: threshold 0.08 reads much lighter than the old 0.45 cut (slider `strive_threshold`, toggle `strive_cel`); SDF vs proxy face (`vrm_face_mode`, SDF is default).
0d. **NEW BOSS: multi-armed horned colossus** (user go-ahead 2026-12-17, a NEW boss, does NOT replace Void). BLOCKED until the user approves the A1/D look on the iQOO. Plan: `docs/D_COLOSSUS_PLAN.md` (6 arms, about 48 bones on HIGH).
0e. **Original hero:** the user exports a VRoid model; follow `docs/VROID_EXPORT_CHECKLIST.md`, then convert and replace the CC0 sample as default.
0c. **Block D "Reference look"** (user request 2026-12-17; technique only, never characters). DONE on PC (items 1-5, see `docs/A1_COST_LOG.md`): world-fixed hard key per arena (look data `light_cam_follow` 0, sun azimuth/elevation/energy sliders), flat near-black blue shadow (`ref_shadow_*`), saturation 0.35 with accent exemption (`ref_saturation`), arena darkness (`ref_arena_bright`), thinner brown-black lines (`npr_outline_*`, look `outline_color`), dark stone slab + 2 window light shafts (`light_shafts.gd`, `ref_shaft_strength`), hair ring (A1), painted cloth folds from the albedo (`ref_fold_*`). PENDING PHONE: feel on iQOO 12 HIGH. Item 6 colossus: PLAN ONLY in `docs/D_COLOSSUS_PLAN.md` (6 arms, about 48 bones on HIGH), waits for the user's OK.
0a. **Block A1 "Make it look like anime"** (TOP PRIORITY, user request 2026-12-17; X2 item 9 paused; amended: LOOK FIRST, no perf budgets, target PC + iQOO 12 HIGH, Redmi LOW only has to launch). A VRM default + C shader pass DONE on PC (507ca4b, feel PENDING PHONE; costs in `docs/A1_COST_LOG.md`). B DONE with option 3 (CC0 sample as interim hero): SDF face shadow on VRM, 8 stepped expression keys (eye/brow/mouth squash, not authored sprite sheets), open-sleeve black-disc fix, flat skin palette. An original hero still needs the user's own VRoid export or a Blender redesign (old note: needs a decision (see the report: own VRoid export, or a heavy Blender redesign of the CC0 sample, or keep the sample as interim); shader hooks it needs exist (hair ring, flat cel, rim guard); still to build for it: SDF face shadow for VRM (Col.a on face skin + Head vectors), UV-swapped eye/mouth sprites, 6-8 stepped expression shape keys, outline width slider already exists (`npr_outline_px`, `outline_dist_scale`).
0b. **Block A2 "Optimise the anime look for Redmi LOW"** (PLAN ONLY, one-page outline in docs/A2_PLAN.md; after A1; do not start without the user's OK). Inputs: `docs/A1_COST_LOG.md`. Plan: (1) measure on the Redmi first (remote bench, LOW, VRM default) and rank costs; (2) LODs: generate per-role LODs (face/hair gentle, body/cloth hard) for the shipped hero, LOW loads LOD1; (3) bake: palette/atlas texture at 512 (LOW), drop ink hull on LOW (already), drop spring bones and expression morphs on LOW; (4) budgets: set new tri/bone/draw ceilings from what the Redmi sustains (currently gates [18] still say 20k HIGH / 6k LOW: revisit then, they pass today because the sample has a 6k LOW LOD); (5) fall back to the procedural fighter on LOW only if the numbers cannot be met (`fighter_model` per tier), as a last option. Acceptance: Redmi LOW avg >= 55 fps, 1% low >= 40 (the old P2 numbers), HIGH look unchanged. Also (2026-12-21): A5 cost about 4.5 fps on the Redmi LOW (48.4 -> 43.9), price it; and the A5 leftovers (aa/ih/ou mouths, per-arena accent, foliage wind, cel props on the fighter ramp) are listed at the end of docs/A2_PLAN.md.
3c. **Block Q1 "FPP + clarity"** (user request 2026-12-17, from Gemini QA of iQOO 12 footage; inserted before X2 items 3-9). Wave 1 (items 1-5 + quick wins) built on PC (apk-63583b6), feel PENDING PHONE. Wave 2 (6 sleeve caps + outline taper, 7 cloak seams G=0, 8 TUNE pause/dock, CLANNG! lift, card wrap) DONE on PC (799eea5), feel PENDING PHONE. Wave 3 stays plan-only (plan written: docs/Q1_WAVE3_PLAN.md). Dome (35-45%) and shards wait for the user iQOO timestamps on build 63583b6.
   Wave 2 (TODO): 6 cap FPP sleeve ends + taper FPP outline below 1.5x, 7 zero COLOR.g on Void Wanderer inner cloak seams, 8 [TUNE] pauses combat or docks away from ATK/JUMP,
   lift CLANNG! above the ART bar, BENCH/A-B card text overflow (item 5 VICTORY vs rank card and the minimap were done early as wave-1 quick wins).
   Wave 3 (PLAN ONLY, wait for the user's OK): beat grades (report quad vs uniforms + A/B cost), shader-uniform rim/sky tint + 2-frame ink impact frame, VFX ban list (cartoon smoke puffs,
   7-point hit-star, matte-black floor discs, neon mint tufts, red debug parry arrows), FPP cast-pose set (gather/hold/release), pillar occlusion dither.
   Open from wave 1: the iQOO 35-45% torso dome did not reproduce on PC; giant yellow shards (item 5) unconfirmed (needs footage timestamps + the HUD build id).

4. **Block X2 "FPP & UI fixes"** (IN PROGRESS: items 1-8 DONE on PC (feel PENDING PHONE; 6 slimmer forearms + wrist weights done, sleeve caps were Q1 wave 2; 7 obsolete, the eyelid shutter was removed in Q1; 8 callouts: CLANNG! was already clamped, the HUD pills clamp to the bar), 9 WAITS for the iQOO timestamps on build 2af4cd6 (overlaps Q1 shards/dome), directly after P2; from Gemini QA of iQOO gameplay footage, Ink Cathedral, apk-64b5e0d):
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

- **N2** (backlog only, optional): Wi-Fi Direct plugin for phone-to-phone play without a router or hotspot.
- **N3** (backlog only): 5v5 + 5-player co-op labyrinth on top of N1's data-driven players/teams/spawns.
- **N4** (backlog only): online play / ranked with a dedicated server, anti-cheat.

11. **Block H "Roster 10"**: step 1 Varkhen DONE on PC (2026-12-22); step 1b (adult male build via `roster_shape.gd`,
   male face, thicker wider blades + Tab 8 `fighter_blade_thick_cm`) DONE on PC (2026-12-22); step 1c (armour bulk x1.6
   pauldrons, standing plates, coat flare; painted 2-tone face + jaw/nose ink; sheet skin hexes under the arena key and
   in Ink Comic; Tab 8 `roster_face_rim`; `tools/roster/silhouette.sh`) DONE on PC (2026-12-22). APPROVED by the user
   (2026-12-22; plate-edge cuirass + deeper coat added on review). 03 Zevrik, 08 Kharzul, 04 Dromak DONE on PC
   (2026-12-22): WAITING FOR USER REVIEW of those three. Later: 07 Saevra, 05 Ilyth, 06 Othren, 02 Neris, 09 Rhaziel,
   10 Maelith (no single sheet: use `roster_sheet.png`, flag it). Build: `bash tools/roster/build_fighter.sh <id>`. Phone look + Redmi LOW numbers: PENDING PHONE.
   Next APK: add `models/roster/*` to every preset's `exclude_filter` (the 500 KB parts GLB is a build input, never
   loaded in game; a preset change cannot ride an OTA patch, so it ships in patches until then).

## PENDING PHONE (built, verified on PC)

- Block O: acceptance numbers (iQOO ULTRA avg >= 110 / 1% low >= 50, 15 min stable), Redmi pending.
- Block G: beat grades, speed tunnel, blood + wall slams, camera shots feel, `fx_slam_speed` tuning.
- Block D: elemental WEAVE feel and cost.
- Block V/V2/V3: VRM colour mode, fists, FPP hands, outline, face at 512 on LOW, spring cost.
- Block S "Ink Comic" (2026-12-22, PC done, off by default): phone screencaps off/on (face close, full body, mid-hit, arena wide), 10 s clip, Redmi + iQOO bench lines; user approval before it becomes default. Stop if Redmi LOW drops > 5 fps with it on.
- PvP on the stats (2026-12-23, PC done): two phones, both updated: health bars agree after every move, guard and parry work, a phone on the old patch gets the update text.
- Fighter stats + contact sync (2026-12-23, PC done): tap feel (5-7 frames to the blow), recovery after a string, one air dash, trait of each fighter.
- PvP room arena (2026-12-22, PC done): two phones, host picks each arena once, joiner lands in the same one.
- Original fighters (2026-12-22, PC done): cards 11-14 readable at 7 per row on both phones, Redmi LOW fps with each.
- Movement of Varkhen, Kharzul, Dromak (2026-12-23, PC done; user review pending): stance, run, string, heavy in third person, coat and kilt springs, LOW tier.
- Block M2 Zevrik movement (2026-12-22, PC done; user review pending): stance, run, combo and dash feel in third person, feet on the floor, camera height (`cam_ground_follow`), win pose beside the result card, LOW tier.
- Block U menus (2026-12-22, PC done): button sizes and safe area on both phones, Android back on every screen, first fighter load time in the select, PvP with two different fighters.
- Item k (2026-12-22, PC done): iQOO Tab 8 `perf_fps_cap` 60 and 90 vs 0, then `perf_vsync_only` ON (late frames, 1% low); Redmi: `low_scale_055` (A/B `scale` row). Done on the Redmi 2026-12-22: small patch installs, A/B prices of the other savers. LOW arena shader DONE (-4.5 to -6.5 ms). NEXT PERF: the Redmi's 1% low (closing-spell compile stall).
- Block H eye pass (2026-12-22, PC done): faces at fight distance on both phones, blink and hit / guard / attack expressions, LOW tier.
- Block H 03 Zevrik, 08 Kharzul, 04 Dromak (2026-12-22, PC done): Tab 8 `vrm_model` = 3 / 8 / 4; scarf tails, kilt and sash in motion (springs), green veins / faults readable, Redmi LOW + iQOO bench lines vs the sample.
- Block H step 1/1b/1c Varkhen (2026-12-22, PC done): Tab 8 `vrm_model` = Varkhen on the phone; face close-up (brows, eyes, scar), full body front/side,
  blades from the side at `fighter_blade_thick_cm` 2.4 / 4 / 8, LOW blade hide; Redmi LOW + iQOO bench lines with Varkhen vs the sample.
  1c: painted face shading + jaw ink readable at phone size, skin warm under the arena key and with `ink_comic` on, `roster_face_rim` 0 / 0.15 / 1.

## DONE (see AGENT_HANDOFF.md for details)

X, O, G-a (Style Match, grades), G-b (camera, tunnel), G-c (slams, blood), D, Tooling, F6 lane scope, V stops 0-3, V2, V3.
