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
