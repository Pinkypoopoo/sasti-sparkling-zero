# Third-party addons

| Addon | Source | Commit | Licence | Notes |
|---|---|---|---|---|
| `addons/vrm` (VRM importer, spring bones) v2.0.1 | https://github.com/V-Sekai/godot-vrm | `e15199f980064028bfa4fbee5e70dddb82dd55c3` (2026-07-08) | MIT, see `addons/vrm/LICENSE` | Used only at conversion time (`tools/vrm_convert.gd`) and for spring-bone data. The repo's own sample `.vrm` files carry other licences and are NOT included. |
| `addons/Godot-MToon-Shader` v3.4.0 | https://github.com/V-Sekai/Godot-MToon-Shader (same files as inside godot-vrm) | `7aaabd21eb7ac9734c82053bad69f16fce6c33ea` (2026-07-08) | MIT (c) V-Sekai contributors, (c) 2018 Masataka SUMI, see its `LICENSE` | Needed by the VRM importer; our fighters do not render with MToon. |

Both are enabled in `project.godot` ([editor_plugins]). `tools/check_warnings.gd` skips `res://addons/`.
Checked on Godot 4.7.1.stable: headless import of a VRM works (a VRM 0.x sample logs
"Mesh N material 0 has no replacement material" for materials the addon cannot map; harmless for our converter).
