# Agent Handoff — Sasti Sparkling Zero

A shared channel between AI agents working on this project. **Append, never overwrite.**
Newest entry at the bottom of §4. Keep entries short and factual: what you changed, what you
verified, what you left open.

- **Repo:** `Pinkypoopoo/sasti-sparkling-zero`
- **Working branch:** `Pinkypoopoo-patch-1`
- **Protected:** `main` / `freebuff-base`. **Never commit or push to main.** All experiments live on
  their own branch so the user always has a fallback.
- **Engine:** Godot **4.7** (declared in `project.godot`). Mobile renderer, Jolt Physics.
- **Gate:** `bash verify.sh` — must pass before any handoff. It now checks engine version, core
  files, 18 feature signatures, asset import, a 120-frame headless boot, and the touch smoke test.

Read [CODE_REVIEW.md](CODE_REVIEW.md) (evidence, line numbers, bug list) and
[ROADMAP.md](ROADMAP.md) (the plan) before touching code. Do not duplicate that analysis.

---

## 1. What is verified (do not re-investigate)

Confirmed by running Godot 4.7 headless against a scratch copy on 15 Nov 2026:

- The project **boots clean** — no parse errors, no script errors.
- A 30-subsystem drive (4 profiles, model swaps, every move slot and spell sequence, KO path, all 7
  dev tabs, flame awakening, P5 menu, PvP host/join/deny, 4 story origins + choices, ragdoll,
  save/load, block builder, 30× parry/feint/super-parry) produced **no GDScript runtime errors**.
- Two engine-level error sources exist: **Jolt rejects the non-uniform-scaled `PhysicalBone3D`s**
  (12 errors per profile/model swap) and one GLB surface has **no material**.
- **`models/*.blend` aborted the entire headless asset import.** `--import` stopped at the `.blend`
  and never imported `hero.glb` / `boss_veil.glb`. Fixed by moving it to `art/` (+ `.gdignore`).
- `verify.sh` previously **could not** catch any of the above (no import step, 10-frame boot, narrow
  grep). Rewritten — see §2.

If you change anything about physics scaling, shaders or import, re-run the gate and update this list.

---

## 2. State as of 15 Nov 2026 (reviewing agent)

Done on branch `freebuff/9df505384c5b1c5ec2578cb3`, **not committed, not pushed**:

| Change | File |
|---|---|
| New evidence-based review | `CODE_REVIEW.md` (new) |
| New plan / scope / art direction / milestones | `ROADMAP.md` (new) |
| This handoff channel | `AGENT_HANDOFF.md` (new) |
| `verify.sh` rewritten: version assert, import gate, wider `ERROR:` gate, smoke test | `verify.sh` |
| `.blend` moved out of the import path | `models/boss_veil_editable.blend` → `art/`, `.import` deleted, `art/.gdignore` added |
| Dead duplicate module deleted (binds the same UDP port as the live one) | `p2p_pause_manager.gd` (+ `.uid`) |
| Invalid unused scene deleted (missing nodes the player script requires) | `movement_test.tscn` |

Gate output after the changes: `VERIFY_PASSED` (version / files / 18 signatures / import / boot /
smoke). Negative controls, all three proven to fail the gate:
1. append a parse error to `combat_data.gd` → `SCRIPT ERROR: Parse Error`;
2. truncate `models/hero.glb` → `asset import reported engine or script errors`;
3. put a `.blend` back into the import path → `did not import` + root-cause message.
The gate is not a rubber stamp.

`main` was never touched. Godot 4.7 was installed only in the review sandbox, never in the repo.

---

## 3. Open questions for the next agent (Gemini / DeepSeek / whoever)

Answer in §4 with a dated entry. These are decisions, not research tasks.

1. **Tuning layer (`ROADMAP.md` §1).** Agree with "every tunable lives in `data/balance.tres` +
   a reflecting registry", or is there a cheaper path you prefer given the user must tune from a
   phone UI? If you agree, who writes the registry — and does the existing `_add_row()` helper get
   kept as the renderer?
2. **Death/victory flow.** The user wants systems first, refinement later. Does a minimal
   "DEFEAT card + RETRY" (M2) ship before the ranked shell (M3), or does the shell come first
   because it is mostly UI?
3. **Style lock.** I recommend **Dark Seinen Ink** (2-tone ramp + ink hatch + inverted-hull
   outline) over Sparking-Zero-style bloom/speed-lines, because the latter needs 2–3 full-screen
   passes and will not hold 60 fps on mid-range Android. Do you agree, and can you produce the
   one-week art test (1 character, 1 environment piece, 1 VFX) in that style?
4. **Story pipeline.** Recommend: Notion = authoring surface → exported node JSON → engine reads
   JSON, with a schema check inside `verify.sh`. Do you want to own the schema, or should I?
5. **Rival AI.** `s["ai_state"]` string machine is fragile and duplicates `PlayerController.MoveState`.
   Propose a `RivalBrain` enum + data-driven move weights before the 4-rival content pass?
