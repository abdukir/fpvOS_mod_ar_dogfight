#!/usr/bin/env python3
# Makes every model in assets/: the aircraft, the station, shots, blasts and the sight.
#   python3 src/make_models.py assets
# It needs Python 3 and nothing else. All the aircraft are this mod's own designs: no real maker's or
# film's craft, names, marks or colours.
#
# Shapes are written forward, right, up, in metres; a .glb has x to its left, y up, z forward.
import json, math, os, struct, sys

WHITE, GLASS, DARK, STEEL = (.95, .95, .93), (.10, .16, .24), (.12, .12, .14), (.55, .58, .62)
sub = lambda a, b: (a[0] - b[0], a[1] - b[1], a[2] - b[2])
add = lambda a, b: (a[0] + b[0], a[1] + b[1], a[2] + b[2])
mul = lambda a, k: (a[0] * k, a[1] * k, a[2] * k)
dot = lambda a, b: a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
# (forward, right, up) is left-handed: the cross product with its sign turned
cross = lambda a, b: (a[2] * b[1] - a[1] * b[2], a[0] * b[2] - a[2] * b[0], a[1] * b[0] - a[0] * b[1])


def unit(a, other=(1, 0, 0)):
    n = math.sqrt(dot(a, a))
    return mul(a, 1 / n) if n > 1e-9 else other


