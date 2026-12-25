"""The Minder's two worn states (look only; drawn by godot/client/minder_view.gd on the second and third visit).

From godot/assets/entities/minder_v2.glb, which is only read, this builds
  godot/assets/entities/minder_worn.glb          the meshes Worn2 and Worn3, bound to the same bones, no clips; each has the
                                                 added parts and what is left of the card (material Minder_mask: the same picture and glow)
  godot/assets/entities/minder_worn_body2.webp   the figure's own texture worn, holes where the hide is gone (and _body3)
  godot/assets/entities/minder_worn_parts.webp   the added parts' picture

State 2: a piece of the card is broken out and swings from its string, old bone behind it with nothing where eyes would be;
the spine has come up through the hide in a row of thorns; paper streamers and a dead balloon hang from it. State 3: half
the card, slipped, on a long bare skull with its teeth showing; the ribs stand outside the hide; a string of little flags is
wound along the taller spine; one foreleg is two bones and what paper still holds round them.

  tools/blender/blender-5.3.0-windows-x64/blender.exe --background --factory-startup -t 4 --python-exit-code 1 \\
      --python assets_src/blender/minder/build_minder_worn.py
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "worn"))
import kit  # noqa: E402
from kit import ENT, Body, Parts, mix, noise, rough, step  # noqa: E402

import bpy  # noqa: E402

SIZE = 512
BONE = np.array([0.50, 0.44, 0.33])
SPINE = ("head", "neck1", "neck2", "chest", "spine_04", "spine2", "spine1", "hips")
P_SKULL = (0.0, 0.5, 0.5, 1.0)       # v 1 the back of the skull, 0 the snout; u 0.5 its top
P_BONE = (0.5, 0.75, 0.75, 1.0)
P_THORN = (0.75, 0.75, 1.0, 1.0)     # v 0 the root, 1 the tip
P_CREPE = [(0.5 + 0.125 * i, 0.25, 0.62 + 0.125 * i, 0.75) for i in range(4)]
P_FLAG = [(0.125 * i, 0.375, 0.125 * i + 0.12, 0.495) for i in range(4)]
P_BALLOON = (0.0, 0.125, 0.25, 0.375)
P_STRING = (0.25, 0.25, 0.3125, 0.375)
P_CARD = (0.25, 0.0, 0.5, 0.25)      # the back of the card


def parts_picture():
    s = SIZE
    out = np.zeros((s, s, 4))

    def patch(p, fn):
        a, b, c, d = [int(round(q * s)) for q in p]
        v, u = np.mgrid[0:d - b, 0:c - a]
        u, v = (u + 0.5) / (c - a), (v + 0.5) / (d - b)
        q = np.stack([u * (c - a), v * (d - b), np.full_like(u, a * 1.7 + b)], -1)
        r = fn(u, v, q)
        out[b:d, a:c] = r if r.shape[-1] == 4 else np.concatenate([r, np.ones(u.shape + (1,))], -1)

    def bone(q, seed=0, dirt=1.0):
        c = np.tile(BONE, q.shape[:-1] + (1,)) * (0.80 + 0.36 * rough(q, 34, 3 + seed))[..., None]
        c = mix(c, np.array([0.21, 0.15, 0.10]), step(0.44, 0.74, rough(q, 40, 5 + seed)) * 0.85 * dirt)
        c = mix(c, np.array([0.10, 0.075, 0.06]), step(0.0, 1.0, 1 - np.abs(rough(q, 30, 9 + seed) - 0.5) * 40) * 0.75)
        return c * (0.92 + 0.16 * noise(q, 2.0, 7 + seed))[..., None]

    def skull(u, v, q):
        c = bone(q, 0, 0.8)
        side = np.abs(u - 0.5) * 2
        # The seams between its plates, and a hollow at each temple where nothing ever was.
        for line, w in ((np.abs(u - 0.5 - 0.012 * np.sin(v * 70) - 0.006 * np.sin(v * 190)) * 2, 0.018),
                        (np.abs(v - 0.70 - 0.05 * side - 0.016 * np.sin(u * 90) - 0.008 * np.sin(u * 230)), 0.012)):
            c = mix(c, np.array([0.11, 0.08, 0.06]), (1 - step(w * 0.5, w * 1.3, line)) * 0.85 * (v > 0.30))
        c = mix(c, np.array([0.13, 0.10, 0.075]), (1 - step(0.3, 1.0, np.hypot((side - 0.62) / 0.30, (v - 0.42) / 0.16))) * 0.75)
        c = mix(c, np.array([0.035, 0.025, 0.022]), (np.hypot((side - 0.055) / 0.040, (v - 0.055) / 0.040) < 1 + 0.4 * (noise(q, 7, 12) - 0.5)) * 1.0)
        return c * (1 - 0.55 * step(0.78, 1.0, side) - 0.30 * step(0.86, 1.0, v))[..., None]

    def thorn(u, v, q):
        c = bone(q, 20)
        grain = noise(np.stack([q[..., 0], q[..., 1] * 0.12, 0 * u], -1), 3.0, 21)
        c = c * (0.75 + 0.45 * grain)[..., None]
        return mix(c, np.array([0.10, 0.07, 0.06]), (1 - step(0.02, 0.30, v)) * 0.85) * (0.85 + 0.3 * v)[..., None]

    def crepe(k):
        base = [np.array(x) for x in ([0.46, 0.17, 0.19], [0.13, 0.29, 0.31], [0.50, 0.39, 0.13], [0.40, 0.37, 0.31])][k]

        def fn(u, v, q):
            c = np.tile(base, u.shape + (1,)) * (0.62 + 0.5 * noise(np.stack([q[..., 0] * 0.2, q[..., 1], 0 * u], -1), 1.8, 30 + k))[..., None]
            c = mix(c, np.array([0.17, 0.13, 0.10]), step(0.45, 0.8, rough(q, 30, 40 + k)) * 0.65)
            keep = np.minimum(u, 1 - u) > 0.16 * noise(q, 8, 50 + k) - 0.02
            keep &= v > 0.10 * noise(q, 10, 60 + k)
            keep &= noise(q, 13, 70 + k) < 0.86
            return np.concatenate([c, keep[..., None] * 1.0], -1)
        return fn

    def flag(k):
        base = [np.array(x) for x in ([0.45, 0.16, 0.17], [0.50, 0.40, 0.15], [0.14, 0.27, 0.32], [0.47, 0.44, 0.37])][k]

        def fn(u, v, q):
            c = np.tile(base, u.shape + (1,)) * (0.72 + 0.4 * rough(q, 18, 80 + k))[..., None]
            c = mix(c, np.array([0.16, 0.12, 0.09]), step(0.48, 0.8, rough(q, 20, 90 + k)) * 0.7)
            keep = (np.abs(u - 0.5) < 0.5 * v + 0.02 - 0.10 * noise(q, 8, 95 + k)) & (v > 0.05 + 0.3 * noise(q, 14, 99 + k) * (k % 2))
            return np.concatenate([c, keep[..., None] * 1.0], -1)
        return fn

    def balloon(u, v, q):
        c = np.tile(np.array([0.42, 0.13, 0.15]), u.shape + (1,)) * (0.65 + 0.35 * rough(q, 25, 101))[..., None]
        fold = noise(np.stack([q[..., 0], q[..., 1] * 0.13, 0 * u], -1), 5, 102)
        c = c * (0.6 + 0.7 * fold)[..., None]
        return mix(c, np.array([0.70, 0.52, 0.48]), step(0.74, 0.9, fold) * 0.35)

    def card(u, v, q):
        c = np.tile(np.array([0.32, 0.27, 0.20]), u.shape + (1,)) * (0.8 + 0.35 * rough(q, 20, 110))[..., None]
        return mix(c, np.array([0.12, 0.10, 0.08]), step(0.5, 0.8, rough(q, 30, 111)) * 0.6)

    patch(P_SKULL, skull)
    patch(P_BONE, lambda u, v, q: bone(q, 10) * (0.8 + 0.2 * np.sin(u * 6.28))[..., None])
    patch(P_THORN, thorn)
    for i in range(4):
        patch(P_CREPE[i], crepe(i))
        patch(P_FLAG[i], flag(i))
    patch(P_BALLOON, balloon)
    patch(P_STRING, lambda u, v, q: np.tile(np.array([0.36, 0.32, 0.25]), u.shape + (1,)) * (0.6 + 0.6 * noise(q, 3, 120))[..., None])
    patch(P_CARD, card)
    out[..., :3] = kit.spread(out[..., :3], out[..., 3] > 0.5, 6)
    return out


# --- the shape it goes on ---------------------------------------------------------------------------------------------
def only_spine(n):
    return n in SPINE


class Build:
    def __init__(self, body, which):
        self.b, self.which, self.p = body, which, Parts(f"Worn{which}")
        t = np.nonzero(body.mat == 1)[0]
        self.suv, self.sco = body.uv[t].reshape(-1, 2), body.co[body.tri[t]].reshape(-1, 3)
        a = np.concatenate([self.suv, np.ones((len(self.suv), 1))], 1)
        self.fit = np.linalg.lstsq(a, self.sco, rcond=None)[0]
        self.away = np.cross(self.fit[0], self.fit[1])
        self.away /= np.linalg.norm(self.away)
        if self.away[1] > 0:
            self.away = -self.away
        self.head = lambda p: {"head": 1.0}

    def spine(self, p):
        return self.b.near_weights(p, 8, only_spine)

    def card(self, u, v):
        """A place on the whole card, u to its left, v up."""
        q = np.array([u, v, 1.0]) @ self.fit
        i = np.argsort(np.hypot(self.suv[:, 0] - u, self.suv[:, 1] - v))[:6]
        return q + self.away * ((self.sco[i] - q) @ self.away).mean()

    def shard(self, us, vs, place):
        """A piece of the card: its printed face with the card's own picture, and its bare back."""
        rows = [[place(u, v) for u in us(v)] for v in vs]
        uvs = [[(u, v) for u in us(v)] for v in vs]
        self.p.sheet(rows, None, self.head, mat=1, uvs=uvs)
        # The back only within the oval, a little behind.
        def tuck(u, v):
            d = np.array([u - 0.5, v - 0.5])
            r = np.hypot(*d)
            return d * min(1.0, 0.455 / max(r, 1e-6)) + 0.5
        back = [[place(*tuck(u, v)) - self.away * 0.004 for u in reversed(us(v))] for v in vs]
        self.p.sheet(back, P_CARD, self.head)

    def turned(self, about, angle, shift, tip=0.0):
        """Card places turned in its own plane about (u, v), moved by `shift`, tipped off the face by `tip`."""
        mid = self.card(*about)
        x = np.array([1.0, 0, 0])
        z = np.cross(x, self.away)
        z = z if z[2] > 0 else -z
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))

        def place(u, v):
            d = self.card(u, v) - mid
            a, b, e = d @ x, d @ z, d @ self.away
            return mid + x * (a * c - b * s) + z * (a * s + b * c) + self.away * (e + tip * -(a * s + b * c)) + np.asarray(shift, float)
        return place

    # The head's own middle line, from the neck to the snout.
    def axis(self, t):
        return np.array([0.0, -0.42 - 0.235 * t, 1.095 - 0.135 * t])

    def skull(self, back=0.02, off=0.006, rows=11, cols=14, under=128):
        """The bone under the hide: the head's own shape a little proud of it, open below."""
        grid = []
        fwd = self.axis(1) - self.axis(0)
        fwd /= np.linalg.norm(fwd)
        up = np.cross(np.array([1.0, 0, 0]), fwd)
        up = up if up[2] > 0 else -up
        for i in range(rows + 1):
            t = back + (1.0 - back) * min(1.0, i / (rows - 4))
            bend = max(0, i - (rows - 4)) / 4 * 80
            line = []
            for j in range(cols + 1):
                a = math.radians(-under + 2 * under * j / cols)
                r = math.sin(a) * np.array([1.0, 0, 0]) + math.cos(a) * up
                d = r * math.cos(math.radians(bend)) + fwd * math.sin(math.radians(bend))
                o = self.axis(t)
                hit = self.b.outside(o, d, 0.30)
                q = hit[0] if hit is not None else o + d * 0.09
                dist = min(np.linalg.norm(q - o), 0.13)
                # Pinched behind the brow and at the temples, so that it is a skull and not a cap.
                s = abs(math.sin(a))
                pinch = 0.10 * s * math.exp(-((t - 0.45) / 0.18) ** 2) - 0.03 * math.exp(-((t - 0.78) / 0.1) ** 2)
                line.append(o + d * (dist * (1 - pinch) + off))
            grid.append(line)
        self.p.sheet(grid, P_SKULL, self.head)
        return grid

    def back(self, y):
        """The top of its back at `y`."""
        hit = self.b.bvh.ray_cast(kit.Vector((0.002, y, 1.8)), kit.Vector((0, 0, -1)), 1.5)
        return np.array(hit[0])

    def thorns(self, ys, high):
        tips = []
        for k, y in enumerate(ys):
            r = self.back(y)
            h = high(y) * (0.62 + 0.75 * noise(np.array([[k * 3.7, 1.0, 2.0]]), 1.0, 5)[0]) * (0.45 if k in (4, 11) else 1.0)
            lean = np.array([0.006 * math.sin(k * 2.1), 0.45, 1.0])
            lean /= np.linalg.norm(lean)
            w = self.spine(r)
            p = [r - lean * 0.014, r + lean * h * 0.35, r + lean * h * 0.75 + np.array([0, 0.10 * h, 0]), r + lean * h + np.array([0, 0.22 * h, 0])]
            self.p.tube(p, [0.021, 0.014, 0.010, 0.0025], P_THORN, lambda q, w=w: w, sides=4, flat=1.5, up=(1.0, 0, 0))
            tips.append((p[-1], p[1], w))
        return tips

    def streamer(self, top, length, k, turns=2.2, width=0.034, sway=(0.0, 0.0), n=9, phase=0.0, w=None):
        """A twist of crepe paper hanging from `top`."""
        top = np.asarray(top, float)
        w = w or self.spine(top)
        rows = []
        for i in range(n + 1):
            t = i / n
            c = top + np.array([sway[0] * t * t + 0.016 * math.sin(phase + t * 6), sway[1] * t * t, -length * t])
            g = phase + turns * math.pi * t
            s = np.array([math.cos(g), math.sin(g), 0.25 * math.sin(g)]) * width * 0.5
            rows.append([c - s, c + s])
        self.p.sheet(rows, P_CREPE[k], lambda p, w=w: w)

    def balloon(self, at, drop, r, w):
        """A balloon with hardly any air left, on its string."""
        at = np.asarray(at, float)
        end = at + np.array([0.01, 0.0, -drop])
        self.p.tube(kit.curve([at, at * 0.5 + end * 0.5 + np.array([0.012, 0.01, 0]), end], 2), 0.0022, P_STRING, lambda p: w, sides=3)
        pts = [end + np.array([0, 0, 0.010]), end, end + np.array([0, 0, -0.35 * r]), end + np.array([0.01, 0, -1.2 * r]), end + np.array([0.012, 0, -2.2 * r]), end + np.array([0.012, 0, -2.9 * r]), end + np.array([0.01, 0, -3.1 * r])]
        self.p.tube(pts, [0.012, 0.005, 0.36 * r, 0.85 * r, r, 0.62 * r, 0.10 * r], P_BALLOON, lambda p: w, sides=8)

    def ribs(self, ys, off, a0=24, a1=128):
        for k, y in enumerate(ys):
            for side in (-1, 1):
                pts = []
                top = self.back(y)
                o = np.array([0.0, y, top[2] - 0.23])
                last = a1 - 26 * noise(np.array([[k * 5.1, side * 3.0, 1.0]]), 1.0, 9)[0] - (14 if (k + side) % 3 == 0 else 0)
                for i in range(8):
                    a = math.radians(a0 + (last - a0) * i / 7)
                    d = np.array([side * math.sin(a), 0.16 * math.sin(a) + 0.05 * math.sin(k * 3 + i), math.cos(a)])
                    hit = self.b.ray(o, d / np.linalg.norm(d), 0.6)
                    r = min(np.linalg.norm(hit[0] - o), 0.31) if hit is not None else 0.2
                    pts.append(o + d / np.linalg.norm(d) * (r + off * math.sin(math.pi * min(1, (i + 0.6) / 5))))
                w = self.spine(np.array([0, y, top[2]]))
                self.p.tube(pts, [0.013, 0.014, 0.014, 0.013, 0.0125, 0.0115, 0.010, 0.006], P_THORN, lambda p, w=w: w, sides=4, along=0.98, flat=0.7, up=(0, 1, 0))


