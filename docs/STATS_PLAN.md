# Fighter stats (built 2026-12-23; numbers live in data/fighter_stats.json only)

| Fighter | Health | Run m/s | Dash m/s | 3-tap string | Heavy | Reach m | Wind-up light / heavy (60 Hz frames) | Trait | Plan: health / string / heavy / reach |
|---|---|---|---|---|---|---|---|---|---|
| Zevrik | 960 | 18.5 | 68 | 205 (55/60/90) | 120 | 4.8 | 4 / 8 | Second Wind: Two dashes in the air, not one | 900 / 190 / 110 / 4.8 |
| Varkhen | 1020 | 16.0 | 62 | 215 (60/65/90) | 135 | 5.2 | 5 / 10 | Ember Plate: One hit cannot stop his heavy | 1000 / 215 / 135 / 5.2 |
| Kharzul | 1045 | 14.5 | 57 | 232 (62/72/98) | 145 | 5.4 | 6 / 12 | Fault Line: Heavy sends a crack 8 m ahead | 1080 / 240 / 150 / 5.6 |
| Dromak | 1180 | 13.5 | 54 | 265 (75/80/110) | 165 | 4.8 | 7 / 14 | Grave Grip: Third tap goes through a guard up close | 1150 / 265 / 165 / 4.6 |
| Void Wanderer | 970 | 16.0 | 62 | 215 (60/65/90) | 130 | 5.2 | 5 / 10 | Clean Read: A timed parry gives 30 more mana | 1000 / 215 / 130 / 5.2 |
| Gilded Veil | 915 | 15.5 | 60 | 205 (55/60/90) | 125 | 5.5 | 5 / 11 | Aureate Cage: A parry returns 25% of the blow | 950 / 205 / 125 / 5.5 |

Heavy wind-ups are shorter than the approved plan (13 / 15 / 18 / 22 frames -> 8 / 10 / 12 / 14): contact sync puts the damage on the
contact drawing, so the wait for it was cut first. After a blow each fighter recovers (`gaps_f`) before the next one starts; taps queue, a dash cuts it.
The third tap is caught by a guard (Dromak's grip apart); the swipe down stays the guard breaker. Fighters with numbers have one air dash (Zevrik
two), given back by the floor, a wall or a landed blow. The hidden bosses and the sample model keep the old shared numbers.
Solo: the rival has `rival_hp_mult` (1.5) times his fighter's health and hits by his fighter's power, speed, reach and wind-up. Tab 8 `fighter_stats` = off gives the old numbers.

## Bot fights (`bash tools/bot_fights.sh 150`, 300 fights per pairing, both sides)
```
row beats col   Varkhen   Zevrik   Dromak  Kharzul Void Wan Gilded V     mean
Varkhen               -    49.3%    49.0%    53.3%    48.0%    50.7%    50.1%
Zevrik            50.7%        -    44.7%    41.7%    52.0%    48.3%    47.5%
Dromak            51.0%    55.3%        -    44.7%    52.0%    45.7%    49.7%
Kharzul           46.7%    58.3%    55.3%        -    49.3%    53.0%    52.5%
Void Wanderer     52.0%    48.0%    48.0%    50.7%        -    50.3%    49.8%
Gilded Veil       49.3%    51.7%    54.3%    47.0%    49.7%        -    50.4%
bot side wins 62.0% (mirror 62.7%), 150 fights per side, 27.3 s each, pairings outside 45-55%: 3 of 15
```
The bot is a simple player with human pauses; the other side is the game's own rival, levelled for the test (2.5x health, 140 damage). It does not
use Zevrik's second air dash or his speed to run rings round anyone, so a good Zevrik player is better than his row. 300 fights = +-6 points per cell.

## Same numbers on both phones
See the PvP section of AGENT_HANDOFF.md: checksum in JOIN / ACCEPT, move numbers with a counter, the phone that is hit looks the damage up.
