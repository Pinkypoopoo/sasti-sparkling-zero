# Phone checklist: everything built on 2026-12-15 (Blocks X, O, G, D)

Nothing below has run on a phone yet. Every item is PENDING PHONE in `AGENT_HANDOFF.md`.
Build: `Pinkypoopoo-patch-1` at the commit that added this file; APK `build/ssz-debug.apk` (30 MB).

## 0. Install the APK
1. **PC to phone with USB debugging:** `~/Android/Sdk/platform-tools/adb install -r build/ssz-debug.apk`
   (`adb devices` first; allow the prompt on the phone). Or **copy the file** to the phone and tap it
   (allow "install unknown apps" for your file manager).
2. The app is "Sasti Sparkling Zero" (`com.pinkypoopoo.sastisparklingzero`). It has its **own save
   folder**: tuning, calibration and presets from the Godot editor app do not carry over.
3. It is a debug-signed build. Installing over a previous copy of itself keeps its data.
4. Open it once, **leave it alone on the first launch**: a small "tuning... tap to skip" tag shows
   for about 12 s while it picks tier, scale and frame cap for the phone (do not tap it).
   A toast "Tuned for <model>: ..." says what it chose. **Write that line down.**

## 1. Both phones: 5-minute smoke test (Block X + G + D)
Do these in any region, rival ON.
- [ ] **View (X):** walk toward the rival: view turns first person at about 4 m (floor rings show),
      third person again past about 5.5 m. No switch in the middle of an attack or dash.
      Tap the view button = locks FPP/TPP; long-press = back to AUTO. Overlay line `view: ...` agrees.
- [ ] **Grades (G):** a clash goes grey with grain, a knockout goes crimson, an ultimate goes violet,
      a super parry goes ice blue. Each cut is instant, lasts 1-2 s, then the normal colours return
      (also after changing region). Tab 5 > "GRADES": pick one, tick "Show this grade", move a slider.
- [ ] **Camera shots (G):** big moments give a short push-in / dutch tilt / low angle / top-down.
      Tab 8 "Camera drama" 0 = none; first person never leaves the eyes (it only tilts/zooms).
- [ ] **Speed tunnel (G):** white streaks at the screen edges while dashing; none on LOW.
- [ ] **Wall slam (G):** knock the rival into the arena edge (stone ball at full charge does it):
      crack in the wall, dust and rubble, rival pinned about 0.4 s. Cracks fade in about 10 s.
- [ ] **Blood (G):** ink drops and floor pools on hits; Tab 8 "Blood: crimson" toggles the colour,
      "Blood level" 0/1/2.
- [ ] **Elements (D):** left WEAVE orb, thumb down then flick: UP fire, DOWN stone, LEFT water,
      RIGHT air. Quick flick = small fast shot. Hold longer (before or after the flick) = bigger,
      faster, costs more mana; the charge orb at your left hand grows (check first person too).
      Three visible form changes while holding. Fire burns and explodes when charged, water slows,
      air staggers (and pulls when charged), stone breaks guard and throws. Tab 8 "Magic: 0 Runic
      weave / 1 Elements" = 0 brings the old weave back.

## 2. iQOO 12 (the fast phone): the numbers that matter
Phone cool, battery above 50 %, brightness fixed, Do Not Disturb, run each test after a 10 min rest.

**A. Refresh rate and normal play (Block O)**
- [ ] Settings > Display > refresh rate = 120 Hz (or "highest"). Open the app, turn on Tab 8
      "Performance Overlay" (or 3-finger tap). Note the Hz the overlay shows and the `adapt` line.
- [ ] Play a fight for 2 minutes in Gothic. Screenshot the overlay (fps, gpu ms, scale, cap).

**B. Benchmark (once in the APK, once in the Godot editor app)**
- [ ] Tab 8 > **RUN BENCHMARK (60 s per region, 3 regions)**. Do not touch the phone. ~3.5 min.
      Screenshot the results card. **Acceptance: ULTRA avg >= 110 fps, 1% low >= 50 fps.**

