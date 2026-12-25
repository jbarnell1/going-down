"""The Temp's two worn states (look only; drawn by godot/client/temp_view.gd on the second and third visit).

From godot/assets/entities/temp_v2.glb, which is only read, this builds
  godot/assets/entities/temp_worn.glb          the meshes Worn2 and Worn3, bound to the same bones, no clips; each has the
                                               added parts and a new face sheet (material temp_face_sheet, the page the game draws)
  godot/assets/entities/temp_worn_body2.webp   the figure's own texture worn, holes where cloth is gone (and _body3)
  godot/assets/entities/temp_worn_parts.webp   the added parts' picture

State 2: the page has slipped and curls off its staples, a copy gone black shows behind it; one sleeve is gone and there
is only a roll of paper in it; its own yellow notes have begun to grow over that shoulder. State 3: the page is torn
through: one eye and the mouth are left on it, the other eye hangs from the tear out over the shoulder, and where it was
is a hole through copy after copy; the notes are a mane over both shoulders;
its side is open on a ream of paper that spills out behind it in one long fold, and one shin is a roll of paper too.

  tools/blender/blender-5.3.0-windows-x64/blender.exe --background --factory-startup -t 4 --python-exit-code 1 \\
      --python assets_src/blender/temp/build_temp_worn.py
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
M = "mixamorig:"
PAPER = np.array([0.84, 0.83, 0.78])
OLD = np.array([0.66, 0.60, 0.46])
TONER = np.array([0.075, 0.075, 0.085])

P_BLACK = (0.0, 0.625, 0.25, 1.0)       # the copy that has gone black
P_LAYER = (0.25, 0.75, 0.5, 1.0)        # copies torn through, by ring: v 0 the torn edge
P_DARK = (0.25, 0.625, 0.3125, 0.6875)
P_REAM = (0.5, 0.75, 1.0, 1.0)          # the edges of a great many sheets
P_ROLL = (0.5, 0.5, 0.75, 0.75)         # a roll of paper with bands round it
P_FAN = (0.75, 0.25, 1.0, 0.75)         # folded listing paper, holes down both its sides
P_CLIP = (0.3125, 0.625, 0.375, 0.6875)
P_NOTE = [(0.125 * (i % 4), 0.375 - 0.125 * (i // 4), 0.125 * (i % 4) + 0.12, 0.495 - 0.125 * (i // 4)) for i in range(8)]
P_SCRAP = (0.375, 0.5, 0.5, 0.75)       # a torn strip of copy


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

    def paper(q, dirt=0.5, seed=0):
        c = np.tile(PAPER, q.shape[:-1] + (1,)) * (0.90 + 0.14 * rough(q, 30, 3 + seed))[..., None]
        c = mix(c, OLD, step(0.48, 0.75, rough(q, 45, 5 + seed)) * dirt)
        return mix(c, OLD * 0.6, step(0.0, 1.0, 1 - np.abs(rough(q, 24, 9 + seed) - 0.5) * 28) * 0.4)

    def black(u, v, q):
        # Copied until nothing is left of it but two pale smears where the eyes were, run down the page.
        c = np.tile(TONER, u.shape + (1,)) * (0.8 + 0.7 * noise(q, 3, 1))[..., None]
        streak = noise(np.stack([q[..., 0], q[..., 1] * 0.03, 0 * u], -1), 3, 2)
        c = mix(c, np.array([0.30, 0.30, 0.29]), step(0.62, 0.85, streak) * 0.8)
        for ex in (0.31, 0.68):
            d = np.hypot((u - ex) / 0.10, (v - 0.64) / 0.05)
            run = (np.abs(u - ex - 0.02 * np.sin(v * 20)) < 0.035) & (v < 0.64) & (v > 0.38)
            c = mix(c, np.array([0.72, 0.71, 0.66]), np.clip((1 - step(0.6, 1.2, d + 0.3 * noise(q, 6, 4))) * 0.95 + run * 0.35 * noise(q, 4, 5), 0, 1))
            c = mix(c, TONER, (np.hypot((u - ex) / 0.03, (v - 0.64) / 0.022) < 1) * 0.95)
        rim = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
        return mix(c, PAPER * 0.9, (rim < 0.02 + 0.02 * noise(q, 7, 6)) * 1.0)

    def layer(u, v, q):
        c = paper(q, 0.6, 20)
        c = mix(c, TONER, step(0.35, 0.75, rough(q * np.array([1.0, 0.4, 1.0]), 22, 21) + 0.25 * (1 - v)) * 0.85)
        return mix(c, np.array([0.90, 0.89, 0.85]), (v < 0.10 + 0.08 * noise(q, 5, 22)) * 0.95) * 0.6

    def ream(u, v, q):
        line = noise(np.stack([q[..., 0] * 0.035, q[..., 1], 0 * u], -1), 1.6, 30)
        c = np.tile(PAPER, u.shape + (1,)) * (0.52 + 0.55 * line)[..., None]
        c = mix(c, OLD * 0.8, step(0.45, 0.75, rough(q, 50, 31)) * 0.6)
        return mix(c, np.array([0.16, 0.14, 0.12]), step(0.70, 0.9, noise(np.stack([q[..., 0] * 0.06, q[..., 1], 0 * u], -1), 7, 32)) * 0.85)

    def roll(u, v, q):
        c = paper(q, 0.7, 40) * (0.82 + 0.18 * np.sin(u * 2 * np.pi * 1 + 0.6))[..., None]
        edge = np.abs(((u + v * 0.55) % 1.0) - 0.5)
        c = mix(c, np.array([0.25, 0.22, 0.18]), (edge < 0.018) * 0.9)
        c = mix(c, TONER, (step(0.66, 0.74, rough(q * np.array([1, 0.35, 1]), 14, 41))) * 0.75)
        for y in (0.13, 0.40, 0.43, 0.78):
            c = mix(c, np.array([0.40, 0.20, 0.13]), (np.abs(v - y - 0.012 * np.sin(u * 6.3)) < 0.013) * 0.95)
        return c

    def fan(u, v, q):
        c = paper(q, 0.45, 50)
        c = mix(c, np.array([0.52, 0.62, 0.50]), ((v * 16) % 2 < 1) * 0.45)
        fold = np.abs((v * 8) % 1 - 0.5)
        c = mix(c, OLD * 0.55, (fold > 0.46) * 0.8)
        hole = (np.hypot((np.minimum(u, 1 - u) - 0.05) * 128, ((v * 32) % 1 - 0.5) * 8) < 2.0)
        return mix(c, np.array([0.12, 0.11, 0.10]), hole * 0.95)

    def note(k):
        base = [np.array(x) for x in ([0.80, 0.70, 0.27], [0.76, 0.68, 0.34], [0.82, 0.74, 0.36], [0.70, 0.60, 0.26],
                                      [0.78, 0.70, 0.42], [0.74, 0.62, 0.22], [0.66, 0.60, 0.38], [0.80, 0.72, 0.30])][k]

        def fn(u, v, q):
            c = np.tile(base, u.shape + (1,)) * (0.82 + 0.24 * rough(q, 25, 60 + k) - 0.14 * (1 - v))[..., None]
            c = mix(c, OLD * 0.62, step(0.5, 0.8, rough(q, 20, 70 + k)) * 0.6)
            if k % 3 != 2:      # a pen's marks that say nothing
                for j in range(3):
                    y = 0.70 - 0.2 * j + 0.02 * np.sin(u * 40 + k * 3 + j * 5) + 0.01 * np.sin(u * 90 + j)
                    c = mix(c, np.array([0.13, 0.13, 0.22]), ((np.abs(v - y) < 0.025) & (u > 0.12) & (u < 0.55 + 0.3 * ((k * 7 + j * 3) % 5) / 5)) * 0.8)
            keep = (v > 0.12 * noise(q, 9, 80 + k) - 0.03)
            return np.concatenate([c, keep[..., None] * 1.0], -1)
        return fn

    def scrap(u, v, q):
        c = paper(q, 0.5, 90)
        c = mix(c, TONER, step(0.5, 0.62, rough(q, 16, 91)) * 0.8)
        d = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v)) - 0.16 * rough(q, 11, 92)
        return np.concatenate([mix(c, np.array([0.9, 0.89, 0.85]), (d < 0.06) * 0.8), (d > 0)[..., None] * 1.0], -1)

    patch(P_BLACK, black)
    patch(P_LAYER, layer)
    patch(P_DARK, lambda u, v, q: np.tile(np.array([0.02, 0.018, 0.02]), u.shape + (1,)))
    patch(P_CLIP, lambda u, v, q: np.tile(np.array([0.30, 0.30, 0.31]), u.shape + (1,)))
    patch(P_REAM, ream)
    patch(P_ROLL, roll)
    patch(P_FAN, fan)
    for i, p in enumerate(P_NOTE):
        patch(p, note(i))
    patch(P_SCRAP, scrap)
    out[..., :3] = kit.spread(out[..., :3], out[..., 3] > 0.5, 6)
    return out


# --- the figure's own texture ---------------------------------------------------------------------------------------
def along(body, p, a, b):
    """How far along from bone `a` to bone `b` each point is (0 to 1), and how far off that line."""
    a, b = body.bone(M + a), body.bone(M + b)
    ab = b - a
    t = (p - a) @ ab / (ab @ ab)
    return t, np.linalg.norm(p - (a + np.clip(t, 0, 1)[..., None] * ab), axis=-1)


def sort_triangles(body, px):
    c = body.colours(px)
    p = body.co[body.tri].mean(1)
    base = body.mat == 0
    arm = np.abs(p[:, 0]) > 0.17
    skin = body.smooth_flags(base & arm & (p[:, 2] < 1.16) & (c.max(1) < 0.62) & (c[:, 0] > c[:, 2]), 4)
    shirt = base & (p[:, 2] > 0.80) & (p[:, 2] < 1.45) & ~skin
    trouser = base & (p[:, 2] <= 0.98) & (p[:, 2] > 0.10) & (np.abs(p[:, 0]) < 0.24) & (c.max(1) < 0.33)
    return shirt & ~trouser, trouser, skin


def opening(which, p):
    """How far inside its open side a spot on the shirt is (metres, above 0 open)."""
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    a = np.degrees(np.arctan2(x, -(y - 0.06)))      # 0 in front, + its left
    if which == 2:
        r = 1.0 - np.hypot((a - 74) / 22, (z - 1.075) / 0.075)
    else:
        r = 1.0 - np.hypot((a - 66) / 50, (z - 1.085) / 0.135)
    return r * 0.09 + (rough(p, 0.07, 7 + which) - 0.5) * 0.075


def body_picture(body, px, sorts, which):
    small = kit.shrink(px[..., :3], SIZE)
    pos, nrm, used, tri = body.bake(SIZE)
    shirt, trouser, skin = [np.where(tri >= 0, f[np.maximum(tri, 0)], False) for f in sorts]
    c = small.copy()
    x, y, z = pos[..., 0], pos[..., 1], pos[..., 2]
    alpha = np.ones(used.shape)
    k = 0.45 if which == 2 else 0.8
    # The shirt yellowed and stained, toner run down its front from the page.
    cloth = small * (0.98 if which == 2 else 0.93)
    cloth = mix(cloth, np.array([0.55, 0.47, 0.32]), step(0.46, 0.76, rough(pos, 0.16, 11)) * k * 0.75)
    run = noise(np.stack([x * 1.0, 0 * x, z * 0.05], -1), 0.012, 12)
    reach = step(1.40 - (0.20 if which == 2 else 0.42), 1.42, z + 0.10 * (noise(np.stack([x, 0 * x, 0 * x], -1), 0.02, 13) - 0.5))
    cloth = mix(cloth, TONER * 1.3, step(0.60, 0.74, run) * reach * (y < 0.03) * (np.abs(x) < 0.11) * 0.8)
    c = np.where((shirt & (small.min(-1) > 0.3))[..., None], cloth, c)
    # The hands and arms papery, the fingers black with toner.
    grey = small.mean(-1, keepdims=True) * np.array([1.10, 1.06, 0.97])
    sk = mix(small, grey, np.full(used.shape, k)) * (0.9 + 0.2 * rough(pos, 0.06, 14))[..., None]
    crack = 1 - np.abs(rough(pos, 0.05, 15) - 0.5) * 34
    sk = mix(sk, sk * 0.45, step(0.0, 1.0, crack) * k)
    sk = mix(sk, TONER * 1.4, (1 - step(0.40, 0.56, z + 0.08 * (rough(pos, 0.05, 16) - 0.5))) * (0.5 if which == 2 else 0.85))
    c = np.where((skin | (np.abs(x) > 0.40))[..., None], sk, c)
    # Trousers worn grey at the knee and hem.
    t = small * 1.05 + 0.05 * step(0.5, 0.75, rough(pos, 0.08, 17))[..., None]
    c = np.where(trouser[..., None], t, c)
    # What is open: the side, the left sleeve, on the last one shin and the face behind the page.
    d = opening(which, pos)
    torso = shirt & (np.abs(x) < 0.215) & (z < 1.32) & (small.min(-1) > 0.0)
    c = np.where((torso & (d > -0.012))[..., None], np.array([0.80, 0.77, 0.68]), c)
    alpha = np.where(torso & (d > 0), 0.0, alpha)
    ta, _ = along(body, pos, "LeftArm", "LeftForeArm")
    ragged = 0.10 * (noise(pos, 0.03, 18) - 0.5)
    sleeve = shirt & (x > 0.165) & (ta > 0.10 + ragged) & ~skin
    alpha = np.where(sleeve | (skin & (x > 0) & (ta < 0.80 + ragged) & (ta > 0.0) & (z > 0.98)), 0.0, alpha)
    if which == 3:
        hem = 0.545 + 0.07 * (noise(pos, 0.035, 19) - 0.5)
        shin = (x < -0.02) & (z < hem) & (z > 0.115) & (np.abs(x) < 0.24)
        alpha = np.where(shin, 0.0, alpha)
        c = np.where(((x < -0.02) & (z < hem + 0.012) & (z > hem - 0.01) & (np.abs(x) < 0.24))[..., None], np.array([0.42, 0.42, 0.40]), c)
        head = (z > 1.545) & (np.hypot(x / 0.070, (z - 1.655) / 0.098) < 1.0) & (y < 0.02)
        alpha = np.where(head, 0.0, alpha)
    c = kit.spread(c, used, 8)
    a = kit.spread(np.repeat(alpha[..., None], 3, -1), used, 8)[..., 0]
    return np.concatenate([c, (a > 0.5)[..., None] * 1.0], -1)


# --- the added parts ------------------------------------------------------------------------------------------------
class Build:
    def __init__(self, body, which):
        self.b, self.which, self.p = body, which, Parts(f"Worn{which}")
        t = np.nonzero(body.mat == 1)[0]
        self.suv = body.uv[t].reshape(-1, 2)
        self.sco = body.co[body.tri[t]].reshape(-1, 3)
        self.head = lambda p: {M + "Head": 1.0}

    def page(self, u, v):
        """A place on the page as it was stapled on: u its right to its left, v up."""
        d = np.hypot(self.suv[:, 0] - u, (self.suv[:, 1] - v) * 1.4) + 1e-4
        i = np.argsort(d)[:8]
        w = 1 / d[i] ** 2
        # Linear about the nearest corners, so that the ends of the page are where they were.
        q = (self.sco[i] * w[:, None]).sum(0) / w.sum()
        return np.array([-0.0825 + 0.165 * u, q[1], 1.5362 + 0.233 * v])

    def face(self, place, us, vs, mat=1, patch=None, weigh=None):
        """A piece of the page: `place` (u, v) -> where; its picture the page's own, or `patch` of the parts'."""
        rows, uvs = [], []
        for v in vs:
            r = us(v)
            rows.append([place(u, v) for u in r])
            uvs.append([(u, v) if patch is None else (patch[0] + (patch[2] - patch[0]) * u, patch[1] + (patch[3] - patch[1]) * v) for u in r])
        self.p.sheet(rows, None, weigh or self.head, mat=mat, uvs=uvs, both=True)

    def notes(self, places, size, lift, seed, down=(0, 0, -1)):
        """Its yellow notes stuck on by their top edge, one over another, their ends lifting off."""
        rng = np.random.default_rng(seed)
        for k, (q, n) in enumerate(sorted(places, key=lambda o: o[0][2])):
            d = np.asarray(down, float) + rng.normal(0, 0.28, 3)
            d -= n * d.dot(n)
            if np.linalg.norm(d) < 0.2:
                d = np.cross(n, (1.0, 0.2, 0.0))
            d /= np.linalg.norm(d)
            s = np.cross(d, n)
            z = size * rng.uniform(0.82, 1.15)
            up = lift * rng.uniform(0.45, 1.3)
            rows = []
            for t in (0.0, 0.5, 1.0):
                g = up * t
                c = q + n * (0.005 + z * t * math.sin(g) * 0.9 + 0.002 * (k % 3)) + d * (z * t * math.cos(g) - 0.012)
                rows.append([c - s * z * 0.5, c + s * z * 0.5 + n * 0.010 * t * rng.uniform(-1, 1)])
            w = self.b.near_weights(q, 4)
            self.p.sheet(rows, P_NOTE[int(rng.integers(8))], lambda p, w=w: w, both=True)

    def roll(self, pts, radius, weigh, sides=9, along=1.0):
        self.p.tube(kit.curve(pts, 2), radius, P_ROLL, weigh, sides=sides, along=along)

    def ream(self, a0, a1, z0, z1, off=-0.016, cols=8, rows=5):
        """The paper it is stuffed with, seen through its open side."""
        grid = []
        for i in range(rows + 1):
            z = z1 + (z0 - z1) * i / rows
            line = []
            for j in range(cols + 1):
                g = math.radians(a0 + (a1 - a0) * j / cols)
                d = np.array([math.sin(g), -math.cos(g), 0.0])
                c = np.array([0.0, 0.06, z])
                hit = self.b.ray(c + d * 0.5, -d, 0.5) if abs(d[0]) < 0.5 else self.b.ray(c, d, 0.22)
                r = np.clip((hit[0] - c).dot(d), 0.05, 0.155) if hit else 0.10
                line.append(c + d * (r + off + 0.006 * math.sin(i * 2.4 + j)))
            grid.append(line)
        self.p.sheet(grid, P_REAM, lambda p: self.b.near_weights(p, 6, lambda n: "Spine" in n or "Hips" in n))

    def strip(self, pts, width, patch, weigh, side):
        side = np.asarray(side, float)
        rows = [[np.asarray(p) - side * width * 0.5, np.asarray(p) + side * width * 0.5] for p in pts]
        self.p.sheet(rows, patch, weigh, both=True)


def jag(t, k, amp):
    return amp * (noise(np.array([[t * 9.0, k * 5.0, 0.0]]), 1.0, 3)[0] - 0.5) + 0.5 * amp * (noise(np.array([[t * 31.0, k * 7.0, 0.0]]), 1.0, 4)[0] - 0.5)


def shoulders(body, test):
    p = body.co[body.tri].mean(1)
    n = np.cross(body.co[body.tri[:, 1]] - body.co[body.tri[:, 0]], body.co[body.tri[:, 2]] - body.co[body.tri[:, 0]])
    n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12
    return np.nonzero((body.mat == 0) & test(p[:, 0], p[:, 1], p[:, 2], n))[0]


def arm_roll(b, r=0.031):
    sh, el, wr = (b.b.bone(M + n) for n in ("LeftArm", "LeftForeArm", "LeftHand"))
    def w(p):
        t = float(np.clip((p - sh) @ (el - sh) / ((el - sh) @ (el - sh)), -1, 2))
        k = float(step(0.72, 1.05, np.array(t)))
        j = float(1 - step(-0.12, 0.10, np.array(t)))
        return {M + "LeftShoulder": j, M + "LeftArm": (1 - k) * (1 - j), M + "LeftForeArm": k * (1 - j)}
    b.roll([sh + np.array([-0.035, 0, 0.015]), sh * 0.75 + el * 0.25, sh * 0.45 + el * 0.55, el * 0.92 + sh * 0.08], [r * 1.05, r, r * 1.02, r * 1.0, r * 0.98, r * 1.02, r * 1.12], w)
    # Another sheet come unrolled from it.
    a, c = sh * 0.6 + el * 0.4, sh * 0.25 + el * 0.75
    out = np.array([0.75, 0.55, 0.25])
    b.p.sheet([[a + out * 0.030, a + out * 0.075 + np.array([0, 0.03, -0.02])], [c + out * 0.030, c + out * 0.10 + np.array([0, 0.03, -0.05])], [c * 0.8 + el * 0.2 + out * 0.03 + np.array([0, 0, -0.04]), c + out * 0.085 + np.array([0, 0, -0.13])]],
              P_SCRAP, w, both=True)


def state2(body):
    b = Build(body, 2)
    # The black copy behind, where the page was, a little askew.
    def back(u, v):
        q = b.page(u, v)
        g = math.radians(-4)
        x, z = q[0], q[2] - 1.70
        return np.array([x * math.cos(g) - z * math.sin(g), q[1] + 0.0015, 1.704 + x * math.sin(g) + z * math.cos(g)])
    b.face(back, lambda v: [i / 6 for i in range(7)], [1 - i / 6 for i in range(7)], mat=0, patch=P_BLACK)
    # The page slipped off it: turned, hung from one staple, its foot curling out, one corner gone.
    def slid(u, v):
        q = b.page(u, v)
        g = math.radians(13)
        x, z = q[0] - 0.055, q[2] - 1.755
        curl = max(0.0, 0.62 - v)
        side = max(0.0, 0.45 - u)
        return np.array([0.058 + x * math.cos(g) - z * math.sin(g), q[1] - 0.019 - 0.16 * curl ** 2 - 0.05 * side ** 2 * 4 * (1 - v) - 0.004 * math.sin(v * 9 + u * 3),
                         1.728 + x * math.sin(g) + z * math.cos(g) + 0.05 * curl ** 2])
    def across(v):
        lo = 0.012 + 0.5 * abs(jag(v, 1, 0.05)) + max(0.0, (v - 0.80) / 0.20) * 0.30 + (jag(v, 2, 0.06) if v > 0.8 else 0.0)
        return [lo + (0.995 - lo) * i / 8 for i in range(9)]
    b.face(slid, across, [1 - i / 12 for i in range(13)])
    b.p.tube([b.page(0.86, 0.955) + np.array([-0.008, -0.013, 0.002]), b.page(0.86, 0.955) + np.array([0.012, -0.013, -0.002])], 0.0022, P_CLIP, b.head, sides=4)
    arm_roll(b)
    b.ream(40, 112, 0.985, 1.17, cols=6, rows=3)
    b.notes(kit.scatter(body, shoulders(body, lambda x, y, z, n: (x > 0.045) & (x < 0.215) & (z > 1.26) & (z < 1.44) & (n[:, 2] > -0.15)), 34, 5, 0.026), 0.066, 0.95, 5, down=(0.55, 0.1, -0.8))
    b.notes(kit.scatter(body, shoulders(body, lambda x, y, z, n: (x > 0.02) & (x < 0.19) & (z > 1.10) & (z < 1.30) & (y > 0.05)), 14, 6, 0.045), 0.066, 0.6, 6)
    b.notes(kit.scatter(body, shoulders(body, lambda x, y, z, n: (x > 0.055) & (x < 0.17) & (z > 1.18) & (z < 1.32) & (y < 0.05)), 7, 7, 0.05), 0.064, 0.55, 7)
    # Paper out at the shirt's tail.
    hips = lambda p: {M + "Hips": 1.0}
    b.strip([(0.13, 0.10, 1.03), (0.150, 0.135, 0.95), (0.145, 0.15, 0.85), (0.155, 0.14, 0.76)], 0.105, P_FAN, hips, (0.45, 0.88, 0.05))
    return b.p


def state3(body):
    b = Build(body, 3)
    front = b.page(0.5, 0.5)[1]
    # What is behind the tear: copies torn through one after another, down to nothing.
    n = 22
    hx, hz = 0.030, 1.690
    for k in range(3):
        ix, iz = 0.040 - 0.009 * k, 0.070 - 0.016 * k
        y0 = front + 0.010 + 0.016 * k
        rings = [[], [], []]
        uvs = [[], [], []]
        for i in range(n + 1):
            g = 2 * math.pi * (i % n) / n
            j = 1 + 1.6 * jag((i % n) / n, 11 + k, 0.26)
            s, c = math.sin(g), math.cos(g)
            bend = 0.55 * (abs(s) ** 2) * 0.05
            out, inn = np.array([s * 0.076, y0 + bend, 1.652 + c * 0.112]), np.array([hx + ix * j * s, y0 - 0.004, hz + iz * j * c])
            for r, (q, vv) in enumerate(((out, 1.0), ((out + inn) / 2, 0.5), (inn, 0.02))):
                rings[r].append(q)
                uvs[r].append((P_LAYER[0] + 0.004 + (P_LAYER[2] - P_LAYER[0] - 0.008) * ((i / n * 0.9 + 0.17 * k) % 1.0), P_LAYER[1] + 0.004 + (P_LAYER[3] - P_LAYER[1] - 0.008) * vv))
        b.p.sheet(rings, None, b.head, uvs=uvs)
    b.p.sheet([[np.array([x * 0.07, front + 0.058 - 0.02 * abs(x), 1.652 + z * 0.10]) for x in (-1, 0, 1)] for z in (1, 0, -1)], P_DARK, b.head)
    # The page, torn from the top edge down through one eye to the corner of the mouth. What is left lies flat on the face
    # with its other eye and its mouth; what was torn off hangs by the tear's foot, out over the shoulder.
    def tear(v):
        return 1.0 - (1.0 - 0.585 - 0.03 * v - jag(v, 21, 0.10)) * float(step(0.17, 0.33, np.array(v)))
    def kept(u, v):
        q = b.page(u, v)
        lip = max(0.0, (u - tear(v) + 0.10) / 0.10) if v > 0.25 else 0.0
        return np.array([q[0], q[1] - 0.012 - 0.010 * lip ** 2, q[2]])
    down = [1 - i / 14 for i in range(15)]
    b.face(kept, lambda v: [tear(v) * i / 8 for i in range(9)], down)
    foot = b.page(0.97, 0.26)
    def fallen(u, v):
        q = b.page(u, v)
        g = math.radians(126) * float(step(0.22, 0.44, np.array(v)))
        x, z = q[0] - foot[0], q[2] - foot[2]
        k = max(0.0, v - 0.30)
        return np.array([foot[0] + x * math.cos(g) + z * math.sin(g), foot[1] - 0.016 - 0.10 * k * (1 - k) - 0.012 * math.sin(u * 7), foot[2] - x * math.sin(g) + z * math.cos(g)])
    b.face(fallen, lambda v: [tear(v) + 0.012 + (0.988 - tear(v)) * i / 4 for i in range(5)], [0.78 - 0.54 * i / 9 for i in range(10)])
    arm_roll(b, 0.030)
    # One shin is a roll of paper into the shoe.
    kn, ft = body.bone(M + "RightLeg"), body.bone(M + "RightFoot")
    def shin(p):
        t = float(np.clip((kn[2] + 0.03 - p[2]) / 0.09, 0, 1))
        f = float(np.clip((0.16 - p[2]) / 0.06, 0, 1))
        return {M + "RightUpLeg": 1 - t, M + "RightLeg": t * (1 - f), M + "RightFoot": t * f}
    b.roll([kn + np.array([0.004, 0.012, 0.10]), kn * 0.98 + ft * 0.02 + np.array([0, 0.010, 0]), kn * 0.5 + ft * 0.5 + np.array([0, 0.012, 0]), ft + np.array([0, 0.006, -0.055])], [0.045, 0.043, 0.041, 0.040, 0.037, 0.035, 0.034], shin, along=2.0)
    b.ream(10, 128, 0.965, 1.245, cols=11, rows=6)
    # The mane: over both shoulders, up the neck and down the back.
    b.notes(kit.scatter(body, shoulders(body, lambda x, y, z, n: (np.abs(x) > 0.035) & (np.abs(x) < 0.215) & (z > 1.25) & (z < 1.45) & (n[:, 2] > -0.2) & ((x > 0) | (y > 0.03))), 66, 5, 0.026), 0.060, 0.72, 5, down=(0.0, 0.35, -0.8))
    b.notes(kit.scatter(body, shoulders(body, lambda x, y, z, n: (np.abs(x) < 0.17) & (z > 1.06) & (z < 1.36) & (y > 0.08)), 40, 6, 0.036), 0.066, 0.70, 6)
    b.notes(kit.scatter(body, shoulders(body, lambda x, y, z, n: (np.abs(x) < 0.08) & (z > 1.40) & (z < 1.56) & (y > 0.055)), 13, 7, 0.026), 0.060, 1.0, 7)
    b.notes(kit.scatter(body, shoulders(body, lambda x, y, z, n: (x < -0.18) & (z > 1.02) & (z < 1.28)), 12, 8, 0.04), 0.062, 0.7, 8, down=(-0.3, 0, -0.9))
    # The listing it is full of, out of its side and down behind it, fold on fold.
    hips = lambda p: {M + "Hips": 1.0}
    pts = [(0.115, 0.05, 1.075), (0.165, 0.085, 1.045)]
    for i in range(9):
        z = 0.985 - 0.095 * i
        pts.append((0.165 + (0.030 if i % 2 else -0.018), 0.135 + (0.030 if i % 2 else -0.012) + 0.004 * i, z))
    b.strip(pts, 0.098, P_FAN, hips, (0.52, 0.85, 0.06))
    b.strip([(0.10, -0.045, 1.02), (0.135, -0.085, 0.97), (0.130, -0.088, 0.88), (0.145, -0.075, 0.80)], 0.10, P_SCRAP, hips, (0.86, 0.5, 0.0))
    return b.p


def main():
    body = Body(os.path.join(ENT, "temp_v2.glb"))
    px = kit.image_pixels(next(i for i in bpy.data.images if i.size[0] == 1024))
    sorts = sort_triangles(body, px)
    kit.save_webp(parts_picture(), os.path.join(ENT, "temp_worn_parts.webp"))
    for w in (2, 3):
        kit.save_webp(body_picture(body, px, sorts, w), os.path.join(ENT, f"temp_worn_body{w}.webp"))
    m = [kit.material("temp_worn"), kit.material("temp_face_sheet_worn")]
    kit.export(body, [state2(body).build(body, m), state3(body).build(body, m)], os.path.join(ENT, "temp_worn.glb"))


main()