def jag(t, k, amp):
    return amp * (noise(np.array([[t * 9.0, k * 5.0, 0.0]]), 1.0, 3)[0] - 0.5) + 0.5 * amp * (noise(np.array([[t * 31.0, k * 7.0, 0.0]]), 1.0, 4)[0] - 0.5)


def state2(body):
    b = Build(body, 2)
    b.skull(back=0.30)
    # The card: its upper left corner broken out, one eye with it.
    def edge(v):
        return 1.0 if v < 0.47 else 0.545 + 0.42 * max(0.0, 1 - (v - 0.47) / 0.10) + jag(v, 1, 0.13)
    vs = [1 - i / 14 for i in range(15)]
    b.shard(lambda v: [edge(v) * i / 7 for i in range(8)], vs, b.turned((0.4, 0.4), -4, b.away * 0.006))
    # The piece itself, swinging by its elastic under the jaw.
    def low(v):
        return 0.60 + 0.38 * max(0.0, 1 - (v - 0.50) / 0.10) + jag(v, 1, 0.13)
    swing = b.turned((0.75, 0.75), -118, (0.120, 0.035, -0.215), 0.15)
    b.shard(lambda v: [low(v) + (1.0 - low(v)) * i / 3 for i in range(4)], [0.98 - 0.46 * i / 6 for i in range(7)], swing)
    b.p.tube(kit.curve([(0.088, -0.640, 1.02), (0.106, -0.690, 0.90), swing(0.86, 0.68) + np.array([0, -0.003, 0.03]), swing(0.84, 0.70)], 2), 0.0028, P_STRING, b.head, sides=3)
    b.p.tube(kit.curve([(-0.095, -0.700, 0.94), (-0.108, -0.600, 1.04), (-0.05, -0.50, 1.19), (0.05, -0.50, 1.19), (0.104, -0.58, 1.06), (0.088, -0.640, 1.02)], 2), 0.0034, P_STRING, b.head, sides=3)
    b.thorns([-0.42 + 0.062 * i for i in range(14)], lambda y: 0.058 + 0.030 * min(1.0, abs(y) / 0.3))
    # What hangs from it.
    for (x, y, z, l, k, sx, ph) in ((0.10, -0.30, 1.27, 0.52, 0, 0.03, 0.0), (-0.12, -0.24, 1.29, 0.40, 1, -0.05, 1.7), (0.16, 0.12, 1.20, 0.50, 2, 0.10, 0.8), (-0.15, 0.22, 1.13, 0.44, 0, -0.08, 2.6)):
        hang(b, x, y, z, l, k, sx, ph)
    side = body.outside(np.array([0.0, 0.05, 1.05]), np.array([-1.0, 0, 0.1]), 0.6)[0]
    b.balloon(side + np.array([-0.006, 0, 0]), 0.20, 0.050, b.spine(side))
    return b.p


