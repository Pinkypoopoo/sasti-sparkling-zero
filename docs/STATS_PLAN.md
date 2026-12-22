# Fighter stats: PLAN ONLY (2026-12-22, waits for the user's OK, nothing is built)

Today every fighter shares one set: 1000 health, run 16 m/s, dash 62 m/s, taps 85 / 95 / 130 in solo. In PvP every hit is a flat 65
within 5.2 m, whichever move it was, and the attack is one bit in one packet, so a lost packet is a lost hit.

| Fighter | Health | Run m/s | Dash m/s | 3-tap string | Heavy | PvP reach m | Wind-up light / heavy s | One trait |
|---|---|---|---|---|---|---|---|---|
| Zevrik | 900 | 18.5 | 68 | 190 (50/55/85) | 110 | 4.8 | 0.07 / 0.21 | Second Wind: one extra dash in the air |
| Varkhen | 1000 | 16 | 62 | 215 (60/65/90) | 135 | 5.2 | 0.083 / 0.25 | Ember Plate: one hit cannot stop his heavy (damage still counts) |
| Kharzul | 1080 | 14.5 | 57 | 240 (65/75/100) | 150 | 5.6 | 0.10 / 0.30 | Fault Line: a grounded heavy sends a crack 8 m ahead (40% damage, jump over it) |
| Dromak | 1150 | 13.5 | 54 | 265 (75/80/110) | 165 | 4.6 | 0.12 / 0.36 | Grave Grip: his third tap goes through a guard within 2.5 m |
| OG Void Wanderer | 1000 | 16 | 62 | 215 (60/65/90) | 130 | 5.2 | 0.083 / 0.25 | Clean Read: a perfect parry gives 30 mana |
| OG Gilded Veil | 950 | 15.5 | 60 | 205 (55/60/90) | 125 | 5.5 | 0.09 / 0.27 | Aureate Cage: a parry returns 25% of the blow |
| OG Ink-Vein Oni | 1120 | 14 | 56 | 250 (70/75/105) | 155 | 5.0 | 0.11 / 0.34 | Vein Hide: light hits do not stop his heavy |
| OG Eclipse Sovereign | 920 | 17.5 | 66 | 195 (50/55/90) | 115 | 5.1 | 0.075 / 0.23 | Umbra Step: a feint costs no recovery |

Balance idea: assuming a full string takes about 1.10 s (Zevrik), 1.25 (Varkhen), 1.40 (Kharzul), 1.55 (Dromak), all four deal about 172 damage
per second when nobody dodges. Health then favours the slow ones; speed, first contact and the trait favour the fast ones. Strings needed
against 1000 health: 5.3 / 4.7 / 4.2 / 3.8. These are starting values: 200 bot fights per pairing, then every pairing between 45 and 55% wins.

## Same numbers on both phones
1. One file, `data/fighter_stats.json`, is the only source in PvP. Tab 8 damage, health and speed sliders are ignored while linked.
2. JOIN and ACCEPT carry a checksum of that file. Different checksum = no link, and both phones say "Install the same patch on both phones".
3. An attack is sent as move number + a counter, repeated in every packet until the next one, so a lost packet cannot lose a hit.
4. The phone that is hit looks the damage up in its own copy (attacker's slot + move), checks reach with that fighter's number, and stays the
   owner of its own health, as today. Nobody sends a damage number.
5. Gate [21] grows: two processes with different fighters trade every move and must agree on both health bars; a changed file must be refused.

Order to build: file + solo use, then PvP moves and checksum, then traits one per commit.