**C. Heat test (Block O)**
- [ ] Tab 8 > **15 MIN SUSTAINED (heat test, adapting on)**. Screenshot the card (one row a minute).
      **Acceptance: never below a stable 90 fps for 15 minutes** (60 fps is the fallback if Android
      refuses 90 Hz; it counts as a miss and must be reported).

**D. What each new effect costs (Block G regression, over 5 % limit on the PC bot run)**
- [ ] Tab 8 > **A/B FEATURE COST (about 13 min ...)**. Screenshot the card. Look at the rows
      **beat grades, speed tunnel, blood + wall slams, camera shots**: median GPU ms saved.
      If *beat grades* saves more than about 5 % of GPU time, tell me; the options are default-off
      on LOW or shorter beats.

## 3. Redmi Note 10 Pro (the slow phone)
Same rest and settings as above.
- [ ] First launch tuning toast: write down the tier and scale it chose (expect LOW, scale about 0.65).
- [ ] **RUN BENCHMARK** (APK and editor app). **Acceptance: LOW at 0.65 scale avg >= 55 fps,
      1% low >= 40 fps.** Screenshot the card.
- [ ] **A/B FEATURE COST**, same four new rows as above. The sky and floor should look flatter
      (cheap shading) but not broken.
- [ ] Play 5 minutes: it should stay playable, grain absent, no streaks, grades still cut.
- [ ] Optional: **15 MIN SUSTAINED** (the governor lowers scale, then cheap look, then the frame cap).

## 4. Settings you might want to change after playing
| Feels wrong | Tab 8 slider |
|---|---|
| Camera shots too wild | Camera drama (0.8 now) |
| Slams too rare / too common | Wall slam: from knockback speed (7 m/s) |
| Casts too slow to charge | Magic: hold for full intensity (1.6 s) |
| Elements too weak / strong | Magic: damage, mana, size and speed per element |
| Beats cost too much | `fx_beat_grades` off, or shorter beats in Tab 5 (moments.json seconds) |

## 4b. Anime fighter (VRM), Block V
Tab 8, section Look: **Fighter model** 0 procedural / 1 VRM (default 0). The test model is a CC0 VRoid sample.
- [ ] Flip to 1 on the iQOO: the player becomes the anime girl at once (rivals change at the next duel reset or region change). Idle, run, dash, jab, guard, hit, KO: do the moves read right?
- [ ] First person (stand close to the rival): hands are the model's sleeves, not fists. Acceptable or too messy?
- [ ] Hair and skirt sway: walk, stop, dash, teleport through a gate. No whipping after a teleport.
- [ ] Redmi (LOW tier, 6k-triangle model, rigid hair): run **BENCHMARK** once with Fighter model 0 and once with 1, send both cards. PC cost was +0.1 to +0.3 ms GPU, so a drop of more than 2 fps on the Redmi is worth reporting.
- [ ] A/B row: **VRM hair/cloth spring joints** 24 vs 0 on the iQOO MID/HIGH tier. Any fps change?
- [ ] Hair rim (Tab 8 VRM hair rim, 1.8): too bright or too faint?
- [ ] Block V2: **VRM colour** 0/1/2 (default texture vs palette): which do you prefer? On the Redmi (LOW tier, 1024 atlas) any texture shimmer or a visible fps drop between 1 and 2? (PC: +0.67 MB VRAM, no GPU change.)
- [ ] Fists: guard, jab, hook, uppercut and the smears should show closed fists, casting should open the hands. First person: both fists low in the corners; adjust **VRM first person: arms down / arms out / hand size** and **VRM fists: finger curl** if they sit wrong.
- [ ] Outline: look at the hair and sleeves, is the ink line still unbroken where it matters? (Inner hair strands and small accessories no longer have one.)
- [ ] Do not make VRM the default yet: send the numbers first, then it can become the default.

## 5. What to send back
Screenshots of: the tuning toast, the benchmark cards, the sustained card, the A/B cards (both
phones), plus one line on how the view switch, the grades and the element casts felt.

## Notes
- The Android command-line tool I installed sends usage metrics by default; I never called it
  directly. If you do, add `--no-metrics`.
- The reference frames (`art/reference/tunnel_fight/`) stay private on the PC. The APK was checked
  for them: none are inside. Style Match sheets live in the same ignored folder.
