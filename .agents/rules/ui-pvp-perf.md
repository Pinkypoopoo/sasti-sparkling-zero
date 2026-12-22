---
trigger: glob
globs: "dev_studio.gd, flame_p5_pvp.gd, export_presets.cfg, .github/workflows/*"
description: "Single-tap P5 pause menu, 4-tier GPU quality auto-scaler, UDP 7778 PvP sync, and iOS/Android CI rules."
---
# Book 4: UI, 4-Tier Mobile Performance, PvP & CI

## Touch & UI Invariants
- Top-right `[ MENU ]` opens the viewport-scaled Persona 5 pause menu.
- `_handle_p5_blade_tap()` MUST call `set_input_as_handled()` before row execution so taps never bleed through to the GUI layer underneath. Every row executes on a single tap.
- Preserve all 8 Dev Studio tabs and the 10 Hz HUD redraw throttle.
- Do NOT add cyclic `class_name` type hints (e.g., `PlayerController`) inside `flame_p5_pvp.gd` until a shared `RefCounted` state object is extracted.

## 4-Tier GPU Quality Auto-Scaler (Honest Hardware Ceilings)
- `0: LOW` (Redmi Note 10 Pro / Adreno 5xx–6xx / Mali-G5x floor): `scale 0.65`, MSAA/shadows/fog/afterimages OFF (sun shadows are OFF on every tier since F1.5: arenas are unshaded cel), arena ink hull OFF (P2 2026-12-16: Redmi measured 39-54 fps with every outline on); fighter ink ON since 2026-12-22 (`low_fighter_ink`, anime look; Redmi cost PENDING PHONE, toggle off if it costs > 5 fps), terminator OFF, debris cap `8` (target avg >= 55, 1% low >= 40 @60 Hz).
- `1: MID` (Dell Precision 5550 4GB VRAM / mid Android): `scale 0.85`, MSAA OFF, fog/outline ON, afterimages OFF, debris cap `16` (60–90 fps).
- `2: HIGH` (iQOO 12 / Adreno 740–8xx): `scale 0.92`, MSAA 2X, all effects ON, debris cap `28` (120+ fps).
- `3: ULTRA` (iPad Pro M4 / high-end desktop): `scale 1.00`, MSAA 2X, all effects ON, debris cap `28` (120 fps).

## PvP & Export Invariants
- Custom Room Code + optional Password Lock runs over UDP port `7778`, throttled to `30 Hz` (`0.033s` accumulator that keeps its remainder; network timers run on real time, never on `delta`, which KO slow-mo scales).
- A link is two-way before it counts: the host links on the client's first SYNC, never on a JOIN alone (ACCEPT retried every 0.25 s, 5 s timeout); both sides drop a peer silent for 4 s. While linked the stand-in runs no AI (`NET_AI_MODE` = STATIC_BAG, held every frame). Gate [21] checks all of it.
- `.github/workflows/ios_ipa.yml` MUST target Godot `4.7-stable`.

## Touch Control Layout Invariants (@COOPER.SIMSON Rule)
- **Single Gesture ATK pad (right):** One circular right-side Gesture ATK pad handles ALL attack layers — quick tap (< 24px, < 0.22s) -> `trigger_tap_attack()`, straight swipe -> `trigger_fast_swipe(dir, speed)`, sharp bend (>= 100 deg) -> `trigger_feint_break(seg1, seg2)`. NEVER spawn a duplicate square ATK button next to it.
- **JUMP on the left half:** The dedicated JUMP button lives in the left-thumb zone (hitbox >= 48x48 px, center.x < vp.x * 0.40, beside/above the WEAVE button, no overlap with left-edge margins) and calls `player.request_jump()`. Show a small AIR pip when `ab_jump_air_step` is ON.
- **Integrated Dash (no standalone DASH box):** Dash and Superdash Pierce fire from the left-movement flick / rapid double-flick (< 0.30 s) on the movement pad. The bottom-right corner stays clutter-free: only the circular Gesture ATK pad + contextual ART + LOCK. NEVER spawn a standalone DASH box. The optional dedicated PIERCE pill appears only when `ab_superdash_dedicated_btn` is toggled ON in Tab 8.