class Shape:
    """Triangles by the way they are drawn: "body" in the light, "lit" gives light, "haze" is see-through light."""
    def __init__(self):
        self.parts = {"body": [], "lit": [], "haze": []}

    def put(self, kind, corners, normals, colour):      # turned so that its front is where the normals point
        g = cross(sub(corners[1], corners[0]), sub(corners[2], corners[0]))
        if dot(g, g) < 1e-14:
            return
        if dot(g, add(add(normals[0], normals[1]), normals[2])) < 0:
            corners, normals = (corners[0], corners[2], corners[1]), (normals[0], normals[2], normals[1])
        self.parts[kind].append((corners, normals, colour))

    def flat(self, corners, out, colour, kind="body"):  # a flat face of 3 or 4 corners; out: which side is outside
        for i in range(1, len(corners) - 1):
            t = (corners[0], corners[i], corners[i + 1])
            n = unit(cross(sub(t[1], t[0]), sub(t[2], t[0])))
            if dot(n, out) < 0:
                n = mul(n, -1)
            self.put(kind, t, (n, n, n), colour)

    # A body: rounded sections along its length, front first: (x, up, half width, half height, colour).
    # power 2 is round, more is boxier.
    def loft(self, secs, sides, power=2.0, y0=0.0, kind="body"):
        r = lambda q: math.copysign(abs(q) ** (2 / power), q)
        angles = [2 * math.pi * (k + .5) / sides for k in range(sides)]
        p = [[(s[0], y0 + s[2] * r(math.cos(a)), s[1] + s[3] * r(math.sin(a))) for a in angles] for s in secs]
        n = []
        for i, s in enumerate(secs):
            row = []
            for k in range(sides):
                along = sub(p[min(i + 1, len(secs) - 1)][k], p[max(i - 1, 0)][k])
                way = unit(cross(along, sub(p[i][(k + 1) % sides], p[i][k - 1])))
                row.append(mul(way, -1) if dot(way, sub(p[i][k], (s[0], y0, s[1]))) < 0 else way)
            n.append(row)
        for i in range(len(secs) - 1):
            for k in range(sides):
                j = (k + 1) % sides
                for t in (((i, k), (i, j), (i + 1, j)), ((i, k), (i + 1, j), (i + 1, k))):
                    self.put(kind, [p[a][b] for a, b in t], [n[a][b] for a, b in t], secs[i][4])
        for i, out in ((0, (1, 0, 0)), (len(secs) - 1, (-1, 0, 0))):
            if secs[i][2] >= .004:
                for k in range(sides):
                    self.flat([(secs[i][0], y0, secs[i][1]), p[i][k], p[i][(k + 1) % sides]], out, secs[i][4], kind)

    # A wing, fin or tail from root to tip, each (x, right, up, chord, thickness), in pieces with a colour each.
    def panel(self, root, tip, pieces, colour):
        dy, du = tip[1] - root[1], tip[2] - root[2]
        long, top = math.hypot(dy, du), -1 if dy < 0 else 1
        ny, nu = -du / long * top, dy / long * top

        def rib(k):
            x, y, u, c, t = (a + (b - a) * k for a, b in zip(root, tip))
            return [(x, y, u), (x - .3 * c, y + ny * t * .6, u + nu * t * .6), (x - c, y, u), (x - .3 * c, y - ny * t * .4, u - nu * t * .4)]

        for i in range(pieces):
            a, b = rib(i / pieces), rib((i + 1) / pieces)
            mid = mul((sum(v[0] for v in a + b), sum(v[1] for v in a + b), sum(v[2] for v in a + b)), 1 / 8)
            quads = [([a[k], b[k], b[(k + 1) & 3], a[(k + 1) & 3]], k < 2) for k in range(4)]
            quads += [(a, True)] if i == 0 else []
            quads += [(b, True)] if i == pieces - 1 else []
            for q, upper in quads:
                centre = mul(add(add(q[0], q[1]), add(q[2], q[3])), .25)
                self.flat(q, sub(centre, mid), colour(i, upper))

    def wings(self, root, tip, pieces, colour):
        for side in (1, -1):
            self.panel((root[0], side * root[1]) + root[2:], (tip[0], side * tip[1]) + tip[2:], pieces, colour)

    # A hoop about the length, its section a diamond; the back half gives light.
    def hoop(self, x, up, R, w, deep, n, outer, inner):
        for i in range(n):
            a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
            at = lambda an, r, dx: (x + dx, r * math.cos(an), up + r * math.sin(an))
            s = [[at(an, R, deep / 2), at(an, R + w, 0), at(an, R, -deep / 2), at(an, R - w, 0)] for an in (a, b)]
            mid = at((a + b) / 2, R, 0)
            for k in range(4):
                q = [s[0][k], s[1][k], s[1][(k + 1) & 3], s[0][(k + 1) & 3]]
                centre = mul(add(add(q[0], q[1]), add(q[2], q[3])), .25)
                self.flat(q, sub(centre, mid), inner if k >= 2 else outer, "lit" if k >= 2 else "body")

    # A turning propeller: a faint disc, and two blades in it.
    def prop(self, x, y, up, r):
        rim = [(x, y + r * math.cos(2 * math.pi * k / 16), up + r * math.sin(2 * math.pi * k / 16)) for k in range(16)]
        for out in ((1, 0, 0), (-1, 0, 0)):
            for k in range(16):
                self.flat([(x, y, up), rim[k], rim[(k + 1) % 16]], out, (.8, .8, .8), "haze")

    # A flame backwards: a cone of light.
    def flame(self, x, y, up, r, long, colour):
        n = 8
        rim = [(x, y + r * math.cos(2 * math.pi * k / n), up + r * math.sin(2 * math.pi * k / n)) for k in range(n)]
        for k in range(n):
            a, b = rim[k], rim[(k + 1) % n]
            self.flat([a, b, (x - long, y, up)], sub(mul(add(a, b), .5), (x, y, up)), colour, "haze")
            m = [tuple(c + (o - c) * .5 for c, o in zip((x, y, up), v)) for v in (a, b)]
            self.flat([m[0], m[1], (x - long * .55, y, up)], sub(mul(add(a, b), .5), (x, y, up)), (1, 1, 1), "lit")

    def scaled(self, k):
        for name, faces in self.parts.items():
            self.parts[name] = [(tuple(mul(c, k) for c in f[0]), f[1], f[2]) for f in faces]
        return self

    def write(self, path, standing=False, haze=.3):     # standing: its length is up
        place = (lambda p: (-p[1], p[0], -p[2])) if standing else (lambda p: (-p[1], p[2], p[0]))
        data, views, lists, prims, mats = b"", [], [], [], []
        light = lambda c: tuple(v ** 2.2 for v in c)    # a .glb's colours are counts of light
        for kind, faces in self.parts.items():
            if not faces:
                continue
            seen, pos, nor, col, idx = {}, [], [], [], []
            for corners, normals, colour in faces:
                for p, n in zip(corners, normals):
                    v = tuple(round(x, 5) for x in place(p)) + tuple(round(x, 4) for x in place(n)) + tuple(round(x, 4) for x in light(colour))
                    if v not in seen:
                        seen[v] = len(seen)
                        pos += v[:3]; nor += v[3:6]; col += v[6:]
                    idx.append(seen[v])
            att = {}
            for what, values, code, form in (("POSITION", pos, "f", "VEC3"), ("NORMAL", nor, "f", "VEC3"), ("COLOR_0", col, "f", "VEC3"), ("indices", idx, "H", "SCALAR")):
                raw = struct.pack("<%d%s" % (len(values), code), *values)
                views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(raw)})
                data += raw + b"\0" * (-len(raw) % 4)
                acc = {"bufferView": len(views) - 1, "componentType": 5126 if code == "f" else 5123, "count": len(values) // (3 if form == "VEC3" else 1), "type": form}
                if what == "POSITION":
                    acc["min"], acc["max"] = [min(values[i::3]) for i in range(3)], [max(values[i::3]) for i in range(3)]
                lists.append(acc)
                att[what] = len(lists) - 1
            m = {"name": kind, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, haze if kind == "haze" else 1]}}
            if kind != "body":
                m["extensions"] = {"KHR_materials_unlit": {}}
            if kind == "haze":
                m["alphaMode"] = "BLEND"
            mats.append(m)
            i = att.pop("indices")
            prims.append({"attributes": att, "indices": i, "material": len(mats) - 1})
        head = json.dumps({"asset": {"version": "2.0"}, "extensionsUsed": ["KHR_materials_unlit"], "scene": 0, "scenes": [{"nodes": [0]}],
                           "nodes": [{"mesh": 0}], "meshes": [{"primitives": prims}], "materials": mats, "accessors": lists,
                           "bufferViews": views, "buffers": [{"byteLength": len(data)}]}, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(head) + len(data)) + struct.pack("<II", len(head), 0x4E4F534A) + head
                    + struct.pack("<II", len(data), 0x004E4942) + data)
        print("%-22s %5d triangles" % (os.path.basename(path), sum(len(f) for f in self.parts.values())))


