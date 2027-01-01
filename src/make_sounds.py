#!/usr/bin/env python3
# Makes sounds.json: recipes the goggles make each sound from. No recordings.
#   python3 src/make_sounds.py sounds.json
import json, sys


def tune(volume, *notes):       # (Hz, ms) one after the other; Hz 0: a rest
    at, layers = 0.0, []
    for hz, ms in notes:
        if hz:
            layers.append({"wave": "triangle", "level": .55, "hz": hz, "at": round(at, 3), "attack": .004, "hold": ms / 1000 * .7, "decay": ms / 1000 * .6})
            layers.append({"wave": "glass", "level": .22, "hz": hz, "at": round(at, 3), "decay": ms / 1000 * 2})
        at += ms / 1000
    return {"volume": volume, "room": .16, "room_seconds": .9, "layers": layers}


def loop(volume, seconds, *layers):
    return {"volume": volume, "loop": True, "seconds": seconds, "layers": list(layers)}


S = {
    # What the games say
    "start": tune(.6, (523, 90), (659, 90), (784, 160)),
    "lock": tune(.6, (880, 60), (1319, 110)),
    "lost": tune(.6, (659, 70), (440, 120)),
    "level": tune(.6, (988, 50), (1319, 50), (1568, 90)),
    "figure": tune(.6, (784, 80), (0, 30), (784, 80), (1047, 140)),
    "tag": tune(.7, (1047, 60), (1319, 60), (1568, 60), (2093, 200)),
    "close": tune(.55, (1175, 45), (0, 25), (1175, 45)),
    "spotted": tune(.5, (1400, 35), (1700, 35), (2100, 35), (1700, 35), (2300, 60)),
    "tick": tune(.5, (1000, 40)),
    "over": tune(.7, (784, 140), (659, 140), (523, 140), (392, 320)),
    "wave": tune(.7, (392, 110), (523, 110), (392, 110), (659, 240)),
    "kill": tune(.6, (1319, 50), (1760, 90)),
    "guns_down": tune(.7, (440, 110), (330, 110), (247, 240)),
    "guns_up": tune(.6, (494, 60), (659, 60), (988, 110)),
    "behind": tune(.7, (1865, 55), (0, 45), (1865, 55)),
    "base_low": tune(.7, (622, 130), (466, 170)),
    "base_lost": tune(.8, (392, 220), (330, 220), (262, 220), (196, 600)),
    # Guns and what they do
    "shot": {"volume": .6, "punch": .5, "layers": [
        {"wave": "noise", "level": .6, "attack": .0005, "decay": .05, "filter": "low", "cutoff": [7000, 1200], "drive": .3},
        {"wave": "sine", "level": .55, "hz": [520, 150], "glide": .03, "attack": .0005, "decay": .07, "drive": .3}]},
    "foe_shot": {"volume": .7, "punch": .4, "layers": [
        {"wave": "noise", "level": .7, "attack": .0005, "decay": .08, "filter": "low", "cutoff": [3600, 700], "drive": .35},
        {"wave": "sine", "level": .5, "hz": [330, 95], "glide": .04, "attack": .0005, "decay": .11, "drive": .4}]},
    "hit": {"volume": .6, "layers": [
        {"wave": "glass", "level": .5, "hz": 2150, "decay": .09}, {"wave": "bell", "level": .3, "hz": 3370, "decay": .06},
        {"wave": "noise", "level": .25, "attack": .0005, "decay": .012}]},
    "hurt": {"volume": .9, "punch": .6, "layers": [
        {"wave": "noise", "level": .8, "attack": .0005, "decay": .2, "filter": "low", "cutoff": [1400, 300], "drive": .4},
        {"wave": "sine", "level": .7, "hz": [160, 66], "glide": .06, "attack": .001, "decay": .24, "drive": .4}]},
    "base_hit": {"volume": .7, "room": .2, "layers": [
        {"wave": "bell", "level": .5, "hz": 310, "decay": .35, "fm": 2.5, "fm_ratio": 1.6}, {"wave": "noise", "level": .3, "attack": .0005, "decay": .03}]},
    "bomb": {"volume": .5, "layers": [
        {"wave": "sine", "level": .6, "hz": [1750, 800], "glide": 1.5, "attack": .15, "hold": 1.2, "decay": .2}]},
    "blast": {"volume": 1, "punch": .7, "room": .3, "room_seconds": 1.8, "room_tone": 1800, "layers": [
        {"wave": "noise", "level": .9, "attack": .001, "decay": .35, "filter": "low", "cutoff": [4200, 260], "sweep": .25, "drive": .45},
        {"wave": "noise", "level": .55, "attack": .01, "decay": 1.2, "filter": "low", "cutoff": [700, 120], "sweep": .8},
        {"wave": "sine", "level": .8, "hz": [110, 38], "glide": .16, "attack": .001, "decay": .7, "drive": .35}]},
    # Engines: one for each aircraft, by its name; and the station
    "sunny": loop(.55, 2, {"wave": "saw", "level": .55, "hz": 105, "filter": "low", "cutoff": 2600}, {"wave": "saw", "level": .22, "hz": 211, "filter": "low", "cutoff": 2400},
                  {"wave": "noise", "level": .12, "filter": "band", "cutoff": 900, "tremolo": .4, "tremolo_hz": 26}),
    "bigmo": loop(.65, 4, {"wave": "saw", "level": .34, "hz": 62, "filter": "low", "cutoff": 900}, {"wave": "saw", "level": .34, "hz": 62.75, "filter": "low", "cutoff": 900, "pan": -.4},
                  {"wave": "saw", "level": .3, "hz": 61.5, "filter": "low", "cutoff": 900, "pan": .4}, {"wave": "noise", "level": .3, "filter": "low", "cutoff": 500}),
    "brawler": loop(.65, 2, {"wave": "saw", "level": .5, "hz": 74, "filter": "low", "cutoff": 1500, "drive": .35, "tremolo": .3, "tremolo_hz": 37}, {"wave": "sine", "level": .4, "hz": 37},
                    {"wave": "saw", "level": .2, "hz": 111, "filter": "low", "cutoff": 1100}, {"wave": "noise", "level": .22, "filter": "band", "cutoff": 500}),
    "stiletto": loop(.65, 4, {"wave": "noise", "level": .75, "filter": "low", "cutoff": 1500, "drive": .2}, {"wave": "noise", "level": .35, "filter": "band", "cutoff": 420, "q": 1.2},
                     {"wave": "sine", "level": .05, "hz": 1250}, {"wave": "sine", "level": .03, "hz": 1862.5}),
    "comet": loop(.5, 2, {"wave": "sine", "level": .5, "hz": 174, "vibrato": .2, "vibrato_hz": 6.5}, {"wave": "sine", "level": .38, "hz": 261}, {"wave": "saw", "level": .12, "hz": 524, "filter": "low", "cutoff": 2200, "tremolo": .4, "tremolo_hz": 6.5}),
    "nightray": loop(.6, 2, {"wave": "saw", "level": .5, "hz": 55, "filter": "low", "cutoff": 480, "tremolo": .5, "tremolo_hz": 3}, {"wave": "sine", "level": .25, "hz": 221, "tremolo": .8, "tremolo_hz": 3},
                     {"wave": "sine", "level": .3, "hz": 110}, {"wave": "noise", "level": .2, "filter": "low", "cutoff": 500}),
    "rascal": loop(.5, 2, {"wave": "saw", "level": .42, "hz": 218, "filter": "low", "cutoff": 3600}, {"wave": "sine", "level": .16, "hz": 1521}, {"wave": "noise", "level": .12, "filter": "high", "cutoff": 2400}),
    "station": loop(.5, 4, {"wave": "sine", "level": .5, "hz": 131}, {"wave": "sine", "level": .3, "hz": 262.5, "tremolo": .5, "tremolo_hz": .75}, {"wave": "sine", "level": .1, "hz": 656, "tremolo": .9, "tremolo_hz": .75}),
}
for name, s in S.items():
    for l in s["layers"]:
        for k, v in l.items():
            if isinstance(v, float):
                l[k] = round(v, 4)
with open(sys.argv[1] if len(sys.argv) > 1 else "sounds.json", "w", newline="\n") as f:
    f.write("{\n" + ",\n".join('  "%s": %s' % (k, json.dumps(v)) for k, v in S.items()) + "\n}\n")
print(len(S), "sounds")