- Not built: Block G-d (road-tunnel arena). The PC benchmark left no room (see the handoff).
- Known open items: pillar see-through squash does nothing since F1.5; Redmi numbers for Blocks P/X
  are still the old ones.

## Block P2 (performance) - rows for the new APK
- [ ] Redmi LOW benchmark: targets avg >= 55 @60Hz, 1% low >= 40, worst < 70 ms (was 54/43/39 avg, 16-19 1% low). Note the card line "refresh: asked ... screen now ... Hz": did the Redmi switch to 90/120 Hz?
- [ ] HUD draws on the card (was 80-90): target <= 20. LOW should show "outline 0".
- [ ] Redmi A/B run (Perf HUD > A/B): send the card; it ranks the real Adreno costs (the PC cannot).
- [ ] Tab 8 "LOW tier: render scale 0.55": benchmark with it on and off, compare sharpness vs fps.
- [ ] iQOO Gothic: any frame > 50 ms now? If one shows, the spike line now carries script/engine/GPU ms, memory and "OS: app paused/focus out" to tell a game stall from an OS pause.
- [ ] Optional experiment: install `build/ssz-compat.apk` (SSZ Compat, GLES3 renderer) next to the main app, run the same Redmi LOW benchmark, send both cards.

## Block M: LAN PvP, two phones (iQOO hosts, Redmi joins) - PENDING PHONE

Install the new APK on BOTH phones (older APKs had no network permission and cannot do this at all).
When Android asks to allow network / nearby devices, allow it.

1. Put both phones on the SAME network: the same Wi-Fi (same band, 2.4 and 5 GHz of one router usually work, but a guest network or
   "AP / client isolation" does not), or turn on the iQOO's mobile hotspot and join it from the Redmi (this is the fallback; it always works).
2. iQOO (host): menu -> `ROOM / PVP` row (the PvP lobby opens and the fight pauses). Type a room code (default is `SZ` + the last number of its
   IP address) and, if you like, tick the password lock. Tap host. The status line now shows `HOSTING ROOM 'X' [OPEN] at 192.168.x.y:7778`.
   That address is the host IP. If it shows "no Wi-Fi or hotspot address", Wi-Fi/hotspot is off.
3. Redmi (join): same menu row, type the same code (and password), tap `[ JOIN ]`. The code `SZ148` also works without the host being "seen":
   it points at `<your subnet>.148`. Within a second the status line says `CONNECTED TO ROOM 'X'! LIVE PVP ACTIVE` and the lobby closes itself.
4. Check: both fighters see each other move; a punch that lands takes HP off the other phone (HP bars agree); at 0 HP both show the round end;
   `[ REQUEST REMATCH ]` on both phones starts a fresh round (either phone may tap first). While linked, opening the lobby does NOT pause the fight.
5. Error texts you may see (and what to do):
   - `ACCESS DENIED - WRONG PASSWORD!` -> retype the password.
   - `No answer from room 'X' (...)` -> the phones are not on one network, client isolation is on, the code is wrong, or the host closed its lobby.
     Fix: same Wi-Fi band / same network, router "AP isolation" OFF, or use the iQOO's hotspot.
   - `Room 'X' was seen but did not answer` -> the host lobby closed, host again.
   - `Network socket failed (error N)...` -> the app has no network permission or another app holds port 7778: reinstall the new APK, allow network, restart.
   - `No network address on this phone` -> Wi-Fi is off.
6. Report back: did the link come up (yes/no, which network type), HP parity after 3 hits, KO + rematch worked, any error text shown.

## Remote bench (Wi-Fi ADB), one-time check
- [ ] Setup in `docs/REMOTE_BENCH.md` (pair once). `bash tools/remote_bench.sh --connect <ip:port> --seconds 10` on the Redmi:
      it must launch the game by itself, finish, and print a summary with tier LOW. Then the same on the iQOO with `--tier HIGH`.
      If it prints "could not pull a valid result", send `bench/<device>/<date>.log`.