def hang(b, x, y, z, l, k, sx, ph):
    """A streamer lying over its flank from the spine, then hanging free."""
    s = 1 if x > 0 else -1
    pts = []
    top = b.back(y)
    o = np.array([0.0, y, top[2] - 0.20])
    for a in (4, 30, 56, 80):
        d = np.array([s * math.sin(math.radians(a)), 0.0, math.cos(math.radians(a))])
        hit = b.b.ray(o, d, 0.7)
        pts.append(o + d * ((min(np.linalg.norm(hit[0] - o), 0.42) if hit is not None else 0.25) + 0.010))
    w = b.spine(top)
    rows = [[p - np.array([0, 0.017, 0]), p + np.array([0, 0.017, 0])] for p in pts]
    n = 8
    for i in range(1, n + 1):
        t = i / n
        c = pts[-1] + np.array([s * 0.012 + sx * t * t, 0.02 * math.sin(ph + 5 * t), -l * t])
        g = math.pi / 2 + ph * 0.2 + 1.9 * math.pi * t
        q = np.array([s * -math.cos(g), math.sin(g), 0.0]) * 0.017
        rows.append([c - q, c + q])
    b.p.sheet(rows, P_CREPE[k], lambda p: w)


def state3(body):
    b = Build(body, 3)
    grid = b.skull(back=0.0, off=0.004)
    # Its teeth, on after the grin on the card.
    for k in range(9):
        x = -0.020 + 0.0118 * k
        f = b.card(0.5, 0.5)[1] + 0.030 + 9.0 * max(0.0, abs(x) - 0.03) ** 2
        z = 0.862 + 2.2 * x * x
        n = 0.030 + 0.010 * math.sin(k * 2.3)
        if k == 5:
            continue
        b.p.tube([(x, f + 0.004, z + 0.012), (x, f - 0.004, z - 0.4 * n), (x * 1.02, f + 0.003, z - n)], [0.0062, 0.0056, 0.0016], P_THORN, b.head, sides=4)
    # The other half of the card, slipped down and out.
    def edge(v):
        return 0.50 + jag(v, 5, 0.17) + 0.07 * (v - 0.5)
    b.shard(lambda v: [edge(v) * i / 5 for i in range(6)], [1 - i / 14 for i in range(15)], b.turned((0.25, 0.9), 15, np.array([-0.022, 0.0, -0.030]) + b.away * 0.014, 0.10))
    b.p.tube(kit.curve([(-0.095, -0.705, 0.965), (-0.108, -0.600, 1.06), (-0.05, -0.50, 1.20), (0.05, -0.50, 1.20), (0.106, -0.57, 1.04), (0.09, -0.60, 0.90), (0.075, -0.60, 0.80)], 2), 0.0034, P_STRING, b.head, sides=3)
    tips = b.thorns([-0.43 + 0.062 * i for i in range(15)], lambda y: 0.088 + 0.045 * min(1.0, abs(y) / 0.3))
    # A string of little flags wound along it.
    pick = [0, 2, 5, 7, 10, 13]
    n = 0
    for s, (a, c) in enumerate(zip(pick, pick[1:])):
        pa, pc = tips[a][0] * 0.6 + tips[a][1] * 0.4, tips[c][0] * 0.6 + tips[c][1] * 0.4
        side = 1 if s % 2 else -1
        line = []
        for i in range(6):
            t = i / 5
            line.append(pa + (pc - pa) * t + np.array([side * 0.085 * math.sin(math.pi * t), 0, -0.030 * math.sin(math.pi * t)]))
        wa, wc = tips[a][2], tips[c][2]
        def w(p, pa=pa, pc=pc, wa=wa, wc=wc):
            t = float(np.clip((p - pa) @ (pc - pa) / ((pc - pa) @ (pc - pa)), 0, 1))
            out = {q: v * (1 - t) / sum(wa.values()) for q, v in wa.items()}
            for q, v in wc.items():
                out[q] = out.get(q, 0.0) + v * t / sum(wc.values())
            return out
        b.p.tube(line, 0.0024, P_STRING, w, sides=3)
        for i in range(1, 5):
            if (s * 5 + i) % 7 == 3:
                continue
            m = line[i]
            d = np.array([0.0, 0.030, 0.0])
            down = np.array([side * 0.030, 0.012 * math.sin(n * 2.0), -0.074])
            b.p.sheet([[m - d, m + d], [m - d + down, m + d + down]], P_FLAG[n % 4], w)
            n += 1
    b.ribs([-0.20 + 0.068 * i for i in range(7)], 0.055)
    # One foreleg: two bones into the hand.
    el, wr = body.bone("frontLwr.L"), body.bone("frontHorselink.L")
    ax = wr - el
    def leg(p):
        t = float(np.clip((p - el) @ ax / (ax @ ax), 0, 1))
        k = float(step(0.86, 1.0, np.array(t)))
        return {"frontLwr.L": 1 - k, "frontHorselink.L": k}
    mid = [centre(body, el + ax * t, ax) for t in (0.02, 0.35, 0.65, 0.98)]
    for off, r, bow in ((np.array([0.020, 0.030, 0]), 0.021, 0.016), (np.array([-0.018, -0.024, 0]), 0.016, -0.012)):
        pts = [m + off * (1 + 0.5 * math.sin(math.pi * i / 3)) + np.array([bow * math.sin(math.pi * i / 3), 0, 0]) for i, m in enumerate(mid)]
        pts = kit.curve(pts, 2)
        k = len(pts) - 1
        b.p.tube(pts, [r * (1.0 + 0.65 * abs(2 * i / k - 1) ** 3) for i in range(k + 1)], P_BONE, leg, sides=6, along=1.0)
    # Crepe wound round them, and its end hanging.
    for j, (t0, k) in enumerate(((0.28, 1), (0.60, 0))):
        rows = []
        for i in range(13):
            g = i / 12 * 2 * math.pi * 1.6
            c = centre(body, el + ax * (t0 + 0.10 * i / 12), ax)
            r = 0.056 + 0.004 * math.sin(i * 2)
            q = c + np.array([math.cos(g) * r, math.sin(g) * r, 0])
            rows.append([q - np.array([0, 0, 0.018]), q + np.array([0, 0, 0.018])])
        b.p.sheet(rows, P_CREPE[k], leg)
    e = centre(body, el + ax * 0.42, ax) + np.array([0.060, 0.0, 0.0])
    b.streamer(e, 0.17, 1, turns=1.0, n=5, w={"frontLwr.L": 1.0})
    for (x, y, z, l, k, sx, ph) in ((0.10, -0.33, 1.27, 0.46, 0, 0.02, 0.4), (-0.12, -0.27, 1.29, 0.34, 3, -0.03, 1.9), (-0.15, 0.30, 1.13, 0.48, 2, -0.08, 2.6)):
        hang(b, x, y, z, l, k, sx, ph)
    return b.p


