# The vast world: one page, a plan only (2026-12-26)

But for the small court at the end nothing here is built. Numbers marked *measured* come from the laptop (Quadro T2000, 1600 x 720) on this day; phones are not measured yet.

**Where we stand.** Three round arenas of 92 m radius, one loaded at a time. Changing one costs 11 to 38 ms (*measured*: call of `travel_to_region`; the picture after it 17 to 22 ms, once 90 ms on TARGET), video memory stays at 117 to 121 MB on LOW and 168 MB on TARGET whichever arena is up (*measured*). So an arena is cheap: the world does not need big loading, it needs ways between places.

**The idea: an island chain round a dead city.** Each arena is a place, and between two places lies a *way*: a bridge, a stair, a canyon of 60 to 120 m that is run, dashed and wall-run in 5 to 10 seconds. No fights on a way, only small sights and one secret each.

```
                 Planet of Light (east sky)
   [Ink Cathedral] ==bridge of candles== [Gothic Eclipse] ==black stair== [Ash Court*]
          \\                                   ||
        drowned nave*                    root canyon*
             \\                                ||
              [Drowned Quay*] ==lift shaft== [Megastructure] ==endless hall*== (story end)
                 Planet of Dark (west sky)            * = new, later
```

**Two moons.** A **Planet of Light** in the east and a **Planet of Dark** in the west stand in every sky, both drawn as ordinary moons: pale, round, quiet, one with a thin ring. Nobody speaks of them. In every place they stand where that place's own light comes from, so the player has always seen them. At **one** big story moment (proposal: the end of the third act, when Eclipse Sovereign loses) the light one opens like an eye and the dark one goes out, and from then on every arena has a second light: the shadows turn, the enemy's colours change sides, and the two are the last two places of the world. Cost: two discs in the sky shader that already draws a moon and an eclipse; the change is one number from 0 to 1.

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

**To decide by you:** 1. islands with ways (this plan) or one open field (much dearer, needs new controls); 2. the story moment of the two planets; 3. whether ways may hold small enemies.
