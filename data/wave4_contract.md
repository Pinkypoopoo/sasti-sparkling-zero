# Wave 4 Contract — Canonical Cross-Worker Schema Lock

**Status:** HARD LOCKED. Chrome and Firefox workers MUST share these exact keys,
types, enums and invariants. Renaming a key is a breaking change and requires a
`wave4_contract.md` revision + a migration note in `AGENT_HANDOFF.md`.

Scope of this file: the **contract only**. Implementation lives in
`combat_data.gd` (FeelEvents, difficulty), `gesture_combat.gd` (Ink Cut runtime),
`dash_vfx.gd` (ink substance field), `character_body_3d.gd` (buffer + presets),
`accessory_semaphore.gd` (bone overlay states).

Companion files: [`data/counter_web.md`](counter_web.md) (RPS truth),
[`data/frame_data.json`](frame_data.json) (frame math).

---

## §1 Priority Ladder (hard-locked)

Exactly five rungs. **Higher wins. Never queues.** A lower rung that loses the
arbitration is *discarded*, not deferred — it may not fire later.

```
KO  >  Phase 2  >  Ink Cut  >  FeelDirector  >  ScreenSlash
```

| Rung | Owner | Meaning |
|---|---|---|
| `KO` | gesture_combat.gd | Duel is over. Nothing else may animate, flash or shake. |
| `Phase 2` | gesture_combat.gd | Boss phase transition owns the frame budget. |
| `Ink Cut` | gesture_combat.gd | Slow-mo + guide overlay owns `Engine.time_scale`. |
| `FeelDirector` | combat_data.gd / FEEL_EVENTS | Hitstop, shake, flash, zoom, sfx, haptics. |
| `ScreenSlash` | dash_vfx.gd | Decorative screen-space slash. Lowest — may always be dropped. |

**Invariants**
- An `Ink Cut` never starts while `KO` or `Phase 2` is live.
- A `FeelDirector` event raised during `Ink Cut` is dropped (it does not extend
  or stack the slow-mo).
- Only one rung may write `Engine.time_scale` at a time; the writer is recorded
  so the 80 ms restore ramp can never be stolen mid-flight.

---

## §2 Real-Time vs Game-Time Split

Two clocks. Mixing them is the #1 "the timer froze / the timer ran at 5×" bug.

### REAL-TIME clock
Source: delta of `Time.get_ticks_usec()`, **clamped to `<= 50 000` µs**.
Frozen while `get_tree().paused` is true.

**Abort the Ink Cut immediately — with no grade — if ANY of:**

| # | Condition |
|---|---|
| R1 | `raw_dt_usec > 250_000` (a 250 ms+ frame: app switch, asset hitch) |
| R2 | `hitch_streak >= 3` — three **consecutive** frames that each clamped at 50 ms |
| R3 | `NOTIFICATION_APPLICATION_PAUSED` or `NOTIFICATION_FOCUS_OUT` received |
| R4 | viewport size changed, or `get_window().content_scale_factor` changed |

Real-time consumers (and **only** these):
- Ink Cut window timer (`elapsed_ms`, `window_ms` budget)
- `guide_visible_ms`
- the 80 ms `time_scale` restore ramp
- grade popup timer (`last_popup_timer`)

### GAME-TIME clock
Delta scaled by `Engine.time_scale`. Consumers:
- FeelDirector **hitstop**
- camera **shake decay**
- **particles**
- **AI tick**
- **AnimationMixer** (all clip playback)

> **Rule:** a real-time consumer must never read a game-time delta, and a
> game-time consumer must never read a real-time delta.

---

## §3 `FeelEvent` keys

A `FeelEvent` is a `Dictionary` with **exactly** these keys:

```text
{
  hitstop_f:          int,      # frames of hitstop (game-time, 60 Hz frames)
  shake_frac:         float,    # camera shake amplitude as a fraction
  shake_f:            int,      # shake decay frames
  flash_f:            int,      # flash frames
  flash_kind:         String,   # enum-locked, see below
  cam_zoom:           float,    # camera zoom delta (0.0 = none)
  zoom_f:             int,      # zoom ease frames
  slow_scale:         float,    # time_scale target while slow (1.0 = none)
  slow_ms:            int,      # slow duration in real-time ms
  sfx_cue:            String,   # procedural synth cue id
  sfx_slow_variant:   String,   # slow-motion variant cue id ("" = reuse sfx_cue)
  haptic_ms:          int,      # haptic pulse length
  haptic_strength:    float     # 0.0 .. 1.0
}
```

