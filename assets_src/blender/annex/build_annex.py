"""The Annex's furniture, modelled by hand from numbers (MD2, 21 Dec 2026): one worn 1980s office.

Every piece keeps the footprint and the heights of the boxes it replaces (client/annex_view.gd catalogue, hide_boxes),
so what blocks, hides and is searched is unchanged, and what stands on a top still does. Each comes out in the game's
own frame for it: drawn here with its front at -Y, then turned about (done), so its front is Godot's -Z.
Out: godot/assets/props/annex/<name>.glb. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/annex/build_annex.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import random
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "props", "annex")
PI = math.pi

kit.PAINTS.update({
    "laminate": ("#b3a588", 0.06, 0.35, "#6e5538", 0.20),
    "edge": ("#6b6252", 0.06, 0.30, "#a08a62", 0.25),
    "beige": ("#cbc3a8", 0.04, 0.12, "#9a8f72", 0.30),
    "beige_dark": ("#9d957c", 0.05, 0.10, "#6e6650", 0.25),
    "key": ("#b9b39d", 0.05, 0.0, "#b9b39d", 0.25),
    "tube": ("#28382f", 0.05, 0.0, "#28382f", 0.0),
    "file_grey": ("#8b908e", 0.05, 0.45, "#4c4a45", 0.35),
    "file_dark": ("#53585a", 0.06, 0.40, "#8a8f90", 0.30),
    "cream": ("#b7b39d", 0.05, 0.45, "#5f584a", 0.35),
    "cream_dark": ("#8f8b78", 0.05, 0.35, "#4e483c", 0.35),
    "cloth": ("#4b5668", 0.16, 0.0, "#4b5668", 0.30),
    "plastic": ("#2f3134", 0.06, 0.20, "#6a6c6e", 0.35),
    "wood": ("#86633f", 0.14, 0.30, "#b08d5e", 0.20),
    "wood_dark": ("#5c4531", 0.14, 0.30, "#94754d", 0.25),
    "card": ("#a5814f", 0.07, 0.15, "#c2a273", 0.20),
    "card_dark": ("#8c6b41", 0.07, 0.15, "#b08d5e", 0.20),
    "tape": ("#c2aa72", 0.05, 0.0, "#c2aa72", 0.10),
    "leaf": ("#3d6630", 0.20, 0.0, "#3d6630", 0.0),
    "leaf_pale": ("#5d8440", 0.20, 0.0, "#5d8440", 0.0),
    "leaf_dry": ("#8a7a3c", 0.20, 0.0, "#8a7a3c", 0.0),
    "stem": ("#5e5232", 0.12, 0.0, "#5e5232", 0.0),
    "soil": ("#3a2d21", 0.25, 0.0, "#3a2d21", 0.0),
    "pot": ("#7d6f60", 0.08, 0.30, "#a3917c", 0.35),
    "white": ("#d6d5c9", 0.04, 0.30, "#8b877a", 0.40),
    "water": ("#8fb5c4", 0.05, 0.0, "#8fb5c4", 0.0),
    "blue": ("#3a5f8f", 0.05, 0.0, "#3a5f8f", 0.0),
    "binder_a": ("#3f5478", 0.06, 0.15, "#8d9bb5", 0.15),
    "binder_b": ("#7a3b33", 0.06, 0.15, "#b0827b", 0.15),
    "binder_c": ("#4f6350", 0.06, 0.15, "#93a493", 0.15),
    "formica": ("#c4bb9c", 0.05, 0.25, "#6e5538", 0.30),
    "screen": ("#5f9a78", 0.03, 0.0, "#5f9a78", 0.0),
    "platen": ("#6f9a7c", 0.05, 0.0, "#6f9a7c", 0.0),
    "dark": ("#141311", 0.10, 0.0, "#141311", 0.0),
    "file_card": ("#6b5330", 0.10, 0.0, "#6b5330", 0.0),
    "underlid": ("#7c807a", 0.06, 0.10, "#5b5f5a", 0.30),
    "inside": ("#3c3d38", 0.06, 0.0, "#3c3d38", 0.30),
    "ink": ("#8b8672", 0.05, 0.0, "#8b8672", 0.0),
    "stamp": ("#6a5230", 0.05, 0.0, "#6a5230", 0.0),
    "led": ("#9dffb0", 0.0, 0.0, "#9dffb0", 0.0),
    "shade": ("#4f7360", 0.06, 0.30, "#a9b0b2", 0.20),
    "mug_white": ("#e4e2d6", 0.03, 0.0, "#e4e2d6", 0.12),
    "mug_blue": ("#6f88ad", 0.05, 0.0, "#6f88ad", 0.10),
    "mug_green": ("#8ea367", 0.05, 0.0, "#8ea367", 0.10),
    "tin": ("#5a7f90", 0.05, 0.30, "#a9b0b2", 0.15),
    "ream": ("#d8d2b4", 0.04, 0.0, "#d8d2b4", 0.10),
    "ream_blue": ("#b4bfcf", 0.04, 0.0, "#b4bfcf", 0.10),
    "news": ("#cfcdbf", 0.05, 0.0, "#cfcdbf", 0.10),
    "wire": ("#7d7f78", 0.05, 0.20, "#a5a79e", 0.20),
})
kit.GLOWS.update({"platen": 0.92, "screen": 0.70, "led": 0.25, "water": 0.9})


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def done(p):
    """Drawn with its front at -Y, as the Clinic's; turned about to the Annex's frame."""
    for v in p.bm.verts:
        v.co.x, v.co.y = -v.co.x, -v.co.y
    return finish(p, centre=False)


# --- small things used by several ---------------------------------------------------------------------------


def carton(p, w, d, h, xf, paint, taped=True, label=True):
    p.slab((-w / 2, -d / 2, 0), (w / 2, d / 2, h), paint, 0.006, 1, xf)
    if taped:
        p.box((0, 0, h + 0.0008), (w * 0.995, 0.055, 0.0016), "tape", xf=xf)
        for s in (-1, 1):
            p.box((s * (w / 2 + 0.0008), 0, h - 0.045), (0.0016, 0.055, 0.09), "tape", xf=xf)
    if label:
        p.box((w * 0.16, -d / 2 - 0.0012, h * 0.62), (w * 0.34, 0.0022, h * 0.28), "paper", xf=xf)
        p.box((w * 0.14, -d / 2 - 0.0028, h * 0.65), (w * 0.22, 0.001, 0.009), "ink", xf=xf)
    p.box((-w * 0.30, -d / 2 - 0.0012, h * 0.70), (0.075, 0.0016, 0.022), "stamp", xf=xf)


def binder(p, x, y, z, w, h, d, paint, lean=0.0, xf=None):
    xf = (xf or Matrix()) @ T(x, y, z) @ R(lean, "Y")
    p.slab((0, -d / 2, 0), (w, d / 2, h), paint, 0.004, 1, xf)
    p.box((w / 2, -d / 2 - 0.0012, h * 0.62), (w * 0.62, 0.002, h * 0.30), "paper", xf=xf)
    p.lathe([(0.0, 0.0), (w * 0.20, 0.0), (w * 0.20, 0.003), (0.0, 0.003)], "chrome", 7, xf @ T(w / 2, -d / 2, h * 0.16) @ R(90, "X"))


def sheet(p, xf, lines=3):
    """A typed page lying flat: a few pale strokes, nothing that asks to be read."""
    p.box((0, 0, 0), (0.21, 0.297, 0.004), "paper", xf=xf)
    for i in range(lines):
        p.box((-0.01, 0.085 - i * 0.060, 0.0025), (0.15 - 0.035 * i, 0.009, 0.001), "ink", xf=xf)


# What the crew find standing on the tops: where client/annex_dress.gd `tops` has each one, so its records stay true.
# (Its x is -X here, its z is Y.)


def mug(p, x, y, z, paint, turn=0.0):
    q = T(x, y, z) @ R(turn, "Z")
    p.lathe([(0.0, 0.0), (0.034, 0.0), (0.039, 0.006), (0.040, 0.098), (0.035, 0.098), (0.034, 0.055), (0.0, 0.053)], paint, 14, q)
    p.lathe([(0.0, 0.0), (0.033, 0.0), (0.033, 0.002), (0.0, 0.002)], "amber", 12, q @ T(0, 0, 0.054))
    p.tube([(0.037, 0, 0.082), (0.064, 0, 0.076), (0.064, 0, 0.034), (0.037, 0, 0.024)], 0.0055, paint, 6, 0.016, 3, xf=q)


def telephone(p, x, y, z, turn=0.0):
    f = T(x, y, z) @ R(turn, "Z")
    g = f @ R(5, "X")
    p.slab((-0.100, -0.085, 0.002), (0.100, 0.085, 0.046), "cream_dark", 0.014, 2, g)
    p.box((0.036, -0.016, 0.047), (0.086, 0.116, 0.004), "plastic", 0.001, xf=g)
    for i in range(3):
        for j in range(4):
            p.box((0.012 + i * 0.024, -0.055 + j * 0.026, 0.051), (0.017, 0.018, 0.008), "key", xf=g)
    p.tube([(-0.062, -0.082, 0.085), (-0.062, -0.05, 0.075), (-0.062, 0.05, 0.075), (-0.062, 0.082, 0.085)], [0.025, 0.015, 0.015, 0.025], "cream_dark", 8, xf=f)
    p.tube([(-0.062, -0.095, 0.070), (-0.085, -0.115, 0.020), (-0.020, -0.118, 0.008), (0.040, -0.110, 0.008), (0.050, -0.080, 0.020)], 0.005, "cream_dark", 5, 0.02, 3, xf=f)


def papers(p, xf, n=5):
    """An untidy pile of pages, the top one typed."""
    for i in range(n):
        sheet(p, xf @ T(0.004 * math.sin(i * 2.1), 0.004 * math.cos(i * 1.7), i * 0.005) @ R(5 * math.sin(i * 3.3), "Z"), 3 if i == n - 1 else 0)


def tray(p, xf):
    """A wire letter tray, open at the front."""
    p.slab((-0.13, -0.15, 0.0), (0.13, 0.15, 0.005), "wire", xf=xf)
    p.tube([(-0.126, -0.148, 0.045), (-0.126, 0.146, 0.045), (0.126, 0.146, 0.045), (0.126, -0.148, 0.045)], 0.004, "wire", 5, 0.02, 3, xf=xf)
    for x, y in ((-0.126, -0.146), (0.126, -0.146), (-0.126, 0.0), (0.126, 0.0), (-0.126, 0.144), (0.126, 0.144), (0.0, 0.146)):
        p.tube([(x, y, 0.002), (x, y, 0.045)], 0.0035, "wire", 5, xf=xf)


def leaf(p, base, yaw, pitch, length, width, droop, paint, fold=0.18, n=5):
    """One broad leaf from its stalk's end: two halves folded along the rib, bending down along its length."""
    rows = []
    pos, a = Vector((0, 0, 0)), pitch
    for i in range(n + 1):
        t = i / n
        w = max(0.004, width * math.sin(PI * min(1.0, 0.10 + 0.90 * t) ** 0.80))
        up = Vector((-math.sin(a), 0, math.cos(a)))
        rows.append((pos.copy(), pos + Vector((0, w / 2, 0)) + up * (w * fold), pos + Vector((0, -w / 2, 0)) + up * (w * fold)))
        pos = pos + Vector((math.cos(a), 0, math.sin(a))) * (length / n)
        a -= droop / n
    verts = [q - Vector((0, 0, 0.0025 * side)) for side in (0, 1) for r in rows for q in r]
    faces = []
    k = 3 * (n + 1)
    for i in range(n):
        r, l, s = i * 3, i * 3 + 1, i * 3 + 2
        faces += [(r, r + 3, l + 3, l), (r, s, s + 3, r + 3)]
        faces += [(k + r, k + l, k + l + 3, k + r + 3), (k + r, k + r + 3, k + s + 3, k + s)]
    p.add(verts, faces, paint, False, Matrix.Translation(base) @ Matrix.Rotation(yaw, 4, "Z"))


