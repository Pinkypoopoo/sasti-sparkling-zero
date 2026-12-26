# The vast world: one page, a plan only (2026-12-26)

But for the small court at the end nothing here is built. Numbers marked *measured* come from the laptop (Quadro T2000, 1600 x 720) on this day; phones are not measured yet.

**Where we stand.** Three round arenas of 92 m radius, one loaded at a time. Changing one costs 11 to 38 ms (*measured*: call of `travel_to_region`; the picture after it 17 to 22 ms, once 90 ms on TARGET), video memory stays at 117 to 121 MB on LOW and 168 MB on TARGET whichever arena is up (*measured*). So an arena is cheap: the world does not need big loading, it needs ways between places.

**The idea: big regions joined by paths, not one open field** (decided by the user, 2026-12-26). Each region grows round one arena, and between two regions lies a *path*: a bridge, a stair, a canyon of 60 to 120 m that is run, dashed and wall-run in 5 to 10 seconds. No fights on a way, only small sights and one secret each.

```
   [Ink Cathedral] ==bridge of candles== [Gothic Eclipse] ==black stair== [Ash Court*]
          \\                                   ||
        drowned nave*                    root canyon*
             \\                                ||
              [Drowned Quay*] ==lift shaft== [Megastructure] ==endless hall*== 
                 * = new, later; after the turn the paths lead up, to the moon
```

**Exactly two moons** (decided by the user, 2026-12-26). They exist already, as two cards that turn round the sky once in a quarter of an hour (`world_story.gd`, `ensure_twin_moons`): **Shukla**, white, and **Krishna**, black with a burning edge.
- **First half of the story:** both are ordinary moons, pale and round and quiet. So Krishna has to look normal at first; the black disc of today is what he becomes.
- **Halfway:** one turns **red**, the other goes into **eclipse**, in front of the player's eyes. The cause is the player's own **kind mistake**: something done to help. Nobody blames him for it; that is worse.
- **Second half: the climb to the moon.** The paths lead upward from here, each region higher than the last, the two moons larger in every sky, and the story ends up there.
- Every region keeps its light and colour in the first half; after the turn a second, red light comes from the other side, so the shadows change.
- Cost: two materials that exist; the turn is one number from 0 to 1.

What the sky showed until 2026-12-26 (the last two are gone since then, by the user's word; `look_sky.gdshader` draws nothing round any more, gate look_test checks it):
| disc | what it is | in the plan |
|---|---|---|
| white, large | Shukla | stays, a moon |
| black with a burning edge | Krishna | stays, but pale and whole until the turn |
| pale with a thin ring and a wide halo | the arena's own light (the sun of `look_sky.gdshader`), it stands where the shadows come from | DONE: only a wide faint glow is left, no disc, no ring; the light and the shadows are the same |
| small, pale, with a ring, opposite the light, mostly behind the player | a moon painted into the same sky (`a5_paint`) | DONE: gone |
So exactly two moons stand in the sky now, in all three arenas and on every tier. `tools/sky_shots.gd` takes stills of the whole sky.

**How it loads.** Three rings, only along the way the player walks:
1. *Here*: the place he stands in, complete (colliders, fighters, life).
2. *Next*: when he enters a way, the place at its end is built behind a turn or a gate, a few milliseconds a frame (`arena_batch`, `skyline` and `arena_bounds` already build from numbers; they would be cut into steps of at most 3 ms).
3. *Far*: every other place is one flat painted card on the horizon, as the towers are today.
Leaving a way frees the place behind. Never more than two places at once.

**What it costs on phones (estimates, to be measured first).**
| | now | with a way and the next place |
|---|---|---|
| video memory, LOW | 117-121 MB | about +25 MB |
| triangles, LOW | 14 000-18 000 | +4 000 on a way (the next place shows only its card) |
| draw calls, LOW | 32-40 | +6 |
| longest picture while building | 17-22 ms on the laptop | must stay under 25 ms on the Redmi: build in steps |
| size of the patch | - | about +1 MB a place (numbers, no pictures) |
The Redmi's Gothic Eclipse already runs at 0.55 of its size. A way must therefore be *cheaper* than an arena: no mirror floor, no crowds.

**In linked matches** nothing changes: the host picks one arena, its gates are shut.

**Smallest first test: built the same day, for you to judge** (TARGET, Gothic Eclipse, east wall, switch `world_court`): a gate, a passage of 16 m, a round court of 24 m radius, the rival follows. On the laptop it costs nothing measurable. Next to it would come a real way of 60 to 120 m. The test answers the three open questions: does running there feel good, does the camera cope with a narrow place, does the Redmi stay over 40 pictures a second while the court is built.

**Decided:** big regions with paths; exactly two moons, the turn halfway, the player's kind mistake, the climb to the moon as second half.
**To decide by you:** 1. what the kind mistake is, and for whom it was meant; 2. which of the two moons turns red; 3. whether paths may hold small enemies. All three are story; the user has not decided them (2026-12-26): do not build or guess them.
