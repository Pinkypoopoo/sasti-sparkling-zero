# A3 item 7: inner crease lines by axis-aligned line texture + UV overlap (PLAN ONLY, nothing built)

Idea (Strive method): paint the inner lines (brow ridge, nose side, cloth creases, finger gaps) as a tiling line texture whose
direction is locked to the model's UV axes, and let UV islands overlap so the same line lands where the artist wants it; no extra geometry,
no extra ink pass. The ink hull stays for the silhouette only.

Why it needs the original hero: the CC0 sample's UVs are packed for a colour atlas, islands do not overlap and are not axis-aligned,
so a line texture would swim. A VRoid export has the same problem unless the UVs are authored.

What the VRoid hero export needs (adds to `docs/VROID_EXPORT_CHECKLIST.md`)
1. A second UV set (UV2) per surface, used only for lines: face, hair clumps, each garment piece.
2. In UV2, islands laid out so U runs along the length of the limb/fold and V across it; overlapping islands are allowed and wanted.
3. Garment pieces with creases (sleeve elbows, skirt hem) get a crease strip: a thin UV band along the fold, mapped onto a 1-D line texture.

Engine work when the hero exists (about 1 block)
- Converter: pass UV2 through (today UV2 carries palette index and hand flag; move those to the COLOR.b/a or a custom channel, or use a third set if the mesh format allows).
- Shader: sample a 256x16 line texture with UV2, multiply into the base colour with `npr_outline` tint; width from COLOR.g, strength slider `crease_strength`.
- Cost: one extra texture fetch per fragment on HIGH; LOW skips it.
- Gate: converter test checks UV2 range and that no vertex lost its palette index.