def foliage(p, z0, top, reach, count, seed, big=0.30, x=0.0, y=0.0):
    """A rubber plant: three woody stems, leaves all the way up them in a loose spiral, the low ones going over."""
    rnd = random.Random("leaves:%s" % seed)
    stems = []
    for i in range(3):
        a = 2 * PI * i / 3 + rnd.uniform(-0.4, 0.4)
        h = (top - z0) * (1.0, 0.80, 0.62)[i] - 0.05
        lean = reach * rnd.uniform(0.25, 0.45)
        pts = [Vector((x + math.cos(a) * (0.03 + lean * t * t), y + math.sin(a) * (0.03 + lean * t * t), z0 - 0.04 + (h + 0.04) * t)) for t in (0, 0.25, 0.5, 0.75, 1.0)]
        p.tube(pts, [0.015, 0.013, 0.011, 0.009, 0.006], "stem", 6)
        stems.append(pts)
    for i in range(count):
        pts = stems[i % 3 if i % 5 else 0]
        t = max(0.12, min(1.0, 0.16 + 0.84 * (i + 0.5) / count + rnd.uniform(-0.04, 0.04)))
        j = min(3, int(t * 4))
        base = pts[j].lerp(pts[j + 1], t * 4 - j)
        size = big * (0.75 + 0.45 * math.sin(PI * min(1.0, t * 0.9 + 0.1))) * rnd.uniform(0.85, 1.1)
        size = min(size, (reach - (base - Vector((x, y, base.z))).length) * 1.55)
        paint = "leaf_dry" if t < 0.32 and rnd.random() < 0.5 else ("leaf_pale" if t > 0.7 and rnd.random() < 0.6 else "leaf")
        leaf(p, base, i * 2.399 + rnd.uniform(-0.3, 0.3), 0.25 + 0.85 * t + rnd.uniform(-0.15, 0.15), size, size * 0.62, 1.5 + 0.9 * (1 - t), paint)


