# VRoid export checklist (original hero)

1. **Format:** export VRM 1.0 (0.x also loads) from VRoid Studio, humanoid rig as exported, no extra bones renamed. Put it at `models/vrm/<name>.vrm`, then run `godot --headless --path . -s res://tools/vrm_convert.gd -- <name>` and `godot --headless --path . --import`.
2. **Triangles:** in the Export dialog turn polygon reduction on; target 20k tris or fewer for the whole model (HIGH budget), hair under 6k, face under 3k. The converter builds the 6k LOW version itself.
3. **Textures:** 1 material per part, no transparent layers other than lashes/eye highlights, atlas 2048 or smaller; keep skin and coat on plain flat colours (our palette resamples them). Dark coats: leave fold detail out, the shader paints folds.
4. **Naming:** keep VRoid's default material names (`Face`, `Body`, `Hair`, `Eye`, `EyeHighlight`, `FaceBrow`, `FaceMouth`, `FaceEyeline`, `FaceEyelash`); the converter maps eyes, brows and mouth by those names. Do not merge face and body meshes.
5. **Licence and meta:** set the model's VRM meta (author, commercial use allowed, redistribution allowed, modification allowed) and add a line to `models/vrm/CREDITS.md`; pick one hot accent (eye or hair-tip colour), everything else is desaturated by the look.

## Modelling notes from the Strive / Sparking Zero breakdowns (A3 part 2)
- **Hair:** merge the back hair into one smooth volume (one clump, one smooth normal field); keep the front bangs as separate strands.
- **Brows:** floating brows (their own surface above the skin), never painted into the face texture.
- **Crease lines:** cut-in crease lines on the hands and face (real edge loops or a second UV set, see `docs/A3_CREASE_LINES_PLAN.md`); the shader cannot invent them.
- **Cloth and armour:** zero-thickness single-sided pieces, no inner layer (an inner layer doubles the ink hull and the crevice occlusion).
- **Pose and fingers:** export in a T-pose, fingers along the X axis, thumb along the Z axis (the fist curl in `vrm_fighter.gd` assumes it).
