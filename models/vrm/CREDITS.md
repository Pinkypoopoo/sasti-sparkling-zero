# VRM sources and credits

Raw `.vrm` files are git-ignored (large). Download them again from the source below; the converted fighter scenes
(`*.fighter.tscn`) are what the game ships.

## AvatarSample_D_Darkness.vrm (test character)
- Author: VRoid Project (pixiv). Released by VRoid under **CC0** (public domain dedication).
- Source: https://opengameart.org/content/vroid-studio-cc0-models (file `avatarsample_d_darkness.zip`, entry
  `AvatarSample_D_Darkness.vrm`), exported from VRoid Studio 0.14.0. Their note: these models come from alpha versions of VRoid
  Studio and were explicitly released by VRoid under CC0
  (https://vroid.pixiv.help/hc/en-us/articles/4402614652569-Do-VRoid-Studio-s-sample-models-come-with-conditions-of-use).
- SHA-256 of the file we used: `037951ea624ff5ab8ef302e00abe74edfe823f381f009a8455f962e62357d42a` (21,043,628 bytes).
- The model's own embedded VRM metadata, read by the importer on 2026-12-15: `license_name = CC0`, `allowed_user_name = Everyone`,
  `commercial_usage_type = AllowCorporation`, `modification = AllowModificationRedistribution`, `allow_redistribution = Allow`,
  `violent_usage = Allow`, `sexual_usage = Allow`, `credit_notation` = not required (hub licence URL says `credit=unnecessary`).
- Use here: slot 0, the test model, and the base body the converted fighters are reshaped from. It is a stock sample, not a character
  of this game: since 2026-12-24 slot 15, Ismere (own body shape, face, hair, outfit, moves; `data/roster/ismere.json`), stands where the
  bare sample used to show up as the default rival.

## target/Varkhen_A, target/Varkhen_B (TARGET tier, own Varkhen)
- Body: as above. Heads: `art/heads/README.md` (both CC0; B = Blender Studio, Human Base Meshes, Dan Ulrich).

## Other candidates checked and rejected
- godot-vrm samples: Alicia Solid (Nikoniko/DWANGO licence, restricted) and Godette (CC-BY 3.0, low-poly, no anime character).