def terminal(p, xf):
    """A terminal: a deep-backed case on its foot, its glass bulging, all beige going brown."""
    p.lathe([(0.0, 0.0), (0.135, 0.0), (0.135, 0.012), (0.075, 0.030), (0.0, 0.030)], "beige_dark", 14, xf)
    secs = []
    for y, w, h, z in ((-0.205, 0.405, 0.325, 0.195), (-0.195, 0.420, 0.340, 0.195), (0.00, 0.420, 0.340, 0.195), (0.05, 0.390, 0.310, 0.195), (0.19, 0.250, 0.215, 0.180), (0.205, 0.225, 0.190, 0.180)):
        secs.append([xf @ Vector((a, y, z + b)) for a, b in rounded(w, h, 0.022, 3)])
    p.loft(secs, "beige")
    p.box((0, -0.2055, 0.205), (0.350, 0.004, 0.265), "plastic", xf=xf)
    n, m = 8, 6
    verts, faces = [], []
    for i in range(n + 1):
        for j in range(m + 1):
            u, v = 2 * i / n - 1, 2 * j / m - 1
            verts.append((u * 0.160, -0.2075 - 0.014 * (1 - u * u) * (1 - v * v), 0.207 + v * 0.120))
    for i in range(n):
        for j in range(m):
            a = i * (m + 1) + j
            faces.append((a, a + m + 1, a + m + 2, a + 1))
    p.add(verts, faces, "screen", True, xf)
    p.box((0.150, -0.207, 0.045), (0.030, 0.006, 0.012), "red", xf=xf)


def keyboard(p, xf):
    k = xf @ R(3, "X")
    p.slab((-0.225, -0.080, 0.0), (0.225, 0.080, 0.020), "beige_dark", 0.006, 1, k)
    for r in range(4):
        for c in range(11):
            p.box((-0.195 + c * 0.0312, -0.048 + r * 0.0275, 0.0245), (0.025, 0.021, 0.009), "key", xf=k)
        p.box((0.178, -0.048 + r * 0.0275, 0.0245), (0.052, 0.021, 0.009), "beige", xf=k)


# --- the pieces --------------------------------------------------------------------------------------------


# The three that are searched (sim/findables.gd) come twice: shut, and as a search leaves them.


def filing(opened=False):
    p = Piece("filing_open" if opened else "filing")
    p.slab((-0.23, -0.292, 0.02), (0.23, 0.31, 1.32), "file_grey", 0.006, 2)
    p.slab((-0.215, -0.275, 0.0), (0.215, 0.295, 0.03), "file_dark")
    for i in range(4):
        z0 = 0.045 + i * 0.316
        y = -0.292 - (0.018 if i == 2 else 0.0)  # one drawer never shuts
        if opened and i == 1:
            # Pulled right out: the dark it came from, its thin sides, and the files hanging in it, one gap pushed open.
            p.box((0, -0.2925, z0 + 0.150), (0.420, 0.003, 0.292), "dark")
            y -= 0.345
            for s in (-1, 1):
                p.slab((s * 0.200, y, z0 + 0.012), (s * 0.194, -0.280, z0 + 0.215), "dark")
            p.slab((-0.198, y, z0 + 0.010), (0.198, -0.280, z0 + 0.016), "file_dark")
            f, k = y + 0.022, 0
            while f < -0.312:
                lean = 16 if f < y + 0.13 else -9
                h = 0.222 + 0.008 * math.sin(k * 2.7)
                q = T(0, f, z0 + 0.018) @ R(lean, "X")
                p.box((0, 0, h / 2), (0.372, 0.007, h), ("file_card", "stamp", "file_card", "binder_c")[k % 4], xf=q)
                p.box((-0.12 + 0.08 * (k % 4), 0, h + 0.009), (0.060, 0.003, 0.020), "paper", xf=q)
                f += 0.058 if abs(f - (y + 0.115)) < 0.016 else 0.0185
                k += 1
        p.slab((-0.213, y - 0.016, z0), (0.213, y + 0.012, z0 + 0.300), "file_grey", 0.005)
        p.box((0, y - 0.017, z0 + 0.150), (0.125, 0.006, 0.040), "file_dark")
        p.box((0, y - 0.024, z0 + 0.172), (0.135, 0.018, 0.010), "chrome", 0.002)
        p.box((0, y - 0.018, z0 + 0.226), (0.090, 0.005, 0.045), "paper")
        p.box((-0.006, y - 0.021, z0 + 0.230), (0.055, 0.001, 0.007), "ink")
    tray(p, T(0.07, 0.04, 1.32))
    papers(p, T(0.07, 0.04, 1.328))
    mug(p, -0.13, -0.18, 1.32, "mug_white", 150)
    return done(p)