def centre(body, p, ax):
    """The middle of the limb round `p`."""
    d = body.co - p
    n = ax / np.linalg.norm(ax)
    near = (np.abs(d @ n) < 0.03) & (np.linalg.norm(d, axis=1) < 0.15)
    return body.co[near].mean(0) if near.any() else p


# --- the figure's own texture ---------------------------------------------------------------------------------------
def body_picture(body, px, which, cardback):
    small = kit.shrink(px[..., :3], SIZE)
    pos, nrm, used, tri = body.bake(SIZE)
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    k = 0.6 if which == 2 else 1.0
    trunk = (np.abs(x) < 0.33) & (z > 0.62) & (y > -0.42) & (y < 0.50)
    c = small * (1.03 if which == 2 else 1.10)
    # The hide dried, greyer, cracked like old leather.
    grey = c.mean(-1, keepdims=True) * np.array([1.05, 1.0, 0.92])
    c = mix(c, grey, np.full(used.shape, 0.5 * k))
    crack = 1 - np.abs(rough(pos, 0.07, 15) - 0.5) * 30
    c = mix(c, c * 0.35, step(0.0, 1.0, crack) * 0.8 * k)
    # Split along the spine, dark each side of the thorns, a pale torn lip beyond.
    tear = np.abs(x) + 0.030 * (noise(pos, 0.035, 16) - 0.5)
    wide = 0.030 if which == 2 else 0.042
    along = (y > -0.46) & (y < 0.46) & (nrm[..., 2] > 0.35) & (z > 0.90)
    c = mix(c, np.array([0.21, 0.17, 0.13]), (along & (tear < wide * 1.35)) * 0.6)
    c = mix(c, np.array([0.045, 0.028, 0.026]), (along & (tear < wide)) * 0.95)
    if which == 3:
        # Sunk between the ribs.
        row = (y - 0.16 * np.abs(x) + 0.20) / 0.068
        gap = 0.5 - np.abs((row % 1.0) - 0.5)
        flank = trunk & (y > -0.25) & (y < 0.30) & (z < 1.30)
        c = mix(c, np.array([0.050, 0.034, 0.030]), step(0.16, 0.36, gap + 0.12 * (rough(pos, 0.03, 17) - 0.5)) * flank * 0.75)
    # What was behind the card was the card's own pale colour: old bone now.
    behind = (np.abs(x) < 0.13) & (y < -0.60) & (z > 0.74) & (small.max(-1) > 0.26)
    c = np.where(behind[..., None], np.array([0.17, 0.13, 0.10]) * (0.7 + 0.6 * rough(pos, 0.03, 22))[..., None], c)
    alpha = np.ones(used.shape)
    if which == 3:
        el, wr = body.bone("frontLwr.L"), body.bone("frontHorselink.L")
        ax = wr - el
        t = (pos - el) @ ax / (ax @ ax) + 0.13 * (noise(pos, 0.030, 18) - 0.5) + 0.05 * (noise(pos, 0.011, 19) - 0.5)
        leg = (x > 0.26) & (y < 0.12) & (z < 0.60)
        alpha = np.where(leg & (t > 0.12) & (t < 0.80), 0.0, alpha)
        c = np.where((leg & (((t > 0.09) & (t <= 0.12)) | ((t >= 0.80) & (t < 0.83))))[..., None], np.array([0.20, 0.15, 0.12]), c)
    if which == 3:
        # The hide of the head is gone from the brow to the snout.
        s = (-0.42 - y) / 0.235
        mid = 1.095 - 0.135 * s
        up = (z - mid) + 0.10 * np.abs(x)
        head = (np.abs(x) < 0.125) & (y < -0.46 - 0.05 * noise(pos, 0.03, 23)) & (up > -0.035 + 0.05 * (noise(pos, 0.022, 24) - 0.5)) & (z > 0.80)
        alpha = np.where(head, 0.0, alpha)
    # The back of the whole card goes: what is left of it has a back of its own.
    alpha = np.where((tri >= 0) & cardback[np.maximum(tri, 0)], 0.0, alpha)
    c = kit.spread(c, used, 8)
    a = kit.spread(np.repeat(alpha[..., None], 3, -1), used, 8)[..., 0]
    return np.concatenate([c, (a > 0.5)[..., None] * 1.0], -1)


