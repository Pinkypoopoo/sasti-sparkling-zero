# Fighter stats (numbers live in data/fighter_stats.json only; retuned for all thirteen on 2026-12-25)

| Fighter | Health | Run m/s | Dash m/s | 3-tap string | Heavy | Reach m | Wind-up light / heavy (60 Hz frames) | Trait |
|---|---|---|---|---|---|---|---|---|
| 01 Varkhen | 1010 | 16.0 | 62 | 212 (59/64/89) | 134 | 5.2 | 5 / 10 | Ember Plate: One hit cannot stop his heavy |
| 02 Neris | 1000 | 15.0 | 60 | 211 (59/63/89) | 129 | 5.3 | 5 / 11 | Still Water: Mends a little when almost beaten |
| 03 Zevrik | 1010 | 18.5 | 68 | 221 (59/65/97) | 129 | 4.8 | 4 / 8 | Second Wind: Two dashes in the air, not one |
| 04 Dromak | 1085 | 13.5 | 54 | 247 (70/75/102) | 153 | 4.8 | 7 / 14 | Grave Grip: Third tap goes through a guard up close |
| 05 Ilyth | 980 | 17.0 | 64 | 218 (61/65/92) | 123 | 4.9 | 4 / 10 | Widow's Fire: Her heavy leaves a fire that burns on |
| 06 Othren | 990 | 15.5 | 60 | 214 (59/65/90) | 132 | 5.3 | 5 / 11 | Undertow: Heavy blows lose a fifth of their force on him |
| 07 Saevra | 970 | 17.5 | 66 | 219 (60/64/95) | 132 | 5.0 | 4 / 9 | Carrion Eye: Hits harder once you are low on health |
| 08 Kharzul | 1005 | 14.5 | 57 | 223 (60/69/94) | 140 | 5.4 | 6 / 12 | Fault Line: Heavy sends a crack 8 m ahead |
| 09 Rhaziel | 1005 | 13.8 | 55 | 229 (63/69/97) | 142 | 4.9 | 6 / 13 | Last Ember: One killing blow a round leaves him standing |
| 10 Maelith | 980 | 15.8 | 61 | 220 (59/65/96) | 135 | 5.4 | 5 / 11 | Black Ice: Her heavy slows you for a moment |
| OG Void Wanderer | 995 | 16.0 | 62 | 221 (62/67/92) | 133 | 5.2 | 5 / 10 | Clean Read: A timed parry gives 30 more mana |
| OG Gilded Veil | 945 | 15.5 | 60 | 212 (57/62/93) | 129 | 5.5 | 5 / 11 | Aureate Cage: A parry returns 25% of the blow |
| OG Ismere | 975 | 17.0 | 64 | 217 (58/64/95) | 129 | 5.0 | 4 / 9 | Dust Veil: Blows close behind the first hurt less |

Heavy wind-ups are shorter than the approved plan (13 / 15 / 18 / 22 frames -> 8 / 10 / 12 / 14): contact sync puts the damage on the
contact drawing, so the wait for it was cut first. After a blow each fighter recovers (`gaps_f`) before the next one starts; taps queue, a dash cuts it.
The third tap is caught by a guard (Dromak's grip apart); the swipe down stays the guard breaker. Fighters with numbers have one air dash (Zevrik
two), given back by the floor, a wall or a landed blow. The hidden bosses and the sample model keep the old shared numbers.
Solo: the rival has `rival_hp_mult` (1.5) times his fighter's health and hits by his fighter's power, speed, reach and wind-up. Tab 8 `fighter_stats` = off gives the old numbers.

Traits that change a blow (Dust Veil, Carrion Eye, Widow's Fire, Undertow, Still Water, Last Ember, Black Ice) are rules in `fighter_traits.gd`; the side
that is hit applies them, in solo and in PvP.
Why everybody moved on 2026-12-25: the rival's counters to mashing hit the player now instead of the rival, which made slow hard hitters (Dromak, Kharzul)
stronger and light ones weaker. Only health and damage were changed, speed, reach, wind-ups and traits are the design.

## Bot fights (100 per pairing, 50 from each side; `bash tools/bot_fights.sh 50`)
```
row beats col   Varkhen   Zevrik   Dromak  Kharzul Void Wan Gilded V   Ismere   Saevra    Ilyth   Othren    Neris  Rhaziel  Maelith     mean
Varkhen               -    45.0%    54.0%    59.0%    47.0%    44.0%    52.0%    51.0%    55.0%    50.0%    48.0%    47.0%    47.0%    49.9%
Zevrik            55.0%        -    44.0%    50.0%    53.0%    48.0%    55.0%    46.0%    51.0%    52.0%    49.0%    55.0%    45.0%    50.2%
Dromak            46.0%    56.0%        -    49.0%    51.0%    53.0%    50.0%    56.0%    60.0%    50.0%    43.0%    48.0%    58.0%    51.7%
Kharzul           41.0%    50.0%    51.0%        -    45.0%    48.0%    52.0%    53.0%    57.0%    44.0%    57.0%    51.0%    49.0%    49.8%
Void Wanderer     53.0%    47.0%    49.0%    55.0%        -    57.0%    52.0%    55.0%    45.0%    54.0%    54.0%    46.0%    51.0%    51.5%
Gilded Veil       56.0%    52.0%    47.0%    52.0%    43.0%        -    48.0%    48.0%    45.0%    49.0%    45.0%    44.0%    50.0%    48.2%
Ismere            48.0%    45.0%    50.0%    48.0%    48.0%    52.0%        -    52.0%    59.0%    42.0%    51.0%    49.0%    46.0%    49.2%
Saevra            49.0%    54.0%    44.0%    47.0%    45.0%    52.0%    48.0%        -    54.0%    47.0%    40.0%    49.0%    43.0%    47.7%
Ilyth             45.0%    49.0%    40.0%    43.0%    55.0%    55.0%    41.0%    46.0%        -    44.0%    52.0%    36.0%    49.0%    46.2%
Othren            50.0%    48.0%    50.0%    56.0%    46.0%    51.0%    58.0%    53.0%    56.0%        -    58.0%    50.0%    61.0%    53.1%
Neris             52.0%    51.0%    57.0%    43.0%    46.0%    55.0%    49.0%    60.0%    48.0%    42.0%        -    47.0%    40.0%    49.2%
Rhaziel           53.0%    45.0%    52.0%    49.0%    54.0%    56.0%    51.0%    51.0%    64.0%    50.0%    53.0%        -    61.0%    53.2%
Maelith           53.0%    55.0%    42.0%    51.0%    49.0%    50.0%    54.0%    57.0%    51.0%    39.0%    60.0%    39.0%        -    50.0%
bot side wins 45.0% (mirror 0.0%), 50 fights per side, 19.8 s each, pairings outside 45-55%: 29 of 78
```
Read the last column: it stands on 1200 fights (about +-3 points). A single cell stands on 100 (about +-10), so even perfectly level fighters would
have a third of the cells outside 45-55%. The bot is a simple player with human pauses against the game's own rival, levelled for the test (1.5x health,
100 damage); at the solo settings (1.5x, 55) the same bot wins about 95%. It uses neither Zevrik's second air dash nor his speed.

## Same numbers on both phones
See the PvP section of AGENT_HANDOFF.md: checksum in JOIN / ACCEPT, move numbers with a counter, the phone that is hit looks the damage up.