## Q1 wave 1 (FPP + clarity), iQOO 12 first
- [ ] **Build id:** bottom-left of the HUD says `build <hash>`; match it to the APK tag in your footage notes.
- [ ] **Dome:** first person, walk up to the rival, look down: no dark torso dome (target <= 20% of the screen; PC measured 4-11% at 16:9 and 20:9).
- [ ] **Yellow flash:** Phase II awakening in first person: no yellow screen. In third person the dome and the flame column are smaller (Tab 8 `fx_dome_max_scale`, `fx_flame_aura_width`).
- [ ] **View switch:** no black blink; a short FOV whip (Tab 8 `cam_whip_s` 0.12, `cam_whip_fov`). Hold WEAVE: the view does not flip to third person mid-cast.
- [ ] **WEAVE in first person:** both arms stay in view; the orb sits in the palm (midpoint for a two-hand cast) and a released spell starts at least 0.9 m ahead (`magic_release_fwd_m`).
- [ ] **Giant yellow shards:** NOT confirmed fixed. Watch heavy strikes and Phase II; note the HUD build id and the time if it still shows.
- [ ] **Minimap** shows with the Tab 8 toggle ON and the Dev HUD OFF. **VICTORY** shows alone for 1.6 s (`ui_victory_s`), then the rank card.

## Q1 wave 2 (FPP + clarity)
- [ ] FPP: sleeve ends read as closed dark cuffs, no see-through tube, no thick ink ring at the cut (sliders `fpp_sleeve_cap_m`, `fpp_outline_taper_m`, `fpp_outline_taper_min`).
- [ ] Void Wanderer cloak: no black scribble seams on the inside of the capelet tiers.
- [ ] `[ TUNE ]` freezes the duel while open; with `tuner_pauses_combat` OFF the rail docks left and ATK / JUMP stay clear.
- [ ] CLANNG! sits above the ART bar; BENCH / A-B card text is not cut off on the iQOO and the Redmi.

## X2 items 3-8
- [ ] FPP punch spam: no stretched yellow triangles tearing across the view (`fpp_smear_len`, `fx_lens_clear_m`).
- [ ] Walk the camera into / along pillars in FPP and TPP: never a grey screen (`cam_clear_m`).
- [ ] FPP lock-on walk-around and circling: the rival stays in the central 60% (`cam_lock_center`), no side arrow while locked.
- [ ] Forearms read slimmer; punches bend the wrist smoothly.
- [ ] Open the PvP lobby, a modal or the benchmark card: the duel stands still; the card closes the lobby first.

- [ ] OTA (first OTA APK): boot shows "Checking for updates" then the game; after `tools/export_patch.sh` the next start shows "Update <commit> (X MB)", UPDATE installs it, bottom-left reads `apk <a> + patch <b>`; Tab 8 CHECK NOW / ROLL BACK work; airplane mode boots normally.
- [ ] OTA-2: with Tab 8 auto_update ON, after `tools/export_patch.sh` the next start shows only a thin "Updating... X%" bar, then the game, bottom-left shows the new patch; OFF brings the UPDATE / LATER prompt back; airplane mode boots silently.
- [ ] A4: jab / cross / hook / cleave read as held drawings with strong anticipation + follow-through; Tab 8 a4_hold_*, a4_key_pose, a4_smear, a4_impact_frames A/B; heavy hits freeze for 1-2 frames; shadow does not crawl while a drawing holds.

## 2026-12-24: looks, new fighters, online, counters
- [ ] Redmi after the patch: Settings say GRAPHICS LOW by themselves (once; a later choice stays).
- [ ] Pause menu LOOK: one tap changes Current / Ink v2, survives a restart. Fighter select > COMPARE LOOKS: the same fighter twice, runs smoothly on LOW (else Tab 8 `menu_compare_flip`).
- [ ] Bench LOW in both looks (`ink_v2` off / on), same fighter: average, 1% low, GPU ms.
- [ ] Saevra, Ilyth, Othren, Neris, Rhaziel, Maelith, Ismere: face, cloth, one full string, heavy, dash; first person shows gloved hands.
- [ ] Mash blindly at the rival: his counter hurts you, not him; guard, dash or parry answers it.
- [ ] After the relay is deployed: two phones, ONLINE, one on mobile data: create, code, join, fight, flight mode for 3 s mid-fight, rematch, leave.