def copier(opened=False):
    p = Piece("copier_open" if opened else "copier")
    p.slab((-0.50, -0.30, 0.05), (0.50, 0.32, 0.80), "beige", 0.012, 2)
    p.slab((-0.47, -0.27, 0.0), (0.47, 0.30, 0.06), "plastic")
    p.slab((-0.50, -0.325, 0.80), (0.50, 0.32, 0.865), "beige_dark", 0.014, 2)
    for z in (0.10, 0.27, 0.44):
        p.tray_front(-0.45, 0.20, z, z + 0.155, -0.30, "beige", bead=False)
        p.box((-0.125, -0.320, z + 0.118), (0.16, 0.010, 0.022), "plastic", 0.003)
    p.slab((0.225, -0.312, 0.10), (0.465, -0.298, 0.595), "beige", 0.004)
    p.box((0.345, -0.313, 0.55), (0.10, 0.008, 0.018), "plastic")
    p.box((-0.02, -0.303, 0.70), (0.62, 0.012, 0.10), "plastic", 0.004)
    # The lid, a finger open, and the feeder on it. Lifted: its white underside, and the glass lit from below.
    lid = T(-0.02, 0.30, 0.868) @ R(-64 if opened else -1.6, "X")
    if opened:
        p.box((-0.08, -0.02, 0.8665), (0.80, 0.50, 0.006), "plastic")
        p.box((-0.08, -0.02, 0.8705), (0.66, 0.43, 0.005), "platen")
        p.box((-0.06, -0.30, -0.003), (0.74, 0.50, 0.008), "underlid", xf=lid)
    p.slab((-0.46, -0.575, 0.0), (0.34, 0.0, 0.045), "plastic", 0.010, 2, lid)
    p.slab((-0.42, -0.50, 0.045), (0.02, -0.12, 0.085), "beige", 0.012, 2, lid)
    for i, paint in enumerate(("ream", "ream_blue")):
        # The reams that stood on the lid go down under the out tray.
        q = (T(0.655, 0.02, 0.001 + i * 0.100) if opened else T(0.25, 0.10, 0.918 + i * 0.100)) @ R((2, -5)[i] + (90 if opened else 0), "Z")
        p.slab((-0.149, -0.105, 0.0), (0.149, 0.105, 0.098), paint, 0.006, 1, q)
        p.box((0.0, -0.106, 0.050), (0.10, 0.002, 0.040), "paper", xf=q)
        p.box((0.0, -0.1075, 0.050), (0.07, 0.001, 0.008), "ink", xf=q)
    # The panel: a sloped board with keys, a counter, the green button and the red.
    pan = T(0.12, -0.325, 0.868) @ R(14, "X")
    p.slab((-0.36, -0.006, -0.02), (0.36, 0.085, 0.012), "beige_dark", 0.006, 1, pan)
    for i in range(3):
        for j in range(3):
            p.box((-0.02 + i * 0.030, 0.022 + j * 0.022, 0.015), (0.021, 0.015, 0.006), "key", xf=pan)
    p.box((-0.19, 0.045, 0.013), (0.17, 0.035, 0.004), "tube", xf=pan)
    p.lathe([(0.0, 0.0), (0.020, 0.0), (0.020, 0.007), (0.0, 0.010)], "led", 12, pan @ T(0.14, 0.045, 0.012))
    p.lathe([(0.0, 0.0), (0.013, 0.0), (0.013, 0.006), (0.0, 0.008)], "red", 10, pan @ T(0.195, 0.045, 0.012))
    # The out tray at one side, a skewed heap of copies in it.
    tray = T(0.50, 0.0, 0.62) @ R(-9, "Y")
    p.slab((-0.02, -0.19, -0.008), (0.29, 0.19, 0.004), "beige_dark", 0.003, 1, tray)
    p.slab((0.275, -0.19, -0.008), (0.29, 0.19, 0.03), "beige_dark", 0.003, 1, tray)
    for i, a in enumerate((-3, 2, -7, 11)):
        sheet(p, tray @ T(0.130 + 0.006 * i, 0.004 * i, 0.007 + i * 0.0055) @ R(a, "Z"), 3 if i == 3 else 0)
    for x in (-0.42, 0.42):
        for y in (-0.22, 0.25):
            p.lathe([(0.03, 0.0), (0.03, 0.05)], "rubber", 9, T(x, y, 0))
    return done(p)


def plant():
    p = Piece("plant")
    p.lathe([(0.0, 0.0), (0.185, 0.0), (0.205, 0.022), (0.195, 0.022), (0.175, 0.010), (0.128, 0.010), (0.140, 0.04), (0.172, 0.29), (0.186, 0.295), (0.188, 0.345), (0.170, 0.345), (0.166, 0.30), (0.0, 0.30)], "pot", 16)
    p.lathe([(0.168, 0.300), (0.08, 0.318), (0.0, 0.322)], "soil", 12)
    foliage(p, 0.32, 1.56, 0.25, 34, "office", 0.34)
    return done(p)


def planter():
    p = Piece("planter")
    p.slab((-0.495, -0.275, 0.03), (0.495, 0.275, 0.49), "wood", 0.010)
    for x in (-0.25, 0.0, 0.25):
        p.box((x, 0, 0.25), (0.010, 0.558, 0.42), "wood_dark")
    p.slab((-0.50, -0.28, 0.450), (0.50, 0.28, 0.500), "wood_dark", 0.008)
    p.slab((-0.47, -0.25, 0.0), (0.47, 0.25, 0.035), "plastic")
    p.slab((-0.45, -0.23, 0.495), (0.45, 0.23, 0.508), "soil")
    for i, (x, t) in enumerate(((-0.27, 1.50), (0.0, 1.78), (0.27, 1.36))):
        foliage(p, 0.50, t, 0.255, 22, "trough%d" % i, 0.30, x, 0.0)
    return done(p)


def cooler():
    p = Piece("cooler")
    p.slab((-0.16, -0.16, 0.02), (0.16, 0.16, 0.90), "white", 0.014, 2)
    p.slab((-0.145, -0.145, 0.0), (0.145, 0.145, 0.03), "plastic")
    p.slab((-0.16, -0.16, 0.893), (0.16, 0.16, 0.920), "beige_dark", 0.010)
    p.box((0, -0.160, 0.715), (0.235, 0.010, 0.215), "file_dark", 0.004)
    p.box((0, -0.167, 0.612), (0.22, 0.026, 0.012), "plastic", 0.003)
    for x, c in ((-0.05, "blue"), (0.05, "red")):
        p.box((x, -0.166, 0.775), (0.034, 0.024, 0.034), "white", 0.004)
        p.box((x, -0.172, 0.797), (0.030, 0.014, 0.012), c)
    # The bottle, ribbed, neck down; the sleeve of cups on its side.
    p.lathe([(0.045, 0.915), (0.050, 0.955), (0.095, 0.985), (0.128, 1.02), (0.130, 1.085), (0.123, 1.095), (0.130, 1.105), (0.130, 1.175), (0.123, 1.185), (0.130, 1.195), (0.130, 1.27), (0.112, 1.305), (0.06, 1.320), (0.0, 1.320)], "water", 16)
    p.lathe([(0.0, 0.42), (0.036, 0.42), (0.036, 0.72), (0.0, 0.73)], "beige", 10, T(0.150, -0.02, 0) @ Matrix.Diagonal((0.55, 1, 1, 1)))
    return done(p)