plain = lambda c: lambda i, upper: c
tipped = lambda top, under, tip, start: lambda i, upper: tip if i >= start else top if upper else under


def sunny():        # a high-wing trainer
    a, r, s = (1, .76, .08), (.9, .16, .12), Shape()
    s.loft([(.72, 0, .07, .07, DARK), (.68, 0, .12, .12, r), (.40, .02, .15, .17, a), (.10, .02, .15, .18, a), (-.25, .02, .12, .15, a), (-.98, .06, .03, .06, a)], 10, 3.2)
    s.loft([(.36, .19, .05, .02, GLASS), (.24, .22, .12, .07, GLASS), (-.05, .22, .12, .07, GLASS), (-.22, .17, .06, .02, GLASS)], 8, 3)
    s.wings((.30, 0, .31, .40, .055), (.28, 1.02, .40, .34, .04), 6, tipped(a, WHITE, r, 5))
    s.wings((-.72, 0, .08, .27, .025), (-.76, .38, .08, .19, .02), 2, tipped(a, WHITE, r, 1))
    s.panel((-.70, 0, .08, .30, .025), (-.82, 0, .42, .19, .02), 2, tipped(r, r, WHITE, 1))
    for k in (-1, 1):
        s.panel((.22, k * .12, -.10, .05, .02), (.20, k * .55, .35, .05, .02), 1, plain(WHITE))
        s.panel((.30, k * .10, -.12, .06, .02), (.32, k * .26, -.32, .06, .02), 1, plain(STEEL))
        s.loft([(.37, -.34, .005, .03, DARK), (.34, -.34, .025, .07, DARK), (.28, -.34, .03, .09, DARK), (.22, -.34, .025, .07, DARK), (.19, -.34, .005, .03, DARK)], 6, 2, k * .28)
    s.prop(.74, 0, 0, .30)
    return s


