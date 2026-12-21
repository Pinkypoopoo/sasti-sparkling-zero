# A2 outline: optimise the anime look for Redmi LOW (PLAN ONLY, wait for the user's OK)

Source of truth: BACKLOG 0b. Inputs: `docs/A1_COST_LOG.md` (A1, A3 and shadow-share rows). Acceptance: Redmi LOW avg >= 55 fps, 1% low >= 40, HIGH look unchanged.

## What the cost log already says (PC, HIGH, VRM fighter, 13 draws, 55.8k tris incl. arena)
- Cel math is the only moving cost: legacy 1.51 ms, strive threshold 1.56, strive + bias 2.22 (SDF face 2.11, proxy face 1.59). Tone ramp +1 fetch, MatCap +1 fetch, pushback only in the hull (off on LOW).
- Geometry, draws and tris did not change in any A1/A3 row. LOW already drops: ink hull, MSAA, shadows, fog, afterimages.

## Steps
1. **Measure first (Redmi, remote bench, LOW, VRM default).** One run per row: fighter model off/on, strive off/on, ramp off, MatCap 0, spring joints 0, expression ticks off, pendulum off. Output a ranked table (ms and fps) in the cost log. Nothing else starts before this.
2. **LOW shader variant.** `update_cel_shader` already swaps cut/outline variants: add a LOW variant of the cel shader with the ramp texture replaced by a two-smoothstep constant, MatCap and the bias term compiled out (shader `#define` markers like `//NEAR_CUT`). Expected win: the +0.7 ms strive/bias step.
3. **LOW data.** 512 px palette/face atlas (`*_low.png` exists), drop spring bones and expression morphs on LOW (spring guard cap -> 0, `tick_expression` returns), pose rate stays 12.
4. **LODs.** Per-role meshes for the shipped hero (face/hair gentle, body/cloth hard) from `generate_lods`; LOW loads LOD1; gates [18] ceilings recomputed from what the Redmi sustains.
5. **Fallback only if steps 1-4 miss:** `fighter_model` per tier (procedural on LOW).

## Gates and rollout
- Each step is one commit with verify.sh + playtest + a bench row; HIGH stills compared against the current ones (same 2400x1080 key-45 set) so the look cannot drift.
- Tab 8 A/B row gets a `LOW VARIANT` toggle so the iQOO can preview LOW's look.
- Risks: LOW look differing from HIGH (mitigate with the stills diff), shader permutation count (keep it to one extra variant), no Redmi footage yet (step 1 blocks the rest).

## A5 leftovers (not built, recorded 2026-12-21; plan only, no code)
Each is per-material uniforms (patch-safe) with a slider in an existing tab and a gate check, like the rest of A5. The A2 pass must price each on the Redmi LOW before it ships.
1. **aa / ih / ou mouth shapes.** The face has one mouth-open value, so only open/closed mouths show. Needs a viseme set in the face shader (or morph targets in the VRM) and `expression_for` mappings. Cost: one more uniform vec4 on the face material.
2. **Per-arena accent colour.** A5 tints motes and debris only. Add one accent per arena look (`data/grades/looks.json`) and feed it to rim, aura, crack glow, sky ring and props, so each arena has exactly one saturated colour.
3. **Foliage / cloth wind.** `a5_wind` only sways motes. Add vertex sway in the arena shader (per-material uniform, TIME based, stepped to 12 Hz on attacks) for foliage cards and hanging cloth props.
4. **Cel props on the fighter ramp.** Arena props (pillars, crates, banners) use the arena cel shader, not the fighter tone ramp. Move them onto the same 2-band ramp + rim so props and fighters share one light.