def fridge():
    p = Piece("fridge")
    p.slab((-0.35, -0.29, 0.06), (0.35, 0.34, 1.75), "white", 0.022, 3)
    p.slab((-0.33, -0.27, 0.0), (0.33, 0.32, 0.07), "plastic")
    for z0, z1 in ((0.085, 1.135), (1.155, 1.742)):
        p.box((0, -0.294, (z0 + z1) / 2), (0.67, 0.012, z1 - z0 - 0.03), "file_dark")
        p.slab((-0.345, -0.342, z0), (0.345, -0.298, z1), "white", 0.018, 3)
    for z0, z1 in ((0.72, 1.06), (1.22, 1.50)):
        p.tube([(-0.285, -0.340, z0), (-0.285, -0.364, z0 + 0.02), (-0.285, -0.364, z1 - 0.02), (-0.285, -0.340, z1)], 0.011, "chrome", 7, 0.02, 3)
    p.box((0.22, -0.344, 1.66), (0.12, 0.004, 0.026), "chrome")
    for x, z, w, h, a, c in ((0.04, 1.47, 0.14, 0.19, 3, "paper"), (0.21, 1.40, 0.10, 0.13, -6, "tape"), (0.10, 0.93, 0.20, 0.13, -2, "paper")):
        q = T(x, -0.3435, z) @ R(a, "Y")
        p.box((0, 0, 0), (w, 0.002, h), c, xf=q)
        p.lathe([(0.0, 0.0), (0.011, 0.0), (0.009, 0.007), (0.0, 0.008)], "red" if a > 0 else "blue", 8, q @ T(0, -0.001, h * 0.38) @ R(90, "X"))
        for i in range(3):
            p.box((0, -0.0015, h * 0.12 - i * h * 0.17), (w * (0.7 - 0.12 * i), 0.001, 0.007), "ink", xf=q)
    carton(p, 0.42, 0.34, 0.215, T(0, 0.05, 1.752) @ R(3, "Z"), "card")
    return done(p)


def boxes(opened=False):
    p = Piece("boxes_open" if opened else "boxes")
    carton(p, 0.60, 0.45, 0.40, T(0, 0, 0), "card")
    carton(p, 0.50, 0.38, 0.335, T(-0.035, 0.015, 0.402) @ R(4, "Z"), "card_dark", label=False)
    top = T(0.045, -0.02, 0.740) @ R(-9, "Z")
    if not opened:
        carton(p, 0.36, 0.28, 0.255, top, "card")
        return done(p)
    # The top one torn open: four thin walls, its flaps thrown back, files standing in crumpled paper.
    w, d, h, t = 0.36, 0.28, 0.255, 0.006
    p.slab((-w / 2, -d / 2, 0), (w / 2, d / 2, t), "card", xf=top)
    for s in (-1, 1):
        p.slab((s * w / 2, -d / 2, 0), (s * (w / 2 - t), d / 2, h), "card", xf=top)
        p.slab((-w / 2, s * d / 2, 0), (w / 2, s * (d / 2 - t), h), "card", xf=top)
        p.slab((-t, -d / 2 + 0.004, -0.004), (0.0, d / 2 - 0.004, 0.135), "card_dark", xf=top @ T(s * w / 2, 0, h) @ R(s * (62 if s > 0 else 78), "Y"))
        p.slab((-w / 2 + 0.004, 0.0, -0.004), (w / 2 - 0.004, t, 0.125), "card_dark", xf=top @ T(0, s * d / 2, h) @ R(-s * (122 if s < 0 else 35), "X"))
    p.box((w * 0.16, -d / 2 - 0.0012, h * 0.50), (w * 0.34, 0.0022, h * 0.28), "paper", xf=top)
    for i in range(2):
        p.box((w * 0.14, -d / 2 - 0.0028, h * 0.55 - i * h * 0.09), (w * 0.22, 0.001, 0.007), "ink", xf=top)
    p.slab((-w / 2 + t, -d / 2 + t, t), (w / 2 - t, d / 2 - t, 0.120), "dark", xf=top)
    for i, c in enumerate(("binder_a", "binder_c", "binder_a", "binder_b")):
        binder(p, -0.165 + i * 0.047, 0.0, 0.120, 0.042, 0.108 - 0.006 * (i % 2), 0.20, c, xf=top)
    papers(p, top @ T(0.095, 0.0, 0.122) @ R(8, "Z") @ Matrix.Diagonal((0.62, 0.80, 1, 1)), 7)
    return done(p)


def filing_open():
    return filing(True)


def copier_open():
    return copier(True)


def boxes_open():
    return boxes(True)


def cabinet_low():
    p = Piece("cabinet_low")
    W = "wood_dark"
    p.slab((-0.45, -0.25, 0.69), (0.45, 0.25, 0.72), W, 0.005)
    for s in (-1, 1):
        p.slab((s * 0.45, -0.248, 0.0), (s * 0.422, 0.25, 0.692), W, 0.003)
    p.slab((-0.425, 0.232, 0.0), (0.425, 0.25, 0.69), W)
    p.slab((-0.425, -0.235, 0.035), (0.425, 0.235, 0.055), W, 0.003)
    p.slab((-0.425, -0.225, 0.0), (0.425, -0.210, 0.04), W)
    p.slab((-0.425, -0.235, 0.358), (0.425, 0.235, 0.380), W, 0.003)
    rnd = p.rng
    for z in (0.055, 0.380):
        x = -0.415
        while x < 0.31:
            w = rnd.choice((0.052, 0.070, 0.070, 0.040))
            paint = rnd.choice(("binder_a", "binder_a", "binder_b", "binder_c", "file_dark"))
            if rnd.random() < 0.13:
                x += rnd.uniform(0.05, 0.12)
                binder(p, x, -0.05, z, w, 0.262, 0.27, paint, -13)
                x += w + 0.065
                continue
            binder(p, x, -0.06 + rnd.uniform(-0.012, 0.012), z, w, rnd.uniform(0.255, 0.272), 0.27, paint)
            x += w + 0.003
    telephone(p, -0.22, 0.02, 0.720, 6)
    for i, paint in enumerate(("binder_a", "binder_c")):
        binder(p, 0.0, 0.0, 0.0, 0.058, 0.30, 0.24, paint, xf=T(0.36, 0.0, 0.722 + i * 0.060) @ R((3, -4)[i], "Z") @ R(-90, "Y"))
    return done(p)


def shelf():
    p = Piece("shelf")
    for s in (-1, 1):
        for t in (-1, 1):
            x, y = s * 0.898, t * 0.223
            p.slab((x, y, 0.0), (x - s * 0.038, y - t * 0.004, 2.0), "file_grey")
            p.slab((x, y, 0.0), (x - s * 0.004, y - t * 0.038, 2.0), "file_grey")
        p.tube([(s * 0.893, -0.20, 0.25), (s * 0.893, 0.20, 0.95)], 0.006, "file_grey", 5)
        p.tube([(s * 0.893, 0.20, 0.25), (s * 0.893, -0.20, 0.95)], 0.006, "file_grey", 5)
    rnd = p.rng
    for k in range(4):
        z = 0.10 + k * 0.5
        p.slab((-0.892, -0.217, z), (0.892, 0.217, z + 0.030), "file_grey", 0.004)
        for i in range(3):
            w = 0.38 + 0.08 * ((k + i) % 3)
            h = 0.30 - 0.04 * ((k * 2 + i) % 3)
            cx = -0.55 + i * 0.55
            if (k + i) % 4 == 3:
                b = cx - w / 2
                while b < cx + w / 2 - 0.05:
                    bw = rnd.choice((0.05, 0.068))
                    binder(p, b, -0.03, z + 0.030, bw, 0.27, 0.28, rnd.choice(("binder_a", "binder_b", "binder_c", "file_dark")))
                    b += bw + 0.003
            else:
                carton(p, w, 0.36, h, T(cx, rnd.uniform(-0.01, 0.01), z + 0.030) @ R(rnd.uniform(-3, 3), "Z"), "card" if (k + i) % 2 == 0 else "card_dark", rnd.random() < 0.7, (k * 2 + i) % 3 == 0)
    return done(p)