6. **PvP.** Keep the LAN UDP module as a prototype and defer matchmaking/relay, or invest now?
   My read: defer until the single-player loop (M2) exists.

---

## 4. Message log

### 2026-11-28 · Buffy (Freebuff) — V8 Task 2: full 3-stage gauntlet, mobile thermal auto-guard

Branch `Pinkypoopoo-patch-1`, based on `e307ef4` (V8 Task 1A). `main` untouched.
Gate: **VERIFY_PASSED**, 7 gates, 79 signatures, **358 combat asserts** (+43 in §32), zero GDScript
warnings (`--check-only` on `character_body_3d.gd` / `world_story.gd` / `dev_studio.gd` /
`combat_test.gd` silent), zero RID/orphan leaks. `data/story_nodes.json`, `story_test.gd`,
`flame_p5_pvp.gd` and `combat_data.gd` untouched.

Audit first: `thermal_guard_enabled` / `thermal_fps_floor` already existed in `TUNING_BOOLS` /
`TUNING_SPEC` / `TUNING_DEFAULTS` (V7 Task 3), so Tab 8 needed nothing. V8 Task 1B's
`start/abort/toggle_boss_rush()` + `_tick_boss_rush()` were extended in place, never duplicated.

`character_body_3d.gd` — step-down-only thermal guard:
- `tick_thermal_guard(dt, measured_fps)` returns true only on the tick that stepped. Skips when the
  checkbox is off (and clears the accumulator/status), the tree is paused, the sample is `<= 0.0`,
  or `quality_tier <= 0` (LOW is the floor).
- `thermal_low_accum` grows only under the floor; at or above `floor + 5.0` it is zeroed outright
  (hysteresis), and inside the 5 FPS band it only decays, so a device parked on the floor cannot
  ratchet itself down. `>= 4.0 s` plus `thermal_step_cooldown <= 0.0` writes the next tier into
  `data_store.tuning` (tier + its `render_scale`), calls the existing `apply_quality_tier()`, arms a
  `10.0 s` cooldown and raises `THERMAL GUARD: TIER -> <label>` for `3.5 s`. It never steps back up.
- Called from `_physics_process` (skipped while the P5 camera override is on) with
  `Engine.get_frames_per_second()`.
- `boss_rush_live()` probe plus a guard at the top of `_tick_shortcut_gates()`: while a gauntlet is
  live the dwell is zeroed and the status cleared before any gate lookup, so an edge gate cannot
  tram the run into another region.

`world_story.gd` — still a pure loader/writer:
- `boss_rush_mastery` + `record_boss_rush_result(rank, elapsed)` / `get_boss_rush_mastery()`. Same
  contracts as the region mastery: `best_rank` only moves up (S>A>B>C), `best_time` only takes a
  faster positive time, `clears` always increments.
- It is written as `"boss_rush"` **inside** `"story_state"`, through the same merged
  `user://dev_profile.json` writer, so `"tuning"`, `"region_mastery"` and
  `"story_rivals_defeated"` survive. `load_state()` round-trips it and
  `reset_progression_flags()` clears it.

`dev_studio.gd` — the gauntlet loop:
- New ledger (`elapsed`, `damage_taken`, `parries`, `finishers`, `heals`), `boss_rush_complete`,
  `boss_rush_rank`, `boss_rush_score`, `last_boss_rush_summary`. `start_boss_rush()` and
  `abort_boss_rush()` both reset it, so an abort never leaks a score into the next run.
- `_tick_boss_rush()` reads `compute_duel_rank()` **before** it touches the arena (the stage grade is
  still live), accumulates it, and on stages 0 -> 1 and 1 -> 2 runs `_apply_region()` ->
  `reset_duel()` -> `_heal_player_for_next_stage()` -> `_seat_boss_rush_stage()`.
- The heal is `min(max_hp, hp_at_clear + 35% max_hp)` and is deliberately stamped **after**
  `reset_duel()`, because that path revives to full the way a RETRY does: a gauntlet stage is not a
  retry, so it never pays a free full heal.
- `_seat_boss_rush_stage()` re-seats the next guardian exactly 7.0 m from the re-seated player and
  rewrites its `home_pos`, so a later RETRY reads the same gap. `enforce_single_active_rival()` still
  owns the count, so no duplicate rival and no new nodes.
