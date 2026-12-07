# Sasti Sparkling Zero — Mistake-Prevention Ledger

Concrete bugs caught on Android playtests (v1 → v9), and the permanent engineering rule each became.
If you touch the system that triggered one, read the rule first.

## Thermal Guard auto-downgrading user quality choice
- v1 shipped with `thermal_guard_enabled` forced true, so a user who set LOW to throttle the GPU
  got silently overridden back to a hotter path on the next scene load.
- **Rule:** `thermal_guard_enabled` defaults to `false` and `quality_user_locked` is honored.
  The guard is opt-in, never a unilateral downgrade of the player's choice.

## Water plane z-fighting and LOW-tier wipeout
- v2 put the water at ground level with a shared base mesh; on LOW it fought the terrain polygons
  and the whole water tier was torn out for that level.
- **Rule:** water `y >= 0.22`, ripples are non-negative, and the water floor is decoupled from the
  gameplay terrain via `vfx_water_floor`. No flat water at y=0.0, no negative ripple amplitude.

## Duplicate right-side ATK/DASH buttons
- v3 carried an ATK pad and a separate DASH pad both mapped on the right thumb, plus a jump that
  fought the movement thumb for the same cluster of inputs.
- **Rule:** one unified Gesture ATK pad on the right, JUMP on the left half (`x < 40%`), and a
  movement-integrated dash (burble into movement, not a second discrete button). Two right-side
  action pads is a regression.

## Forced shortcut gate teleports
- v4 auto-accepted shortcut gates and teleported the player past the prompt without a confirm.
- **Rule:** gates are strictly opt-in; the only gate interaction is an explicit `[ ENTER GATE ]`
  prompt. Shortcuts never fire on proximity or auto-advance.

## WorldStoryManager §35 contract
- v5 let level authors pile StaticBody3D children directly under WorldStoryManager, which made
  collision ownership ambiguous and broke the story/root landmark invariant.
- **Rule:** exactly 1 landmark root, ≤ 48 children, and **zero** StaticBody3D under WorldStoryManager.
  Jolt collisions for story-dev content are attached in dev_studio, not baked into the story node tree.

## Godot 4.7 API & isolation rules
- v6–v7 surfaced several Godot 4.7 misuses (wrong ground color hint, PlayerController refs leaking
  into the PvP module, shadowed GDScript built-ins, `.blend` files sitting in `models/`).
- **Rule:** use `ground_bottom_color` (never `sky_ground_color`); `flame_p5_pvp.gd` holds zero
  `PlayerController` refs; GDScript is TAB-only with zero shadowed built-ins; `models/` has no
  `.blend` files. These are checked by the contract gate, not assumed.

## Wrap
Treat each rule as a gate, not a guideline. If a later change would violate one, the contract test
should fail before it ships — the ledger exists so the next person hits the rule in code, not in a
playtest report six versions later.