def chair():
    p = Piece("chair")
    for i in range(5):
        a = PI / 2 + i * 2 * PI / 5
        c, s = math.cos(a), math.sin(a)
        p.tube([(c * 0.02, s * 0.02, 0.105), (c * 0.13, s * 0.13, 0.092), (c * 0.225, s * 0.225, 0.066)], [0.022, 0.019, 0.013], "plastic", 7)
        p.castor(c * 0.225, s * 0.225, 0.023, 0.068, "plastic", turn=a + 0.7 * i, width=0.030)
    p.lathe([(0.032, 0.075), (0.032, 0.14), (0.024, 0.15), (0.024, 0.27), (0.015, 0.275), (0.015, 0.385)], "plastic", 10)
    p.box((0, 0.01, 0.392), (0.20, 0.24, 0.024), "plastic", 0.005)
    secs = []
    for i in range(9):
        t = i / 8
        z = 0.432 + 0.018 * math.cos(t * PI * 1.1) - 0.030 * max(0.0, 0.18 - t) / 0.18
        secs.append([Vector((a, -0.225 + 0.43 * t, z + b)) for a, b in rounded(0.45 * (1 - 0.10 * (2 * t - 1) ** 6), 0.062 * (0.55 if i in (0, 8) else 1.0), 0.026, 3)])
    p.loft(secs, "cloth")
    p.tube([(0, 0.08, 0.392), (0, 0.235, 0.392), (0, 0.247, 0.50), (0, 0.240, 0.72)], 0.014, "plastic", 7, 0.05, 4)
    secs = []
    for i in range(9):
        u = 2 * i / 8 - 1
        q = T(u * 0.205, 0.215 - 0.038 * u * u, 0.745) @ R(-6, "X") @ R(u * 17, "Z")
        secs.append([q @ Vector((0, a, b)) for a, b in rounded(0.056 * (1 - 0.4 * abs(u) ** 6), 0.405 * (1 - 0.13 * abs(u) ** 3.2), 0.026, 3)])
    p.loft(secs, "cloth")
    return done(p)


def chair_row():
    p = Piece("chair_row")
    p.slab((-0.85, -0.030, 0.295), (0.85, 0.030, 0.345), "file_dark", 0.004)
    for x in (-0.80, 0.80):
        p.tube([(x, -0.20, 0.018), (x, 0.0, 0.055), (x, 0.20, 0.018)], 0.018, "file_dark", 7)
        p.slab((x - 0.022, -0.022, 0.04), (x + 0.022, 0.022, 0.30), "file_dark", 0.004)
    # One moulded shell each: the seat's front lip, its dip, the bend, the back.
    line = [(-0.248, 0.400), (-0.238, 0.428), (-0.10, 0.415), (0.06, 0.402), (0.145, 0.420), (0.188, 0.480), (0.205, 0.62), (0.222, 0.80), (0.224, 0.878)]
    for x in (-0.55, 0.0, 0.55):
        p.box((x, 0, 0.368), (0.20, 0.22, 0.05), "file_dark")
        secs = []
        for i, (y, z) in enumerate(line):
            a, b = line[max(0, i - 1)], line[min(len(line) - 1, i + 1)]
            d = Vector((0, b[0] - a[0], b[1] - a[1])).normalized()
            n = Vector((0, -d.z, d.y))
            w = 0.50 * (0.90 if i in (0, 8) else 1.0)
            cup = 0.020 if 1 < i < 8 else 0.0
            up = [Vector((x + (q / 4 - 1) * w / 2, y, z)) + n * (cup * (q / 4 - 1) ** 2 + 0.008) for q in range(9)]
            dn = [Vector((x + (q / 4 - 1) * w / 2, y, z)) + n * (cup * (q / 4 - 1) ** 2 - 0.008) for q in reversed(range(9))]
            secs.append(up + dn)
        p.loft(secs, "cloth")
    return done(p)


def desk():
    """The desk you crawl under: open at its front, a panel at its back, nothing across the kneehole."""
    p = Piece("desk")
    top = 0.760
    p.slab((-0.80, -0.40, 0.722), (0.80, 0.40, top), "laminate", 0.006, 2)
    p.box((0, -0.4005, 0.741), (1.58, 0.004, 0.030), "edge")
    for s in (-1, 1):
        p.slab((s * 0.80, -0.38, 0.0), (s * 0.762, 0.38, 0.722), "edge", 0.004)
        p.slab((s * 0.800, -0.382, 0.0), (s * 0.758, 0.382, 0.030), "plastic")
    # (In front of the drawn wall, which covers what is past 0.33.)
    p.slab((-0.765, 0.290, 0.04), (0.765, 0.385, 0.70), "edge")
    # What you see from under it: the rail and the cables.
    p.slab((-0.765, 0.240, 0.655), (0.765, 0.292, 0.722), "edge")
    p.tube([(-0.55, 0.265, 0.66), (-0.30, 0.255, 0.60), (0.05, 0.260, 0.615), (0.35, 0.250, 0.59), (0.60, 0.265, 0.655)], 0.010, "plastic", 5)
    p.tube([(-0.35, 0.265, 0.655), (-0.33, 0.275, 0.30), (-0.42, 0.272, 0.02)], 0.010, "plastic", 5, 0.05, 3)
    # The boxes had the terminal at +X of the game's frame, which is -X here.
    terminal(p, T(-0.35, 0.115, top) @ R(6, "Z"))
    keyboard(p, T(-0.30, -0.250, top) @ R(-2, "Z"))
    for i, a in enumerate((4, -5, 12)):
        sheet(p, T(0.50, -0.05, top + 0.003 + i * 0.005) @ R(a, "Z"), 3 if i == 2 else 0)
    telephone(p, 0.12, 0.20, top, -8)
    for i in range(2):
        tray(p, T(0.62, 0.25, top + i * 0.110))
        papers(p, T(0.62, 0.25, top + 0.007 + i * 0.110) @ R((2, -3)[i], "Z"), (6, 3)[i])
    for x, y in ((0.496, 0.104), (0.744, 0.104), (0.496, 0.392), (0.744, 0.392)):
        p.tube([(x, y, top), (x, y, top + 0.155)], 0.0045, "wire", 5)
    mug(p, -0.66, -0.24, top, "mug_blue", 200)
    # The lamp: a weighted foot, a bent neck, a deep green shade looking down at the blotter.
    p.lathe([(0.0, 0.0), (0.072, 0.0), (0.072, 0.012), (0.030, 0.030), (0.0, 0.032)], "wire", 14, T(0.30, 0.31, top))
    p.tube([(0.30, 0.31, top + 0.02), (0.30, 0.33, 1.05), (0.30, 0.29, 1.165), (0.30, 0.10, 1.150)], 0.009, "chrome", 7, 0.05, 5)
    p.lathe([(0.075, 0.0), (0.064, 0.050), (0.030, 0.092), (0.0, 0.098), (0.0, 0.090), (0.026, 0.085), (0.058, 0.046), (0.069, 0.0)], "shade", 16, T(0.30, 0.10, 1.070) @ R(-12, "X"))
    p.lathe([(0.0, 0.0), (0.020, 0.012), (0.024, 0.030), (0.012, 0.060), (0.0, 0.062)], "mug_white", 10, T(0.30, 0.10, 1.082))
    return done(p)