def bigmo():        # four engines and a tall tail
    a, o, s = (.10, .52, .55), (1, .55, .15), Shape()
    s.loft([(2.10, -.06, .05, .05, WHITE), (1.95, -.02, .24, .24, WHITE), (1.60, .03, .38, .38, WHITE), (.9, .05, .42, .42, WHITE), (.35, .05, .42, .42, a),
            (-.55, .05, .42, .42, WHITE), (-1.30, .17, .27, .30, a), (-2.15, .36, .05, .08, a)], 14, 2.3)
    s.loft([(1.86, .20, .05, .02, GLASS), (1.72, .29, .22, .08, GLASS), (1.52, .36, .24, .08, GLASS), (1.38, .38, .1, .03, GLASS)], 8, 3)
    s.wings((.55, 0, .48, .82, .12), (.28, 2.6, .62, .44, .06), 8, tipped(WHITE, a, o, 7))
    s.panel((-1.35, 0, .35, .80, .06), (-1.85, 0, 1.25, .42, .04), 3, tipped(a, a, o, 2))
    s.wings((-1.85, 0, 1.25, .42, .04), (-2.02, .95, 1.27, .26, .03), 2, tipped(WHITE, a, o, 1))
    for y in (-1.65, -.85, .85, 1.65):
        x, up = .72 - .10 * abs(y), .44 + .05 * abs(y)
        s.loft([(x + .16, up, .05, .05, o), (x + .08, up, .10, .10, a), (x - .35, up, .11, .12, a), (x - .75, up + .02, .03, .04, a)], 8, 2, y)
        s.prop(x + .14, y, up, .36)
    return s


def brawler():      # a low-wing fighter with a big nose
    a, u, o, s = (.22, .33, .26), (.62, .70, .74), (1, .42, .05), Shape()
    s.loft([(.98, 0, .03, .03, o), (.86, 0, .11, .11, DARK), (.84, 0, .21, .21, o), (.60, 0, .23, .23, a), (.10, .01, .19, .22, a), (-.45, .03, .13, .17, o),
            (-.62, .04, .11, .14, a), (-1.12, .07, .03, .06, a)], 12, 2.1)
    s.loft([(.26, .20, .03, .02, GLASS), (.10, .27, .10, .09, GLASS), (-.14, .27, .10, .09, GLASS), (-.42, .18, .03, .03, GLASS)], 8)
    s.wings((.42, 0, -.08, .66, .09), (.22, 1.22, .06, .30, .035), 6, lambda i, upper: o if i == 4 else a if upper else u)
    s.wings((-.78, 0, .10, .32, .03), (-.88, .45, .10, .18, .02), 2, tipped(a, u, o, 1))
    s.panel((-.72, 0, .12, .40, .03), (-.94, 0, .52, .20, .02), 2, tipped(a, a, o, 1))
    s.prop(.93, 0, 0, .42)
    return s


def stiletto():     # a delta with small wings in front
    a, b, r, s = (.86, .89, .93), (.13, .27, .62), (.95, .18, .20), Shape()
    s.loft([(1.55, 0, .01, .01, r), (1.25, .01, .07, .07, a), (.75, .03, .14, .14, a), (.25, .03, .20, .17, b), (-.45, .03, .21, .17, a), (-1.02, .03, .15, .15, STEEL),
            (-1.14, .03, .12, .12, DARK)], 12, 2.4)
    s.loft([(1.02, .10, .02, .01, GLASS), (.80, .18, .08, .07, GLASS), (.48, .21, .085, .08, GLASS), (.10, .18, .02, .02, GLASS)], 8)
    s.wings((.42, .12, 0, 1.35, .07), (-.62, 1.10, -.02, .32, .02), 5, lambda i, upper: r if i == 4 else b if upper and i == 2 else a)
    s.wings((.92, .10, .06, .32, .025), (.72, .48, .10, .14, .015), 2, tipped(b, a, r, 1))
    s.panel((-.25, 0, .16, .75, .04), (-.95, 0, .72, .28, .02), 3, tipped(b, b, r, 2))
    for k in (-1, 1):
        s.loft([(.46, -.03, .05, .10, DARK), (.44, -.03, .07, .12, a), (-.2, -.02, .06, .10, a), (-.6, 0, .01, .03, a)], 6, 4, k * .20)
    s.flame(-1.12, 0, .03, .11, 1.2, (.35, .65, 1))
    return s


