# Roster 10 design sheets (Block H)

The user's design sheets, named by the title on each sheet. Single sheets win over `roster_sheet.png` where they
differ; the accents below come from `roster_sheet.png`. This folder has a `.gdignore`: the sheets never ship.

| # | Fighter | Sheet | Accent |
|---|---------|-------|--------|
| 01 | Varkhen, the Ash Warden (fire) | `01_varkhen.png` | #FF482B |
| 02 | Neris | `02_neris.png` | #35D5DA |
| 03 | Zevrik | `03_zevrik.png` | #B9F54A |
| 04 | Dromak | `04_dromak.png` | #E8AC35 |
| 05 | Ilyth | `05_ilyth.png` | #FF245D |
| 06 | Othren | `06_othren.png` | #467BFF |
| 07 | Saevra | `07_saevra.png` | #BD83FF |
| 08 | Kharzul | `08_kharzul.png` | #64E39B |
| 09 | Rhaziel | `09_rhaziel.png` | #FF8329 |
| 10 | Maelith | none (only on `roster_sheet.png`) | #89EFFF |

All ten are built (2026-12-24). Slot 15 Ismere has no sheet: her design is `tools/roster/build_ismere.py`. Newer fighters use `roster_wear.py`
(plate legs and arms, capes, long hair, masks) on top of `roster_parts.py`. Both looks side by side: `tools/roster/compare_looks.gd`.
Shoot stills with an empty profile (`XDG_DATA_HOME=$(mktemp -d)`): a saved look on the PC lights fighters differently from a phone.

Build a fighter: `bash tools/roster/build_fighter.sh <id>` (data in `data/roster/<id>.json`, parts in `tools/roster/build_<id>.py`
on `roster_parts.py`). Build + quick look next to the sheet: `bash tools/roster/look.sh <id> <label>`. In game: Tab 8 `vrm_model` = the # above.
Face work (json `face.eyes`, no Blender): `bash tools/roster/face_look.sh <id> <label> --convert`; review sheet: `bash tools/roster/face_set.sh <id> <label> [before_label]`.
Stills next to the sheet: `godot --path . --resolution 1200x540 -s res://tools/roster/roster_stills.gd -- <id> <label> <tier 0..3> [ink_comic 0/1]`,
then `bash tools/roster/compare_sheet.sh docs/roster/NN_<id>.png /tmp/ssz_stills/<label> <id> <caption> <out.png>`.

## Own movement (Block M2)
`tools/roster/moves_<id>.py` holds the key poses; bake with
`blender -b --factory-startup --python-exit-code 1 --python tools/roster/build_moves.py -- <id>` into `models/moves/<id>_moves.glb`,
then list the clips in the fighter's json under `moves`. A clip that is not listed is the shared one. Attack clips keep the shared length
and contact time. Look at it with `bash tools/roster/moves_sheet.sh <id> <label> side|front|fight [seconds]`.
Licence of every clip: original, hand-keyed for this game; nothing traced, captured or copied.
