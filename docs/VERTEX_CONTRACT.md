# Vertex data contract (what every channel means today, state at A3 part 2)

| Channel | Procedural fighters (Blender) | VRM fighters (converter) | Read by |
|---|---|---|---|
| COLOR.r | shadow bias, 0.5 neutral (0 crevice, 1 highlight) | crevice mask from 12-ray occlusion (below 0.5 only); on FACE SKIN it holds the SDF coordinate across the face | cel shader: `bias_map = (a > 0.5) ? 0.5 : r`; cut = `strive_threshold + (0.5 - r) * strive_bias_strength`; tone ramp reads the same shifted value |
| COLOR.g | outline weight 0..1 | outline weight: 1 on the silhouette, down to 0.45 in creases, 0 near eyes and mouth | ink hull width x g |
| COLOR.b | specular / MatCap mask (gold, iron, visor) | 1 on gloss materials (names with metal, armor, chain, buckle, button, accessory, gold, ring, belt, shoe, boot); on FACE SKIN it holds the SDF coordinate down the face | stepped half-vector highlight and the view-space MatCap, both masked by b (0 on face skin) |
| COLOR.a | SDF face switch (> 0.5) | same | face SDF path; also makes the shader ignore r/b as bias/gloss |
| UV | albedo | albedo atlas tile | |
| UV2.x | palette index | palette index (face detail: feature id 1 eye white/lash, 2 brow, 3 mouth, 4 iris, 5 highlight) | |
| UV2.y | free | hand flag (0 body, 1 hand, 2 cuff, 3 other) + 0.4 x ink pushback share (0..1) | near-cut / hand width compare against ranges, so the fraction is safe; hull shader reads `fract` for the pushback |
| instance uniforms 0-13 | 0-2 dent, 3 hit flash, 4 rim colour, 5 outline colour, 6-7 smear, 8-9 near cut, 10 expression, 11 fighter key light, 12 fighter ramp set, 13 look target | | |

Why the pushback rides in UV2.y: R, G, B and A are all taken (and R/B double as SDF coordinates on the face skin), so a new
per-vertex amount needs either a custom mesh channel or a spare fraction. The fraction is 0.4 wide so every existing range test
(`< 0.5`, `> 1.5`, `< 2.5`) still holds.
