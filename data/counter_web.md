# Counter-Web — Canonical RPS Truth Table (1 Page)

## Tone Lock

> **"Seinen art, Shonen heart"**

Brutal **obsidian/bone Seinen silhouettes** carrying **joyful, hyper-responsive
Shonen combat flow**. The look is quiet and expensive; the feel is loud and
instant. Every readable silhouette holds the **60 / 25 / 15** sunlit contrast
split: **60 % obsidian mass**, **25 % bone/gilded rim light**, **15 % accent
signal** (crimson ink, cyan visor, gold crater). Nothing else may occupy the
accent budget — the player must be able to parse the entire duel at a glance in
direct sunlight on a 5-inch panel.

Silhouette contrast is a *reading* contract, not a mood board: black reads
against bone, bone reads against sky, accent reads against black. If two states
differ, they must differ in silhouette or accent — never in hue alone.

---

## The Counter-Web (8 nodes, no rock-paper-scissors triangle)

This replaces the 3-node RPS with an **8-node web**. Every node answers at least
one thing and is answered by at least one thing. No node is strictly dominant.

**Legend** — `W` = row beats column · `L` = row loses to column · `≈` = even /
trade / no interaction · `—` = self.

| Row beats column → | Tap | Heavy | Feint | Guard | Parry | Dodge | Superdash | Ink Art |
|---|---|---|---|---|---|---|---|---|
| **Tap / Fast Swipe** (Light / Flow) | — | L | **W** | L | L | **W** | **W** | L |
| **Heavy Overhead / Air Meteor Slam** | **W** | — | L | **W** | L | L | L | ≈ |
| **Half-Swipe Feint Break** (≥ 100°) | L | **W** | — | **W** | **W** | L | L | L |
| **Active Guard** | **W** | L | L | — | ≈ | ≈ | L | L |
| **Perfect Parry** (+ Ink Cut Counter) | **W** | **W** | L | ≈ | — | L | **W** | **W** |
| **Shadow-Step Dodge** (i-frames) | L | **W** | **W** | ≈ | **W** | — | **W** | **W** |
| **Superdash Pierce** (−20 Mana) | L | **W** | **W** | **W** | L | L | — | **W** |
| **Ink Arts** (−50 Cleave / −100 Eclipse) | **W** | ≈ | **W** | **W** | L | L | L | — |

### Per-node identity

| Node | Cost | Answers | Answered by | Frame truth |
|---|---|---|---|---|
| **Tap / Fast Swipe** | none, free flow | Feint, Dodge, Superdash | Heavy, Guard, Parry, Ink | `slash_side` 6/3/8 · adv **+2 / −2** |
| **Heavy Overhead / Air Meteor Slam** | stamina | Tap, Guard | Feint, Parry, Dodge, Superdash | `slash_down` 9/4/11 · adv **+3 / −3**; `air_slam` 11/5/16 |
| **Half-Swipe Feint Break** | ≥ 100° arc, no Mana | Heavy, Guard, Parry | Tap, Dodge, Superdash, Ink | `feint_snap` 5/2/6 · adv **+8 / +4** |
| **Active Guard** | 0, hold | Tap | Heavy, Feint, Superdash, Ink | `guard_sway` 3/0/6 · adv **−6 / −6** |
| **Perfect Parry** (+ Ink Cut) | 0, and opens Ink Cut | Tap, Heavy, Superdash, Ink | Feint (bait), Dodge (whiff punish) | 90 ± 20° deflect window |
| **Shadow-Step Dodge** | 0, i-frames | Heavy, Feint, Parry, Superdash, Ink | Tap (tracks), Feint (delayed) | i-frames `dash_lunge` 4/2/7 |
| **Superdash Pierce** | **−20 Mana** | Heavy, Feint, Guard, Ink | Tap, Parry, Dodge | `dash_lunge` 4/2/7 · pierces Guard |
| **Ink Arts** | **−50 Cleave / −100 Eclipse** | Tap, Feint, Guard | Parry, Dodge, Superdash | `cleave_arc` 14/6/18 · adv **+4 / −4** |