## 2026-12-25: Block F1 "Make it felt"
- [ ] Vibration: a light hit ticks, a heavy one is longer, a parry is two ticks, a KO short then long; Settings VIBRATION off = none. Too weak or too strong: Tab 8 `haptic_strength`, `haptic_*_ms`.
- [ ] Hitstop 6 / 12 / 15: blows have weight, the three-tap string does not feel slower (measured: equally long).
- [ ] Tap fast while the rival hits you: your next blow comes out right after the stun. Mashing gives 1-2-3, 1-2-3.
- [ ] Sound on the phone's own speaker and on headphones: whoosh, then crack + thud; blocked blow, parry, dash, spell, KO, menu tap all differ; nothing cuts another off. Music in the menu and in each arena, loops without a gap, dips on heavy hits and the KO. Settings EFFECTS / MUSIC.
- [ ] `bash tools/bench_looks.sh looks <serial>`: Current, Ink v2, Ink v2 + linear tonemap on LOW (decides the default look). `strokes`, `pace`, `scale` likewise.
- [ ] Ink v2 in the dark parts of all three arenas: hair, shoulders and hems stand out.
- [ ] Gothic Eclipse on LOW: softer picture acceptable? (Tab 8 `low_scale_055` off = as before.)
- [ ] Settings FRAME RATE offers 40 on the Redmi (120 Hz): does steady 40 feel better than an uneven 50-60?

## 2026-12-25: Block F2 "Make it playable"
- [x] FIRST: the new base APK over the old one: `adb install -r build/ssz-debug.apk`, or download it on the phone and tap it (never uninstall: the save lives in the app). Redmi, 2026-12-25: save and settings identical by checksum, the old patches dropped, the new one came by itself.
- [ ] Then the F1 rows above: `bench_looks.sh looks`, `pace`, `scale`.
- [ ] ATK pad: a long, slow swipe is one blow; four quick swipes are four; three taps are the string; holding only blocks.
- [ ] Come down on the rival's head, and let him come down on yours: whoever is on top slides off at once. Same with two phones.
- [ ] Juggle the rival high while locked on: both stay in the picture, nothing jumps, nothing makes you dizzy. Off: Tab 8 `cam_juggle_max_m` 0.
- [ ] Blows you take vibrate, a heavy one longer; burning does not.
- [ ] Buttons: every one is easy to hit, none under the camera hole. SETTINGS > BUTTONS: drag, SIZE, OPACITY, RESET; close the game and open it again: still there. ART's left half no longer makes you jump.
- [ ] Teaching fight: comes by itself at the first start, SKIP works, HOW TO FIGHT in the main menu plays it again. Let someone play it who does not know the game: where do they stop? How long does it take (planned: about 90 s)?

## 2026-12-25: two phones in one match (docs/REMOTE_BENCH.md)
- [x] Both phones on USB with the same patch, unlocked: `bash tools/bot_match.sh <serial 1> <serial 2>` ends with MATCH_AGREES (2026-12-25, Redmi and iQOO, two rounds: ping 25 ms, nothing lost, 0 script errors).
- [ ] The same with `--human`: you on the first phone. After a KO tap REMATCH. Do blows land when they look like it? Does the other fighter move smoothly? (Played once on 2026-12-25: both phones agree on three KOs, but no strike came from the person; taps placed on the Redmi's ATK button do land.)

## 2026-12-25: iPad test build (install: docs/IPAD.md)
- [ ] It starts, full screen, landscape, and turns over when the iPad is turned over. Bottom left says `ipa <commit>`.
- [ ] First start: leave it alone for 12 s ("tuning..."), write down the line it shows (tier, scale, Hz).
- [ ] Same place, same fighter as on the Redmi: colours, outlines, sky, floor, spells, rubble. Anything black, missing or flickering: a screenshot.
- [ ] Sound with the side switch / silent mode off and on. Thumbs reach ATK, JUMP and WEAVE (else SETTINGS > BUTTONS).
- [ ] Leave the app for a minute and come back: it goes on, music too. Benchmark (Tab 8): the card, GPU ms reads 0 there.
- [ ] Two players, same Wi-Fi: allow "local network", then the automatic code SZ... in both directions.
