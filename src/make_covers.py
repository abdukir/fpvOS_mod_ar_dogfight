#!/usr/bin/env python3
# Draws cover.jpg (CHASE) and cover-game-1.jpg (RAID) from the mod's own models.
#   python3 src/make_covers.py .       (it needs numpy and Pillow)
import math, os, sys
import numpy as np
from PIL import Image, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_models as M

W, H, S = 1280, 720, 2
LIGHT = np.array([-.45, -.55, .7]) / np.linalg.norm([-.45, -.55, .7])     # x right, y ahead, z up; towards the light


class Picture:
    def __init__(self, sky, far=1150):
        self.w, self.h, self.f = W * S, H * S, far * S
        y = np.linspace(0, 1, self.h)[:, None]
        at, colours = [k for k, _ in sky], np.array([c for _, c in sky], float)
        self.rgb = np.repeat(np.stack([np.interp(y[:, 0], at, colours[:, i]) for i in range(3)], 1)[:, None], self.w, 1)
        self.z = np.full((self.h, self.w), 1e9)
        self.glow = np.zeros_like(self.rgb)

    def see(self, p):
        p = np.asarray(p, float)
        return np.stack([self.w / 2 + self.f * p[..., 0] / p[..., 1], self.h / 2 - self.f * p[..., 2] / p[..., 1]], -1)

    def tri(self, p, colour, alpha=1, glow=0):          # p: 3 corners; colour: one, or one for each corner
        p, c = np.asarray(p, float), np.broadcast_to(np.asarray(colour, float), (3, 3))
        if p[:, 1].min() < .2:
            return
        q = self.see(p)
        x0, y0 = np.maximum(np.floor(q.min(0)).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(q.max(0)).astype(int) + 1, [self.w, self.h])
        d = (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[2, 0] - q[0, 0]) * (q[1, 1] - q[0, 1])
        if x0 >= x1 or y0 >= y1 or abs(d) < 1e-9:
            return
        X, Y = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
        b = ((X - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[2, 0] - q[0, 0]) * (Y - q[0, 1])) / d
        g = ((q[1, 0] - q[0, 0]) * (Y - q[0, 1]) - (X - q[0, 0]) * (q[1, 1] - q[0, 1])) / d
        a = 1 - b - g
        z = 1 / (a / p[0, 1] + b / p[1, 1] + g / p[2, 1] + 1e-12)
        box = (slice(y0, y1), slice(x0, x1))
        on = (a >= 0) & (b >= 0) & (g >= 0) & (z < self.z[box])
        col = a[on, None] * c[0] + b[on, None] * c[1] + g[on, None] * c[2]
        self.rgb[box][on] = self.rgb[box][on] * (1 - alpha) + col * alpha
        if alpha == 1:
            self.z[box][on] = z[on]
            self.glow[box][on] = 0
        if glow:
            self.glow[box][on] += col * glow

    def model(self, shape, at, nose, up, k=1, tint=(1, 1, 1), sky=(.45, .5, .62)):
        nose = np.array(nose, float) / np.linalg.norm(nose)
        up = np.array(up, float) - nose * np.dot(up, nose)
        up /= np.linalg.norm(up)
        turn = np.stack([nose, np.cross(nose, up), up])         # forward, right, up
        for kind in ("body", "lit", "haze"):
            for corners, normals, colour in shape.parts[kind]:
                p = np.array(corners) * k @ turn + at
                c = np.array(colour) * tint
                if kind == "body":
                    n = np.array(normals) @ turn
                    shade = np.clip(n @ LIGHT, 0, 1)[:, None] * np.array([1.0, .88, .72]) * 1.05 + (.62 + .38 * n[:, 2:3]) * np.array(sky) * .62
                    view = -p.mean(0) / np.linalg.norm(p.mean(0))
                    rim = np.clip(1 - np.abs(n @ view), 0, 1)[:, None] ** 3 * np.array([1, .6, .35]) * .35
                    self.tri(p, np.clip(c * shade + rim, 0, 1.2))
                elif kind == "lit":
                    self.tri(p, c, glow=.9)
                else:
                    self.tri(p, c, alpha=.22, glow=.05)

    def ribbon(self, points, wide, colour, alpha, glow=0):      # wide: of how far along it is, 0 to 1
        pts = np.array(points, float)
        n = len(pts)
        side = np.array([np.cross(pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)], pts[i]) for i in range(n)])
        side /= np.linalg.norm(side, axis=1)[:, None]
        w = np.array([wide(i / (n - 1)) for i in range(n)])[:, None]
        a, b = pts - side * w, pts + side * w
        for i in range(n - 1):
            fade = alpha(i / (n - 1)) if callable(alpha) else alpha
            self.tri((a[i], b[i], a[i + 1]), colour, fade, glow)
            self.tri((b[i], b[i + 1], a[i + 1]), colour, fade, glow)

    def ring(self, x, y, r, parts, wide, colour, glow=.8):      # on the screen, in pixels of the cover
        at = lambda a, q: ((x + q * math.cos(a) - W / 2) * S / self.f * .5, .5, (H / 2 - y + q * math.sin(a)) * S / self.f * .5)
        for lo, hi in parts:
            n = max(2, int((hi - lo) / 2))
            for i in range(n):
                a, b = (math.radians(lo + (hi - lo) * k / n) for k in (i, i + 1))
                for t in ((at(a, r), at(a, r + wide), at(b, r)), (at(a, r + wide), at(b, r + wide), at(b, r))):
                    self.tri(t, colour, .95, glow)

    def ball(self, at, r, colour, strength):                    # soft light
        c, r = self.see(at), r * self.f / at[1]
        Y, X = np.mgrid[0:self.h, 0:self.w]
        k = np.clip(1 - np.hypot(X - c[0], Y - c[1]) / r, 0, 1)[..., None]
        self.rgb += np.array(colour) * strength * k ** 2 * (self.z > at[1])[..., None]

    def save(self, path):
        im = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((W, H), Image.LANCZOS)
        out = np.asarray(im(self.rgb), float) / 255
        g = im(self.glow)
        for r, k in ((4, .7), (14, .6), (40, .5)):
            out += np.asarray(g.filter(ImageFilter.GaussianBlur(r)), float) / 255 * k
        Y, X = np.mgrid[0:H, 0:W]
        out *= (1 - .32 * np.clip(np.hypot((X - W * .58) / W, (Y - H / 2) / H) * 1.25, 0, 1) ** 2)[..., None]
        im(out).save(path, quality=90, optimize=True)
        print(path, os.path.getsize(path) // 1024, "KB")


def trail(at, nose, turn, n=60, step=.28):                      # back along a bend from there
    p, d, pts = np.array(at, float), -np.array(nose, float) / np.linalg.norm(nose), []
    for i in range(n):
        pts.append(p.copy())
        p = p + d * step
        d = d + np.array(turn, float) * step
        d /= np.linalg.norm(d)
    return pts


def chase():            # RASCAL gets away
    c = Picture([(0, (.10, .16, .36)), (.35, (.36, .33, .52)), (.58, (.93, .55, .38)), (.63, (1, .72, .45)), (.64, (.26, .22, .25)), (1, (.07, .09, .11))])
    c.ball((1.9, 30, -3.2), 14, (1, .62, .3), .5)
    at, nose, up = np.array([.66, 3.0, .12]), np.array([.66, .62, .36]), np.array([-.42, -.72, .55])
    f = nose / np.linalg.norm(nose)
    u = up - f * np.dot(up, f); u /= np.linalg.norm(u)
    r = np.cross(f, u)
    for s in (-1, 1):
        tip = at + r * s * .62 + f * .05
        c.ribbon(trail(tip, nose, (-.10, .02, .13), 70, .07), lambda t: .012 + .05 * t, (1, .62, .30), lambda t: .62 * (1 - t) ** .8, .10)
    c.model(M.rascal(), at, nose, up)
    x, y = c.see(at) / S
    c.ring(x, y, 236, [(a - 17, a + 17) for a in (45, 135, 225, 315)], 7, (.72, 1, .12))
    return c


def raid():             # one comes down on the station, shots pass
    c = Picture([(0, (.03, .06, .16)), (.45, (.10, .20, .36)), (.66, (.42, .36, .42)), (.72, (.78, .48, .34)), (.73, (.10, .12, .16)), (1, (.03, .04, .07))])
    c.ball((-1, 30, -5), 16, (1, .5, .3), .35)
    c.model(M.station(), (-1.9, 19, -5.2), (0, .12, 1), (0, -1, .1), 1)
    for p, r in (((6.6, 26, 4.6), 2.6), ((7.5, 27, 5.3), 1.7)):
        c.ball(p, r, (1, .55, .18), 1.0); c.ball(p, r * .5, (1, .9, .6), .9)
    c.model(M.brawler(), (4.9, 22, 3.2), (-.75, -.5, -.25), (-.2, .2, .9))
    c.model(M.stiletto(), (-2.1, 24, 4.2), (.3, -.8, -.42), (.5, .1, .8))
    at, nose, up = np.array([.95, 5.6, .25]), np.array([-.62, -.62, -.36]), np.array([-.52, -.18, .84])
    c.ribbon(trail(at, nose, (.05, .03, .05), 60, .2), lambda t: .05 + .22 * t, (.75, .78, .84), lambda t: .42 * (1 - t), 0)
    c.model(M.brawler(), at, nose, up)
    f = nose / np.linalg.norm(nose)
    for k, side in ((1.9, -.3), (1.9, .3), (3.3, -.3), (3.3, .3)):
        q = at + f * k + np.cross(f, up) * side
        if q[1] > .6:
            c.ribbon([q, q + f * .55], lambda t: .004 + .016 * t, (1, .35, .18), 1, 1)
    for p in ((-.55, 2.2, -.52), (.02, 3.4, -.36), (.30, 4.3, -.18)):
        a = np.array(p); d = np.array([.62, 5.3, .30]) - np.array([-.9, 1.6, -.7]); d /= np.linalg.norm(d)
        c.ribbon([a, a + d * .5], lambda t: .004 + .012 * t, (.35, .95, 1), 1, 1)
    x, y = c.see(at) / S
    c.ring(x, y, 262, [(a + 8, a + 82) for a in (0, 90, 180, 270)], 4, (.72, 1, .12))
    return c


to = sys.argv[1] if len(sys.argv) > 1 else "."
chase().save(os.path.join(to, "cover.jpg"))
raid().save(os.path.join(to, "cover-game-1.jpg"))
