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

### 2026-12-10 · Claude Code (Sonnet 5.5) — Void Wanderer demo fighter (`tools/build_demo_fighter.py` -> `art/demo_fighter.blend` + `models/demo_fighter.glb`)

VERIFY_PASSED (Godot 4.7.1): 3868 tris, 22 bones, 15 clips, 7 `Slot_*`, 6 shape keys; not wired into gameplay or Gate 3b. `Col` is written via `color` (`color_srgb` exports 0.5 as 0.216); OPEN: `models/demo_fighter.glb.import` left uncommitted, `AnimeFaceSkin`/`ObsidianIndigo` have no `CEL_ALBEDO` entry.

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 2A: Void Wanderer playable (22 clips, vertex dent, dual-thumb IK cast, deflect parry, atomic profile save)

VERIFY_PASSED (Godot 4.7.1), 627 combat asserts; also fixed `_apply_seinen_shader_to_glb` recursion (cel/outline never reached any GLB mesh before, so hero + bosses now look different). OPEN: `lut_ink_cathedral.png` grade renders the arena red/magenta (pre-existing, untouched); `dev_studio.gd` polls `is_ink_cut_active()` which `gesture_combat.gd` does not implement; no on-device feel pass.

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 2B: playtest visual + UI rescue
- LUT root cause: the 256x16 strip was assigned as a `Texture2D`, which Godot reads as a 1D per-channel ramp. Now resampled to a 32^3 `ImageTexture3D` on texel centres (`dev_studio.gd build_lut_slices`), strength `LUT_STRENGTH = 0.45`. After regenerating LUT PNGs run `godot --headless --path . --import`, or the game keeps the old cached grade.
- Pinwheel + white screen flash replaced by a slash ribbon + spark fan (140 ms) and `CLANNG!` / `BREAK!`; all impact VFX hide while the result card or pause menu is up.
- `gesture_combat.gd`: `TimeScaleArbiter` is the only writer of `Engine.time_scale`; Ink Cut (0.15x, 720 ms, 2.5 s cooldown) on a heavy deflect or 2nd parry within 1.8 s.
- JUMP is now an orb up-left of ATK. This was an explicit user request and supersedes the "JUMP on the left half" rule in `.claude/rules/ui-pvp-perf.md`, which still needs updating.
- Top-left HUD is one stacked layout (`compute_left_hud_layout`); pause menu restyled, 20 rows unchanged.
- Gate: `VERIFY_PASSED`; combat_test 671 ok / 0 fail. Desktop screenshots checked at 1600x720; not yet checked on the Android device.
- Not done: `[ MENU ]` still overlaps `LOCK` top-right (pre-existing); `LUT_STRENGTH` and Ink Cut timings are consts, not Tab 8 tunables (`combat_data.gd` was outside the file lock).

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 2C: free roam + PC/phone controls (VERIFY_PASSED, combat_test 701 ok / 0 fail, not device-tested)
WEAVE pad is now an analog stick (flick past 80 px = WEAVE); PC keys/mouse wired (dev panel Tab -> F1, V = ART, G = gate); LOCK left of MENU; slim rings, <=12 shards. OPEN: unused `delta` warning in `smoke_test.gd` (outside file lock).

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 3: hybrid FPP/TPP camera (C cycles, Tab 8), edge threat markers, 6 synth cues + Ink Cut silence drop, Android fixes
VERIFY_PASSED, combat_test 741 ok / 0 fail, not device- or eye-tested. Pitch is -12 up..+42 down (`cam_rot_x` -42..+12), free roam included; hybrid hold is skipped only for Ink Cut.

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 4: trailer HUD (Tab 8 / H), legacy RIVAL chevron removed, LUT rebuild debounced to slider release
VERIFY_PASSED, combat_test 753 ok / 0 fail, not device-tested; in trailer mode [ MENU ] is invisible but tappable. OPEN: playtest notes arrived blank, so FPP framing / SFX mix / move speed are untuned.

### 2026-12-10 · Claude Code (Sonnet 5.5) — Block 5: `tools/auto_playtest.gd` GPU soak (run: `godot --path . --resolution 960x540 -s res://tools/auto_playtest.gd`, PNGs in /tmp/ssz_playtest/)
PLAYTEST_PASS + VERIFY_PASSED (763 ok); fixed FPP framing/occlusion (cloak + torso culled in FPP), audio starving <43 fps, crack clipping, pause/victory/chevron HUD overlaps; trailer mode hides all HUD. Not tested on a phone.

### 2026-12-11 · Claude Code (Sonnet 5.5) — Block 6: spin fixes (pillar colliders, forced 180 flips, lock-on singularity, emulated drag, TiltPivot), 12-FPS anime stepping, twin moons, Tab 8 accordions + `T` live tuner, Aura Flex (hold J/ATK or `U`)
VERIFY_PASSED, combat_test 815 ok / 0 fail, GPU PLAYTEST_PASS (85 ok); not device-tested. Region 0 sky darkened so the moons read. OPEN: repo is still mid-`git am` (empty patch, user to resolve); `flame_p5_pvp.gd` PvP camera still lerps yaw in the old degree form (outside file lock).