def main():
    body = Body(os.path.join(ENT, "minder_v2.glb"))
    imgs = [i for i in bpy.data.images if i.size[0] >= 1024]
    img = next((i for i in imgs if "atlas" in i.name.lower()), imgs[0])
    px = kit.image_pixels(img)
    # The sheet behind the card: its corners all have one and the same spot of the picture.
    m = body.mat == 0
    flat = m & (np.ptp(body.uv, axis=1).max(1) < 1e-5) & (body.co[body.tri][:, :, 1].max(1) < -0.68)
    print("[worn] the card's back:", int(flat.sum()), "triangles at", body.uv[flat][0, 0] if flat.any() else None, flush=True)
    body.without(flat | (body.mat == 1))
    kit.save_webp(parts_picture(), os.path.join(ENT, "minder_worn_parts.webp"))
    for w in (2, 3):
        pic = body_picture(body, px, w, flat)
        if flat.any():
            u, v = body.uv[flat][0, 0]
            i, j = int(v * SIZE), int(u * SIZE)
            pic[i - 2:i + 3, j - 2:j + 3, 3] = 0.0
        kit.save_webp(pic, os.path.join(ENT, f"minder_worn_body{w}.webp"))
    mats = [kit.material("minder_worn"), kit.material("Minder_mask")]
    kit.export(body, [state2(body).build(body, mats), state3(body).build(body, mats)], os.path.join(ENT, "minder_worn.glb"))


main()