def comet():        # a needle through a hoop of light, three fins
    a, d, c, g, s = (.92, .93, .96), (.17, .18, .24), (.25, .95, .95), (1, .74, .22), Shape()
    s.loft([(1.95, 0, .01, .01, g), (1.45, 0, .07, .06, a), (.55, .02, .17, .15, d), (.35, .02, .19, .17, a), (-.55, .02, .15, .14, d), (-.95, .02, .06, .06, c)], 12)
    s.loft([(1.02, .09, .02, .01, GLASS), (.75, .15, .08, .06, GLASS), (.38, .17, .03, .02, GLASS)], 8)
    s.hoop(-.62, .02, .86, .085, .34, 26, a, c)
    for i in range(3):
        y, up = math.cos(math.pi / 2 + i * 2 * math.pi / 3), math.sin(math.pi / 2 + i * 2 * math.pi / 3)
        s.panel((.10, .12 * y, .02 + .12 * up, .72, .05), (-.42, .80 * y, .02 + .80 * up, .36, .03), 3, tipped(a, a, g, 2))
        s.panel((-.45, .92 * y, .02 + .92 * up, .42, .035), (-.92, 1.25 * y, .02 + 1.25 * up, .18, .02), 1, plain(g))
    s.flame(-.95, 0, .02, .07, .9, c)
    return s


def nightray():     # a crescent with two hot engines in its notch
    a, b, p, s = (.20, .15, .34), (.34, .24, .55), (1, .30, .75), Shape()
    s.loft([(.62, .02, .05, .02, b), (.42, .04, .26, .09, b), (0, .05, .34, .14, a), (-.45, .04, .26, .10, a), (-.72, .03, .10, .04, a)], 12, 2.4)
    s.loft([(.44, .10, .04, .01, p), (.26, .15, .13, .05, GLASS), (.02, .19, .08, .03, GLASS)], 8)
    stripe = lambda i, upper: b if upper and i == 1 else a
    s.wings((.56, .10, .03, 1.05, .13), (.42, .72, .05, .78, .09), 3, stripe)
    s.wings((.42, .72, .05, .78, .09), (.72, 1.30, .16, .34, .045), 3, stripe)
    s.wings((.72, 1.30, .16, .34, .045), (1.12, 1.46, .26, .04, .01), 1, plain(p))
    for k in (-1, 1):
        s.loft([(-.05, .10, .05, .03, b), (-.25, .10, .11, .08, b), (-.66, .08, .10, .07, a), (-.72, .08, .08, .055, p)], 8, 3, k * .44)
        s.flame(-.72, k * .44, .08, .085, .8, p)
    return s


def rascal():       # a small pusher wing swept forwards, a pod with a camera, two fins
    a, d, l, s = (.96, .36, .10), (.13, .14, .16), (.75, 1, .15), Shape()
    s.loft([(.44, .02, .035, .035, DARK), (.41, .02, .065, .055, d), (.30, .03, .085, .08, d), (.05, .03, .095, .085, a), (-.22, .02, .075, .06, d), (-.32, .02, .035, .035, STEEL)], 10, 3.2)
    s.loft([(.485, .02, .022, .022, GLASS), (.43, .02, .028, .028, STEEL)], 8)
    s.wings((.06, .05, .02, .36, .05), (.26, .58, .035, .24, .028), 5, lambda i, upper: l if i == 4 else (d if i == 2 else a) if upper else d)
    for k in (-1, 1):
        s.panel((-.06, k * .24, .02, .24, .018), (-.20, k * .28, .20, .13, .012), 2, tipped(d, d, l, 1))
    s.prop(-.34, 0, .02, .15)
    return s.scaled(1.35)       # larger than life: it has to be seen from 30 m


