# VRoid export checklist (original hero)

1. **Format:** export VRM 1.0 (0.x also loads) from VRoid Studio, humanoid rig as exported, no extra bones renamed. Put it at `models/vrm/<name>.vrm`, then run `godot --headless --path . -s res://tools/vrm_convert.gd -- <name>` and `godot --headless --path . --import`.
2. **Triangles:** in the Export dialog turn polygon reduction on; target 20k tris or fewer for the whole model (HIGH budget), hair under 6k, face under 3k. The converter builds the 6k LOW version itself.
3. **Textures:** 1 material per part, no transparent layers other than lashes/eye highlights, atlas 2048 or smaller; keep skin and coat on plain flat colours (our palette resamples them). Dark coats: leave fold detail out, the shader paints folds.
4. **Naming:** keep VRoid's default material names (`Face`, `Body`, `Hair`, `Eye`, `EyeHighlight`, `FaceBrow`, `FaceMouth`, `FaceEyeline`, `FaceEyelash`); the converter maps eyes, brows and mouth by those names. Do not merge face and body meshes.
5. **Licence and meta:** set the model's VRM meta (author, commercial use allowed, redistribution allowed, modification allowed) and add a line to `models/vrm/CREDITS.md`; pick one hot accent (eye or hair-tip colour), everything else is desaturated by the look.