`flash_kind` is **enum-locked** to exactly one of:

```text
"none" | "white" | "inverted" | "cyan_edge" | "red_white" | "crimson_vignette"
```

Any other string is a contract violation (fail loudly in dev builds).

Canonical event ids (defined in `combat_data.gd::FEEL_EVENTS`):
`"light_hit"`, `"heavy_hit"`, `"parry"`, `"perfect_dodge"`, `"finisher"`, `"ko"`.

---

## §4 `InkCutState` keys

```text
{
  active:                     bool,
  restoring:                  bool,
  phase_a:                    bool,
  capture_armed:              bool,
  first_pointer_id:           int,
  trigger_source:             String,   # "heavy_parry" | "finisher_parry" | "clash_meter"
  guide_angle_rad:            float,
  guide_origin:               Vector2,
  guide_length_px:            float,
  elapsed_ms:                 float,    # REAL-TIME
  guide_visible_ms:           float,    # REAL-TIME
  window_ms:                  float,    # 900 / 810 / 720 / 600 by difficulty
  orientation_lock_window_ms: int,
  last_grade:                 String,   # "S" | "A" | "B" | "deflect" | "fail"
  last_mode:                  String,   # "parallel" | "perpendicular" | "fail"
  last_err_deg:               float,
  last_popup_timer:           float     # REAL-TIME
}
```

- `trigger_source` ∈ `"heavy_parry" | "finisher_parry" | "clash_meter"`.
- `last_mode` ∈ `"parallel" | "perpendicular" | "fail"`.

---

## §5 `InkCutStats` keys

Stored in **both** places, identical shape:

- `last_victory_summary["ink_cut_stats"]` (last duel)
- `dev_profile["ink_cut_lifetime"]` (career)

```text
{
  attempts:            int,
  s_count:             int,
  a_count:             int,
  b_count:             int,
  deflect_count:       int,
  fail_count:          int,
  total_bonus_dmg:     float,
  total_bonus_posture: float
}
```

Invariant: `s_count + a_count + b_count + deflect_count + fail_count == attempts`.

---

## §6 Ink Cut Rules

### 6.1 Entry & slow-mo
- On entry: `Engine.time_scale = 0.15`.
- Restore ramp: **80 ms** back to `1.0` (real-time clock — see §2).
- `restoring = true` for exactly the ramp; no second Ink Cut may arm during it.

### 6.2 Phase timeline (real-time ms)
| Phase | Duration | Behaviour |
|---|---|---|
| **A** | `66 ms` | Flash-freeze. No flash, no vignette. Input is captured but not graded. |
| **Guide fade-in** | `100 ms` | Guide line alpha 0 → 1. |
| **Window** | `window_ms` | Grading live: **900 / 810 / 720 / 600 ms** (APPRENTICE / WARRIOR / MASTER / SEINEN). |

- `capture_armed` becomes true at **66 ms**.
- `orientation_lock_window_ms` locks the guide's orientation for its declared
  duration so a mid-swipe camera nudge cannot rotate the target.

### 6.3 Capture rules (`capture_armed`)
A stroke qualifies when EITHER:
- a **fresh pointer-down** arrives, OR
- cumulative travel `> 45 px`.

Ignore:
- the **left half**: `x < 0.40 * vp.x`
- the **edge exclusion band**: `maxf(24.0, min_dim * 0.045)`

### 6.4 Grade thresholds
| Grade | Angle error | Window used | Stroke length | Straightness `chord/path` | Extra |
|---|---|---|---|---|---|
| **S** | `<= 10°` | `<= 65 %` of `window_ms` | `>= maxf(44.0, min_dim * 0.11)` px | `>= 0.92` | **AND** `guide_visible_ms >= 60.0` at pointer-down |
| **A** | `<= 20°` | — | — | `>= 0.87` | — |
| **B** | `<= 32°` | — | — | `>= 0.82` | — |
| **Deflect** | `90 +/- 20°` | — | — | — | posture break, `+15` Mana, **`0` damage** |
| **Fail** | else | — | — | — | — |