def station():      # what the raid is after: it hangs in the air. Its length is up.
    a, d, c, s = (.80, .83, .87), (.20, .23, .29), (.10, .85, 1), Shape()
    s.loft([(.9, 0, .7, .7, d), (.6, 0, 1.9, 1.9, a), (0, 0, 2.2, 2.2, d), (-.9, 0, .9, .9, a), (-2.0, 0, .12, .12, d)], 8)
    s.loft([(-1.9, 0, .2, .2, c), (-2.3, 0, .26, .26, c), (-2.9, 0, .02, .02, c)], 8, kind="lit")
    s.loft([(5.0, 0, .32, .32, d), (4.6, 0, .42, .42, a), (2.2, 0, .55, .55, d), (2.0, 0, .60, .60, a), (.85, 0, .75, .75, a)], 8)
    s.loft([(6.5, 0, .02, .02, c), (5.9, 0, .36, .36, c), (5.3, 0, .02, .02, c)], 6, kind="lit")
    s.hoop(3.6, 0, 1.45, .16, .34, 24, a, c)
    for k in (-1, 1):
        s.panel((3.75, k * .40, 0, .3, .12), (3.70, k * 1.34, 0, .2, .08), 1, plain(d))
    return s


def ball(colour, kind, rings=7, sides=12):      # 1 m across
    s = Shape()
    s.loft([(.5 * math.cos(math.pi * i / rings), 0, .5 * math.sin(math.pi * i / rings) + 1e-6, .5 * math.sin(math.pi * i / rings) + 1e-6, colour) for i in range(rings + 1)], sides, kind=kind)
    return s


def streak(colour):                             # a shot, 1 long
    s = Shape()
    s.loft([(.5, 0, .004, .004, (1, 1, 1)), (.35, 0, .018, .018, (1, 1, 1)), (.1, 0, .016, .016, colour), (-.5, 0, .002, .002, colour)], 5, kind="lit")
    return s


def bomb():
    s = Shape()
    s.loft([(.35, 0, .02, .02, (1, .35, .1)), (.25, 0, .11, .11, (1, .35, .1)), (.1, 0, .13, .13, DARK), (-.2, 0, .08, .08, DARK), (-.35, 0, .03, .03, DARK)], 8)
    s.wings((-.18, .04, 0, .2, .02), (-.28, .17, 0, .12, .02), 1, plain((1, .35, .1)))
    s.panel((-.18, 0, .04, .2, .02), (-.28, 0, .17, .12, .02), 1, plain((1, .35, .1)))
    return s


def band(pieces, width, colour=(1, 1, 1)):      # parts of a flat ring, 1 m across, seen from both sides: from, to (degrees)
    s = Shape()
    for a0, a1 in pieces:
        n = max(1, round((a1 - a0) / 7.5))
        for k in range(n):
            q = []
            for a, r in ((k, .5), (k, .5 - width), (k + 1, .5 - width), (k + 1, .5)):
                an = math.radians(a0 + (a1 - a0) * a / n)
                q.append((0, r * math.cos(an), r * math.sin(an)))
            for out in ((1, 0, 0), (-1, 0, 0)):
                s.flat(q, out, colour, "lit")
    return s


if __name__ == "__main__":
    to = sys.argv[1] if len(sys.argv) > 1 else "assets"
    for make in (sunny, bigmo, brawler, stiletto, comet, nightray, rascal):
        make().write(os.path.join(to, make.__name__ + ".glb"))
    station().write(os.path.join(to, "station.glb"), standing=True)
    ball((1, .55, .15), "haze").write(os.path.join(to, "blast.glb"), haze=.75)
    ball((1, .95, .75), "lit", 5, 8).write(os.path.join(to, "flash.glb"))
    streak((.3, .95, 1)).write(os.path.join(to, "shot.glb"))
    streak((1, .25, .15)).write(os.path.join(to, "foe_shot.glb"))
    bomb().write(os.path.join(to, "bomb.glb"))
    band([(a + 8, a + 82) for a in (0, 90, 180, 270)], .012).write(os.path.join(to, "sight.glb"))
    band([(a - 14, a + 14) for a in (45, 135, 225, 315)], .09).write(os.path.join(to, "mark.glb"))
