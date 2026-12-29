# Hand signs and the first summon (2026-12-30, a version to try)

Nothing here is decided. Pumpkin's wish was "hand-sign casting with both thumbs, summoning while standing still, weapon buffs". The five signs, the four arts, the Tollkeeper, every number and the switch being ON are Claude's proposal. Solo fights only; linked matches and the teaching fight do not have it. Own signs, own creature, no letter of any alphabet and no pose of any known series.

Switch: SETTINGS > HAND SIGNS (`hand_signs`). Off = no button, the key does nothing.

## How it is played

- Phone: SIGNS (the round button up and right of WEAVE, can be moved like all others). He raises his hands and stands still. The left half of the screen is his left hand, the right half his right hand. Flick both thumbs at the same moment.
- Keyboard: Left CTRL. Left hand W A S D, right hand the arrows, I J K L or a flick of the mouse. Any other key closes it.

| Sign | Both hands |
|---|---|
| RISE | up |
| ROOT | down |
| OPEN | away from each other |
| CLOSE | towards each other |
| TURN | one up, one down |

| Art | Signs | What it does | Mana |
|---|---|---|---|
| INK BURST | CLOSE, OPEN | a wave of 5 m, 45 damage, throws him back | 14 |
| INK FANG | ROOT, RISE | the floor under him blackens, 0.34 s later a black fang throws him up, 90 damage; he can step off | 16 |
| BLACK EDGE | RISE, CLOSE, TURN | draws the weapon, 12 s of black flame, own blows x 1.35 (fists too, when a fighter has no weapon) | 25 |
| TOLLKEEPER | ROOT, CLOSE, TURN, OPEN, then 0.7 s still | a tall thing with a cracked bell for a head. 10 s; the bell tolls, a ring shows where its hand will fall, for the last 0.4 s the place stays. 75 damage a hand, both hands 98 | 45, then 20 s rest |

A sign that leads nowhere drops the row. A hit breaks everything, the mana of the signs is gone. The call throws back whoever is within 9 m once, without damage, also through a guard.

## Fair for keyboard and thumbs

Both need two hands at the same moment (0.3 s apart at most), both have 0.2 s at least between two signs, and a mouse has to lie still for 0.09 s before it counts again.

## Measured (`tools/sign_risk.gd`, the game's own rival on WARRIOR, a practised hand: a sign every 0.35 s)

- In the open: INK BURST 15 of 21, INK FANG 15 of 21, BLACK EDGE 7 of 21, the TOLLKEEPER 0 of 36.
- Right after the rival was thrown away or his guard was broken: the TOLLKEEPER came 48 of 48 at 0.35 and 0.45 s a sign, so it has to be earned first. At 0.55 s a sign it still comes after a broken guard (12 of 12), no longer after a throw (0 of 12).
- With 1.2 s standing still it never came at all, that is why it is 0.7 s.
- Its hands hit the rival, who fights the player meanwhile, 161 times of 192. It strikes from the side, so it does not hide him.
- The four difficulties gave the same result, the rival's pressure on somebody who stands still does not depend on them.

## Files

`hand_signs.gd` rules and input, `sign_fx.gd` + `sign_ink.gdshader` drawings, `tollkeeper.gd` + `tollkeeper.gdshader` the creature (built from numbers, no model file), `signs_hud.gd` the screen, `varkhen_signs.gd` his poses (baked by `tools/bake_moves.gd`). Sliders `sign_*`. Gate [48] `signs_test.gd`. Pictures and film: `tools/sign_film.gd`.

Not judged: how it feels under real thumbs, how it sounds, how fast it is on a phone. Only Varkhen has hands drawn for it; the others hold them roughly.
