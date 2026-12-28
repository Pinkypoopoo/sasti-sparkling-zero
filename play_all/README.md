# play_all: one start for every test

One command for the laptop (fish or bash). The first time it downloads the branch into `~/ssz-tests`, after that it only gets what is new:

    test -d ~/ssz-tests; or git clone --depth 1 -b sprite-lab https://github.com/Pinkypoopoo/sasti-sparkling-zero ~/ssz-tests; bash ~/ssz-tests/play_all/start.sh

(bash instead of fish: `||` in place of `; or`.) It shows a list with pictures; F10 in a test comes back to it. Every test has its own save under
`~/.cache/ssz-tests`, so the real save and the normal game are not touched. No net: it starts the version that is there.

| Test | Opens | Belongs to |
|---|---|---|
| New combat | `fight.gd`: Varkhen against Varkhen, F3 = the fight as it was, F4 = gore | the game's own files |
| First / third person | `camera_lab/play.tscn` | `camera_lab/` |
| Living arena | `world_lab/play.gd` through `nave.gd` | `world_lab/` |
| Loop boss | `loop_lab/loop.tscn` | `loop_lab/` |
| Drawn look | `fight.gd` with `look=1`: the game's own switch `look4` (SETTINGS, FIGHTERS), F3 = the look of today | `sprite_lab/` |
| The whole game | `boot.tscn` | the game |

`tests.gd` is the list: a new test is one more entry there and a 960x540 picture in `pictures/`. No file of another folder is changed.

After a change in any folder: `bash play_all/check.sh` picks each test, lets it run and goes back with F10 (half a minute, no window). With a folder behind it,
it saves a picture of each test there.

If Godot 4.7 is not found: `env GODOT=/path/to/godot bash ~/ssz-tests/play_all/start.sh`. It looks on the path and in `~/Downloads`.

## On a phone

`KEY=<ssz-tests.keystore> bash play_all/build_phone.sh` builds `build/ssz-tests.apk`, the app "SSZ Tests": the same list and the same tests, beside the normal game,
with a save of its own and without update checks. `phone.gd` is the list, `phone_bar.gd` the TEST button with what the laptop has on keys (`touch` and `taps` in
`tests.gd`), `nave_phone.gd` the living arena as a node. BACK TO THE LIST starts the app again, so every test begins clean. The key is not in the repo.
