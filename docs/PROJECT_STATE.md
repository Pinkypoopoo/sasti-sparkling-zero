As of 2026-12-26 · block NIGHT ORDER: FEEL FIRST, blasts, small cuffs, pose loop · base 794f619
# Project state (rewritten at the end of every block)
**HEAD:** the TARGET tier, on top of the look rounds (b3d0cf5, 2c3c933, a7f8d09, 1b66b90, feb12b0); before them fbb074a (ATK log); pushed on `Pinkypoopoo-patch-1`.
**Latest APK:** https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases/tag/apk-bdaa38d (123 MB, all fighters and the sound; same key, goes over the old one, the save stays: done on the Redmi on 2026-12-25). apk-63583b6 carries ssz-compat.apk.
**Latest OTA patch:** see the newest `patch-*` release on base apk-bdaa38d (https://github.com/Pinkypoopoo/sasti-sparkling-zero/releases); a new base APK with the repaired patch safety net closes this order.
**iPad (iPhone too):** an UNSIGNED IPA from the hand-started GitHub job `ios_ipa.yml` (`gh workflow run ios_ipa.yml --ref Pinkypoopoo-patch-1`, free, kept there for 30 days); building and installing: `docs/IPAD.md`.

## Built
- Five-fight run (2026-12-26): `five_run.gd`, menu pages, seven bonuses, best run per level, bot balance 60 / 25 / 10 % (`tools/bot_runs.sh`); gate [43].
- Court beyond the wall (2026-12-26, Gothic Eclipse on TARGET): `arena_court.gd`, `target_gate.gd`; shut in linked matches; gate [39].
- Living Gothic Eclipse (2026-12-26, TARGET): `target_life.gd` (clouds, crows, lanterns, banners, figures, flicker, dust, all stirred by a heavy blow), fighters stand free of the arena (`target_part_*`); plan of the world in `docs/WORLD_PLAN.md`.
- Armour (2026-12-26, Varkhen on TARGET): drawn metal with scratches, dents, worn edges (`mark_metal.gd`, `metal_wear.py`, `tg_metal`), steel band on the coat; 0.1 to 0.2 ms.
- Weapon mode (2026-12-26, Varkhen on TARGET): `weapon_mode.gd` (for every fighter with a `weapon` block), `varkhen_blades.gd`, DRAW button, linked; one proposal for each other fighter in `docs/MOVES.md`; gate [42].
- Wall run, second version (2026-12-26, Varkhen): `wall_run.gd`, soles on the stone, climb, clean jump-off, a blow that leaps at the rival; the fight camera never loses the fighter; gate [41].
- POSE LOOP (2026-12-26, Varkhen on TARGET): stance, guard, tired, hurts, blows, jump, knockdown redrawn for clear black shapes (`tools/shape_sheet.gd`), rival answers with the struck part (`target_flinch.gd`), camera frames a lying body, `fpp_feel`; scores in `docs/MOVES.md`; gate [39].
- Held blasts (2026-12-26, Varkhen): `ki_charge.gd`, `varkhen_blasts.gd`, four strengths each for ki and cast, linked too; gate [40]. Smaller cuffs (`cuff` in `target_variants.py`).
- FEEL FIRST (2026-12-26): `dash_rules.gd` (presets A 6 m, B 8 m, C 10 m, stops 1.5 m before a rival), `strike_reach.gd` + `body_touch.gd` (a blow counts where the fist is, step in, arm finds the skin, rival bends at once), `fight_camera.gd` (both whole bodies in the picture, never behind the drawn wall), first person hands at the sides, victory shot, TARGET at 1440 lines (60 fps on the laptop), gate 669 s -> about 250 s, gate [39] `feel_test.gd`.
- MOVE LIKE ANIME A to C (2026-12-26): Varkhen's own 42 clips on his skeleton (`varkhen_moves.gd`, `target_body.gd`), drawn face with 20 expressions (`target_face.gd`), gates [37] and [38].
- Block H step 1 + 1b + 1c Varkhen (2026-12-22): roster pipeline `tools/roster/` (rig dump, Blender parts, `build_fighter.sh`, stills + sheet compare, `silhouette.sh`), converter `--roster` graft, `roster_shape.gd` (body bone scale + face reshape, no new bones), painted 2-tone face tile + jaw/nose ink (`_paint_face_skin`), oversized armour (x1.6 pauldrons, standing plates, flared coat), `data/roster/varkhen.json`; Tab 8 `vrm_model` / `vrm_rival_model`, `fighter_back_blades` (+ `_low`), `fighter_blade_thick_cm`, `roster_face_rim`; per-owner cel materials, per-fighter A5 face scales, Ink Comic own accent + own skin; gates [18] + [19].
- Block H 03 Zevrik + 08 Kharzul + 04 Dromak (2026-12-22): `tools/roster/roster_parts.py` shared part builders + `build_<id>.py`, `look.sh`, `reconvert_all.sh`; `vrm_model` = roster slot (0 sample, 1 Varkhen, 3 Zevrik, 4 Dromak, 8 Kharzul); exact palettes for flat-coloured parts; gate [19] checks every roster fighter.
- Block H eye pass (2026-12-22): roster faces wear drawn eyes and brows (`roster_shape.gd` EYE_DEFAULTS, json `face.eyes`; converter `_close_sockets` + `_draw_eyes`; face-shader `drawn_eye` with a real closing lid); Zevrik's hair narrowed to 1.09x the sheet; drawn frown mouths (json `face.mouth`, MOUTH_DEFAULTS, shader `drawn_mouth`: closed, clenched-teeth shout, win grin); `face_look.sh`, `face_set.sh`; gates [18] + [19] check eyes, mouth, blink and every expression.
- k (2026-12-22): saved FPS cap 60/90/120/165 (`perf_fps_cap`), `perf_vsync_only`, LOW savers `perf_low_occluder_fade` / `perf_low_simple_cel` / `perf_low_layers` (all at today's look by default), priced on the phone by the A/B bench; `tools/perf_savers.gd`; OTA patches export changed files only + boot rehearsal (`tools/patch_rehearsal.sh`).
- Block U main menu (2026-12-22): `main_menu.gd` in the DevStudio HUD (title, fighter / rival / arena select, settings, quit), `roster_info.gd` + `data/roster/*.json` for all 10 slots, `ui/roster/` cards (`build_cards.sh`), Training, result card Rematch / Change fighter / Main menu, Android back everywhere, roster slot in the PvP handshake; gate [25], gate [21] extended.
- Block M2 movement (2026-12-22/23): per-fighter clip sets (json `moves`, `models/moves/`, `tools/roster/build_moves.py`), shared clip as fallback; Zevrik (hunting bird, APPROVED), Varkhen (walking gate), Kharzul (landslide), Dromak (jaws): 18 own clips each incl. intro and win pose; gate [19].
- PvP room arena (2026-12-22): the host picks it, the joiner gets the same one (ACCEPT + SYNC); gate [21].
- Original fighters in the select (2026-12-22): Void Wanderer, Gilded Veil, Ink-Vein Oni, Eclipse Sovereign as slots 11-14 (json `model` + `outfit`; the last two only with Tab 8 `menu_show_bosses`), old models and shared clips; gate [25].
- Contact sync (2026-12-23): every melee blow of either fighter lands on its contact drawing (`contact_sync.gd`), 5 / 10 frames after the press; gate [26].
- Fighter stats (2026-12-23): own health, speed, damage, reach, wind-up and one trait for all thirteen fighters of the select (`data/fighter_stats.json`, `fighter_stats.gd`), bars on the select screen, bot-fight table (`tools/bot_fights.sh`); gate [27].
- Ink Comic v2 (2026-12-24): `ink_v2` (OFF) + `ic2_*` sliders: black brushed shadow shapes, uneven ink, two flat earthy tones, broken wall strokes, cracked floor; LOOK button (pause, settings), COMPARE LOOKS on the select (`main_menu._make_twin`), `tools/roster/compare_looks.gd`; gates look_test + [25].
- Roster complete (2026-12-24): 02 Neris, 05 Ilyth, 06 Othren, 07 Saevra, 09 Rhaziel, 10 Maelith, and slot 15 Ismere (own fighter on the CC0 sample, default rival); shared wardrobe `tools/roster/roster_wear.py`; each with drawn face or mask, 18 own clips, card, stats, trait; gates [18] [19] [25] [26] [27].
- Trait rules (2026-12-24): `fighter_traits.gd` (blow scaling, burn, slow, mending, last stand), judged on the side that is hit; gate [27].
- Online rooms (2026-12-24, relay NOT deployed): `relay/` (Cloudflare Worker + Durable Object per code), `relay_link.gd` in place of the UDP socket, ONLINE / SAME WI-FI, `data/online.json` holds the address; gate [28].
- PvP on the stats file (2026-12-23): checksum on connect ("UPDATE BOTH PHONES"), numbered move messages repeated in every packet (`pvp_blows.gd`), per-move damage, guard / parry / dash / traits judged on the phone that is hit, the peer's wind-up is shown; gate [21].
- LOW arena shader (2026-12-22): `perf_low_arena` (ON): colour maths per vertex, no unused derivatives, no beat-grade grain on walls and floor; same picture (no pixel over 8 / 255 apart from moving water); `remote_bench.sh --only`.
- Block S Ink Comic (2026-12-22): Tab 8 `ink_comic` (OFF by default) + `ic_*` sliders, `ic_*` palette per region look; hard 2 bands, object-space hatch, bone rim on dark cloth, constant-width black ink; inked floor seams + cracks; gate in look_test.
- PvP link safety (2026-12-22): stand-in runs no AI while linked, two-way handshake, 4 s watchdog + rejoin, real-time 30 Hz SYNC, fresh HP on every link; gate [21].
- Profile schema 10: `anime_step_fps` 24 -> 12 for profiles still on the old default.
- P2 (perf): HUD batched (64 -> 13 canvas draws), stall gate [20] + black box, refresh-rate request, `low_scale_055`, Compat APK script.
- Anime look v2: model colours, tinted shadows, lit faces, fighter ink + full mesh on LOW (`low_fighter_ink`, `vrm_low_full_mesh`).
- PvP cross-device test hook: `auto_pvp.gd` (same Wi-Fi on a beat; since 2026-12-25 also a real online match, see "Phone tests").
- Combat/movement: lock-on, Z-vanish, wall-run, guard/punch/kick, hitstop, 60 Hz physics tick, bot fights.
- Perf (O): 4-tier quality, perf governor, baked arenas (gate [14]).
- Beat grades + Style Match (G-a); camera shots, speed tunnel, dash copies (G-b); wall slams, ink blood (G-c).
- Elemental WEAVE magic (D): 4 elements x 3 intensities, gate [17].
- VRM anime fighters (V-V3, A1, A1 B, A3): converter, atlas, fists, SDF face, expressions, per-fighter key light, tone ramp, MatCap, `fighter_model` 1 default.
- PvP / lobby / netcode: `flame_p5_pvp.gd`, raw UDP 7778, room code + password, LAN beacon, `join_by_ip()`, rematch, gate [21]. Split-screen: not in the repo.
- Camera: proximity FPP with hysteresis, FPP sleeve caps / outline taper, X2 items 3-8.
- D reference look, profile/look migrations, A5 faces + world layers, SK1 ink sketch (OFF by default).
- C1 stages 1-4: camera/jump numbers, obsidian floor, 12 fps attacks + impact frames, ATK ring, occluder dither.
- A4 animation: per-clip holds, key-pose overlay, smear ribbon, impact freeze, gate [24].
- OTA patch + auto update (gate [23]); RB1-RB4 remote bench + post-patch check; FX1 material audit + launcher icon.
- Tooling: lanes + merge routine, auto bench, Gemini worker, APK pre-releases (newest 3), `tools/stills_pair.sh`; loop-guard hook allows 3 tries per step, never stops on parse checks/tests.
- Hits (F1, 2026-12-25): `haptic_pulse.gd` (18 / 32 ms, parry two ticks, KO short + long, one pulse at a time), hitstop 6 / 12 / 15, input buffer on its slider (240 ms, holds taps, swipes, feints), the tap string stays 1-2-3 however fast you tap; `tools/string_time.gd`, `tools/tap_loss.gd`; gate [26].
- Sound (F1, 2026-12-25): `sound_bank.gd`, 16 pooled players, 37 CC0 recordings (`audio/sfx`), four looping CC0 tracks (`audio/music`: per arena + menu), own volumes, ducking on heavy hits and KO, Ink Cut silence; `docs/AUDIO_LICENCES.md`, `tools/audio/build_audio.py`; `tools/fight_clip.sh` renders a fight with sound; gate [29].
- Ink v2 edge (F1, 2026-12-25): light inner line as a shell of its own on every contour (`ic2_rim_px`), `tools/roster/readable.gd/.py` measure it; `tools/bench_looks.sh` benches looks, strokes, pace and scale back to back.
- LOW (F1, 2026-12-25): Gothic Eclipse at 0.55 render scale (`low_scale_055`), others 0.65; contours stay, mid-distance walls get half as many, twice as large ink strokes. FRAME RATE offers a steady 40 on 120 Hz screens.
- ATK pad (F2, 2026-12-25): `atk_gesture.gd` reads the finished line once, `gesture_combat.gd` alone owns the finger: tap, swipe, bent swipe, or only a guard; gate [30].
- Two fighters (F2, 2026-12-25): `off_head.gd` (nobody stands on a head, PvP too), `pair_camera.gd` (locked camera in high juggles, `cam_juggle_*`), blows taken vibrate; `tools/pair_view.sh`; gates [31] [21].
- Update of the APK (F2, 2026-12-25): a new APK drops the old one's patches (`Ota.drop_stale`), `tools/apk_update_rehearsal.sh` runs before anything is published, `tools/pack_list.py`; gate [23].
- Touch layout (F2, 2026-12-25): `touch_layout.gd`: every control 48 dp or more, none on another, clear of hole and edge; edit mode SETTINGS > BUTTONS (`touch_edit.gd`), saved in the profile; menus likewise; gate [32].
- Teaching fight (F2, 2026-12-25): `teach_fight.gd`: seven lessons by doing, waits for the player, no trace in the save; offered at the first start, HOW TO FIGHT in the main menu; `tools/teach_clip.sh`; gate [33].
- iPad test build (2026-12-25): iOS preset, `tools/export_ios.sh` + `tools/ipa_check.py`, GitHub job on a free Mac runner, `device.gd` keeps vibration, APK patches and QUIT quiet on iOS; `docs/IPAD.md`; gate [34].
- Phone tests (2026-12-25): two bots (or a person and a bot) play an online match to the KO, on two phones over USB or in two copies here (`pvp_bot.gd`, `auto_pvp.gd relay=`, `tools/bot_match.sh`; Redmi and iQOO agreed on every KO), `tools/match_compare.py` says whether both saw the same fight; ping in the SYNC; `tools/phone_state.sh`, rest breaks between benches; every benchmark run is measured in one view and its card names look, fighters and build; `docs/REMOTE_BENCH.md`; gate [35].
- End cards, stutter tool, ATK log (2026-12-25): `dev_studio.end_card_open()` clears hit words and sparks for every card; the benchmark keeps the 20 slowest frames per arena, taken apart (`stall_log.gd`, `tools/stutter_report.py`, `--passes 2`); `atk_trace.gd` + `tools/atk_report.py` follow every press on ATK to its hit on the other phone; gates [9] [22] [28] [30] [35].
- Ink v2: light strokes on solid black walls beside the lens (`ic2_light`, `ic2_light_m`); gate [12].
- Look rounds (2026-12-25): `tools/look_shots.gd` (six fixed shots), `skyline.gd` (a drawn horizon for each arena), `data/ink_v2_looks.json` (values per arena), `dash_brush.gd` (dash and spell strokes), drawn hit burst and ink splash, figure shadow `ic2_cast_shadow`, painted brush on the walls `ic2_brush_m`, Varkhen's hair and poses, `pose_view.sh`; scores in `docs/LOOK_ROUNDS.md`; gates [9] [12] [18].
- TARGET tier (2026-12-25): above ULTRA, by hand only: `target_look.gd` (finish per arena), `target_scene/finish/dash/face/ki.gdshader`, `target_debris.gd`, own Varkhen with a modelled head (`tools/roster/head_varkhen.py`, `vrm_converter_target.gd`, `build_target.sh`), cloth and hair on 50 joints (`target_cloth.gd`), dash strokes, ki blast (`target_ki.gd`, `target_flinch.gd`), own Ink Cathedral and Megastructure (`skyline.gd` `_nave`, `_engine`); films `tools/target_clips.gd`, `tools/target_moment.gd`; bench `tools/tier_bench.sh`; gate [36].
- Movement library (2026-12-26, Varkhen on TARGET only): `varkhen_moves.gd` (37 clips + first person), `pose_solver.gd`, `pose_limits.gd`, `tools/bake_moves.gd` -> `models/moves/target_varkhen.res`; in the game `target_body.gd` (melting from move to move, planted feet, looks at the rival, finger shapes) and `target_moves.gd` (which clip); measuring `tools/anim_audit.gd`, `tools/move_film.gd`, `tools/pose_sheet.gd`; list of faults and of the other fighters' faults in `docs/MOVES.md`; gate [37].
- Drawn face (2026-12-26, Varkhen on TARGET only): `target_face.gdshader` draws brows, lids, lines, teeth, tongue and shadow shapes on one sheet over the face, `target_face.gd` picks one of 20 expressions by 26 events (`data/expressions.json`) and moves jaw, cheeks, brows and nose on 8 bones, comic faces (`target_comic`); EXPRESSION MAKER in tab 6 (`expression_maker.gd`, own ones in `user://expressions.json`); hair with painted strands and a fringe; `tools/face_sheet.gd`; gate [38]. The rejected head A is gone.
- Phones by name (2026-12-25): `tools/find_phone.sh` over USB or Wi-Fi, six answers; names in `~/.config/ssz/phones`.
- Tester build (2026-12-25): SEND FEEDBACK in the settings (`feedback.gd`, link in `data/feedback.json`, empty), page draft `docs/tester_page/index.html` (not published); gate [25].

## In progress
- NIGHT ORDER (`docs/BACKLOG.md`): all items done but for the PC plan's own decisions.
- TARGET LOOK 2 (`docs/BACKLOG.md`): all six items built on the laptop, film and contact sheet with the user. WAITS for the user's yes on the head and the pick smooth / stepped cloth. Nothing carried to other fighters or tiers. No phone has seen any of it. Behind it: Redmi baseline (its USB link broke off at 14:33 on 2026-12-25), look bench, stutter causes, five-fight run (parked), new base APK.
- iPad: the user installs the IPA with iLoader and an Apple ID of their own; look, sound, feel and speed on a real iPad are open (last rows of the phone checklist).
- Redmi: the game is up to date; the benches `looks` (decides whether Ink v2 becomes the default), `pace` and `scale` wait for more than 40 % battery. Feel of vibration, sound, buttons, juggle camera and teaching fight: the user.
- Relay: the match between two phones passed, the login steps are with the user (`relay/README.md`); no deploy without the user's yes.
- Still open from before: review of the seven new fighters, deploying the relay (`relay/README.md`); queued l (VISION_GAP top-10 without user input), m (slice scene + stills compare), n (state + Drive note).

## Next 5 (see `docs/BACKLOG.md`)
1. Redmi over 40 %: `bash tools/bench_looks.sh looks <serial>` and the default look; `remote_bench.sh --passes 2` and `tools/stutter_report.py`: top 3 causes with proof, then the fixes (1% low 40+)  2. Relay deployed (the user logs in, no deploy without a yes), then ONLINE over the internet, one phone on mobile data  3. The user against the bot again: `bash tools/bot_match.sh <Redmi> <iQOO> --human`, the ATK report says where a blow got lost  4. User: feel of hits, sound, buttons, juggle camera; somebody new plays the teaching fight; the two questions in the backlog's F2 row  5. iPad: install, the iPad rows of the phone checklist

## Known bugs / flaws
- iPad: no rooms by name on the same Wi-Fi (Apple gives broadcasts to paid accounts only; the automatic code goes straight to the address), GPU ms always 0 (Metal), and a free signature ends after 7 days.
- Every APK up to bdaa38d: a patch that makes the game fail at the start is not dropped after two tries (the count was always read as 0). Repaired in `ota.gd`, reaches phones with the next APK; until then only the rehearsal before each patch protects them.
- iQOO: its cracked screen touches itself in one corner, so the bot plays there.
- A tap the full queue drops still gives ink.
- When a pillar comes between lens and fighters in a high juggle the camera has to jump inwards (seen once in 24 bot fights).
- The developer tabs and the tuning rail have rows of 27 to 29 dp; everything a player uses is 48 dp or more.
- The bench gate leans on this PC's profile: with an empty one two checks of perf_test fail (VRM outline drops pixels in open sleeves by design).
- Redmi: 1% low 26 fps against the 40 target; no first-use hitch is left in the worst list, what remains is steady GPU load in GOTHIC_ECLIPSE and the feint-break frame (49 ms).
- Fixed 2026-12-24: the rival's RIPOSTE and HYPER-ARMOR counters hit the player now (`rival_counter_mult` 1.5), so mashing is punished in solo.
- PvP: thrown spells are not simulated on the other phone; a cast counts as one 65-damage blow in arm's reach, as before.
- Ink-Vein Oni and Eclipse Sovereign are rough box models.
- Varkhen: face paint shapes are hard polygons; bandaged forearms hidden in the guard pose.
- In game every VRM is fitted to the hero's head height, so Varkhen's 1.80 m shows as adult proportions, not extra height.
- VRM first-person hands are pale fists with long forearms (bell sleeves of the test model).
- Block G over the 5% GPU limit with constant beats (bench bot only).
- Ink Comic: dark cloth is near-black in both bands by spec, so its folds read only through the bone rim and the hatch.
- Redmi: `restricted_networking_mode` was 1 (OTA failed); set to 0 on 2026-12-21. If it returns, no in-game network works.

## Phone numbers
- 2026-12-25, started by the user by hand (apk-bdaa38d + patch 6ba9087, Ink v2 ON, 20 s per arena; Ink Cathedral / Megastructure / Gothic Eclipse):
  Redmi LOW, THIRD person, 23 % battery, 32 C: 55.7 / 59.6 / 68.6 avg, 28.3 / 26.8 / 30.5 1% low, GPU 14.9 / 13.4 / 11.2 ms (Gothic at 0.55), worst frame 46 ms: every arena over 50.
  iQOO ULTRA at scale 1.0, first person, other apps busy meanwhile: 76.2 / 88.4 / 88.0 avg, 32.6 / 37.8 / 36.7 1% low, GPU 7.8 / 6.7 / 7.0 ms, worst frame 37 ms.
  Every Redmi result before this one was first person: do not set them against each other (the benchmark pins its view since this block).
- 2026-12-25, matches over the laptop's relay and the USB cables: Redmi against iQOO, bots, two rounds: ping 25 ms (slow 43, worst 67), 1096 of 1097 packets, no disconnect, 0 script errors, both KOs agreed within 43 ms, health the same 99.7 % of the time, a fighter's picture 0.1 m from the real place once 40 ms of way are taken out; Redmi about 53 fps while fighting, iQOO never under 91. A person on the Redmi, 5 minutes, three KOs: the same.
- 2026-12-25: the Redmi's look bench waits for the battery. PC (LOW, 2400x1080): Current / Ink v2 without edge / Ink v2 0.47 / 0.46 / 0.48 ms in Ink Cathedral, 0.49 / 0.50 / 0.51 in Gothic Eclipse.
- 2026-12-24: no phone was connected; Ink v2 on the Redmi is not measured. PC (T2000, 1200x540): LOW Varkhen Current / Ink v2 2.00 / 1.98 ms, HIGH 2.6-3.2 / 2.6-3.1 ms.
- Newest bench-results file is still I2220_315ca0c (2026-12-17); nothing newer from the phones.
- Redmi M2101K6P LOW (48fa203, 2026-12-23): 51.9 avg / 26.1 1% low / GPU 16.40 ms, worst frame 49 ms (156 on 2026-12-22, 73 before the letters were warmed). Five runs of the night with fighters mixed: 51.7-56.5 avg. Target 55 / 40: average close, 1% low missed; GOTHIC_ECLIPSE is the slow arena (GPU 19 ms).
- Redmi M2101K6P LOW (fab85a5, 2026-12-22): 51.2 avg / 24.4 1% low / GPU 15.27 ms, worst frame 74 ms (was 156).
- Redmi M2101K6P LOW (0f1e1c8, 2026-12-22): 51.9 avg / 21.8 1% low / GPU 15.25 ms (cbe073f, before the LOW arena shader: 41.0 / 18.0 / 21.26); target 55 / 40: average close, 1% low missed.
- Redmi A/B (0f1e1c8, five rounds): LOW arena shader saves 4.5-6.5 ms, render scale 0.55 (`low_scale_055`, off) would save 2.3-3.4 ms more.
- Redmi A/B (781ae03, LOW, noise up to about 1.3 ms): arena drawing 6.1-8.6 ms, simple fighter shading saves 0.5-1.2 ms, beat grades 0.8-1.6, occluder fade -0.4..1.1 (inside noise), motes + shafts + sky paint nothing measurable.
- iQOO I2220 ULTRA 120 Hz (315ca0c): about 97-102 avg / 39-42 1% low / GPU 6.3-6.5 ms, 14.6-15.7% late frames (pacing, not GPU); target 120, missed.
- PC (Quadro T2000, 1200x540): Ink Comic off/on HIGH 2.42 / 2.30 ms, LOW 1.75 / 1.62 ms. TPP idle HIGH / LOW / Ink Comic (eye pass): Varkhen 2.86 / 1.93 / 2.78 ms (17,145 / 5,539 tris, 11 draws), Zevrik 2.72 / 1.90 / 2.64 ms (15,902 / 5,490 tris, 9 draws), Kharzul 2.86 / 1.98 / 2.79 ms (18,613 / 5,955 tris, 9 draws), Dromak 2.80 / 1.95 / 2.71 ms (17,757 / 5,438 tris, 9 draws); sample HIGH 2.67.

## Locked rules
- Branch `Pinkypoopoo-patch-1` only; never main; no rebase; only Claude Code pushes it; `verify.sh` green before every commit.
- No post-processing passes, no new CanvasLayers, no 9th tab; every tunable in `combat_data.gd`; zero GDScript warnings; TAB indentation.
- Godot 4.7.1 Mobile + Jolt, 60 physics ticks, interpolation on; no PhysicalBone3D.
- Budgets: VRM fighter <= 20k tris HIGH / 6k LOW / 12 draw calls; Block G effects <= +5% GPU vs Block O.
- Reference frames in `art/reference/` are private study only; the Block S reference artist is never named. Roster sheets in `docs/roster/` never ship.
