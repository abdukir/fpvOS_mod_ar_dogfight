# Dogfight

An AR game for fpvOS goggles, made with [fpvOS ModKit](https://github.com/gehee/fpvOS_modkit) 2.

![Dogfight](cover.jpg)

**How it is played:** there are aircraft in the air with you.

- **CHASE:** stay close behind one that flies its patterns, and keep it in the picture. The longer you hold on, the more it
  counts (up to X5) and the bolder it flies. RASCAL, a little wing, is different: it runs away when you come near. Touch it.
  Every hard turn costs it battery, and with little left it cannot dodge any more.
- **RAID:** waves of them attack a station that hangs in the middle of the field. Your guns fire by themselves at what is
  in the ring, where the small mark says. Raiders dive at the station, bombers are slow and take many hits, hunters come
  after you. Too many hits and your guns are down for 4 seconds. It is over when the station is lost.

After a round the next one starts by itself.

**Options:**

| | |
|---|---|
| Game | CHASE or RAID |
| Plane | For a chase. SUNNY and BIG MO are easy to follow; BRAWLER and NIGHT RAY turn harder; STILETTO and COMET are fast; RASCAL runs away. |
| Round | How long a chase is: 60 to 180 s |

**What it needs:**

- GPS, and an open field: about 120 by 75 m ahead of you, or a play area with at least 105 by 60 m inside it.
- 25 m of height or more. The aircraft stay at least 5 m over the ground at your take-off, in RAID 10 m.
- **A spotter.** You will look at the aircraft and turn hard. A mod cannot see trees, wires or people, and the aircraft
  fly through them. Fly where it is safe and allowed.

**Runs on:** Caddx Ascent VRX Pro (fpvOS with ModKit 2).

**To try it from this folder:** copy the folder to `fpvos/mods/dogfight` on the goggles' SD card.

**State:** checked with ModKit's own checker and made-up pilots. It has not been flown with real goggles yet.

## For those who change it

| | |
|---|---|
| `main.luau` | One round after the other, and what is said of it |
| `chase.luau`, `raid.luau` | The rules |
| `flight.luau`, `crafts.luau` | How the aircraft fly, and which there are |
| `room.luau` | Where in the field it is played |
| `show.luau`, `noise.luau` | What is drawn and heard |
| `src/` | Makes `assets/`, `sounds.json` and the covers: `make_models.py`, `make_sounds.py`, `make_covers.py` |
| `test/` | Made-up pilots play the rules for many rounds. `run.cpp` is built against ModKit's Luau. |

All aircraft, names and sounds are this mod's own, made by the scripts in `src/`.

MIT licence (`LICENSE`).