> **S-grade gate:** if `guide_visible_ms < 60.0` at pointer-down, the result is
> **capped at A** even when every other S condition is met. This exists so a
> mashing player cannot S-rank by swiping before the guide is readable.

### 6.5 Combat interaction
- **2nd consecutive parry within `1.8 s`** breaks the boss attack string.
- **`2.5 s` cooldown** after any Ink Cut before another may arm.
- **ATK pad is suppressed** for the whole of `active || restoring`.
- An **off-screen rival** auto-resolves as a normal **Perfect Parry** (no Ink Cut
  is offered — you cannot be graded against a target you cannot see).

---

## §7 Input Buffer Contract

| Property | Value |
|---|---|
| Default window | **`240 ms`** (Tab 8 knob `buffer_window_ms`, `60.0 .. 300.0`, step `5.0`). Until 2026-12-25 the knob was read nowhere and 240 ms was hard-coded; `130 ms` was measured against it (`tools/tap_loss.gd`) |
| Timer | runs only while the fighter is **stunned**; freezes during **hitstop**, **pause** and **Ink Cut** |
| Consume | on the **first legal post-hitstop frame** |
| Clear | **only** on Ink Cut entry / KO / duel reset |

**Defensive overwrite priority** (higher overwrites lower in the same slot):

```
DODGE > PARRY > JUMP > SUPERDASH > FEINT_BREAK > SWIPE_ATTACK > TAP_ATTACK
```

A buffered input is **never** queued behind an existing one — it is overwritten
or discarded by the ladder above.

---

## §8 Ink Ignition & Gold Shotgun Contract

### 8.1 Ink substance field
- **One** `MultiMeshInstance3D`, **36 slots**, **single draw call**.
- Surface index encodes ownership:

| Index | Substance |
|---|---|
| `0` | **Own Bone-Crimson** (player-ignited) |
| `1` | **Rival Pitch-Gilded** |
| `2` | **Gold Crater** |

- All blotches sit at **`y = 0.025`**.
- Minimum spacing between blotches: **`1.1 m`**.
- Query API: `dash_vfx.get_ink_substance_at(pos) -> int` (returns 0/1/2, `-1` for dry ground).

### 8.2 Standing on ink
| Surface | Effect |
|---|---|
| **Own ink**, while moving | **`+12 %` dash burst** and **`+20 %` Mana** on hit; blotch linger `+1.5 s` |
| **Rival ink** | **`-12 %` move speed** and **`+12 %` posture damage taken** |

### 8.3 Detonation
- **Heavy / Air Meteor Slam / Cleave** detonates ink in a **`4.5 m`** radius:
  **`+8` posture per blotch**, hard cap **`+32`** posture from one detonation.

### 8.4 Gold Pillar (Aureate Cage)
- **Superdash-only** shatter.
- Shattering scorches own ink within **`3.0 m`** and spawns a **Gold Crater**
  (surface index `2`).

### 8.5 Gold Shotgun
- **Heavy or Air Meteor Slam** performed on a **Gold Crater** fires the
  **`8 m` Bone-Crimson beam**.
- The beam leaves **`4` blotches** stamped along its path at **`1.8 m`**
  intervals.

---

## §9 Wave 5 Forward-Compat Interfaces

These must exist **now** so Wave 5 bosses are additive, never invasive.

### 9.1 `register_boss_twist(id, hooks)`
```text
register_boss_twist(id: String, hooks: Dictionary) -> void
```
Reserved `id` values: `"gilded_veil"`, `"ink_vein_oni"`, `"eclipse_sovereign"`.
Reserved `hooks` keys: `on_ready`, `on_parry`, `on_dodge`, `on_wave`,
`on_damage_taken`, `on_defeat`. Unknown keys must be preserved and ignored, not
rejected — forward compatibility is the point.

### 9.2 `arena_hazards: Array[Dictionary]`
Each entry:
```text
{ id: String, kind: String, pos: Vector3, radius: float, active: bool, data: Dictionary }
```
Reserved `kind` values: `"floor_vein"` (Ink-Vein Oni), `"shadow_clone"`
(Eclipse Sovereign), `"gold_pillar"` (Gilded Veil).