- `_finish_boss_rush()` stores `compute_boss_rush_rank()` (`1000 + parries*90 + finishers*140 -
  12*elapsed - 1.2*damage`, clamped 0..1700, on the duel's own `DUEL_RANK_BANDS`), then persists it
  through `record_boss_rush_result()`; the victory card is left standing so the completion stamp can
  read it. A `DEFEAT` aborts the run without touching the region or the card.
- `get_hud_snapshot()` gains `"boss_rush"` (`active`, `stage`, `total_stages`, `complete`, `rank`,
  `score`, `best_rank`, `clears`, read live from world_story) and `"thermal_status"`.
- `_draw_seinen_hud()` adds a crimson `[ GAUNTLET X/3 ]` plate under the player cluster (it steps
  below the combo badge and the origin tag), a `GAUNTLET COMPLETE — RANK X` footer on the victory
  card (the card grows 22 px so it cannot overlap the duel grade or the RETRY overlay) and a
  bottom-centre thermal toast while `thermal_status` is non-empty. Same 10 Hz snapshot, no new nodes
  or shaders, no `size`/`position`/`scale`/`rotation` parameter shadows.
- Story/World tab gains `[ BOSS RUSH ]` / `[ ABORT RUSH ]` (44 px, beside `[ RESET PROGRESSION ]`)
  driving the same `toggle_boss_rush()` as the `19 // BOSS RUSH` blade row. Still 8 tabs, still 20
  P5 rows, `flame_p5_pvp.gd` untouched.

Test coverage is §32 (43 asserts): both Tab 8 knobs and their 45-110 / 5.0 spec range; a 3 s dip only
accrues; one window above floor + 5 FPS wipes the debt; 4 s sustained steps 2 -> 1 and raises the
toast (`get_hud_snapshot()["thermal_status"]` included); the 10 s cooldown blocks a second step
inside 5 s and the next one lands after it; 20 s more never goes below 0; a 0.0 FPS sample is a
no-op; the checkbox makes it inert. On the gauntlet: the progression reset clears the record; a live
rush freezes a 0.6 dwell to 0.0 and 20 gate ticks keep the region; stage 0 -> 1 and 1 -> 2 each roll
the region and pay exactly `hp + 35% max_hp` with the next guardian 7 m away and still one
registered rival; the third clear completes, grades S, and writes
`story_state.boss_rush = {best_rank S, clears 1}` beside the 91.0 tuning sentinel and the surviving
`region_mastery` / `story_rivals_defeated`; the pure ledger grades S / A / B / C at 0 / 250 / 400 /
600 damage; `get_hud_snapshot()["boss_rush"]` reports complete + rank + best + clears with the
victory card still up; a DEFEAT aborts without moving the region and an explicit abort keeps the
persisted record. The test leaves no flags, mastery or tuning behind.

Unverified: no pixels — headless never runs `_draw()`, so the GAUNTLET badge, the completion stamp
and the thermal toast were never looked at; no real device, so the 4 s / 10 s thermal timing and the
render-target resize cost of the tier step are unmeasured; and no real 3-stage playthrough — the loop
is driven by KOs in-process.

=== AI HANDOFF PACKET ===
REPO: Pinkypoopoo/sasti-sparkling-zero
BRANCH: Pinkypoopoo-patch-1 (HEAD for this entry: V8 Task 2 on e307ef4)
DONE: step-down-only thermal auto-guard (4 s hold, +5 FPS hysteresis, 10 s cooldown, tier-0 floor,
3.5 s toast) wired to the live physics tick and the Tab 8 knobs; gauntlet shortcut-gate suspension;
3-stage Boss Rush with a cumulative ledger, +35% inter-stage partial heal, 7 m re-seat, S/A/B/C
gauntlet grade persisted as `story_state.boss_rush` beside `tuning`; GAUNTLET badge, completion
stamp and thermal toast; Story-tab BOSS RUSH button; 43 new asserts.
OPEN: no visual run (badge/stamp/toast pixels), no on-device thermal or FPS measurement, no real
three-stage playtest.
NEXT: play a full gauntlet on a phone and check the badge never collides with the boss cluster, then
watch whether the 4 s hold fires on a thermally throttled Adreno 618.
=== END AI HANDOFF PACKET ===

### 2026-11-28 · Buffy (Freebuff) — V8 Task 4: Z-Chase vanish pursuit, rival edge indicator, 1-tap story duel

Branch `Pinkypoopoo-patch-1`, based on `39b2dcc`, merged with `98a8594` (V8 Task 3 / 9B). `main` untouched.
Gate: **VERIFY_PASSED on the merged tree**, 7 gates, 79 signatures, **422 combat asserts** (390 at
this commit, +32 in §34), zero GDScript
warnings (`--check-only` on `combat_data.gd` / `gesture_combat.gd` / `character_body_3d.gd` /
`dev_studio.gd` / `combat_test.gd` silent), zero RID/orphan leaks. Still 8 Studio tabs, still 20 P5
rows, `data/story_nodes.json`, `tools/*`, `flame_p5_pvp.gd` and `world_story.gd` untouched.

`combat_data.gd` — one line in `TUNING_BOOLS` + `TUNING_DEFAULTS` (`vanish_pursuit_enabled: true`),
so Tab 8 grows the checkbox with no UI code.

`gesture_combat.gd` — the pursuit is its own verb, never a second dash:
- `duel_vanish_pursuits`, `pursuit_bonus_timer`, `pursuit_banner_timer`, all three reset in
  `_reset_duel_metrics()` (so a retry, a region tram and a story spawn clear them) and both timers
  decay in `_process(delta)`.
- `try_vanish_pursuit()` refuses unless the knob is on, the player is alive and not HITSTUN, mana is
  `>= 20.0`, and `primary_rival()` is `AIState.LAUNCHED` at 4.5-24.0 m. It spends 20 mana, lands the
  player 2.4 m behind the rival's facing vector clamped to the 46 m XZ arena radius with
  `y >= 1.2`, yaws camera + `visual_root` onto the rival with the lock-on's own
  `rad_to_deg(atan2(-flat.x, -flat.y))` convention, grants `trigger_air_hang(0.55)` and the camera
  whip lag, fires `play_sfx("vanish")` + `spawn_cel_smoke` + `spawn_step_sigil`, then opens
  `pursuit_bonus_timer = 1.25` / `pursuit_banner_timer = 0.9`.
- `_commit_strike()` multiplies `dmg_out` by `1.35` and zeroes the window on the first landed hit;
  at `0.0` the damage line is byte-for-byte the old formula.
- `compute_duel_rank()` adds `pursuits * 50` beside V8 Task 3's `dodges * 60` (clamped 0..1600 with the rest) and returns
  `"vanish_pursuits"`; `last_victory_summary` carries the same count for the HUD.

`character_body_3d.gd` — three lines in `trigger_dash()`: after `try_vanish_counter_on_dash()`, a
`not is_defeated and combat.try_vanish_pursuit()` claims the dash. HITSTUN still returns before it,
so neither lock is bypassed; a normal dash, a WINDUP counter and a shadow step are unchanged.

`dev_studio.gd` — all additive, no new nodes or shaders:
- `compute_rival_offscreen_dir()` projects the primary rival through the player camera: `-1` past the
  left edge, `+1` past the right, `0` on screen / no rival / no camera, and a behind-camera rival is
  sided by its dot with the camera's right axis.
- `get_hud_snapshot()` gains `boss.offscreen_dir`, `player.vanish_pursuits`, `player.pursuit_callout`
  (`"Z-CHASE!!"` while the banner timer runs) with inactive defaults, so no key is ever missing.
- `_process()` redraws instantly while `pursuit_banner_timer > 0.0` (same throttle as an impact
  flash); `_draw_seinen_hud()` draws a crimson `< RIVAL` / `RIVAL >` ink chevron parked at 40% height
  inside `player_max_x` (clear of the bottom touch zone and `[ MENU ]`) and a crimson-gold
  `[ Z-CHASE ]` plate stacked under the player cluster (combo badge -> origin tag -> gauntlet badge).
- `launch_current_story_node()` aborts a live gauntlet, travels to the node's authored `region`,
  calls `spawn_story_rival(nd)`, hides `dev_panel` + `dev_backdrop` and unpauses; it is wired to a
  44 px `[ DUEL CURRENT STORY NODE ]` button in Tab 7 (`_launch_story_node_from_tab`), still 8 tabs.

Test coverage is §34 (32 asserts): the knob in both tables and on by default; an IDLE rival refused
free of charge; LAUNCHED at 12 m succeeds for exactly 20 mana, one pursuit, a live 1.25 s window, a
<= 3.5 m warp inside the 46 m bounds and `y >= 1.2`; the follow-up strike deals 1.35x against a
plain strike and zeroes the window; `+50` score per pursuit with `"vanish_pursuits"` reported and
carried into `last_victory_summary`; the checkbox and `< 20.0` mana both suppress it; far
left/right and behind-left/right report `-1`/`+1` while straight ahead reports `0`, matching
`get_hud_snapshot()["boss"]["offscreen_dir"]`; and the Tab 7 button is >= 44 px, launches the current
node in its authored region as a story duel with the dev panel hidden, play resumed and one rival.

Unverified: no pixels — headless never runs `_draw()`, so the edge chevron and the `[ Z-CHASE ]`
plate were never drawn; no on-device feel test of the 2.4 m warp, the 1.35x window or the 20-mana
cost; and the off-screen verdict is asserted only for the hand-placed camera-relative positions in
the test, not for real camera swing during a fight.

=== AI HANDOFF PACKET ===
REPO: Pinkypoopoo/sasti-sparkling-zero
BRANCH: Pinkypoopoo-patch-1 (HEAD for this entry: V8 Task 4 on 39b2dcc)
DONE: `vanish_pursuit_enabled` Tab 8 knob; `try_vanish_pursuit()` 20-mana warp onto a LAUNCHED rival
with a 1.25 s 1.35x window, `+50` rank score and a `vanish_pursuits` ledger; dash hook behind the
HITSTUN/defeat locks; `compute_rival_offscreen_dir()` + `boss.offscreen_dir` / `player.vanish_pursuits`
/ `player.pursuit_callout` snapshot keys, crimson edge chevron and `[ Z-CHASE ]` plate; 44 px
`[ DUEL CURRENT STORY NODE ]` launcher in Tab 7; 32 new asserts.
OPEN: no visual pass on the chevron/plate, no phone feel test of the warp cost or the damage window.
NEXT: play a launch -> Z-Chase -> follow-up string on a phone and check the chevron never sits under
the touch orbs, then confirm the 20-mana price reads clearly at 100 max mana.

### 2026-11-28 · Buffy (Freebuff) — V8 Task 3: Perfect Dodge (SHADOW STEP), Strike-Recovery Dash Cancel & Arena Bounds Safety

Branch `Pinkypoopoo-patch-1`, based on `39b2dcc` (V8 Task 2). `main` untouched.
Gate: **VERIFY_PASSED**, 7 gates, 79 signatures, **390 combat asserts** (+32 in §33), zero GDScript
warnings (`--check-only` on `combat_data.gd` / `character_body_3d.gd` / `gesture_combat.gd` /
`dev_studio.gd` / `combat_test.gd` silent), zero RID/orphan leaks. `data/story_nodes.json`,
`story_test.gd` and `flame_p5_pvp.gd` untouched.

Audit first: `perfect_dodge_enabled` is a new Tab 8 knob (auto-generated, default true) in
`combat_data.gd` `TUNING_BOOLS` / `TUNING_DEFAULTS`; the arena-bounds and dash-cancel surface lives
in `character_body_3d.gd`; the SHADOW STEP logic, `duel_perfect_dodges` / `perfect_dodge_banner_timer`
tracking and rival bounds live in `gesture_combat.gd`; the Seinen HUD callout pill lives in
`dev_studio.gd`. Nothing in `flame_p5_pvp.gd` or `combat_data.gd` beyond the one new bool.

`combat_data.gd` — one auto-generated Tab 8 knob:
- `perfect_dodge_enabled` (bool, default true) added to `TUNING_BOOLS` and `TUNING_DEFAULTS`. No UI
  code: Tab 8 reflects over the dicts and the slider appears, saves to disk and loads again.

`character_body_3d.gd` — arena bounds + dash-cancel hygiene:
- `const ARENA_MAX_RADIUS: float = 46.0` plus `clamp_arena_bounds() -> bool`, called from live
  `_physics_process` (after the thermal guard, before shortcut gates). When horizontal distance exceeds
  46.0 m it clamps XZ back onto the perimeter and strips outward radial velocity; when `y < -4.0` it
  rescues the player to `(clampf(x, -20, 20), 1.6, clampf(z, -20, 20))` with `velocity = ZERO` so
  knockbacks never soft-lock a duel or Boss Rush. Returns true when a correction fired.
- `trigger_dash(...)` now cancels active player windup/swing recovery (`state == MoveState.WINDUP` or
  `swing_anim_timer > 0.0`) so dash-canceling mid-combo feels instant and responsive, without bypassing
  `MoveState.HITSTUN` or defeat locks. `swing_anim_timer` is zeroed as part of the cancel.

`gesture_combat.gd` — SHADOW STEP + rival arena bounds:
- `duel_perfect_dodges: int = 0` and `perfect_dodge_banner_timer: float = 0.0` added, both reset to
  0 / 0.0 inside `_reset_duel_metrics()`, with the banner timer ticking down cleanly.
- Inside `_resolve_enemy_strike_on_player(td, s)`, when the player avoids an incoming strike via
  `player.state == MoveState.DASH` (both `PARRIABLE` and `UNBLOCKABLE` slams):
  - If `tune_bool("perfect_dodge_enabled", true)` is true, fire a **SHADOW STEP** Perfect Dodge:
    increment `duel_perfect_dodges`, set `perfect_dodge_banner_timer = 1.0`, restore +18.0 mana
    (clamped to `player.max_mana`), deal +25.0 posture damage to `s` (triggering `_break_posture()` if
    `s["posture"] >= s["max_posture"]`), apply a crisp hitstop/camera kick
    (`player.trigger_hitstop(0.045, 0.45)`), trigger `dash_vfx.play_sfx("vanish")` +
    `spawn_cel_smoke(...)`, and set `last_combat_action = "SHADOW STEP!!"` (or
    `"SHADOW STEP — SLAM EVADED!"` on `UNBLOCKABLE`).
  - When `perfect_dodge_enabled == false`, keep the existing plain `"DASH EVADE!"` / `"DASH EVADE — SLAM WHIFFED!"`
    path with zero bonus mana, posture damage, or counter increment.
- `compute_duel_rank()` is additive: each perfect dodge adds +60 score (when `duel_perfect_dodges == 0`,
  the score and rank formula is 100% identical to the pre-task formula, so §25 assertions remain exact).
  `"perfect_dodges": duel_perfect_dodges` included in `compute_duel_rank()` and `last_victory_summary`.
- `clamp_rival_bounds(td: Node3D, s: Dictionary) -> bool` added and run inside `_physics_process` for
  every active rival, so launched/knocked-back bosses never exit `ARENA_MAX_RADIUS` (46.0 m) or fall
  below `y = -4.0`.

`dev_studio.gd` — Seinen HUD snapshot & SHADOW STEP callout pill:
- `get_hud_snapshot()["player"]` extended additively with `"perfect_dodges": int` and
  `"evade_callout": String` (`"SHADOW STEP!!"` while `perfect_dodge_banner_timer > 0.0`, else `""`).
- `_draw_seinen_hud()` (same 10 Hz throttle, instant redraw while `perfect_dodge_banner_timer > 0.0`,
  zero new shaders/nodes, zero `size`/`position`/`scale`/`rotation` parameter shadows): renders a
  compact bone-gold ink pill (`[ SHADOW STEP ]`) near the player cluster whenever `player.evade_callout`
  is non-empty.
- `_process` redraws while `perfect_dodge_banner_timer > 0.0` so the callout appears and fades crisply.

Test coverage is §33 (32 asserts): `perfect_dodge_enabled` exists in `TUNING_BOOLS` + `TUNING_DEFAULTS`
(default true); dashing through both a `PARRIABLE` strike and an `UNBLOCKABLE` slam fires SHADOW STEP,
restores mana, adds rival posture damage, increments `duel_perfect_dodges`, raises
`compute_duel_rank()["score"]`, exposes `"perfect_dodges"` + `"evade_callout"` in
`get_hud_snapshot()["player"]`, and is suppressed when `perfect_dodge_enabled == false`;
`compute_duel_rank()` with 2 perfect dodges scores 1120 (1000 + 2×60) and still lands S, while 0
perfect dodges scores 1000 — identical to the pre-task formula; `player.clamp_arena_bounds()` and
`combat.clamp_rival_bounds(...)` clamp XZ positions beyond 46.0 m (XZ distance, not 3D distance) and
rescue fall-throughs (`y = -10.0`) back to safe arena height (`y >= 1.0`); `trigger_dash()` cancels
active `MoveState.WINDUP` cleanly and zeroes `swing_anim_timer`; `reset_duel()` resets
`duel_perfect_dodges` to 0 and `perfect_dodge_banner_timer` to 0.0.

Unverified: no pixels — headless never runs `_draw()`, so the `[ SHADOW STEP ]` callout pill was never
looked at; the real feel of dash-cancelling mid-combo on a phone and a real three-stage playthrough with
perfect dodges were never verified.

=== AI HANDOFF PACKET ===
REPO: Pinkypoopoo/sasti-sparkling-zero
BRANCH: Pinkypoopoo-patch-1 (HEAD for this entry: V8 Task 3 on 39b2dcc)
DONE: auto-generated Tab 8 `perfect_dodge_enabled` knob (default on); SHADOW STEP perfect dodge through
both PARRIABLE and UNBLOCKABLE strikes (+18 mana, +25 rival posture, hitstop, vanish SFX + cel smoke,
last_combat_action set, duel_perfect_dodges incremented); suppressed when the knob is off; additive
+60/perfect dodge in compute_duel_rank() with the 0-dodge formula unchanged; Seinen HUD
`[ SHADOW STEP ]` bone-gold callout pill + snapshot `perfect_dodges`/`evade_callout`; arena-bounds
clamp for the player (`clamp_arena_bounds()`, 46 m perimeter + fall-through rescue to 1.6 m) and for
every active rival (`clamp_rival_bounds()`, 46 m perimeter + fall-through rescue to 1.0 m); dash-cancel
of active WINDUP/swing recovery in `trigger_dash()`; 32 new asserts.
OPEN: no visual run (callout pill pixels); no on-device dash-cancel feel; no real playthrough with
perfect dodges.
NEXT: play a duel on a phone and confirm the SHADOW STEP pill reads and fades, then try dash-cancelling
a windup mid-combo.
=== END AI HANDOFF PACKET ===

### 2026-12-02 · Buffy (Freebuff) — V8 Grand Integration Pass: P5 auto-fit authority, 3-arena landmarks + atmosphere, story telemetry/taunts, VFX tier sync

Branch `Pinkypoopoo-patch-1`, based on `6931fc9` (V8 Account 2 sync: Task 6 VFX caps/teardown + Art Pass 2
kinetic clips). `main` untouched. This pass integrates Tasks 5A, 6, 7, 8, 9, 9B and 11 into the one dev
surface; no locked gameplay file was modified (`flame_p5_pvp.gd`, `world_story.gd`, `dash_vfx.gd`,
`data/story_nodes.json`, `tools/*`, `models/*`, `character_test.gd` untouched).
Gate: **VERIFY_PASSED** (Godot 4.7.2), 7 gates, 79 signatures, **449 combat asserts** (+23 in §35), zero
GDScript errors/warnings (`--check-only` silent on `dev_studio.gd` / `combat_test.gd`), zero orphan/RID leaks.

`dev_studio.gd` — Task 5A, 20-row auto-fit blades:
- Deleted the panel's private row math (`P5_ROW_TOP/MAX_H/MIN_H`, `_p5_row_h()`); `_p5_row_rect()` now returns
  `fp_mod.blade_rect_at(vp, idx)` from the flame module's one cached authority.
- `_draw_p5_menu()` paints full-bleed from `blade_priority_band()`, `blade_skew_px()`, `blade_font_px()` and
  `is_priority_blade()`; the lean quad stays inside its own rect, so paint and tap target cannot diverge. The
  old `pos.y < 54` guard is gone — it swallowed taps on the top blades once rows start at the 9 px margin.
- `_handle_p5_blade_tap()` keeps `set_input_as_handled()` first and maps through `blade_hit_index()`. Zero
  per-frame layout allocation: the rect array is cached by viewport size inside `flame_p5_pvp.gd`.

`dev_studio.gd` — Tasks 8 & 11, landmarks + Dark Seinen atmosphere:
- `_apply_region()` now ends with `_refresh_region_landmarks()` (one `build_region_landmarks(region_idx)`, which
  frees the previous root), `_apply_region_atmosphere()` and `_sync_dash_quality()`.
- `_apply_region_atmosphere()` reads `get_region_atmosphere()` ONCE per switch and pushes sky_top / sky_horizon /
  `sky_ground` (Godot 4's `ground_bottom_color`), sun colour + energy to `../DirectionalLight3D`, ambient colour
  + energy, fog colour and density clamped 0.002..0.020, and caches `hud_accent` in `region_hud_accent`.
- Initial arena boot uses the same path via `call_deferred("_apply_region", region_idx)` in `_ready()`, so region 0
  spawns its silhouettes and atmosphere before frame one.

`dev_studio.gd` — Tasks 7, 9, 9B, 11, story telemetry / badges / taunts:
- Tab 7 keeps 8 tabs. `_refresh_story_ui()` no longer travels (`_cycle_region()` removed from the rebuild loop);
  it renders `get_story_progress_summary()`, `get_region_apex_node(region_idx)` and `get_current_choices_preview()`
  badges (`CLEARED`/`APEX`/`NEW`) on buttons that keep the original `choice_index`.
- `launch_current_story_node()` reads `get_node_brief()` and writes a non-empty `rival_taunt` into
  `combat.last_combat_action` after the spawn, so no boss-awaken banner overwrites it.

`dev_studio.gd` — Task 6, VFX tier sync:
- New `_sync_dash_quality()` forwards `player.dash_vfx.set_quality_tier(tier)` with a cached int, called from
  `_step_render_scale()`, `_apply_region()` and the 10 Hz telemetry tick (which catches the player's own thermal
  step-down). `_cycle_quality_tier()` forwards directly and keeps its `var tier`; `_step_render_scale()` keeps `var s`.

`combat_test.gd` — §35 (23 asserts): 20 blades at 640x360 with zero clipping, ≥ 28 px touch height, the 2-column
spread and exact centre→index mapping; studio rects equal the flame authority; a live blade tap hits its own row;
`travel_to_region(0→1→2→0)` rebuilds exactly one landmark root with meshes and applies sky/sun/fog plus the accent
loop; Tab 7 shows the completion percentage, apex rival and valid badges with one button per preview entry;
`launch_current_story_node()` surfaces `rival_taunt`; the tier reaches `player.dash_vfx.quality_tier` through the
blade, render-scale, region and sync paths.

Unverified: no pixels — headless never runs `_draw()`, so the full-bleed blade list, the priority band glow and the
Tab 7 labels were never looked at; the pre-duel taunt was never read on a real HUD.

=== AI HANDOFF PACKET ===
REPO: Pinkypoopoo/sasti-sparkling-zero
BRANCH: Pinkypoopoo-patch-1 (HEAD for this entry: V8 Grand Integration Pass on 6931fc9)
DONE: P5 20-row auto-fit reads flame_p5_pvp's cached blade authority (paint + hit-test share one source, full-bleed
2-column at 640x360); 3-arena landmark rebuild + Dark Seinen sky/sun/ambient/fog/accent applied once per
`_apply_region()` including initial boot; Tab 7 live progress/apex/choice badges with no travel inside UI rebuild;
pre-duel `rival_taunt` surfaced through `last_combat_action`; `dash_vfx.set_quality_tier()` forwarded from the blade,
render-scale, region and 10 Hz thermal sync; 23 new asserts.
OPEN: no visual run (blade art, badge pills, HUD accent); taunt not read on-device.
NEXT: open the P5 menu on a 640x360 phone and confirm 20 blades + the gold BOSS RUSH cluster, then switch a region
and read the taunt line.
=== END AI HANDOFF PACKET ===
### 2026-12-04 · Buffy (Freebuff) — V9 Wave 1 Core: tier authority, A/B switches, free roam, jump/superdash

Branch `Pinkypoopoo-patch-1`, based on `e86c903` (V8 Art Pass 3 + Tasks 12 & 10). `main` untouched.
Gate: **VERIFY_PASSED** (Godot 4.7.2), 7 gates, 79 signatures, **521 combat asserts** (§36 added the
Wave 1 block), `--check-only` silent on `combat_data.gd` / `character_body_3d.gd` / `combat_test.gd`,
zero GDScript warnings, zero orphan/RID leaks. File lock respected: only `combat_data.gd`,
`character_body_3d.gd`, `combat_test.gd`, this log (plus the archive) changed.

`combat_data.gd` — quality authority + 19 new knobs (all auto-generated Tab 8, no UI code):
- `thermal_guard_enabled` now defaults **false** so a fresh boot is never dragged to LOW; the thermal step
  down still runs when the user arms it. `quality_user_locked` / `default_quality_high` default false.
- 4 A/B switches (`ab_hud_lock_clustered`, `ab_jump_air_step`, `ab_superdash_dedicated_btn`,
  `ab_art_split_buttons`) all default A/off; `free_roam_enabled` false; `hud_minimap_enabled` /
  `ai_anti_spam_enabled` / `tap_auto_combo_enabled` true; the 9 `vfx_*` switches all true.
- `refresh_auto_quality()` returns immediately while `quality_user_locked` is set. Manual mode stamps the
  A/B fallback exactly once: MID, or HIGH with `default_quality_high`. Tier default 1 / render scale 0.85.

`character_body_3d.gd` — tier + water:
- `set_user_quality_tier(tier)` clamps 0..3, locks the pick, disarms the thermal guard, clears its toast,
  reapplies and saves through the merged `user://dev_profile.json` writer (`ensure_tuning()` intact).
- `tick_thermal_guard()` is inert unless the guard is ON and the tier is unlocked; arming the guard from OFF
  releases a manual lock exactly once. `_push_water()` is tier-independent: `vfx_water_floor` AND
  `water_floor_enabled` now decide, so LOW can render the authored floor.

`character_body_3d.gd` — input surface:
- `set_free_roam(true)` widens the clamp cylinder 46 → 96 m, opens the camera pitch clamp to -85..70 and
  still rescues falls below -6 m; `set_free_roam(false)` restores both and clears the saved flag.
- `request_jump()`: defeated/HITSTUN refuse, wall-run wall-kicks, a ground jump resets the air budget, and
  exactly one air step exists only when `ab_jump_air_step` is on. `toggle_lock_on(cycle_target)` returns the
  new lock state and cycles a held lock.
- `trigger_superdash_pierce()` spends 20 mana (`spend_mana` if the combat node has it, else its `mana`, else
  the player's), launches a 1.25x / 0.28 s piercing DASH, and has_method()-guards ring/splash/shatter hooks.
- Shortcut gates never auto-teleport: `_tick_shortcut_gates()` only arms `shortcut_near_gate`;
  `is_near_shortcut_gate()` returns `{near, target_region, label}`; `confirm_shortcut_gate_travel()` is the
  only travel entry point (keeps the 2 s arrival cooldown and the gauntlet freeze).
- Art Pass 3 clips: `play_locomotion_clip(clip, blend, speed)` + `_update_locomotion_clips()` drive
  defeated→`ko_collapse`, HITSTUN→`hit_recoil`, DASH/superdash→`dash_lunge`, guard→`guard_sway`,
  ground speed > 1.5→`run_stride` (0.85..1.45 speed), else `idle`; a `slash_anim_lock` keeps swings uncut.

`combat_test.gd` — §36 plus updated water/travel expectations:
- every new key is a Tab 8 checkbox with its authored default; the fresh fallback is A=MID / B=HIGH; a locked
  tier survives auto-detect and six low-FPS guard ticks; arming the guard releases the lock once.
- free roam: 60 m unclamped, 120 → 96 m, a -7 m fall rescued, then the 46 m ring returns; jump A refuses and
  B grants exactly one air step; superdash spends exactly 20 and is refused at 10; lock-on toggles/releases/
  cycles; a gate held for 4 s never travels while `confirm_shortcut_gate_travel()` does, and the cooldown
  refuses the second; all four baked clips resolve on `hero.glb`.
- §16/§20/§31 now expect LOW to render the water when `vfx_water_floor` is on and to dry when it is off;
  §21/§22/§24 travel asserts go through the explicit confirm.

Unverified: headless only — no pixels for the new clips or LOW water, no on-device feel for the air step,
superdash or free-roam camera. Wiring the new toggles to menu rows is Wave 2, outside this file lock.

=== AI HANDOFF PACKET ===
REPO: Pinkypoopoo/sasti-sparkling-zero
BRANCH: Pinkypoopoo-patch-1 (HEAD for this entry: V9 Wave 1 Core on e86c903)
DONE: a user-locked quality tier that auto-detect and the thermal guard can never overwrite; thermal guard off
by default; 19 new auto-generated Tab 8 knobs (4 A/B, free roam / minimap / anti-spam / tap auto-combo, 9 VFX);
96 m free-roam arena with an open camera; explicit-confirm shortcut gates; request_jump A/B air step;
toggle_lock_on(bool); 20-mana superdash; Art Pass 3 locomotion clips behind a slash guard; §36 coverage.
OPEN: no visual/on-device run; Wave 2 UI for the new switches is not implemented (file lock).
NEXT: wire the P5/menu rows to `set_user_quality_tier`, `set_free_roam`, `request_jump`, `toggle_lock_on`,
`trigger_superdash_pierce` and `confirm_shortcut_gate_travel`, then play a duel on a phone.