def break_table():
    p = Piece("break_table")
    p.slab((-0.60, -0.28, 0.70), (0.60, 0.28, 0.74), "laminate", 0.010, 2)
    p.box((0, -0.2805, 0.720), (1.17, 0.004, 0.026), "edge")
    p.slab((-0.57, -0.268, 0.02), (0.57, -0.248, 0.70), "edge", 0.003)
    for s in (-1, 1):
        p.slab((s * 0.582, -0.26, 0.02), (s * 0.560, 0.26, 0.70), "edge", 0.003)
        p.slab((s * 0.585, -0.270, 0.0), (s * 0.556, 0.262, 0.03), "plastic")
    for x in (-0.29, 0.29):
        p.slab((x - 0.24, -0.274, 0.12), (x + 0.24, -0.266, 0.60), "edge", 0.004)
    # Yesterday's paper, folded, and two cups nobody washed.
    q = T(0, 0.05, 0.740) @ R(-7, "Z")
    for i in range(3):
        p.slab((-0.17 + 0.002 * i, -0.13, i * 0.004), (0.17 - 0.003 * i, 0.13 - 0.004 * i, i * 0.004 + 0.0035), "news", 0.001, 1, q)
    p.box((0.0, 0.092, 0.0120), (0.27, 0.030, 0.001), "ink", xf=q)
    p.box((-0.075, 0.000, 0.0120), (0.125, 0.105, 0.001), "file_dark", xf=q)
    for i in range(5):
        p.box((0.078, 0.045 - i * 0.022, 0.0120), (0.13, 0.006, 0.001), "ink", xf=q)
        p.box((0.0, -0.068 - i * 0.012, 0.0120), (0.28, 0.004, 0.001), "ink", xf=q)
    mug(p, 0.34, -0.08, 0.740, "mug_blue", 40)
    mug(p, -0.30, -0.10, 0.740, "mug_white", 200)
    return done(p)


def counter():
    p = Piece("counter")
    top = 0.900
    p.slab((-0.90, -0.285, 0.09), (0.90, 0.30, 0.86), "wood", 0.004)
    p.slab((-0.88, -0.235, 0.0), (0.88, 0.29, 0.10), "plastic")
    p.slab((-0.92, -0.32, 0.86), (0.92, 0.32, top), "formica", 0.012, 2)
    p.slab((-0.92, 0.295, top - 0.005), (0.92, 0.32, 0.985), "formica", 0.006)
    for r in range(3):
        for c in range(3):
            x, z = -0.6 + c * 0.6, 0.10 + r * 0.252
            p.tray_front(x - 0.29, x + 0.29, z, z + 0.240, -0.285, "wood", bead=False)
            p.pull((x, -0.303, z + 0.165), 0.16, out=0.024, r=0.008)
    # A microwave.
    m = T(0.50, 0.03, top) @ R(-4, "Z")
    p.slab((-0.25, -0.18, 0.015), (0.25, 0.18, 0.300), "white", 0.012, 2, m)
    p.box((-0.060, -0.184, 0.158), (0.34, 0.010, 0.235), "plastic", 0.004, xf=m)
    p.box((-0.060, -0.190, 0.158), (0.25, 0.003, 0.155), "tube", xf=m)
    p.box((0.185, -0.183, 0.240), (0.085, 0.006, 0.030), "tube", xf=m)
    for i in range(3):
        for j in range(3):
            p.box((0.158 + i * 0.027, -0.184, 0.085 + j * 0.036), (0.020, 0.006, 0.026), "beige_dark", xf=m)
    # The coffee machine with its burnt jug, and the cups.
    c = T(-0.40, 0.05, top) @ R(7, "Z")
    p.slab((-0.095, -0.13, 0.0), (0.095, 0.11, 0.030), "plastic", 0.008, 1, c)
    p.slab((-0.095, 0.03, 0.03), (0.095, 0.11, 0.30), "plastic", 0.008, 1, c)
    p.slab((-0.095, -0.12, 0.235), (0.095, 0.11, 0.320), "plastic", 0.014, 2, c)
    p.lathe([(0.0, 0.0), (0.060, 0.0), (0.072, 0.025), (0.070, 0.085), (0.050, 0.125), (0.054, 0.140), (0.0, 0.140)], "amber", 14, c @ T(0, -0.045, 0.034))
    p.tube([(0.0, -0.095, 0.155), (0.0, -0.145, 0.150), (0.0, -0.145, 0.075), (0.0, -0.112, 0.070)], 0.008, "plastic", 6, 0.02, 3, xf=c)
    mug(p, 0.02, -0.12, top, "mug_white", 160)
    mug(p, -0.13, -0.14, top, "mug_green", 75)
    p.lathe([(0.0, 0.0), (0.057, 0.0), (0.057, 0.135), (0.060, 0.137), (0.060, 0.158), (0.054, 0.162), (0.0, 0.162)], "tin", 16, T(-0.72, 0.12, top))
    p.lathe([(0.0575, 0.045), (0.0575, 0.105)], "paper", 16, T(-0.72, 0.12, top))
    p.lathe([(0.0, 0.0), (0.024, 0.0), (0.034, 0.085), (0.031, 0.085), (0.022, 0.008), (0.0, 0.008)], "porcelain", 10, T(-0.66, -0.13, top))
    return done(p)