### 9.3 6-signal Event Bus
```text
on_parry
on_clash
on_perfect_dodge
on_heavy_landed
on_cleave_landed
on_air_slam_landed
```

- Exactly **six** signals, no more, no fewer.
- Every signal carries the actor `id` and the world position of the interaction.
- The bus is the **only** sanctioned way for Wave 5 twists to observe combat;
  twists must never poll `gesture_combat.gd` state directly.

---

## §10 Change policy

1. Adding a **key** to an existing dictionary: allowed, needs a note here.
2. **Renaming or removing** a key: breaking. Requires a migration shim + a
   handoff entry.
3. Changing an **enum string** (`flash_kind`, `trigger_source`, `last_mode`,
   `kind`): breaking.
4. Changing a **numeric invariant** in §6/§7/§8: breaking.
5. Adding a new **event id** to `FEEL_EVENTS`: allowed (extend, never renumber).

---

## Audit Addenda (Locked) — Wave 4A-Polish

Sealed from the Qwen Bug Audit and the GPT Viral Roast. These **add to** the
contract above; §1–§10 are not renumbered. Every item binds Chrome **and**
Firefox.

### A1 `TimeScaleArbiter` — single owner, priority tokens
- Exactly **one** arbiter may write `Engine.time_scale`, under a priority
  token: `KO > PHASE2 > INK_CUT > FEEL > BASE`. Higher preempts, lower is
  **discarded** (never queued, never deferred).
- Each acquisition returns a handle; releasing a stale handle is a **no-op**,
  so a late restore can never steal the ramp mid-flight.
- `BASE` is the resting token and always resolves to `1.0`.
- The arbiter exposes a **synthetic abort seam**: one call that drops the live
  token, restores `1.0` and fires **no grade**. It is the only legal exit for a
  mid-cut app switch.

### A2 Abort + thermal guards
- `hitch_streak >= 3` — three **consecutive** frames clamped at 50 ms — is a
  **thermal abort**: drop to the LOW tier, abort any live cut, grade nothing.
- Abort on a **`vp_size` delta** or a **`content_scale_factor` delta**.
- **NEVER** call `screen_get_orientation()`: it blocks and lies under Android
  split-screen. Orientation is inferred from the viewport aspect only.

### A3 Buffer + defensive tier
- Buffer entries expire by a **raw age cap of `250 ms`** on the real-time
  clock, regardless of game-time consumed by slow-mo.
- `DODGE == PARRY`: tied at the **top defensive tier**. Neither outranks the
  other; the earlier press owns the frame.

### A4 Touch hygiene
- A fresh pointer **down** is honoured only **after an arm**; a moving stick
  never hijacks an in-flight gesture.
- Gestures commit on `InputEventScreenTouch` **release**, never on drag-end.
- `path_len < 1e-3` is the **NaN / degenerate-stroke guard** — discarded before
  the classifier sees it.
- An `S` counts only with `completion` in **`[0.0, 0.65]`** after window start
  **and** `guide_visible_ms >= 60`.

### A5 Deflect farm + crater hygiene
- **`4.5 s` post-break stagger immunity**: a broken guard cannot re-break for
  4.5 s, so Deflect farming can never chain-lock a boss.
- The Gold Crater is **one-shot**; its detonation ignores **1 frame** of further
  contact so one crater cannot double-dip.
- Ink quads render with `depth_draw_disabled = true` and `render_priority = 1`
  so decals never z-fight the floor.

### A6 GPT Visual Language (locked)
- **"ALONG = CUT"** — crimson directional **arrowheads** along the stroke path.
- **"ACROSS = DEFLECT"** — a **midpoint cross-tick** perpendicular to it.
- **`50 ms` crack beat** before every cut (the `ink_cut_crack` FeelEvent).
- The Gold Crater pulses at **`4 Hz`**.
- The Tempo Ribbon lerps at **`80 ms`** — smooth, never a snap.

### A7 Hitstop hierarchy (locked values)
| Event | `hitstop_f` |
|---|---|
| `light_hit` | `3` |
| `ink_cut_crack` | `3` |
| `parry` | `4` (Phase A clang → Ink Cut) |
| `heavy_hit` | `5` (crisp; never bogs the rhythm) |
| `perfect_dodge` | `8` |
| `finisher` | `16` |
| `ko` | `24` |