**Hard invariants of the web**

1. **Guard never beats a parry** and **parry never beats a feint** — that pair is
   the whole mind-game spine of the duel.
2. **Dodge beats every defensive answer except Tap.** You cannot dodge your way
   out of pressure; you dodge your way out of commitment.
3. **Superdash is the only Mana answer to posture**, so it may never be free.
4. **Ink Arts never beat Parry or Dodge.** A 100-Mana Eclipse that loses the
   read must lose the exchange.
5. A **Heavy vs Ink Art** collision is an even **trade** — both commit, both pay.
6. **No node has more than five favourable rows and none has fewer than one.**
   Dominance is a schema violation, not a tuning choice.

---

## 3 Boss Fighting Identities + Signature Twists

### 1) Gilded Veil — *Patient Counter-Duellist*

- **Reads first, swings second.** Telegraphs 1.2× and holds Guard/Parry far
  longer than the Hero. Beats impatience; loses to the Feint Break read.
- **Answers:** Tap, Heavy, Guard, Superdash. **Answered by:** Feint, Dodge, Ink.
- **Signature twist — "Aureate Cage":** on a successful parry the Veil raises a
  **3.0 m gold pillar** that reflects the parried blow back at the attacker.
  The pillar is **invulnerable to every input except Superdash** — and
  Superdash-only shatter is the intended line.
- **Gold Shotgun synergy:** the shattered pillar converts into the Gold Crater
  ink surface (see `wave4_contract.md` §8). Heavy or Air Slam onto that crater
  fires the **8 m Bone-Crimson beam** — the Veil is the boss that teaches the
  player to *create* their own ammo, then punishes them for standing in it.

### 2) Ink-Vein Oni — *Armored Posture-Breaker*

- **Walks forward through your light pressure.** Super-armor on Heavy startup
  absorbs Tap; its whole win condition is your posture bar, not your HP.
- **Answers:** Tap, Guard. **Answered by:** Parry, Dodge, Superdash, Feint.
- **Signature twist — "Vein Network" (Wave 5):** at **Wave 5** the arena floor
  grows living veins. Standing on a vein converts any Oni overhead into a
  **downward Vein-Cut** that ignores Guard and applies a hard **stun**. Veins
  creep on a fixed 0.9 s cadence and are always telegraphed one beat early —
  the boss is unfair-feeling only if you are not reading the floor.
- **Counterplay:** the veins are a *positional* puzzle, not a stat check. Dodge
  off the vein, and the Oni's entire kit reverts to a slow, punishable Heavy.

### 3) Eclipse Sovereign — *Feint & Pursuit Apex*

- **Never commits to the first swing.** Its opens are all two-beat: a Feint
  Break that becomes a pursuit the moment you flinch.
- **Answers:** Tap, Guard, Heavy. **Answered by:** Parry, Dodge, Superdash.
- **Signature twist — "Umbra Echo" (Wave 5):** at **Wave 5** the Sovereign
  spawns a **0.5 s shadow clone** of its previous attack. The clone has a real
  hurtbox and a real hitbox, and it is **vulnerable only during a Perfect
  Dodge** — every other interaction passes straight through it. This inverts
  the normal priority: the clone is a *reward window*, not a threat.
- **Counterplay:** the clone is the only way to reach the Apex's real posture
  bar during Wave 5. Perfect Dodge is therefore the boss's *offence*, not its
  defence — the final exam on the Counter-Web's middle column.

---

## Cross-references

- Exact schema lock for every shared key → [`data/wave4_contract.md`](wave4_contract.md)
- Frame-perfect startup/active/recovery data → [`data/frame_data.json`](frame_data.json)
- Feel mapping for hits/parry/KO → `combat_data.gd::FEEL_EVENTS`
- AI difficulty scaling → `combat_data.gd::DIFFICULTY_PRESETS`