def table():
    """The meeting table you hide under: 4.4 by 1.3 m on two wide legs, open all round."""
    p = Piece("table")
    top = 0.760
    p.loft([[Vector((a, b, z)) for a, b in rounded(4.4 - g, 1.3 - g, 0.24, 6)] for z, g in ((0.712, 0.05), (0.722, 0.0), (0.750, 0.0), (top, 0.020))], "wood", False)
    for x in (-1.4, 1.4):
        p.slab((x - 0.15, -0.40, 0.03), (x + 0.15, 0.40, 0.700), "wood_dark", 0.012)
        p.slab((x - 0.13, -0.38, 0.0), (x + 0.13, 0.38, 0.035), "plastic")
        p.slab((x - 0.22, -0.48, 0.690), (x + 0.22, 0.48, 0.716), "wood_dark", 0.004)
    p.slab((-1.25, -0.035, 0.600), (1.25, 0.035, 0.712), "wood_dark", 0.004)
    # Left from the last meeting.
    for i, (x, y) in enumerate((x, y) for x in (-1.5, -0.5, 0.5, 1.5) for y in (-0.42, 0.42)):
        q = T(x, y, top + 0.002) @ R((180 if y > 0 else 0) + (4, -7, 2, 9, -3, -11, 6, 1)[i], "Z")
        sheet(p, q)
        if i % 3 == 0:
            p.box((0.135, 0.01, 0.002), (0.008, 0.14, 0.008), "blue", xf=q @ R(9, "Z"))
    p.lathe([(0.0, 0.0), (0.10, 0.0), (0.115, 0.014), (0.045, 0.045), (0.0, 0.048)], "plastic", 14, T(0.85, 0, top))
    p.lathe([(0.0, 0.0), (0.050, 0.0), (0.060, 0.09), (0.046, 0.19), (0.053, 0.235), (0.0, 0.235)], "water", 14, T(0, 0, top))
    p.tube([(-0.044, 0, 0.205), (-0.095, 0, 0.200), (-0.095, 0, 0.085), (-0.054, 0, 0.070)], 0.008, "water", 6, 0.03, 4, xf=T(0, 0, top))
    for x in (-0.18, 0.18):
        p.lathe([(0.0, 0.0), (0.025, 0.0), (0.031, 0.10), (0.028, 0.10), (0.023, 0.008), (0.0, 0.008)], "water", 12, T(x, 0.04, top))
    return done(p)


def cabinet():
    """The stationery cabinet you hide in: louvred doors as the Clinic's, in office cream, its gaps in the same places."""
    p = Piece("cabinet")
    E, D = "cream", "cream_dark"
    p.slab((-0.45, 0.268, 0.06), (0.45, 0.30, 1.97), E, 0.004)
    for s in (-1, 1):
        p.slab((s * 0.45, -0.275, 0.06), (s * 0.424, 0.285, 1.97), E, 0.005)
    p.slab((-0.45, -0.288, 1.955), (0.45, 0.30, 2.0), E, 0.010, 2)
    p.slab((-0.43, -0.255, 0.0), (0.43, 0.285, 0.075), D, 0.004)
    p.slab((-0.425, -0.27, 0.075), (0.425, 0.27, 0.088), "inside")
    # The back you see: in front of the drawn wall, whose face stands 7 cm out from the line a hide is on.
    p.slab((-0.423, 0.215, 0.09), (0.423, 0.221, 1.955), "inside")
    p.slab((-0.423, -0.05, 1.79), (0.423, 0.216, 1.805), "inside")
    for i in range(5):
        binder(p, -0.38 + i * 0.075, 0.10, 1.805, 0.066, 0.135, 0.20, ("binder_a", "binder_c", "binder_b")[i % 3])
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.006, s * 0.422))
        inner, outer = (x0, x1) if s > 0 else (x1, x0)
        p.slab((inner, -0.300, 0.085), (inner + s * 0.011, -0.274, 1.95), E, 0.003)
        p.slab((outer, -0.300, 0.085), (outer - s * 0.034, -0.274, 1.95), E, 0.004)
        p.slab((x0, -0.299, 0.085), (x1, -0.275, 0.13), E, 0.003)
        p.slab((x0, -0.299, 1.915), (x1, -0.275, 1.95), E, 0.003)
        p.slab((x0 + 0.008, -0.292, 0.12), (x1 - 0.008, -0.280, 0.58), E)
        mx = (x0 + x1) / 2 - s * 0.008
        for i in range(13):
            p.box((0, 0, 0), (x1 - x0 - 0.034, 0.007, 0.050), E, 0.0028, xf=T(mx, -0.288, 0.645 + i * 0.1) @ R(-9, "X"))
        p.box((s * 0.024, -0.303, 1.12), (0.040, 0.006, 0.17), "plastic", 0.002)
        p.tube([(s * 0.024, -0.303, 1.15), (s * 0.024, -0.322, 1.15), (s * 0.024, -0.322, 1.065)], 0.0085, "plastic", 6, 0.01, 2)
        # Stops behind the doors' edges: without them thin slits of light danced beside the frames, seen from inside.
        p.slab((s * 0.404, -0.273, 0.088), (s * 0.430, -0.264, 1.955), E)
        for z in (0.30, 1.05, 1.72):
            p.lathe([(0.008, z - 0.045), (0.008, z + 0.045)], D, 7, T(s * 0.437, -0.284, 0))
    p.slab((-0.010, -0.273, 0.088), (0.010, -0.266, 1.95), E)
    p.box((-0.215, -0.3035, 1.93), (0.10, 0.004, 0.026), "paper")
    carton(p, 0.38, 0.32, 0.255, T(0.205, 0.05, 2.0) @ R(-3, "Z"), "card")
    carton(p, 0.38, 0.32, 0.215, T(-0.21, 0.04, 2.0) @ R(4, "Z"), "card_dark", False, False)
    return done(p)


def bench():
    p = Piece("bench")
    for i in range(4):
        y = -0.188 + i * 0.1253
        p.slab((-0.90, y - 0.054, 0.438), (0.90, y + 0.054, 0.480), "wood", 0.010, 2)
    for x in (-0.72, 0.72):
        p.slab((x - 0.030, -0.215, 0.408), (x + 0.030, 0.215, 0.440), "file_dark", 0.004)
        p.tube([(x, -0.200, 0.012), (x, -0.155, 0.415), (x, 0.155, 0.415), (x, 0.200, 0.012)], 0.020, "file_dark", 8, 0.05, 4)
        p.tube([(x, -0.178, 0.20), (x, 0.178, 0.20)], 0.013, "file_dark", 7)
        for y in (-0.200, 0.200):
            p.lathe([(0.034, 0.0), (0.030, 0.014), (0.0, 0.016)], "file_dark", 10, T(x, y, 0))
    p.tube([(-0.72, 0.0, 0.20), (0.72, 0.0, 0.20)], 0.013, "file_dark", 7)
    return done(p)


PIECES = {f.__name__: (f, 512) for f in (filing, copier, plant, planter, cooler, fridge, boxes, cabinet_low, shelf, chair, chair_row, desk, break_table, counter, table, cabinet, bench,
                                           filing_open, copier_open, boxes_open)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT, tuple(PIECES))
