"""The Hanging Ward's plain furniture, wall pictures and crockery shelves, modelled by hand from numbers: staff housing
hung in the dark, lived in and left.
(The eight big pieces, the range, bed, bath and so on, are build_ward_meshy.py's.)

Looks only. Each piece is made at the size of the box the rules give it (sim/ward/homes.gd), its front along -Y (Godot
+Z), centred, standing on 0; client/ward/homes_dress.gd stretches it the little that its own box wants. The two wardrobes
are hides: hollow, with a crack between the doors that the player looks out of (client/ward/hides_view.gd).
Out: godot/assets/ward/homes/<name>.glb. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/ward/build_ward.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import random
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402
from shapes import R, T, ball, grid, skin, smooth  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "ward", "homes")
PI = math.pi
TAU = math.tau

UP = {"grain": (1.0, 1.0, 0.06)}
ALONG = {"grain": (0.06, 1.0, 1.0)}
DEEP = {"grain": (1.0, 0.06, 1.0)}

kit.PAINTS.update({
    "oak": ("#6a4528", 0.10, 0.35, "#a07a50", 0.40, ALONG),
    "oak_up": ("#6a4528", 0.17, 0.50, "#a07a50", 0.40, UP),
    "oak_dark": ("#452b19", 0.10, 0.35, "#82603d", 0.40, ALONG),
    "oak_dark_up": ("#452b19", 0.17, 0.50, "#82603d", 0.40, UP),
    "deal": ("#98734a", 0.12, 0.30, "#bf9d70", 0.45, ALONG),
    "deal_up": ("#98734a", 0.12, 0.30, "#bf9d70", 0.45, UP),
    "green": ("#4d6150", 0.07, 0.60, "#9a7d57", 0.50, UP),
    "green_flat": ("#4d6150", 0.07, 0.60, "#9a7d57", 0.50, ALONG),
    "inside": ("#3a2a1d", 0.10, 0.0, "#3a2a1d", 0.30, UP),
    "leather": ("#7a3327", 0.12, 0.45, "#a8684a", 0.35),
    "leather_worn": ("#94523a", 0.16, 0.35, "#b78660", 0.35),
    "stuffing": ("#c4b58f", 0.14, 0.0, "#c4b58f", 0.30),
    "lace": ("#cfc7ae", 0.10, 0.0, "#cfc7ae", 0.45),
    "brass": ("#a98242", 0.10, 0.35, "#6d5330", 0.30),
    "iron": ("#3b3d3d", 0.10, 0.45, "#74503a", 0.30),
    "iron_red": ("#5b3a2c", 0.20, 0.30, "#8a5a3c", 0.30),
    "steel": ("#7e8482", 0.12, 0.40, "#7a4c34", 0.35),
    "brick": ("#7d4a39", 0.16, 0.45, "#a7745a", 0.50),
    "brick_b": ("#6b4034", 0.16, 0.45, "#a7745a", 0.50),
    "mortar": ("#8a8172", 0.14, 0.0, "#8a8172", 0.55),
    "tile": ("#3f6a5c", 0.08, 0.35, "#b7ab90", 0.35),
    "tile_b": ("#a8956a", 0.08, 0.35, "#c9bd9c", 0.35),
    "soot": ("#1c1917", 0.20, 0.0, "#1c1917", 0.0),
    "ash": ("#77716a", 0.25, 0.0, "#77716a", 0.0),
    "coal": ("#23211f", 0.20, 0.35, "#4a4744", 0.0),
    "slate": ("#5d5f5f", 0.10, 0.40, "#84857f", 0.45),
    "fireclay": ("#b9ad94", 0.08, 0.45, "#7e6a52", 0.75),
    "fireclay_in": ("#8f8268", 0.14, 0.0, "#8f8268", 0.90),
    "china": ("#c9c6b9", 0.05, 0.25, "#7b6a55", 0.60),
    "china_blue": ("#5e7488", 0.10, 0.20, "#c9c6b9", 0.30),
    "stain": ("#7a5a34", 0.20, 0.0, "#7a5a34", 0.30),
    "linen": ("#c2bba5", 0.07, 0.0, "#c2bba5", 0.45),
    "linen_b": ("#a5a08e", 0.08, 0.0, "#a5a08e", 0.50),
    "coat": ("#3b3c3d", 0.14, 0.0, "#3b3c3d", 0.35),
    "coat_b": ("#544632", 0.14, 0.0, "#544632", 0.35),
    "coat_c": ("#4a2f2a", 0.14, 0.0, "#4a2f2a", 0.35),
    "wool": ("#7a4238", 0.18, 0.0, "#7a4238", 0.25),
    "boot": ("#2d241d", 0.12, 0.35, "#5d4a38", 0.45),
    "tin_a": ("#8a3a2c", 0.08, 0.45, "#8b8a80", 0.30),
    "tin_b": ("#3e5a6a", 0.08, 0.45, "#8b8a80", 0.30),
    "tin_c": ("#a58b52", 0.08, 0.45, "#8b8a80", 0.30),
    "label": ("#cfc3a0", 0.08, 0.0, "#cfc3a0", 0.25),
    "glass": ("#5d6f5e", 0.12, 0.0, "#5d6f5e", 0.25),
    "jam": ("#4b2722", 0.14, 0.0, "#4b2722", 0.10),
    "book_a": ("#6a3a2c", 0.10, 0.35, "#b59a72", 0.25),
    "book_b": ("#36473c", 0.10, 0.35, "#b59a72", 0.25),
    "pages": ("#c8bc99", 0.08, 0.0, "#c8bc99", 0.20),
    "baize": ("#3f5a42", 0.12, 0.25, "#6d7a5a", 0.25),
    "locker": ("#5f6f68", 0.06, 0.60, "#7b533a", 0.50),
    "locker_dark": ("#39443f", 0.06, 0.40, "#6b4a37", 0.35),
    "dark": ("#14110f", 0.10, 0.0, "#14110f", 0.0),
    "mirror": ("#59645f", 0.18, 0.0, "#59645f", 0.40),
})


def frame(p, x0, x1, z0, z1, y, stile, paint_up, paint, depth=0.014):
    """A raised frame round a panel on a face at y looking along -Y: two stiles, two rails."""
    p.slab((x0, y - depth, z0), (x0 + stile, y + 0.004, z1), paint_up, 0.003)
    p.slab((x1 - stile, y - depth, z0), (x1, y + 0.004, z1), paint_up, 0.003)
    p.slab((x0 + stile - 0.002, y - depth + 0.001, z0), (x1 - stile + 0.002, y + 0.004, z0 + stile), paint, 0.003)
    p.slab((x0 + stile - 0.002, y - depth + 0.001, z1 - stile), (x1 - stile + 0.002, y + 0.004, z1), paint, 0.003)


def knob(p, x, y, z, r=0.014, paint="brass"):
    p.lathe([(r * 0.55, 0.0), (r * 0.50, r * 0.8), (r, r * 1.4), (r * 0.85, r * 2.2), (0.0, r * 2.4)], paint, 10, T(x, y, z) @ R(90, "X"))


def bail(p, x, y, z, w=0.085):
    """A drop handle with its two roses."""
    for s in (-1, 1):
        p.lathe([(0.013, 0.0), (0.012, 0.004), (0.005, 0.008), (0.005, 0.014), (0.0, 0.015)], "brass", 9, T(x + s * w / 2, y, z) @ R(90, "X"))
    p.tube([(x - w / 2, y - 0.011, z), (x - w / 2 + 0.006, y - 0.016, z - 0.030), (x + w / 2 - 0.006, y - 0.016, z - 0.030), (x + w / 2, y - 0.011, z)], 0.0052, "brass", 6, 0.012, 3)


def moulded(p, x0, x1, y0, y1, prof, paint):
    """A moulding round the front and both ends of a top: prof is (how far out, height), from the bottom up; its back is
    flat against the wall at y1."""
    p.loft([[(x0 - o, y1, z), (x0 - o, y0 - o, z), (x1 + o, y0 - o, z), (x1 + o, y1, z)][::-1] for o, z in prof], paint, False)


def turned(p, x, y, z0, z1, r, paint):
    """A turned leg."""
    h = z1 - z0
    prof = [(0.55, 0.0), (0.80, 0.03), (0.85, 0.10), (0.60, 0.16), (0.55, 0.22), (0.95, 0.40), (1.0, 0.55), (0.80, 0.72), (0.60, 0.80), (0.95, 0.86), (0.95, 0.90), (0.70, 0.94), (0.70, 1.0)]
    p.lathe([(r * a, z0 + h * b) for a, b in prof], paint, 12, T(x, y, 0))


def cloth(p, x0, x1, z0, z1, y, paint, folds=3.0, deep=0.02, seed=0, nx=16, nz=9, hem=0.012, xf=None, taper=None):
    """A hanging cloth: its folds deepen from the rail down to an uneven hem."""
    rnd = random.Random(seed)
    a, b, c = rnd.uniform(0, TAU), rnd.uniform(0, TAU), rnd.uniform(0, TAU)

    def at(u, v, side):
        w = taper(v) if taper else 1.0
        x = (x0 + x1) / 2 + (u - 0.5) * (x1 - x0) * w
        f = smooth(0.0, 0.7, v)
        yy = y + f * deep * (math.sin(TAU * folds * u + a) + 0.5 * math.sin(TAU * folds * 2.1 * u + b)) + (0.007 if side else 0.0)
        z = z1 + (z0 - z1) * v + v * hem * math.sin(TAU * 1.7 * u + c)
        return (x, yy, z)
    grid(p, nx, nz, at, paint, True, xf)


# --- sitting and warmth -----------------------------------------------------------------------------------------------


def armchair():
    """A leather club chair gone at the seat: buttoned back, rolled arms, a lace cloth where a head used to rest."""
    p = Piece("armchair")
    w, d = 0.30, 0.30
    for sx in (-1, 1):
        turned(p, sx * 0.235, -0.235, 0.0, 0.105, 0.026, "oak_dark_up")
        p.loft([[(sx * 0.235 + a, 0.235 + b, z) for a, b in rounded(k, k, 0.006, 1)] for k, z in ((0.030, 0.0), (0.042, 0.105))], "oak_dark_up", False)
    p.slab((-0.262, -0.268, 0.095), (0.262, 0.262, 0.205), "leather", 0.022, 2)
    # The arms: a scroll rolling out over each side, its front a rosette of pleats.
    for sx in (-1, 1):
        sect = []
        for y in (-0.286, -0.276, -0.10, 0.10, 0.235):
            k = 0.93 if y == -0.286 else 1.0
            top = 0.555 + 0.030 * smooth(-0.1, 0.235, y)
            ring = []
            for i in range(18):
                a = TAU * i / 18
                ring.append((sx * (0.240 + 0.052 * k * math.cos(a)), y, top + 0.050 * k * math.sin(a)))
            sect.append(ring if sx > 0 else ring[::-1])
        p.loft(sect, "leather", True)
        p.slab((sx * 0.200, -0.272, 0.150), (sx * 0.272, 0.240, 0.548), "leather", 0.018, 2)
        p.lathe([(0.040, 0.0), (0.034, 0.006), (0.012, 0.003), (0.011, 0.010), (0.0, 0.012)], "leather_worn", 14, T(sx * 0.240, -0.284, 0.555) @ R(90, "X"))
        for i in range(9):
            # Brass nails down the front of the arm.
            p.lathe([(0.0065, -0.002), (0.005, 0.003), (0.0, 0.004)], "brass", 6, T(sx * 0.236, -0.2722, 0.180 + i * 0.036) @ R(90, "X"))

    # The seat cushion, sunk to one side and split along its front.
    def seat(u, v, side):
        x = (u - 0.5) * 0.395
        y = -0.292 + v * 0.415
        edge = (1 - abs(2 * u - 1) ** 7) * (1 - abs(2 * v - 1) ** 7)
        sink = 0.050 * math.exp(-((u - 0.44) / 0.27) ** 2 - ((v - 0.50) / 0.30) ** 2)
        pucker = 0.006 * math.sin(14 * u + 5 * v) * edge
        return (x, y, (0.292 + 0.098 * max(0.0, edge) ** 0.35 - sink + pucker) if side == 0 else 0.200)
    grid(p, 16, 16, seat, "leather_worn")
    ball(p, (0.095, -0.2905, 0.268), (0.034, 0.012, 0.012), "stuffing", None, 9, 5)
    ball(p, (0.120, -0.2895, 0.273), (0.018, 0.014, 0.010), "stuffing", None, 8, 5)

    # The back: leaning, buttoned in diamonds, rolled over at the top.
    def back(u, v, side):
        x = (u - 0.5) * 0.440 * (1 + 0.05 * math.sin(PI * v))
        z = 0.330 + 0.545 * v
        lean = 0.130 + 0.090 * v
        if side:
            return (x, 0.262 + 0.030 * v * (1 - v), z)
        edge = (1 - abs(2 * u - 1) ** 6) * (1 - abs(2 * v - 1) ** 8)
        y = lean - 0.075 * max(0.0, edge) ** 0.4
        for bx, bz in ((0.5, 0.80), (0.25, 0.62), (0.75, 0.62), (0.5, 0.44), (0.25, 0.26), (0.75, 0.26)):
            y += 0.026 * math.exp(-((u - bx) / 0.055) ** 2 - ((v - bz) / 0.050) ** 2)
            for s in (-1, 1):
                # The creases that run from button to button.
                t = (u - bx) - s * (v - bz) * 1.35
                y += 0.007 * math.exp(-(t / 0.030) ** 2) * math.exp(-((v - bz) / 0.12) ** 2)
        return (x, y, z)
    grid(p, 26, 28, back, "leather")
    for bx, bz in ((0.5, 0.80), (0.25, 0.62), (0.75, 0.62), (0.5, 0.44), (0.25, 0.26), (0.75, 0.26)):
        x, y, z = back(bx, bz, 0)
        ball(p, (x, y - 0.002, z), (0.011, 0.007, 0.011), "leather_worn", None, 8, 5)
    p.slab((-0.232, 0.225, 0.180), (0.232, 0.298, 0.872), "leather", 0.024, 2)
    p.tube([(-0.222, 0.232, 0.868), (0.222, 0.232, 0.868)], 0.034, "leather", 14)

    # The lace over the top of the back: up behind, over the roll, down the front as far as a head rests.
    path = [(0.274, 0.800), (0.2745, 0.850)]
    path += [(0.232 + math.cos(a) * 0.0425, 0.868 + math.sin(a) * 0.0425) for a in (0.0, PI * 0.25, PI * 0.5, PI * 0.75, PI * 0.93)]
    path += [(0.178, 0.840), (0.160, 0.812), (0.148, 0.780), (0.140, 0.742), (0.136, 0.705)]
    n = len(path) - 1

    def lace(u, v, side):
        x = (u - 0.5) * 0.265
        k = min(n - 1, int(v * n))
        f = v * n - k
        y, z = (path[k][i] * (1 - f) + path[k + 1][i] * f for i in (0, 1))
        if k >= 7:
            y = min(y, back(0.5 + x / 0.44, (z - 0.330) / 0.545, 0)[1] - 0.011)
        z += 0.012 * abs(math.sin(u * PI * 6)) * smooth(0.85, 1.0, v)
        return (x, y + (0.005 if side and k >= 7 else 0.0), z - (0.005 if side and k < 7 else 0.0))
    grid(p, 18, n * 2, lace, "lace")
    return finish(p, (0.60, 0.60, 0.90))


def hearth():
    """The parlour's fireplace: brick cheeks, a row of green tiles, an iron grate with last night's ash, a slate shelf with
    a clock-shaped clean patch and two candle ends."""
    p = Piece("hearth")
    hw, y0, y1 = 0.60, -0.21, 0.21
    p.slab((-hw, y0, 0.0), (hw, y1, 0.045), "slate", 0.006)
    # The breast in courses, each brick its own.
    rnd = random.Random("hearth")
    face = -0.105
    p.slab((-0.565, face + 0.014, 0.040), (-0.300, y1, 1.030), "mortar")
    p.slab((0.300, face + 0.014, 0.040), (0.565, y1, 1.030), "mortar")
    p.slab((-0.310, face + 0.014, 0.700), (0.310, y1, 1.030), "mortar")
    ch = 0.0705
    for i in range(14):
        z = 0.046 + i * ch
        x = -0.566 - (0.105 if i % 2 else 0.0)
        while x < 0.560:
            a, b = max(x, -0.566), min(x + 0.205, 0.566)
            x += 0.213
            for lo, hi in ((a, min(b, -0.306)), (max(a, 0.306), b)) if z < 0.700 else ((a, b),):
                if hi - lo < 0.030:
                    continue
                o = rnd.uniform(-0.003, 0.004)
                p.slab((lo + 0.004, face + o, z + 0.004), (hi - 0.004, face + 0.030, z + ch - 0.005), rnd.choice(("brick", "brick", "brick_b")), 0.004)
        for s in (-1, 1):
            for a, b in (((-0.070, 0.030), (0.038, 0.206)) if i % 2 else ((-0.070, 0.100), (0.108, 0.206))):
                p.slab((s * (0.5665 + rnd.uniform(-0.002, 0.002)), a, z + 0.004), (s * 0.545, b, z + ch - 0.005), rnd.choice(("brick", "brick_b")), 0.004)
    # Tiles round the opening, one of them gone.
    for s in (-1, 1):
        for i in range(5):
            if s > 0 and i == 3:
                continue
            z = 0.052 + i * 0.108
            p.slab((s * 0.302, face - 0.013, z), (s * 0.200, face + 0.012, z + 0.102), "tile_b" if i % 2 else "tile", 0.004)
    for i in range(6):
        x = -0.312 + i * 0.104
        p.slab((x + 0.001, face - 0.013, 0.592), (x + 0.103, face + 0.012, 0.694), "tile" if i % 2 else "tile_b", 0.004)
    # The iron insert: an arched mouth, a hood, bars, a basket of cinders.
    p.slab((-0.200, 0.120, 0.045), (0.200, 0.150, 0.600), "soot")
    for s in (-1, 1):
        p.slab((s * 0.200, -0.095, 0.045), (s * 0.182, 0.130, 0.600), "soot")
    arch = []
    n = 16
    for k in range(n + 1):
        a = PI * k / n
        arch.append((math.cos(a) * 0.165, 0.390 + math.sin(a) * 0.130))
    outer = [(0.200, 0.045), (0.200, 0.592), (-0.200, 0.592), (-0.200, 0.045)]
    inner = [(0.165, 0.045)] + arch + [(-0.165, 0.045)]
    # The plate, as strips from the arch out to the frame.
    frame_pts = []
    for x, z in inner:
        if z <= 0.391:
            frame_pts.append((0.200 if x > 0 else -0.200, z))
        else:
            t = math.atan2(z - 0.390, x)
            k = min(0.200 / max(1e-6, abs(math.cos(t))), 0.202 / max(1e-6, math.sin(t)))
            frame_pts.append((math.cos(t) * k, 0.390 + math.sin(t) * k))
    m = len(inner)
    v = [(x, y, z) for y in (-0.112, -0.096) for x, z in inner + frame_pts]
    f = []
    for k in range(m - 1):
        f += [(k, k + 1, m + k + 1, m + k), (2 * m + k, 3 * m + k, 3 * m + k + 1, 2 * m + k + 1), (k, 2 * m + k, 2 * m + k + 1, k + 1), (m + k, m + k + 1, 3 * m + k + 1, 3 * m + k)]
    f += [(0, m, 3 * m, 2 * m), (m - 1, 3 * m - 1, 4 * m - 1, 2 * m - 1)]
    p.add(v, f, "iron")
    p.tube([(x, -0.114, z) for x, z in inner], 0.008, "iron", 6)
    for i in range(4):
        z = 0.115 + i * 0.045
        p.tube([(-0.150, -0.070, z), (-0.110, -0.125, z), (0.110, -0.125, z), (0.150, -0.070, z)], 0.0068, "iron", 6, 0.03, 3)
    for x in (-0.110, 0.0, 0.110):
        p.tube([(x, -0.127, 0.050), (x, -0.127, 0.270)], 0.0075, "iron", 6)
        ball(p, (x, -0.127, 0.278), 0.012, "brass", None, 8, 5)
    p.slab((-0.165, -0.118, 0.092), (0.165, 0.110, 0.104), "iron")
    for k in range(26):
        s = rnd.uniform(0.024, 0.046)
        p.box((0, 0, 0), (s * 1.2, s, s * 0.8), rnd.choice(("coal", "ash", "coal", "iron_red")), s * 0.25, 1, T(rnd.uniform(-0.12, 0.12), rnd.uniform(-0.085, 0.080), 0.115 + rnd.uniform(0, 0.050)) @ R(rnd.uniform(0, 90), "Z") @ R(rnd.uniform(-30, 30), "X"))
    ball(p, (0.02, -0.060, 0.046), (0.120, 0.055, 0.020), "ash", None, 12, 5)
    # The fender, and a poker leaning in it.
    p.tube([(-0.330, -0.115, 0.075), (-0.330, -0.192, 0.075), (0.330, -0.192, 0.075), (0.330, -0.115, 0.075)], 0.010, "brass", 8, 0.035, 4)
    for x in (-0.328, 0.0, 0.328):
        p.lathe([(0.016, 0.044), (0.010, 0.052), (0.008, 0.075)], "brass", 8, T(x, -0.190, 0))
    p.tube([(0.262, -0.170, 0.050), (0.385, -0.122, 0.470)], 0.0065, "iron", 6)
    ball(p, (0.389, -0.120, 0.482), 0.013, "brass", None, 8, 5)
    # The shelf, on two corbels.
    for s in (-1, 1):
        x = s * 0.475
        p.loft([[(x - 0.036, face + 0.004, z), (x + 0.036, face + 0.004, z), (x + 0.036, face - o, z), (x - 0.036, face - o, z)][::-1] for o, z in ((0.012, 0.890), (0.024, 0.915), (0.060, 0.985), (0.078, 1.010), (0.078, 1.040))], "slate", False)
    p.slab((-hw + 0.006, y0 + 0.012, 1.028), (hw - 0.006, y1, 1.050), "slate", 0.006)
    p.slab((-hw, y0, 1.048), (hw, y1, 1.082), "slate", 0.010, 2)
    for x, h in ((-0.420, 0.018), (0.452, 0.012)):
        p.lathe([(0.0, 1.080), (0.030, 1.080), (0.032, 1.084), (0.014, 1.086), (0.013, 1.082 + h), (0.0, 1.081 + h)], "lace", 12, T(x, -0.02, 0))
    return finish(p, (1.20, 0.42, 1.10))


# --- cupboards ----------------------------------------------------------------------------------------------------------


def _carcass(p, w, y0, y1, h, plinth, top, up, flat):
    hw = w / 2
    p.slab((-hw + 0.030, y0 + 0.050, 0.0), (hw - 0.030, y1, plinth), flat, 0.004)
    p.slab((-hw + 0.022, y0 + 0.030, plinth - 0.004), (hw - 0.022, y1, h - top + 0.004), up, 0.003)


def drawers():
    """A chest of drawers on bun feet; the third drawer never shut properly again."""
    p = Piece("drawers")
    w, d, h = 0.85, 0.45, 0.90
    # (The box is as deep as its open drawer.)
    hw, y0, y1 = w / 2, -d / 2 + 0.050, d / 2
    for sx in (-1, 1):
        p.lathe([(0.030, 0.0), (0.040, 0.016), (0.042, 0.040), (0.030, 0.060)], "oak_dark", 14, T(sx * (hw - 0.070), y0 + 0.075, 0))
        p.slab((sx * (hw - 0.100), y1 - 0.075, 0.0), (sx * (hw - 0.045), y1 - 0.010, 0.060), "oak_dark", 0.004)
    p.slab((-hw + 0.022, y0 + 0.034, 0.056), (hw - 0.022, y1, h - 0.030), "oak_up", 0.004)
    moulded(p, -hw + 0.022, hw - 0.022, y0 + 0.034, y1, [(0.0, 0.054), (0.018, 0.058), (0.018, 0.092), (0.008, 0.106), (0.0, 0.116)], "oak_dark")
    for sx in (-1, 1):
        # Reeded corner posts.
        for k in range(3):
            p.tube([(sx * (hw - 0.034 - k * 0.013), y0 + 0.033, 0.130), (sx * (hw - 0.034 - k * 0.013), y0 + 0.033, h - 0.055)], 0.0062, "oak_dark_up", 6)
    z = 0.126
    for i, dh in enumerate((0.226, 0.202, 0.178, 0.140)):
        cols = ((-hw + 0.074, -0.006), (0.006, hw - 0.074)) if i == 3 else ((-hw + 0.074, hw - 0.074),)
        for a, b in cols:
            out = 0.040 if i == 2 else 0.0
            q = T(0, -out, 0) @ (T((a + b) / 2, 0, 0) @ R(-2.2, "Z") @ T(-(a + b) / 2, 0, 0) if out else T(0, 0, 0))
            p.slab((a, y0 + 0.012, z), (b, y0 + 0.040, z + dh - 0.010), "oak", 0.007, 2, q)
            if out:
                p.slab((a + 0.014, y0 + 0.034, z + 0.008), (b - 0.014, y0 + 0.115, z + dh - 0.030), "deal", 0.0, 1, q)
                p.slab((a - 0.004, y0 + 0.031, z - 0.004), (b + 0.004, y0 + 0.036, z + dh - 0.004), "dark")
            for hx in ((a + b) / 2,) if b - a < 0.4 else (a + 0.150, b - 0.150):
                p.slab((hx - 0.062, y0 + 0.007, z + dh * 0.40), (hx + 0.062, y0 + 0.014, z + dh * 0.40 + 0.042), "brass", 0.004, 1, q)
                for s in (-1, 1):
                    p.lathe([(0.009, 0.0), (0.008, 0.004), (0.005, 0.012), (0.0, 0.013)], "brass", 8, q @ T(hx + s * 0.042, y0 + 0.008, z + dh * 0.40 + 0.026) @ R(90, "X"))
                p.tube([(hx - 0.042, y0 - 0.002, z + dh * 0.40 + 0.026), (hx - 0.036, y0 - 0.006, z + dh * 0.40 - 0.004), (hx + 0.036, y0 - 0.006, z + dh * 0.40 - 0.004), (hx + 0.042, y0 - 0.002, z + dh * 0.40 + 0.026)], 0.005, "brass", 6, 0.012, 3, xf=q)
        z += dh
    moulded(p, -hw + 0.022, hw - 0.022, y0 + 0.034, y1, [(0.0, h - 0.052), (0.010, h - 0.040), (0.014, h - 0.030), (0.0215, h - 0.028), (0.0215, h - 0.006), (0.016, h)], "oak_dark")
    return finish(p, (w, d, h))


def cabinet():
    """A painted kitchen cupboard: two panelled doors in green over a deep drawer; the paint has gone where hands went."""
    p = Piece("cabinet")
    w, d, h = 1.00, 0.45, 1.10
    # (The box is as deep as its open door.)
    hw, y0, y1 = w / 2, -d / 2 + 0.060, d / 2
    _carcass(p, w, y0, y1, h, 0.090, 0.040, "green", "green_flat")
    for x0, x1, shut in ((-hw + 0.036, -0.004, True), (0.004, hw - 0.036, False)):
        # One door has dropped on its hinge and stands a little open.
        turn = 0.0 if shut else 6.0
        hinge = x0 if shut else x1
        q = T(hinge, y0 + 0.030, 0) @ R(-turn if shut else turn, "Z") @ R(0.0 if shut else 0.8, "Y") @ T(-hinge, -(y0 + 0.030), 0)
        if not shut:
            p.slab((x0 - 0.004, y0 + 0.027, 0.112), (x1, y0 + 0.0315, 0.820), "dark")
        p.slab((x0, y0 + 0.014, 0.110), (x1, y0 + 0.030, 0.818), "green", 0.003, 1, q)
        for a, b, c, e, paint in ((x0, x0 + 0.070, 0.110, 0.818, "green"), (x1 - 0.070, x1, 0.110, 0.818, "green"), (x0 + 0.068, x1 - 0.068, 0.110, 0.185, "green_flat"),
                                  (x0 + 0.068, x1 - 0.068, 0.745, 0.818, "green_flat"), (x0 + 0.068, x1 - 0.068, 0.455, 0.520, "green_flat")):
            p.slab((a, y0 + 0.002, c), (b, y0 + 0.018, e), paint, 0.004, 1, q)
        kx = x1 - 0.036 if shut else x0 + 0.036
        p.lathe([(0.009, 0.0), (0.008, 0.012), (0.017, 0.020), (0.015, 0.030), (0.0, 0.033)], "oak_dark", 12, q @ T(kx, y0 + 0.006, 0.486) @ R(90, "X"))
        for z in (0.200, 0.730):
            p.slab((hinge - 0.008, y0 + 0.004, z - 0.030), (hinge + 0.008, y0 + 0.026, z + 0.030), "iron", 0.003)
    p.slab((-hw + 0.036, y0 + 0.006, 0.834), (hw - 0.036, y0 + 0.034, 1.042), "green_flat", 0.006)
    for x in (-0.235, 0.235):
        # Cup handles.
        cup = []
        for r in (1.0, 0.72, 0.30):
            cup.append([(x + math.cos(PI * k / 10) * 0.050 * (0.8 + 0.2 * r), y0 + 0.008 - 0.024 * math.sqrt(max(0.0, 1 - r * r)) - 0.002, 0.925 + math.sin(PI * k / 10) * 0.034 * r) for k in range(11)])
        verts = [v for ring in cup for v in ring]
        faces = [(i * 11 + k, i * 11 + k + 1, (i + 1) * 11 + k + 1, (i + 1) * 11 + k) for i in range(2) for k in range(10)]
        back = len(verts)
        verts += [(vx, y0 + 0.012, vz) for vx, _, vz in verts]
        faces += [tuple(back + i for i in reversed(q)) for q in faces]
        p.add(verts, faces, "iron", True)
    p.slab((-hw, y0, h - 0.042), (hw, y1, h), "deal", 0.010, 2)
    p.slab((-hw + 0.004, y1 - 0.020, h - 0.004), (hw - 0.004, y1, h - 0.001), "deal")
    return finish(p, (w, d, h))


def sideboard():
    """The boarding house's sideboard: three carved doors under a long top, turned columns between them."""
    p = Piece("sideboard")
    w, d, h = 1.25, 0.47, 1.00
    hw, y0, y1 = w / 2, -d / 2, d / 2
    _carcass(p, w, y0, y1, h, 0.080, 0.040, "oak_dark_up", "oak_dark")
    moulded(p, -hw + 0.022, hw - 0.022, y0 + 0.030, y1, [(0.0, 0.074), (0.020, 0.080), (0.020, 0.112), (0.006, 0.128), (0.0, 0.132)], "oak_dark")
    n = 3
    cw = (w - 0.044) / n
    for i in range(n):
        x0 = -hw + 0.022 + i * cw + 0.034
        x1 = x0 + cw - 0.068
        for z0, z1, drawer in ((0.150, 0.690, False), (0.720, 0.925, True)):
            p.slab((x0, y0 + 0.014, z0), (x1, y0 + 0.034, z1), "oak" if drawer else "oak_up", 0.005)
            if drawer:
                bail(p, (x0 + x1) / 2, y0 + 0.014, (z0 + z1) / 2 + 0.012, 0.100)
                continue
            frame(p, x0, x1, z0, z1, y0 + 0.014, 0.046, "oak_up", "oak", 0.012)
            # A carved flower in a raised lozenge.
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            v = [(cx, y0 + 0.004, cz), (cx - 0.085, y0 + 0.015, cz), (cx, y0 + 0.015, cz - 0.150), (cx + 0.085, y0 + 0.015, cz), (cx, y0 + 0.015, cz + 0.150), (cx, y0 + 0.026, cz)]
            p.add(v, [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)], "oak_dark_up")
            for k in range(8):
                a = TAU * k / 8
                ball(p, (0, 0, 0), (0.011, 0.007, 0.021), "oak", T(cx + math.cos(a) * 0.024, y0 + 0.006, cz + math.sin(a) * 0.024) @ R(-math.degrees(a) + 90, "Y"), 7, 4)
            ball(p, (cx, y0 + 0.003, cz), (0.012, 0.008, 0.012), "oak_dark", None, 8, 5)
            knob(p, x1 - 0.022 if i != 2 else x0 + 0.022, y0 + 0.003, cz + 0.030, 0.011)
    for i in range(n + 1):
        x = -hw + 0.022 + i * cw + (0.012 if i == 0 else -0.012 if i == n else 0.0)
        turned(p, x, y0 + 0.026, 0.134, 0.935, 0.021, "oak_dark_up")
    moulded(p, -hw + 0.022, hw - 0.022, y0 + 0.030, y1, [(0.0, 0.928), (0.014, 0.938), (0.022, 0.962), (0.022, 0.994), (0.016, 1.0)], "oak")
    return finish(p, (w, d, h))


def _doors(p, w, d, h, wide):
    """A wardrobe: hollow. The player's eyes are 1.5 m up, 14 cm behind the crack between its doors."""
    hw, y0, y1 = w / 2, -d / 2, d / 2
    t = 0.030
    # Sides, back, floor, top: each a skin inside and a face outside.
    for s in (-1, 1):
        p.slab((s * (hw - 0.012), y0 + 0.020, 0.070), (s * (hw - 0.012 - t * 0.6), y1, h - 0.060), "oak_dark_up", 0.002)
        frame_x = s * (hw - 0.012)
        for a, b in ((y0 + 0.020, y0 + 0.075), (y1 - 0.055, y1)):
            p.slab((frame_x, a, 0.072), (s * (hw - 0.002), b, h - 0.062), "oak_dark_up", 0.003)
        for a, b in ((0.072, 0.160), (0.960, 1.030), (h - 0.150, h - 0.062)):
            p.slab((frame_x, y0 + 0.072, a), (s * (hw - 0.003), y1 - 0.052, b), "oak_dark", 0.003)
    p.slab((-hw + 0.014, y1 - 0.014, 0.070), (hw - 0.014, y1 - 0.002, h - 0.060), "inside")
    p.slab((-hw + 0.014, y0 + 0.020, 0.060), (hw - 0.014, y1 - 0.004, 0.085), "inside")
    p.slab((-hw + 0.014, y0 + 0.020, h - 0.085), (hw - 0.014, y1 - 0.004, h - 0.060), "inside")
    # Plinth and cornice.
    moulded(p, -hw + 0.012, hw - 0.012, y0 + 0.022, y1, [(0.004, 0.0), (0.0115, 0.004), (0.0115, 0.070), (0.004, 0.084), (0.0, 0.088)], "oak_dark")
    moulded(p, -hw + 0.012, hw - 0.012, y0 + 0.022, y1, [(0.0, h - 0.105), (0.004, h - 0.096), (0.007, h - 0.060), (0.0115, h - 0.030), (0.0115, h - 0.008), (0.006, h)], "oak_dark")
    # The doors; the crack between them is the hide's (client/ward/hides_view.gd CRACK).
    crack = 0.112 if wide else 0.128   # (the narrow one is fitted to boxes down to 0.60 m: never under 0.10 m there)
    z0, z1 = 0.094, h - 0.110
    edge = 0.330 if wide else hw - 0.014
    for s in (-1, 1):
        a, b = sorted((s * crack / 2, s * edge))
        p.slab((a, y0 + 0.012, z0), (b, y0 + 0.024, z1), "oak_up", 0.0)
        st = 0.052
        for x0, x1, c, e, paint in ((a, a + st, z0, z1, "oak_up"), (b - st, b, z0, z1, "oak_up"), (a + st - 0.002, b - st + 0.002, z0, z0 + 0.100, "oak"),
                                    (a + st - 0.002, b - st + 0.002, z1 - 0.080, z1, "oak"), (a + st - 0.002, b - st + 0.002, 0.760, 0.840, "oak")):
            p.slab((x0, y0 + 0.002, c), (x1, y0 + 0.030, e), paint, 0.004)
        # Raised fields in the panels.
        for c, e in ((z0 + 0.120, 0.740), (0.860, z1 - 0.100)):
            p.slab((a + st + 0.016, y0 + 0.006, c), (b - st - 0.016, y0 + 0.014, e), "oak_up", 0.006)
        for z in (0.230, 1.660):
            p.lathe([(0.0065, -0.040), (0.0065, 0.040)], "brass", 8, T(s * (edge - 0.004), y0 + 0.004, z))
        if s > 0:
            p.slab((a + 0.012, y0 - 0.0005, 0.930), (a + 0.040, y0 + 0.006, 1.030), "brass", 0.002)
            p.tube([(a + 0.026, y0 + 0.002, 0.990), (a + 0.026, y0 + 0.0, 0.955)], 0.006, "brass", 7)
        else:
            p.slab((b - 0.040, y0 - 0.0005, 0.930), (b - 0.012, y0 + 0.006, 1.030), "brass", 0.002)
    if wide:
        # Fixed panels at each end, a spotted looking glass in one.
        for s in (-1, 1):
            a, b = sorted((s * (edge + 0.006), s * (hw - 0.014)))
            p.slab((a, y0 + 0.014, z0), (b, y0 + 0.026, z1), "oak_up", 0.0)
            for x0, x1, c, e, paint in ((a, a + 0.050, z0, z1, "oak_up"), (b - 0.050, b, z0, z1, "oak_up"), (a + 0.048, b - 0.048, z0, z0 + 0.100, "oak"), (a + 0.048, b - 0.048, z1 - 0.080, z1, "oak")):
                p.slab((x0, y0 + 0.003, c), (x1, y0 + 0.030, e), paint, 0.004)
            if s < 0:
                p.slab((a + 0.046, y0 + 0.009, z0 + 0.096), (b - 0.046, y0 + 0.016, z1 - 0.076), "mirror")
            else:
                p.slab((a + 0.064, y0 + 0.007, z0 + 0.116), (b - 0.064, y0 + 0.016, z1 - 0.096), "oak_up", 0.006)
    # Inside, over the eyes and off to the sides: the rail, a few hangers, what was not worth packing.
    p.tube([(-hw + 0.030, 0.040, h - 0.150), (hw - 0.030, 0.040, h - 0.150)], 0.012, "brass", 8)
    xs = (-0.560, -0.470, 0.500, 0.590) if wide else (-0.290, 0.300)
    for k, x in enumerate(xs):
        q = T(x, 0.040, h - 0.150) @ R((8, -5, 11, -9)[k], "Z")
        p.tube([(0, 0, -0.050), (0, 0, 0.012), (0, 0.014, 0.014)], 0.0035, "iron", 5, 0.01, 2, xf=q)
        dd = 0.13 if wide else 0.17
        p.tube([(0, -dd, -0.085), (0, 0, -0.050), (0, dd, -0.085)], 0.0085, "deal", 7, 0.03, 3, xf=q)
        if k in (0, 2) and wide:
            sect = []
            for z, a, b in ((-0.052, 0.012, 0.030), (-0.085, 0.026, dd), (-0.35, 0.034, dd + 0.010), (-0.80, 0.042, dd + 0.022), (-1.05, 0.046, dd + 0.024)):
                sect.append([(math.cos(TAU * i / 18) * a * (1 + 0.12 * math.sin(5 * TAU * i / 18)), math.sin(TAU * i / 18) * b, z + 0.010 * math.sin(3 * TAU * i / 18)) for i in range(18)])
            p.loft(sect[::-1], "coat" if k else "coat_b", True, True, q)
    return finish(p, (w, d, h))


def wardrobe():
    """A narrow double wardrobe."""
    return _doors(Piece("wardrobe"), 0.72, 0.60, 2.00, False)


def wardrobe_wide():
    """A wide one: two doors in the middle, a looking glass gone bad at one side."""
    return _doors(Piece("wardrobe_wide"), 1.42, 0.45, 2.00, True)


def shelf():
    """An open dresser of tins, jars, books and the odd cup: nobody took the food."""
    p = Piece("shelf")
    w, d, h = 1.05, 0.36, 1.45
    hw, y0, y1 = w / 2, -d / 2, d / 2
    for s in (-1, 1):
        p.slab((s * hw, y0 + 0.008, 0.0), (s * (hw - 0.028), y1, h - 0.026), "deal_up", 0.004)
    for i in range(7):
        x = -hw + 0.026 + (w - 0.052) * i / 7
        p.slab((x + 0.001, y1 - 0.014, 0.060), (x + (w - 0.052) / 7 - 0.001, y1 - 0.003 - 0.002 * (i % 2), h - 0.030), "deal_up")
    p.slab((-hw - 0.0, y0, h - 0.030), (hw, y1, h), "deal", 0.006)
    p.slab((-hw + 0.026, y0 + 0.012, 0.030), (hw - 0.026, y0 + 0.030, 0.062), "deal", 0.003)
    rnd = random.Random("shelf")

    def tin(x, y, z, r, ht, paint):
        q = T(x, y, z)
        p.lathe([(0.0, 0.0), (r, 0.0), (r * 1.03, 0.005), (r, 0.010), (r, ht - 0.010), (r * 1.03, ht - 0.005), (r, ht), (r * 0.92, ht - 0.003), (0.0, ht - 0.003)], "steel", 16, q)
        p.lathe([(r * 1.012, 0.014), (r * 1.012, ht - 0.014)], paint, 16, q, True, False)
        a = rnd.uniform(-0.5, 0.5)
        v = [(math.sin(t) * r * 1.03, -math.cos(t) * r * 1.03, zz) for zz in (ht * 0.32, ht * 0.70) for t in (a - 0.55, a - 0.18, a + 0.18, a + 0.55)]
        v += [(vx * 0.9, vy * 0.9, vz) for vx, vy, vz in v]
        p.add(v, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (8, 12, 13, 9), (9, 13, 14, 10), (10, 14, 15, 11), (0, 4, 12, 8), (3, 11, 15, 7), (4, 5, 13, 12), (5, 6, 14, 13), (6, 7, 15, 14), (0, 8, 9, 1), (1, 9, 10, 2), (2, 10, 11, 3)], "label", False, q)

    def jar(x, y, z, r, ht, paint):
        q = T(x, y, z)
        p.lathe([(0.0, 0.0), (r * 0.92, 0.0), (r, 0.008), (r, ht * 0.62)], paint, 14, q)
        p.lathe([(r * 1.004, ht * 0.60), (r, ht * 0.74), (r * 0.72, ht * 0.86), (r * 0.72, ht * 0.90)], "glass", 14, q)
        p.lathe([(0.0, ht * 0.88), (r * 0.80, ht * 0.88), (r * 0.80, ht), (0.0, ht)], "brass", 14, q)

    levels = (0.062, 0.415, 0.750, 1.070)
    for i, z in enumerate(levels):
        p.slab((-hw + 0.026, y0 + 0.010, z), (hw - 0.026, y1 - 0.010, z + 0.026), "deal", 0.003)
        if i:
            # A little gallery rail so nothing walks off: the houses sway.
            p.tube([(-hw + 0.028, y0 + 0.018, z + 0.058), (hw - 0.028, y0 + 0.018, z + 0.058)], 0.0055, "iron", 6)
    z = levels[0] + 0.026
    p.loft([[(-0.300 + a, 0.0 + b, z + zz) for a, b in rounded(ww, ww * 0.62, 0.05, 3)] for ww, zz in ((0.250, 0.0), (0.300, 0.030), (0.310, 0.170), (0.200, 0.215), (0.080, 0.250), (0.110, 0.285))], "linen_b", True)
    p.tube([(-0.342, 0.0, z + 0.250), (-0.30, -0.030, z + 0.250), (-0.258, 0.0, z + 0.250), (-0.30, 0.030, z + 0.250)], 0.006, "deal", 5, 0.0, closed=True)
    p.lathe([(0.0, 0.0), (0.090, 0.0), (0.098, 0.020), (0.105, 0.180), (0.112, 0.200), (0.104, 0.202), (0.096, 0.180), (0.090, 0.040), (0.0, 0.040)], "fireclay", 20, T(0.060, 0.0, z))
    p.slab((0.215, -0.120, z), (0.465, 0.120, z + 0.190), "deal", 0.004)
    p.slab((0.225, -0.110, z + 0.186), (0.455, 0.110, z + 0.192), "dark")
    z = levels[1] + 0.026
    for x, y, r, ht, pt in ((-0.430, 0.02, 0.046, 0.150, "tin_a"), (-0.330, 0.05, 0.046, 0.150, "tin_a"), (-0.225, 0.00, 0.052, 0.110, "tin_b"), (-0.225, 0.00, 0.0, 0.0, ""), (-0.095, 0.03, 0.040, 0.190, "tin_c"), (0.250, 0.03, 0.046, 0.150, "tin_a"), (0.420, 0.02, 0.058, 0.095, "tin_b")):
        if r:
            tin(x, y, z, r, ht, pt)
    tin(-0.225, 0.004, z + 0.110, 0.052, 0.110, "tin_c")
    q = T(0.105, -0.010, z + 0.046) @ R(78, "Z") @ R(90, "X") @ T(0, 0, -0.07)
    p.lathe([(0.0, 0.0), (0.044, 0.0), (0.046, 0.005), (0.044, 0.010), (0.044, 0.130), (0.046, 0.136), (0.040, 0.140), (0.036, 0.020), (0.0, 0.020)], "iron_red", 16, q)
    z = levels[2] + 0.026
    for x, r, ht, pt in ((-0.440, 0.042, 0.170, "jam"), (-0.340, 0.042, 0.170, "stain"), (-0.240, 0.042, 0.170, "jam"), (-0.090, 0.050, 0.210, "linen")):
        jar(x, rnd.uniform(-0.01, 0.05), z, r, ht, pt)
    for k in range(6):
        x = 0.110 + k * 0.040
        lean = 0 if k < 4 else 9
        ht = (0.200, 0.180, 0.215, 0.190, 0.205, 0.185)[k]
        qq = T(x + (0.012 if lean else 0), 0.020, z) @ R(-lean, "Y")
        p.slab((0.0, -0.075, 0.0), (0.034, 0.075, ht), ("book_a", "book_b", "tin_c", "book_a", "book_b", "book_a")[k], 0.003, 1, qq)
        p.slab((0.004, -0.070, ht - 0.003), (0.030, 0.0765, ht + 0.0005), "pages", 0.0, 1, qq)
    z = levels[3] + 0.026
    for k in range(4):
        # Plates on edge at the back, a jug and cups before them.
        p.lathe([(0.0, 0.0), (0.050, 0.0), (0.098, 0.014), (0.100, 0.018), (0.052, 0.008), (0.0, 0.007)], "china", 20, T(-0.400 + k * 0.130, 0.128, z + 0.102) @ R(76, "X"))
        p.ring((-0.400 + k * 0.130, 0.1115, z + 0.106), (0, -0.97, 0.24), 0.078, 0.0055, "china_blue", 22, 5, 0.5)
    p.lathe([(0.0, 0.0), (0.045, 0.0), (0.060, 0.030), (0.064, 0.070), (0.048, 0.120), (0.044, 0.145), (0.054, 0.170), (0.048, 0.168), (0.036, 0.130), (0.0, 0.050)], "china_blue", 18, T(0.200, 0.020, z))
    p.tube([(0.252, 0.020, z + 0.060), (0.292, 0.020, z + 0.075), (0.288, 0.020, z + 0.140), (0.246, 0.020, z + 0.150)], 0.0075, "china_blue", 7, 0.02, 4)
    for x in (0.350, 0.440):
        p.lathe([(0.0, 0.0), (0.022, 0.0), (0.026, 0.006), (0.040, 0.060), (0.037, 0.060), (0.022, 0.010), (0.0, 0.010)], "china", 14, T(x, -0.020, z))
        p.tube([(x + 0.036, -0.020, z + 0.020), (x + 0.058, -0.020, z + 0.026), (x + 0.056, -0.020, z + 0.048), (x + 0.036, -0.020, z + 0.052)], 0.004, "china", 6, 0.01, 3)
    return finish(p, (w, d, h))


# --- water -------------------------------------------------------------------------------------------------------------


def sink():
    """A fireclay sink on brick piers: a brass tap that dripped a brown line down it, a check curtain, a bucket."""
    p = Piece("sink")
    w, d, h = 0.80, 0.45, 0.85
    hw, y0, y1 = w / 2, -d / 2, d / 2
    rnd = random.Random("sink")
    top = 0.800
    for s in (-1, 1):
        x0 = s * (hw - 0.020)
        p.slab((x0 - s * 0.004, y0 + 0.050, 0.0), (s * (hw - 0.136), y1 - 0.004, top - 0.170), "mortar")
        for i in range(9):
            z = 0.002 + i * 0.0700
            cuts = (y0 + 0.044, y0 + 0.044 + (0.215 if i % 2 else 0.105), y1 - 0.130 if i % 2 else y0 + 0.365, y1)
            for a, b in zip(cuts, cuts[1:]):
                if b - a < 0.03:
                    continue
                o = rnd.uniform(-0.002, 0.003)
                p.slab((x0 + s * o, a + 0.004, z + 0.003), (s * (hw - 0.142), b - 0.004, z + 0.065), rnd.choice(("brick", "brick_b", "brick")), 0.004)
    # The basin: one skin, rolled over its rim and down inside.
    rows, paints = [], []
    for (ax, ay, r, z, pt) in ((hw * 2 - 0.020, d - 0.020, 0.020, top - 0.180, "fireclay"), (hw * 2 - 0.006, d - 0.006, 0.026, top - 0.166, "fireclay"), (hw * 2 - 0.006, d - 0.006, 0.026, top - 0.030, "fireclay"), (hw * 2, d, 0.028, top - 0.016, "fireclay"),
                               (hw * 2, d, 0.028, top - 0.006, "fireclay"), (hw * 2 - 0.014, d - 0.014, 0.026, top, "fireclay"), (hw * 2 - 0.070, d - 0.070, 0.022, top, "fireclay"), (hw * 2 - 0.084, d - 0.084, 0.022, top - 0.008, "fireclay_in"),
                               (hw * 2 - 0.100, d - 0.100, 0.030, top - 0.110, "fireclay_in"), (hw * 2 - 0.170, d - 0.170, 0.040, top - 0.138, "fireclay_in")):
        rows.append([(a, b, z) for a, b in rounded(ax, ay, r, 3)])
        paints.append(pt)
    skin(p, rows, paints + ["fireclay_in"], False)
    p.lathe([(0.0, 0.0), (0.030, 0.0), (0.030, 0.004), (0.022, 0.006), (0.0, 0.003)], "brass", 14, T(0.0, 0.040, top - 0.139))
    p.slab((-0.012, y1 - 0.0475, top - 0.120), (0.014, y1 - 0.044, top - 0.010), "stain")
    # Pipe, tap.
    p.tube([(0.0, y1 - 0.020, top - 0.010), (0.0, y1 - 0.020, h - 0.034), (0.0, y1 - 0.120, h - 0.034), (0.0, y1 - 0.135, h - 0.060)], 0.0125, "brass", 10, 0.022, 4)
    p.lathe([(0.017, -0.012), (0.019, 0.0), (0.012, 0.010), (0.010, 0.018)], "brass", 12, T(0.0, y1 - 0.062, h - 0.030))
    p.tube([(-0.032, y1 - 0.062, h - 0.008), (0.032, y1 - 0.062, h - 0.008)], 0.0075, "brass", 8)
    for s in (-1, 1):
        ball(p, (s * 0.034, y1 - 0.062, h - 0.0095), 0.0095, "brass", None, 8, 5)
    # The curtain under it, drawn half aside, and what is behind.
    p.tube([(-hw + 0.130, y0 + 0.058, top - 0.205), (hw - 0.130, y0 + 0.058, top - 0.205)], 0.0055, "iron", 6)
    cloth(p, -hw + 0.140, 0.060, 0.060, top - 0.198, y0 + 0.060, "linen_b", 5.0, 0.014, "curtain", 30, 6)
    p.lathe([(0.0, 0.0), (0.082, 0.0), (0.086, 0.006), (0.108, 0.200), (0.114, 0.206), (0.106, 0.208), (0.082, 0.020), (0.0, 0.020)], "zinc_w", 20, T(0.140, -0.020, 0.0))
    p.tube([(0.034, -0.020, 0.196), (0.050, -0.070, 0.150), (0.140, -0.122, 0.128), (0.230, -0.070, 0.150), (0.246, -0.020, 0.196)], 0.0045, "iron", 6, 0.04, 4)
    return finish(p, (w, d, h))


kit.PAINTS["zinc_w"] = ("#7e8583", 0.12, 0.40, "#6e4a33", 0.55)


def toilet():
    """A wooden-seated pan with its iron cistern close above; the chain has a china pull."""
    p = Piece("toilet")
    w, d, h = 0.45, 0.47, 0.80
    y0, y1 = -d / 2, d / 2

    def egg(rx, front, back, z, n=30):
        out = []
        for k in range(n):
            a = TAU * k / n
            y = math.sin(a)
            out.append((math.cos(a) * rx, 0.010 + (y * back if y > 0 else y * front), z))
        return out
    rows = [egg(0.112, 0.125, 0.125, 0.0), egg(0.118, 0.130, 0.130, 0.010), egg(0.112, 0.122, 0.125, 0.030), egg(0.086, 0.090, 0.110, 0.085), egg(0.088, 0.095, 0.115, 0.140), egg(0.128, 0.150, 0.135, 0.235),
            egg(0.166, 0.200, 0.150, 0.325), egg(0.180, 0.218, 0.156, 0.350), egg(0.180, 0.218, 0.156, 0.366), egg(0.172, 0.208, 0.150, 0.372), egg(0.136, 0.168, 0.112, 0.370), egg(0.122, 0.150, 0.100, 0.330), egg(0.070, 0.085, 0.060, 0.200), egg(0.040, 0.045, 0.035, 0.170)]
    skin(p, rows, ["china"] * 10 + ["china", "china", "stain", "dark", "dark"])
    for k in range(4):
        a = PI / 4 + k * PI / 2
        p.lathe([(0.010, 0.010), (0.009, 0.016), (0.0, 0.018)], "brass", 8, T(math.cos(a) * 0.104, 0.010 + math.sin(a) * 0.114, 0.0))
    # The seat, hinged at the back, worn pale at the front.
    seat = [egg(0.188, 0.226, 0.160, 0.374), egg(0.194, 0.232, 0.166, 0.384), egg(0.188, 0.226, 0.160, 0.396), egg(0.130, 0.160, 0.104, 0.396), egg(0.124, 0.154, 0.098, 0.386), egg(0.130, 0.160, 0.104, 0.374)]
    n = 30
    verts = [v for r in seat for v in r]
    faces = [(i * n + k, i * n + (k + 1) % n, ((i + 1) % 6) * n + (k + 1) % n, ((i + 1) % 6) * n + k) for i in range(6) for k in range(n)]
    p.add(verts, faces, "oak", True)
    for s in (-1, 1):
        p.tube([(s * 0.060, 0.168, 0.372), (s * 0.060, 0.168, 0.402), (s * 0.060, 0.140, 0.402)], 0.0085, "brass", 7, 0.01, 2)
    # The flush pipe and the cistern on two brackets.
    p.tube([(0.0, 0.150, 0.300), (0.0, 0.182, 0.345), (0.0, 0.182, 0.500)], 0.019, "steel", 12, 0.03, 4)
    c = 0.150
    skin(p, [[(a, c + b, z) for a, b in rounded(ww, dd, rr, 3)] for ww, dd, rr, z in ((0.330, 0.130, 0.020, 0.490), (0.360, 0.150, 0.024, 0.506), (0.392, 0.166, 0.024, 0.730), (0.408, 0.170, 0.024, 0.740), (0.408, 0.170, 0.024, 0.762), (0.396, 0.160, 0.022, 0.772))], ["iron"] * 6 + ["iron"], False)
    p.slab((-0.196, c - 0.080, 0.770), (0.196, c + 0.080, 0.785), "oak_dark", 0.004)
    for x in (-0.120, 0.120):
        p.slab((x - 0.045, c - 0.0885, 0.560), (x + 0.045, c - 0.078, 0.680), "iron", 0.004)
    for s in (-1, 1):
        p.slab((s * 0.140 - 0.010, c - 0.050, 0.462), (s * 0.140 + 0.010, y1, 0.492), "iron", 0.003)
    # The lever and its chain.
    p.tube([(0.198, c, 0.790), (0.222, c, 0.792), (0.2225, c - 0.090, 0.780)], 0.0055, "iron", 6, 0.01, 2)
    z = 0.768
    for k in range(9):
        p.ring((0.2175, c - 0.090, z), (1, 0, 0) if k % 2 else (0, 1, 0), 0.0105, 0.0024, "brass", 8, 4)
        z -= 0.0175
    p.lathe([(0.004, 0.0), (0.012, -0.010), (0.014, -0.040), (0.008, -0.052), (0.0, -0.054)][::-1], "china", 12, T(0.2105, c - 0.090, z + 0.004))
    # A roll on a wire, the last of the sheets.
    p.slab((-w / 2, 0.100, 0.0), (-w / 2 + 0.001, 0.102, 0.001), "dark")
    p.slab((w / 2 - 0.001, 0.100, 0.0), (w / 2, 0.102, 0.001), "dark")
    p.slab((-0.001, y0, 0.0), (0.001, y0 + 0.002, 0.001), "dark")
    p.slab((-0.001, 0.0, h - 0.002), (0.001, 0.002, h), "dark")
    return finish(p, (w, d, h))


# --- work ----------------------------------------------------------------------------------------------------------------


def hooks():
    """A row of hooks by the door: two coats, a scarf and a cap still on it, boots and an umbrella under."""
    p = Piece("hooks")
    w, d, h = 1.25, 0.30, 1.80
    hw, y0, y1 = w / 2, -d / 2, d / 2
    p.slab((-hw, y1 - 0.024, h - 0.130), (hw, y1, h), "oak_dark", 0.008, 2)
    p.slab((-hw + 0.010, y1 - 0.060, h - 0.016), (hw - 0.010, y1, h), "oak_dark", 0.006)
    spots = (-0.480, -0.240, 0.0, 0.240, 0.480)
    for x in spots:
        p.lathe([(0.020, 0.0), (0.018, 0.004), (0.0, 0.006)], "brass", 12, T(x, y1 - 0.024, h - 0.075) @ R(90, "X"))
        p.tube([(x, y1 - 0.026, h - 0.066), (x, y1 - 0.085, h - 0.070), (x, y1 - 0.100, h - 0.030)], 0.0065, "brass", 7, 0.02, 4)
        ball(p, (x, y1 - 0.100, h - 0.026), 0.011, "brass", None, 8, 5)
        p.tube([(x, y1 - 0.026, h - 0.085), (x, y1 - 0.060, h - 0.112), (x, y1 - 0.066, h - 0.086)], 0.0055, "brass", 6, 0.012, 3)

    def coat(x, long, paint, seed, lean):
        """A coat hung by its loop: shoulders fallen in, an arm down each side, its skirt in folds."""
        n = 30
        rnd = random.Random(seed)
        ph = rnd.uniform(0, TAU)
        rows = []
        zt = h - 0.085
        for t, rx, ry, cy in ((0.0, 0.034, 0.022, 0.0), (0.030, 0.060, 0.034, 0.0), (0.085, 0.128, 0.044, 0.004), (0.150, 0.150, 0.052, 0.006), (0.340, 0.144, 0.058, 0.004), (0.480, 0.150, 0.060, 0.002), (0.720, 0.168, 0.064, 0.0), (1.0, 0.186, 0.066, 0.0)):
            ring = []
            for k in range(n):
                a = TAU * k / n
                fold = 1 + (0.03 + 0.12 * t) * math.sin(7 * a + ph) + 0.05 * t * math.sin(13 * a + 2 * ph)
                yy = max(-0.105, min(0.055, cy + math.sin(a) * ry * fold))
                ring.append((x + lean * t + math.cos(a) * rx * fold, y1 - 0.082 + yy, zt - long * t + 0.012 * t * math.sin(3 * a + ph)))
            rows.append(ring)
        p.loft(rows[::-1], paint, True)
        for s in (-1, 1):
            q = [(x + s * 0.118, y1 - 0.080, zt - 0.080), (x + s * 0.158 + lean * 0.2, y1 - 0.090, zt - 0.260), (x + s * 0.160 + lean * 0.4, y1 - 0.105, zt - 0.450), (x + s * 0.152 + lean * 0.5, y1 - 0.116, zt - 0.600)]
            p.tube(q, [0.040, 0.044, 0.038, 0.040], paint, 11, 0.10, 4)
        # The open front: a lapel each side, three buttons.
        for s in (-1, 1):
            v = [(x + s * 0.010, zt - 0.045), (x + s * 0.062, zt - 0.075), (x + s * 0.072, zt - 0.150), (x + s * 0.008, zt - 0.330)]
            m = len(v)
            pts = [(a, y1 - 0.143 + o + 0.055 * max(0.0, 1 - (zt - b) / 0.11), b) for o in (0.0, 0.016) for a, b in v]
            p.add(pts, [tuple(range(m)), tuple(reversed(range(m, 2 * m)))] + [(k, k + m, (k + 1) % m + m, (k + 1) % m) for k in range(m)], paint)
        for k in range(3):
            p.lathe([(0.011, 0.0), (0.010, 0.004), (0.0, 0.005)], "brass", 8, T(x + 0.022 + lean * 0.4, y1 - 0.150, zt - 0.370 - 0.085 * k) @ R(90, "X"))
    coat(-0.470, 0.98, "coat", "a", 0.0)
    coat(0.225, 0.80, "coat_b", "b", 0.012)
    # The scarf, a long end and a short one; the cap.
    for s, long in ((-1, 0.62), (1, 0.44)):
        cloth(p, -0.030 + s * 0.026 - 0.036, -0.030 + s * 0.026 + 0.036, h - 0.085 - long, h - 0.060, y1 - 0.094 - 0.012 * s, "wool", 1.0, 0.008, "s%d" % s, 6, 8)
    ball(p, (0.480, y1 - 0.085, h - 0.105), (0.098, 0.052, 0.078), "coat_c", None, 16, 9)
    grid(p, 10, 4, lambda u, v, side: (0.480 + (u - 0.5) * 0.150, y1 - 0.120 - 0.040 * v * math.sin(PI * u), h - 0.130 - 0.060 * v * math.sin(PI * u) + (0.007 if side else 0.0)), "coat_c", True)
    # Boots, one fallen over; the umbrella.
    def boot(q):
        rows = [(0.0, -0.010, 0.044, 0.120), (0.022, -0.010, 0.046, 0.122), (0.055, -0.004, 0.042, 0.110), (0.090, 0.030, 0.038, 0.066), (0.150, 0.048, 0.038, 0.048), (0.250, 0.048, 0.046, 0.054), (0.262, 0.048, 0.048, 0.056)]
        sect = [[(math.cos(TAU * k / 16) * rx, cy + math.sin(TAU * k / 16) * ry, z) for k in range(16)] for z, cy, rx, ry in rows]
        inner = [[(math.cos(TAU * k / 16) * rx, 0.048 + math.sin(TAU * k / 16) * ry, z) for k in range(16)] for z, rx, ry in ((0.262, 0.040, 0.047), (0.150, 0.028, 0.036))]
        skin(p, sect + inner, ["boot"] * 8 + ["dark", "dark"], True, q)
        p.slab((-0.046, -0.128, -0.0), (0.046, 0.100, 0.016), "dark", 0.012, 2, q)
    boot(T(-0.100, 0.000, 0.0) @ R(-8, "Z"))
    boot(T(0.030, 0.016, 0.046) @ R(8, "Z") @ R(90, "Y"))
    top = Vector((0.560, y1 - 0.030, 0.860))
    foot = Vector((0.500, y1 - 0.120, 0.004))
    u = (top - foot).normalized()
    p.tube([foot, foot + u * 0.060], 0.0045, "steel", 6)
    p.tube([foot + u * 0.055, foot + u * 0.20, foot + u * 0.52, foot + u * 0.60], [0.010, 0.030, 0.034, 0.010], "coat", 9)
    p.tube([foot + u * 0.58, top - u * 0.02, top + Vector((0.0, 0.0, 0.028)), top + Vector((0.030, -0.030, 0.036)), top + Vector((0.040, -0.040, 0.0))], 0.009, "oak", 7, 0.02, 4)
    return finish(p, (w, d, h))


def desk():
    """The counting room's desk: a green baize top gone bald, a pedestal of drawers, a ledger left open."""
    p = Piece("desk")
    w, d, h = 0.98, 0.72, 0.75
    hw, y0, y1 = w / 2, -d / 2, d / 2
    top = 0.712
    p.slab((-hw, y0, top - 0.034), (hw, y1, top), "oak_dark", 0.010, 2)
    p.slab((-hw + 0.070, y0 + 0.060, top - 0.004), (hw - 0.070, y1 - 0.060, top + 0.003), "baize")
    p.slab((-hw + 0.030, y0 + 0.030, 0.0), (-hw + 0.050, y1 - 0.030, 0.050), "oak_dark")
    p.slab((-hw + 0.022, y0 + 0.026, 0.050), (-0.090, y1 - 0.022, top - 0.030), "oak_up", 0.004)
    p.slab((-hw + 0.034, y0 + 0.040, 0.0), (-0.102, y1 - 0.034, 0.052), "oak_dark", 0.003)
    for i, (z0, z1) in enumerate(((0.070, 0.275), (0.290, 0.475), (0.490, 0.665))):
        out = 0.022 if i == 1 else 0.0
        p.slab((-hw + 0.042, y0 + 0.012 - out, z0), (-0.110, y0 + 0.034, z1), "oak", 0.006, 2)
        knob(p, -hw + 0.042 + 0.169, y0 + 0.014 - out, (z0 + z1) / 2, 0.013)
        p.lathe([(0.007, 0.0), (0.006, 0.002), (0.0, 0.0025)], "dark", 8, T(-hw + 0.211, y0 + 0.0115 - out, z1 - 0.030) @ R(90, "X"))
    # The apron over the knees and its shallow drawer; two turned legs.
    p.slab((-0.092, y0 + 0.040, top - 0.110), (hw - 0.030, y0 + 0.060, top - 0.030), "oak", 0.003)
    p.slab((-0.070, y0 + 0.028, top - 0.098), (hw - 0.080, y0 + 0.044, top - 0.042), "oak_dark", 0.004)
    knob(p, (hw - 0.150) / 2, y0 + 0.029, top - 0.070, 0.010)
    for y in (y0 + 0.052, y1 - 0.052):
        turned(p, hw - 0.052, y, 0.0, top - 0.032, 0.029, "oak_dark_up")
    p.slab((hw - 0.062, y0 + 0.060, top - 0.110), (hw - 0.040, y1 - 0.060, top - 0.030), "oak", 0.003)
    p.slab((-0.092, y1 - 0.060, 0.300), (hw - 0.040, y1 - 0.040, top - 0.030), "oak_up", 0.003)

    # The ledger, a pen, an inkwell, a spike of bills.
    def page(s):
        def at(u, v, side):
            x = s * u * 0.150
            z = 0.012 * math.sin(min(1.0, u * 1.6) * PI) ** 0.8 * (1 - 0.35 * u) + 0.006
            return (x if s > 0 else x, (v - 0.5) * 0.225, (z if side == 0 else 0.001))
        return at
    q = T(0.120, -0.040, top + 0.004) @ R(11, "Z")
    p.slab((-0.158, -0.120, 0.0), (0.158, 0.120, 0.005), "book_a", 0.002, 1, q)
    for s in (-1, 1):
        grid(p, 8, 1, page(s), "pages", True, q @ T(0, 0, 0.004))
    for k in range(5):
        p.slab((-0.135, 0.075 - k * 0.032, 0.0165), (-0.040, 0.079 - k * 0.032, 0.0180), "ink_w", 0.0, 1, q)
    p.lathe([(0.0, 0.0), (0.028, 0.0), (0.030, 0.006), (0.026, 0.026), (0.013, 0.030), (0.013, 0.034), (0.0, 0.034)], "tin_b", 14, T(-0.150, 0.160, top + 0.002))
    p.tube([(0.300, -0.090, top + 0.009), (0.360, 0.080, top + 0.009)], [0.0055, 0.0035], "oak_dark", 6)
    p.lathe([(0.0, 0.0), (0.034, 0.0), (0.032, 0.006), (0.003, 0.008), (0.0015, 0.036), (0.0, 0.037)], "iron", 12, T(-0.330, 0.200, top + 0.001))
    for k in range(4):
        p.slab((-0.045, -0.030, 0.0), (0.045, 0.030, 0.0018), "pages", 0.0, 1, T(-0.330, 0.200, top + 0.010 + k * 0.004) @ R(k * 23 - 20, "Z"))
    return finish(p, (w, d, h))


kit.PAINTS["ink_w"] = ("#4c4740", 0.05, 0.0, "#4c4740", 0.0)


def lockers():
    """Four staff lockers in dented green steel. One has lost its door and
    been shelved for the spare linen; there is a cap on the top."""
    p = Piece("lockers")
    w, d, h = 1.75, 0.47, 1.80
    # (The box is as deep as the door that stands open.)
    hw, y0, y1 = w / 2, -d / 2 + 0.044, d / 2
    n = 4
    cw = w / n
    gone = 2
    p.slab((-hw + 0.010, y0 + 0.040, 0.0), (hw - 0.010, y1, 0.080), "locker_dark", 0.003)
    p.slab((-hw, y1 - 0.012, 0.076), (hw, y1, h - 0.020), "locker_dark")
    p.slab((-hw, y0 + 0.022, 0.076), (hw, y1 - 0.004, 0.096), "locker", 0.003)
    p.slab((-hw, y0 + 0.014, h - 0.030), (hw, y1, h), "locker", 0.006)
    for i in range(n + 1):
        x = -hw + i * cw
        a, b = max(-hw, x - 0.008), min(hw, x + 0.008)
        p.slab((a, y0 + 0.022, 0.090), (b, y1 - 0.004, h - 0.026), "locker", 0.002)
    for i in range(n):
        x0, x1 = -hw + i * cw + 0.012, -hw + (i + 1) * cw - 0.012
        cx = (x0 + x1) / 2
        if i == gone:
            # Shelved from floor to top and full of linen: nobody could think of standing in it.
            for k, z in enumerate((0.420, 0.760, 1.100, 1.440)):
                p.slab((x0, y0 + 0.030, z), (x1, y1 - 0.010, z + 0.016), "locker", 0.002)
            for k, z in enumerate((0.096, 0.436, 0.776, 1.116)):
                for m in range(4 if k != 2 else 3):
                    q = T(cx, (y0 + y1) / 2, z + m * 0.062) @ R((3, -2, 1, -4)[(k + m) % 4], "Z")
                    p.slab((-0.155 + 0.008 * ((k + m) % 3), -0.150, 0.002), (0.160 - 0.006 * ((k * m) % 3), 0.150, 0.062), "linen_b" if (k + m) % 3 == 0 else "linen", 0.020, 2, q)
            ball(p, (cx, y0 + 0.200, 1.520), (0.105, 0.120, 0.066), "coat_b", None, 16, 9)
            for z in (0.300, 1.500):
                p.lathe([(0.008, -0.040), (0.008, 0.040)], "steel", 7, T(x0 + 0.002, y0 + 0.020, z))
            continue
        turn = 7.0 if i == 0 else 0.0
        q = T(x0, y0 + 0.022, 0) @ R(-turn, "Z") @ T(-x0, -(y0 + 0.022), 0)
        if turn:
            p.slab((x0, y0 + 0.0235, 0.100), (x1, y0 + 0.027, h - 0.034), "dark")
        dent = (0.30, 0.55) if i == 3 else (0.70, 0.24)

        def leaf(u, v, side, x0=x0, x1=x1, dent=dent):
            z = 0.100 + (h - 0.136) * v
            y = y0 + 0.010
            y += 0.014 * math.exp(-((u - dent[0]) / 0.16) ** 2 - ((v - dent[1]) / 0.07) ** 2)
            return (x0 + (x1 - x0) * u, y if side == 0 else y0 + 0.0215, z)
        grid(p, 10, 22, leaf, "locker", True, q)
        for z in (1.480, 1.535, 1.590, 0.220, 0.275, 0.330):
            # Louvres: a hood pressed out over a dark slot.
            p.slab((cx - 0.100, y0 + 0.0085, z), (cx + 0.100, y0 + 0.0115, z + 0.014), "dark", 0.0, 1, q)
            v = [(cx - 0.104, y0 + 0.010, z + 0.034), (cx + 0.104, y0 + 0.010, z + 0.034), (cx + 0.100, y0 - 0.0, z + 0.010), (cx - 0.100, y0 - 0.0, z + 0.010), (cx - 0.104, y0 + 0.012, z + 0.030), (cx + 0.104, y0 + 0.012, z + 0.030), (cx + 0.100, y0 + 0.003, z + 0.008), (cx - 0.100, y0 + 0.003, z + 0.008)]
            p.add(v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7)], "locker", False, q)
        p.slab((x1 - 0.062, y0 + 0.002, 0.860), (x1 - 0.026, y0 + 0.012, 0.980), "steel", 0.004, 1, q)
        p.tube([(x1 - 0.044, y0 + 0.004, 0.955), (x1 - 0.044, y0 + 0.0015, 0.885)], 0.0085, "steel", 8, xf=q)
        p.slab((cx - 0.040, y0 + 0.004, 1.350), (cx + 0.040, y0 + 0.0115, 1.392), "brass", 0.002, 1, q)
        p.slab((cx - 0.033, y0 + 0.0025, 1.356), (cx + 0.033, y0 + 0.006, 1.386), "label", 0.0, 1, q)
        for z in (0.300, 1.500):
            p.lathe([(0.008, -0.040), (0.008, 0.040)], "steel", 7, T(x0 + 0.002, y0 + 0.014, z))
    return finish(p, (w, d, h))


def bench():
    """The workshop bench: a thick beech top with a vice, a tray of nails, shavings nobody swept."""
    p = Piece("workbench")
    w, d, h = 1.92, 0.70, 0.90
    hw, y0, y1 = w / 2, -d / 2, d / 2
    top = 0.815
    for i in range(4):
        a = y0 + 0.020 + (d - 0.040) * i / 4
        p.slab((-hw + 0.006 * (i % 2), a + 0.0015, top - 0.070), (hw - 0.008 * ((i + 1) % 2), a + (d - 0.040) / 4 - 0.0015, top - 0.003 * (i == 2)), "deal", 0.008)
    for x in (-hw + 0.130, hw - 0.130):
        for y in (y0 + 0.085, y1 - 0.075):
            p.slab((x - 0.045, y - 0.040, 0.0), (x + 0.045, y + 0.040, top - 0.068), "oak_up", 0.006)
        p.slab((x - 0.030, y0 + 0.120, 0.120), (x + 0.030, y1 - 0.110, 0.200), "oak", 0.005)
        p.slab((x - 0.028, y0 + 0.120, top - 0.170), (x + 0.028, y1 - 0.110, top - 0.070), "oak", 0.005)
    p.slab((-hw + 0.140, y0 + 0.060, top - 0.200), (hw - 0.140, y0 + 0.095, top - 0.068), "oak", 0.005)
    for i in range(3):
        a = y0 + 0.130 + i * 0.150
        p.slab((-hw + 0.100, a, 0.200), (hw - 0.100, a + 0.142, 0.224), "deal", 0.004)
    # On the shelf: a crate, two paint tins.
    p.slab((-0.700, -0.180, 0.224), (-0.250, 0.180, 0.460), "deal", 0.005)
    p.slab((-0.680, -0.160, 0.452), (-0.270, 0.160, 0.462), "dark")
    for z in (0.300, 0.380):
        p.slab((-0.702, -0.1835, z - 0.004), (-0.248, -0.178, z + 0.004), "dark")
    for x, pt in ((0.120, "tin_a"), (0.330, "tin_b")):
        p.lathe([(0.0, 0.0), (0.085, 0.0), (0.088, 0.006), (0.085, 0.012), (0.085, 0.170), (0.090, 0.176), (0.086, 0.184), (0.078, 0.180), (0.0, 0.178)], pt, 20, T(x, 0.0, 0.224))
        p.tube([(x - 0.086, 0, 0.375), (x - 0.070, -0.070, 0.330), (x + 0.070, -0.070, 0.330), (x + 0.086, 0, 0.375)], 0.003, "steel", 5, 0.03, 3)
    # The vice at the right-hand front.
    vx = hw - 0.330
    p.slab((vx - 0.110, y0 - 0.0, top - 0.150), (vx + 0.110, y0 + 0.024, top - 0.002), "iron", 0.008)
    p.slab((vx - 0.090, y0 + 0.024, top - 0.120), (vx + 0.090, y0 + 0.062, top - 0.060), "iron", 0.004)
    p.tube([(vx, y0 + 0.004, top - 0.095), (vx, y0 + 0.012, top - 0.095)], 0.024, "steel", 12)
    p.tube([(vx - 0.120, y0 + 0.010, top - 0.165), (vx + 0.080, y0 + 0.010, top - 0.040)], 0.0075, "steel", 7)
    # On top: a box plane, a hammer, a nail tray, curls of wood.
    q = T(-0.250, -0.060, top) @ R(16, "Z")
    p.slab((-0.170, -0.034, 0.0), (0.170, 0.034, 0.056), "oak", 0.006, 1, q)
    p.tube([(-0.110, 0, 0.050), (-0.130, 0, 0.084), (-0.090, 0, 0.082), (-0.075, 0, 0.050)], 0.0125, "oak_dark", 8, 0.02, 3, xf=q)
    p.slab((-0.004, -0.026, 0.030), (0.004, 0.026, 0.084), "steel", 0.0, 1, q @ T(0.030, 0, 0) @ R(-38, "Y"))
    q = T(0.200, 0.060, top + 0.014) @ R(-37, "Z")
    p.tube([(-0.160, 0, 0), (0.120, 0, 0)], [0.013, 0.010], "deal", 8, xf=q)
    p.slab((0.108, -0.050, -0.013), (0.138, 0.036, 0.015), "iron", 0.005, 1, q)
    p.add([(0.110, 0.034, 0.012), (0.136, 0.034, 0.012), (0.136, 0.034, -0.010), (0.110, 0.034, -0.010), (0.116, 0.085, 0.002), (0.130, 0.085, 0.002), (0.130, 0.085, -0.004), (0.116, 0.085, -0.004)], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], "iron", False, q)
    p.slab((-0.800, 0.080, top), (-0.520, 0.260, top + 0.012), "iron_red", 0.002)
    for a, b in (((-0.800, 0.080), (-0.790, 0.260)), ((-0.530, 0.080), (-0.520, 0.260)), ((-0.665, 0.080), (-0.655, 0.260)), ((-0.800, 0.080), (-0.520, 0.090)), ((-0.800, 0.250), (-0.520, 0.260))):
        p.slab((a[0], a[1], top), (b[0], b[1], top + 0.045), "iron_red", 0.002)
    rnd = random.Random("nails")
    for k in range(26):
        x, y = rnd.uniform(-0.770, -0.550), rnd.uniform(0.110, 0.230)
        a = rnd.uniform(0, TAU)
        p.tube([(x, y, top + 0.016 + 0.008 * rnd.random()), (x + math.cos(a) * 0.030, y + math.sin(a) * 0.030 * 0.6, top + 0.018)], 0.0025, "steel", 4)
    for k in range(7):
        x, y, r = rnd.uniform(-0.45, 0.10), rnd.uniform(-0.28, -0.12), rnd.uniform(0.012, 0.020)
        qq = T(x, y, top + r) @ R(rnd.uniform(0, 180), "Z")
        grid(p, 11, 1, lambda u, v, side, r=r: (math.cos(u * 5.0) * (r - (0.0015 if side else 0)), (v - 0.5) * 0.026, math.sin(u * 5.0) * (r - (0.0015 if side else 0))), "lace", True, qq)
    p.slab((-0.001, 0.0, h - 0.002), (0.001, 0.002, h), "dark")
    p.slab((-hw + 0.300, y1 - 0.030, top - 0.004), (hw - 0.300, y1 - 0.004, h), "deal", 0.005)
    return finish(p, (w, d, h))


def tool_wall():
    """The board over the bench end: a saw, spanners, a brace, each with its painted shadow; one shadow with nothing on it."""
    p = Piece("tool_wall")
    w, d, h = 1.40, 0.42, 2.00
    hw, y0, y1 = w / 2, -d / 2, d / 2
    f = y1 - 0.036
    for i in range(8):
        z = 0.860 + i * 0.1415
        p.slab((-hw, y1 - 0.026 - 0.002 * (i % 2), z + 0.001), (hw, y1 - 0.004, z + 0.1400), "deal", 0.004)
    for x in (-hw + 0.080, 0.0, hw - 0.080):
        p.slab((x - 0.030, y1 - 0.010, 0.840), (x + 0.030, y1, h), "oak_up", 0.003)

    def shadow(pts):
        m = len(pts)
        v = [(x, y, z) for y in (f + 0.003, f + 0.012) for x, z in pts]
        p.add(v, [tuple(range(m)), tuple(reversed(range(m, 2 * m)))] + [(k, k + m, (k + 1) % m + m, (k + 1) % m) for k in range(m)], "dark")

    def plate(pts, y, t, paint, q=None):
        m = len(pts)
        v = [(x, yy, z) for yy in (y - t, y) for x, z in pts]
        p.add(v, [tuple(range(m)), tuple(reversed(range(m, 2 * m)))] + [(k, k + m, (k + 1) % m + m, (k + 1) % m) for k in range(m)], paint, False, q)

    def nail(x, z):
        p.tube([(x, y1 - 0.030, z), (x, f - 0.040, z + 0.004)], 0.0045, "iron", 6)
    # The saw.
    blade = [(-0.560, 1.560), (-0.560, 1.700), (0.020, 1.612), (0.020, 1.560)]
    shadow([(x - 0.012 if x < 0 else x + 0.012, z + (0.014 if z > 1.58 else -0.014)) for x, z in blade])
    plate(blade, f - 0.020, 0.006, "steel")
    for k in range(18):
        x = -0.550 + k * 0.031
        plate([(x, 1.561), (x + 0.015, 1.546), (x + 0.030, 1.561)], f - 0.021, 0.004, "steel")
    p.tube([(-0.560, f - 0.023, 1.575), (-0.640, f - 0.023, 1.555), (-0.662, f - 0.023, 1.640), (-0.625, f - 0.023, 1.705), (-0.560, f - 0.023, 1.690)], 0.017, "oak", 9, 0.03, 4)
    nail(-0.600, 1.660)
    # Spanners, small to large.
    for k in range(4):
        x, L = 0.150 + k * 0.095, 0.170 + k * 0.045
        z1 = 1.760
        r = 0.018 + 0.004 * k
        body = [(x - r * 0.42, z1 - L), (x + r * 0.42, z1 - L), (x + r * 0.42, z1 - r), (x - r * 0.42, z1 - r)]
        plate(body, f - 0.018, 0.010, "steel")
        for s, zc in ((1, z1), (-1, z1 - L)):
            jaw = [(x + math.cos(a) * r, zc + s * math.sin(a) * r) for a in [math.radians(t) for t in (-250, -215, -180, -140, -110, -70, -40, 0, 35, 70)]]
            jaw = [(x + r * 0.45, zc + s * r * 0.95), (x + r * 0.45, zc + s * r * 0.15), (x - r * 0.45, zc + s * r * 0.15), (x - r * 0.45, zc + s * r * 0.95), (x - r, zc + s * r * 0.35), (x - r * 0.85, zc - s * r * 0.55), (x, zc - s * r), (x + r * 0.85, zc - s * r * 0.55), (x + r, zc + s * r * 0.35)]
            # As two halves so each stays convex.
            for side in (-1, 1):
                pts = [(x, zc - s * r), (x + side * r * 0.85, zc - s * r * 0.55), (x + side * r, zc + s * r * 0.35), (x + side * r * 0.45, zc + s * r * 0.95), (x + side * r * 0.45, zc + s * r * 0.15), (x, zc + s * r * 0.15)]
                a, b = pts[:3] + [pts[4], pts[5]], [pts[2], pts[3], pts[4]]
                plate(a, f - 0.017, 0.012, "steel")
                plate(b, f - 0.017, 0.012, "steel")
        nail(x, z1 - r * 0.2)
    # The brace.
    p.tube([(-0.480, f - 0.035, 1.420), (-0.400, f - 0.035, 1.420), (-0.400, f - 0.035, 1.330), (-0.270, f - 0.035, 1.330), (-0.270, f - 0.035, 1.420), (-0.170, f - 0.035, 1.420)], 0.0095, "steel", 8, 0.02, 3)
    ball(p, (-0.495, f - 0.035, 1.420), (0.018, 0.034, 0.034), "oak_dark", None, 12, 6)
    p.tube([(-0.380, f - 0.035, 1.330), (-0.290, f - 0.035, 1.330)], 0.019, "oak_dark", 9)
    p.tube([(-0.170, f - 0.035, 1.420), (-0.110, f - 0.035, 1.420), (-0.020, f - 0.035, 1.420)], [0.016, 0.016, 0.005], "steel", 9)
    nail(-0.440, 1.408)
    # Pliers; and the shadow of a hatchet that is not there.
    for s in (-1, 1):
        p.tube([(0.150 + s * 0.012, f - 0.018, 1.405), (0.150 + s * 0.045, f - 0.018, 1.330), (0.150 + s * 0.030, f - 0.018, 1.235)], 0.0085, "iron_red", 7, 0.05, 4)
        plate([(0.150, 1.400), (0.150 + s * 0.022, 1.402), (0.150 + s * 0.016, 1.440), (0.150, 1.462)], f - 0.012, 0.012, "steel")
    p.lathe([(0.013, 0.0), (0.011, 0.005), (0.0, 0.006)], "steel", 9, T(0.150, f - 0.026, 1.404) @ R(90, "X"))
    nail(0.150, 1.370)
    shadow([(0.390, 0.960), (0.422, 0.960), (0.422, 1.350), (0.390, 1.350)])
    shadow([(0.310, 1.250), (0.392, 1.285), (0.392, 1.350), (0.310, 1.390)])
    nail(0.406, 1.390)
    # A coil of rope and an oil lamp on their pegs, an apron.
    for k in range(4):
        p.ring((0.590, f - 0.022 - 0.004 * k, 1.150 + 0.006 * k), (0.04 * k, 1, 0.05), 0.092 - 0.004 * k, 0.0095, "linen_b", 26, 6)
    nail(0.590, 1.246)
    cloth(p, -0.640, -0.330, 0.560, 1.180, f - 0.028, "linen_b", 2.6, 0.014, "apron", 16, 7, 0.02, None, lambda v: 0.42 + 0.58 * smooth(0.08, 0.34, v))
    nail(-0.485, 1.175)
    # Under the board: a tool box and a drum with planks standing in it.
    p.slab((-0.560, y0 + 0.030, 0.0), (0.000, y1 - 0.060, 0.230), "green_flat", 0.006)
    p.slab((-0.568, y0 + 0.022, 0.228), (0.008, y1 - 0.052, 0.272), "green_flat", 0.008, 2)
    p.tube([(-0.400, y0 + 0.140, 0.270), (-0.400, y0 + 0.140, 0.330), (-0.160, y0 + 0.140, 0.330), (-0.160, y0 + 0.140, 0.270)], 0.010, "iron", 8, 0.03, 4)
    for x in (-0.450, -0.110):
        p.slab((x - 0.018, y0 + 0.014, 0.175), (x + 0.018, y0 + 0.026, 0.262), "steel", 0.003)
    p.lathe([(0.0, 0.0), (0.150, 0.0), (0.156, 0.008), (0.150, 0.016), (0.150, 0.150), (0.156, 0.158), (0.150, 0.166), (0.150, 0.300), (0.156, 0.310), (0.148, 0.316), (0.140, 0.306), (0.138, 0.080), (0.0, 0.080)], "iron_red", 24, T(0.420, 0.020, 0.0))
    for k, (x, y, lx, ly, ht) in enumerate(((0.360, 0.040, 0.020, 0.080, 0.900), (0.430, 0.060, -0.010, 0.075, 0.760), (0.490, 0.010, 0.030, 0.110, 0.830), (0.400, -0.030, -0.030, 0.150, 0.620))):
        a = Vector((x, y, 0.090))
        b = Vector((x + lx, min(y + ly, 0.150), ht))
        u = (b - a).normalized()
        q = T(*a) @ Vector((0, 0, 1)).rotation_difference(u).to_matrix().to_4x4() @ R(k * 31, "Z")
        p.slab((-0.034, -0.009, 0.0), (0.034, 0.009, (b - a).length), "deal_up" if k % 2 else "oak_up", 0.003, 1, q)
    p.slab((hw - 0.002, y0, 0.0), (hw, y0 + 0.002, 0.002), "dark")
    return finish(p, (w, d, h))


def coal_bin():
    """The scullery's coal bunker: planks and iron straps, the front board down, coal spilling to the lip."""
    p = Piece("coal_bin")
    w, d, h = 0.85, 0.62, 0.80
    hw, y0, y1 = w / 2, -d / 2, d / 2
    for i in range(5):
        z0 = 0.020 + i * 0.156
        for s in (-1, 1):
            # The sides, cut down in a slope to the low front.
            front_h = 0.470
            zz = z0 + 0.150
            cut = y0 + 0.030 if zz <= front_h else y0 + 0.030 + (zz - front_h) / (h - front_h) * 0.330
            cut0 = y0 + 0.030 if z0 <= front_h else y0 + 0.030 + (z0 - front_h) / (h - front_h) * 0.330
            x = s * (hw - 0.004)
            v = [(x, cut0, z0), (x, y1, z0), (x, y1, zz), (x, cut, zz)]
            v += [(s * (hw - 0.028), yy, z) for _, yy, z in v]
            p.add(v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "oak_dark" if i % 2 else "oak")
        p.slab((-hw + 0.026, y1 - 0.026, z0), (hw - 0.026, y1 - 0.002, z0 + 0.150), "oak_dark", 0.003)
        if i < 3:
            tilt = R(-7 if i == 2 else 0, "X")
            p.slab((-hw + 0.024, -0.012, 0.0), (hw - 0.024, 0.012, 0.150), "oak" if i % 2 else "oak_dark", 0.004, 1, T(0, y0 + 0.026, z0) @ tilt)
    for s in (-1, 1):
        for y in (y0 + 0.018, y1 - 0.045):
            p.slab((s * hw, y, 0.0), (s * (hw - 0.012), y + 0.040, 0.480 if y < 0 else h), "iron", 0.003)
        p.slab((s * (hw - 0.110), y0 - 0.0, 0.0), (s * (hw - 0.150), y0 + 0.016, 0.480), "iron", 0.003)
        for z in (0.080, 0.240, 0.400):
            p.lathe([(0.010, 0.0), (0.007, 0.005), (0.0, 0.006)], "iron", 7, T(s * (hw - 0.130), y0 + 0.001, z) @ R(90, "X"))
    # The coal: a heap, and lumps on it.
    rnd = random.Random("coal")

    def heap(x, y):
        return 0.300 + 0.330 * smooth(y0 + 0.02, y1 - 0.05, y) + 0.030 * math.sin(9 * x + 1) * math.cos(8 * y) - 0.10 * abs(x) ** 2
    grid(p, 12, 9, lambda u, v, side: (-hw + 0.030 + (w - 0.060) * u, y0 + 0.042 + (d - 0.072) * v, heap((u - 0.5) * w, y0 + d * v) if side == 0 else 0.050), "coal", False)
    for k in range(64):
        x, y = rnd.uniform(-hw + 0.070, hw - 0.070), rnd.uniform(y0 + 0.075, y1 - 0.070)
        s = rnd.uniform(0.030, 0.068)
        p.box((0, 0, 0), (s * 1.25, s, s * 0.85), "coal", s * 0.26, 1, T(x, y, heap(x, y) + s * 0.18) @ R(rnd.uniform(0, 180), "Z") @ R(rnd.uniform(-35, 35), "X") @ R(rnd.uniform(-35, 35), "Y"))
    # A shovel stuck in it.
    a, b = Vector((0.180, -0.060, 0.430)), Vector((0.270, 0.150, 0.780))
    p.tube([a, b], 0.0135, "deal", 8)
    u = (a - b).normalized()
    q = T(*a) @ Vector((0, 0, -1)).rotation_difference(u).to_matrix().to_4x4()
    grid(p, 6, 5, lambda uu, v, side: ((uu - 0.5) * 0.170, 0.026 * (2 * uu - 1) ** 2 * -1 + (0.004 if side else 0.0), -0.190 * v + 0.020), "steel", True, q)
    return finish(p, (w, d, h))


def drying_rack():
    """The laundry's drying rack: two sheets and a nightshirt that dried stiff years ago."""
    p = Piece("drying_rack")
    w, d, h = 1.80, 0.30, 1.80
    hw, y0, y1 = w / 2, -d / 2, d / 2
    for s in (-1, 1):
        x = s * (hw - 0.026)
        for e in (-1, 1):
            p.tube([(x, e * (d / 2 - 0.018), 0.018), (x, e * (d / 2 - 0.048), h - 0.010)], 0.017, "deal_up", 8)
            p.slab((x - 0.026, e * (d / 2) - 0.036 * (e > 0), 0.0), (x + 0.026, e * (d / 2) + 0.036 * (e < 0), 0.030), "deal", 0.006)
        for z in (0.150, 0.880, h - 0.060):
            p.slab((x - 0.012, y0 + 0.030, z - 0.022), (x + 0.012, y1 - 0.030, z + 0.022), "deal", 0.004)
    for y, z in ((-0.098, h - 0.036), (0.098, h - 0.036), (-0.110, 0.900), (0.110, 0.900), (0.0, 0.160)):
        p.tube([(-hw + 0.026, y, z), (hw - 0.026, y, z)], 0.0125, "deal", 8)

    def hung(x0, x1, y, z, front, back, paint, seed, nx=22):
        """A cloth folded over a rail: down one side and up the other, in one sheet."""
        rnd = random.Random(seed)
        a, b, c = rnd.uniform(0, TAU), rnd.uniform(0, TAU), rnd.uniform(0, TAU)
        total = front + back

        def at(u, v, side):
            s = v * total - front  # negative: the front fall; positive: behind
            r = 0.0165 if side == 0 else 0.0115
            f = smooth(0.02, 0.5, abs(s))
            wave = 0.013 * f * (math.sin(TAU * 2.6 * u + a) + 0.6 * math.sin(TAU * 5.3 * u + b))
            if abs(s) < 0.03:
                t = s / 0.03 * PI / 2
                return (x0 + (x1 - x0) * u, y + math.sin(t) * r, z + math.cos(t) * r)
            sgn = 1 if s > 0 else -1
            edge = 0.014 * math.sin(TAU * 1.4 * u + c) * smooth(0.6, 1.0, abs(s) / (back if s > 0 else front))
            return (x0 + (x1 - x0) * u, max(-0.142, min(0.142, y + sgn * r + wave)), z - (abs(s) - 0.03) + edge)
        grid(p, nx, 22, at, paint)
    hung(-0.820, -0.150, -0.098, h - 0.036, 1.020, 0.500, "linen", "s1")
    hung(0.020, 0.420, 0.098, h - 0.036, 0.560, 0.840, "linen_b", "s2", 16)
    hung(-0.620, -0.240, 0.110, 0.900, 0.320, 0.440, "linen_b", "s3", 14)
    # The nightshirt, pegged by its shoulders.
    y, z = -0.098, h - 0.050
    sect = []
    for t, rx in ((0.0, 0.150), (0.06, 0.158), (0.24, 0.128), (0.50, 0.150), (0.80, 0.186)):
        sect.append([(0.640 + math.cos(TAU * k / 24) * rx * (1 + 0.05 * math.sin(6 * TAU * k / 24) * t * 2), y + math.sin(TAU * k / 24) * (0.012 + 0.028 * t) * (1 + 0.3 * math.sin(5 * TAU * k / 24)), z - t * 1.05 + 0.010 * math.sin(3 * TAU * k / 24)) for k in range(24)])
    p.loft(sect[::-1], "linen", True)
    for s in (-1, 1):
        p.tube([(0.640 + s * 0.130, y, z - 0.020), (0.640 + s * 0.205, y - 0.006, z - 0.200), (0.640 + s * 0.190, y - 0.012, z - 0.430)], [0.034, 0.032, 0.040], "linen", 10, 0.08, 4)
        p.slab((0.640 + s * 0.110 - 0.006, y - 0.018, z - 0.030), (0.640 + s * 0.110 + 0.006, y + 0.018, z + 0.036), "deal_up", 0.002)
    return finish(p, (w, d, h))


def under_stair():
    """The cupboard boxed in under a stair: matchboard all round, a low door nailed shut with two boards."""
    p = Piece("under_stair")
    w, d, h = 1.95, 1.06, 1.00
    hw, y0, y1 = w / 2, -d / 2, d / 2
    p.slab((-hw + 0.020, y0 + 0.020, 0.0), (hw - 0.020, y1 - 0.020, h - 0.020), "inside")
    rnd = random.Random("under")
    for turn, half, off in ((0, hw, -y0), (180, hw, y1), (90, -y0, hw), (270, -y0, hw)):
        q = R(turn, "Z")
        n = 16 if half == hw else 9
        bw = 2 * half / n
        for i in range(n):
            x = -half + i * bw
            o = rnd.uniform(0.0, 0.003)
            if turn == 0 and 5 <= i <= 9:
                continue
            p.slab((x + 0.002, -off + 0.004 + o, 0.090), (x + bw - 0.002, -off + 0.024, h - 0.040), "green", 0.005, 1, q)
        p.slab((-half, -off - 0.0, 0.0), (half, -off + 0.022, 0.095), "oak_dark", 0.004, 1, q)
        p.slab((-half, -off - 0.0, h - 0.048), (half, -off + 0.022, h), "oak_dark", 0.004, 1, q)
    p.slab((-hw + 0.004, y0 + 0.004, h - 0.020), (hw - 0.004, y1 - 0.004, h - 0.001), "oak_dark")
    # The door.
    bw = w / 16
    x0, x1 = -hw + 5 * bw, -hw + 10 * bw
    p.slab((x0, y0 + 0.010, 0.095), (x1, y0 + 0.022, h - 0.048), "dark")
    for i in range(5):
        x = x0 + 0.010 + (x1 - x0 - 0.020) * i / 5
        p.slab((x + 0.0015, y0 + 0.003, 0.108), (x + (x1 - x0 - 0.020) / 5 - 0.0015, y0 + 0.018, h - 0.060), "green", 0.004)
    for z in (0.220, 0.780):
        p.slab((x0 + 0.004, y0 - 0.0, z - 0.016), (x0 + 0.300, y0 + 0.008, z + 0.016), "iron", 0.003)
        p.lathe([(0.010, -0.026), (0.010, 0.026)], "iron", 8, T(x0 + 0.004, y0 + 0.004, z))
    # Nailed up: two boards across it.
    for z, tilt in ((0.640, 5), (0.380, -7)):
        q = T((x0 + x1) / 2, y0 + 0.002, z) @ R(tilt, "Y")
        p.slab((-0.390, -0.018, -0.046), (0.390, 0.002, 0.046), "deal", 0.005, 1, q)
        for x in (-0.345, 0.0, 0.345):
            p.lathe([(0.011, 0.0), (0.009, 0.005), (0.0, 0.006)], "iron", 7, q @ T(x, -0.017, 0.008 * (1 if x else -1)) @ R(90, "X"))
    return finish(p, (w, d, h))


# --- on the walls ------------------------------------------------------------------------------------------------------
# Twelve pictures, each a frame with its scene laid up in thin flat layers behind the slip, like cut card: the street the
# houses stood in, a house already roped, the rigging gang, and the ordinary things people hang up. No words on any.

kit.PAINTS.update({k: (c, 0.10, 0.0, c, 0.10) for k, c in {
    "a_day": "#9db3b0", "a_low": "#d2c69f", "a_cloud": "#d9d2ba", "a_hill": "#7c8b69", "a_grass": "#6c7a44", "a_road": "#b39d78", "a_kerb": "#8d8068",
    "a_brick": "#9c5742", "a_brick_b": "#7f4738", "a_cream": "#cbbd95", "a_green": "#5d7560", "a_roof": "#4c4d55", "a_roof_b": "#5e4a42", "a_glass": "#33424a",
    "a_lit": "#e3b95c", "a_door": "#7d2f2a", "a_door_b": "#2f4a56", "a_dark": "#29231f", "a_tree": "#43552f", "a_tree_b": "#586b3a", "a_rope": "#8f7547",
    "a_sea": "#4b6d6e", "a_sea_b": "#38565c", "a_foam": "#c8cfbf", "a_sail": "#ddd2b0", "a_hull": "#4a2f22", "a_night": "#46618c", "a_night_b": "#6d86a0", "a_moon": "#e4dcb8",
    "a_red": "#a03a2d", "a_gold": "#c79a3c", "a_pear": "#9a9a45", "a_plum": "#4d2f48", "a_cloth": "#cfc5a8", "a_wall": "#5b4a38", "a_jug": "#5f7f8c",
    "a_paper": "#cfc4a2", "a_wax": "#35302e", "a_wax_r": "#a8483a", "a_wax_b": "#41658a", "a_wax_g": "#5f8348",
    "s_pale": "#b9a581", "s_light": "#a08a66", "s_mid": "#79644a", "s_deep": "#4f3f2e", "s_dark": "#2f251c", "s_face": "#c0a985", "s_scratch": "#e3d9bf"}.items()})
kit.PAINTS.update({
    "gilt": ("#94743a", 0.14, 0.60, "#4a3524", 0.55), "ebony": ("#2c2520", 0.10, 0.55, "#5d4a38", 0.45), "mount": ("#c9bd9e", 0.08, 0.0, "#c9bd9e", 0.35),
    "delft": ("#48668a", 0.10, 0.20, "#cfc8b4", 0.20), "chinaware": ("#c6bfa9", 0.06, 0.10, "#8a7a62", 0.35), "crock": ("#8a6a45", 0.10, 0.25, "#5d4630", 0.40)})


class Art:
    """A picture w wide and h high (its frame's outside) in the wall's plane; its scene is drawn in the frame's opening,
    in metres from the middle of its foot, each layer a little nearer than the last."""

    def __init__(self, name, w, h, wood, rail=0.034, mount=None, mount_w=0.0):
        self.p, self.w, self.h = Piece(name), w, h
        self.back, self.step, self.n = 0.0150, 0.0011, 0
        p, o = self.p, rail
        p.slab((-w / 2 + 0.006, 0.0150, 0.006), (w / 2 - 0.006, 0.0175, h - 0.006), "inside", 0.0)
        # The frame: four mitred lengths of moulding, joined at the corners.
        prof = [(0.0, 0.0175), (0.0, -0.0080), (0.006, -0.0150), (0.014, -0.0165), (0.020, -0.0110), (o - 0.005, -0.0075), (o, -0.0020), (o, 0.0175)]
        rings = [[(-w / 2 + e, y, e), (w / 2 - e, y, e), (w / 2 - e, y, h - e), (-w / 2 + e, y, h - e)] for e, y in prof]
        verts = [v for r in rings for v in r]
        k = len(rings)
        p.add(verts, [(i * 4 + j, i * 4 + (j + 1) % 4, ((i + 1) % k) * 4 + (j + 1) % 4, ((i + 1) % k) * 4 + j) for i in range(k) for j in range(4)], wood, False)
        self.x, self.z0, self.z1 = w / 2 - o + 0.002, o - 0.002, h - o + 0.002
        self.mount, self.mount_w = mount, mount_w

    def flat(self, poly, paint, up=1):
        """One layer: a flat shape (x, z), either way round, trimmed to the opening."""
        out = [(x, z) for x, z in poly]
        for axis, lim, s in ((0, -self.x, 1), (0, self.x, -1), (1, self.z0, 1), (1, self.z1, -1)):
            got = []
            for i, a in enumerate(out):
                b = out[(i + 1) % len(out)]
                da, db = (a[axis] - lim) * s, (b[axis] - lim) * s
                if da >= 0:
                    got.append(a)
                if da * db < 0:
                    t = da / (da - db)
                    got.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
            out = got
        if len(out) < 3:
            return
        if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(out, out[1:] + out[:1])) < 0:
            out.reverse()
        y = self.back - self.step * (self.n + up)
        n = len(out)
        self.p.add([(x, y, z) for x, z in out] + [(x, self.back + 0.001, z) for x, z in out],
                   [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)], paint, False)

    def layer(self, k=1):
        self.n += k
        return self

    def rect(self, x0, z0, x1, z1, paint, up=1):
        self.flat([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], paint, up)

    def disc(self, x, z, rx, rz, paint, up=1, n=14, a0=0.0, a1=TAU):
        self.flat([(x + rx * math.cos(a0 + (a1 - a0) * i / (n if a1 - a0 >= TAU - 0.01 else n - 1)), z + rz * math.sin(a0 + (a1 - a0) * i / (n if a1 - a0 >= TAU - 0.01 else n - 1))) for i in range(n)], paint, up)

    def line(self, pts, wide, paint, up=1):
        for a, b in zip(pts, pts[1:]):
            d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1.0
            nx, nz = -(b[1] - a[1]) / d * wide / 2, (b[0] - a[0]) / d * wide / 2
            self.flat([(a[0] + nx, a[1] + nz), (b[0] + nx, b[1] + nz), (b[0] - nx, b[1] - nz), (a[0] - nx, a[1] - nz)], paint, up)

    def all(self, paint):
        self.rect(-self.x, self.z0, self.x, self.z1, paint)
        return self.layer()

    def done(self):
        return finish(self.p, (self.w, 0.035, self.h))


def _house(a, x, z, w, h, wall, roof, door, lit=()):
    """A little house front standing on z: two windows up, one down beside its door, a roof with a chimney."""
    a.rect(x + w * 0.70, z + h, x + w * 0.86, z + h * 1.42, "a_brick_b")
    a.flat([(x - w * 0.05, z + h), (x + w * 1.05, z + h), (x + w * 0.90, z + h * 1.28), (x + w * 0.10, z + h * 1.28)], roof, 2)
    a.rect(x, z, x + w, z + h, wall, 2)
    for i, (u, v) in enumerate(((0.14, 0.58), (0.58, 0.58), (0.58, 0.12))):
        a.rect(x + w * u - w * 0.025, z + h * v - h * 0.02, x + w * (u + 0.28) + w * 0.025, z + h * (v + 0.28) + h * 0.02, "a_cream" if wall != "a_cream" else "a_dark", 3)
        a.rect(x + w * u, z + h * v, x + w * (u + 0.28), z + h * (v + 0.28), "a_lit" if i in lit else "a_glass", 4)
    a.rect(x + w * 0.14, z, x + w * 0.40, z + h * 0.44, door, 3)


def picture_street():
    """The houses of the Ward when they stood on the ground: a row of them down a street, in daylight."""
    a = Art("picture_street", 0.56, 0.36, "gilt")
    a.all("a_day")
    a.rect(-0.3, 0.0, 0.3, 0.175, "a_low")
    a.disc(0.150, 0.285, 0.022, 0.022, "a_moon")
    for i, (x, z, r) in enumerate(((-0.150, 0.275, 0.050), (-0.105, 0.285, 0.040), (0.040, 0.250, 0.045), (0.085, 0.244, 0.034))):
        a.disc(x, z, r, r * 0.36, "a_cloud", 1 + 0.4 * (i % 2))
    a.layer()
    a.flat([(-0.3, 0.0), (0.3, 0.0), (0.3, 0.150), (0.180, 0.170), (0.050, 0.145), (-0.110, 0.180), (-0.3, 0.150)], "a_hill")
    a.layer()
    x = -0.252
    for w, h, wall, roof, door, lit in ((0.088, 0.108, "a_brick", "a_roof", "a_door_b", ()), (0.080, 0.128, "a_cream", "a_roof_b", "a_door", (1,)), (0.104, 0.100, "a_green", "a_roof", "a_dark", ()),
                                        (0.082, 0.136, "a_brick_b", "a_roof", "a_door_b", (0,)), (0.098, 0.108, "a_cream", "a_roof_b", "a_door", ())):
        _house(a, x, 0.095, w, h, wall, roof, door, lit)
        x += w + 0.011
    a.layer(4)
    a.rect(-0.3, 0.0, 0.3, 0.096, "a_kerb")
    a.flat([(-0.3, 0.0), (0.3, 0.0), (0.3, 0.078), (-0.3, 0.084)], "a_road", 2)
    a.line([(0.075, 0.070), (0.075, 0.185)], 0.005, "a_dark", 3)
    a.rect(0.066, 0.182, 0.084, 0.204, "a_dark", 3)
    a.rect(0.070, 0.185, 0.080, 0.200, "a_lit", 4)
    # Somebody and a child, and a dog a little ahead.
    for x, h, c in ((-0.090, 0.050, "a_door"), (-0.068, 0.034, "a_door_b")):
        a.flat([(x - h * 0.17, 0.052), (x + h * 0.17, 0.052), (x + h * 0.09, 0.052 + h * 0.80), (x - h * 0.09, 0.052 + h * 0.80)], c, 3)
        a.disc(x, 0.052 + h * 0.90, h * 0.10, h * 0.12, "a_dark", 3, 8)
    a.flat([(-0.040, 0.052), (-0.036, 0.052), (-0.034, 0.060), (-0.022, 0.060), (-0.020, 0.052), (-0.016, 0.052), (-0.016, 0.068), (-0.010, 0.074), (-0.016, 0.078), (-0.022, 0.070), (-0.040, 0.070)], "a_dark", 3)
    return a.done()


def picture_roped():
    """One tall house, still on its patch of grass, with a rope as thick as a man already made fast round it."""
    a = Art("picture_roped", 0.36, 0.44, "ebony")
    a.all("a_low")
    a.rect(-0.2, 0.230, 0.2, 0.44, "a_day")
    for i, (x, z, r) in enumerate(((-0.090, 0.340, 0.050), (-0.050, 0.350, 0.036), (0.110, 0.300, 0.044))):
        a.disc(x, z, r, r * 0.34, "a_cloud", 1.6 + 0.4 * (i % 2))
    a.layer(2)
    a.flat([(-0.2, 0.0), (0.2, 0.0), (0.2, 0.110), (0.040, 0.124), (-0.2, 0.104)], "a_grass")
    for x, r in ((-0.128, 0.040), (0.136, 0.034)):
        a.rect(x - 0.005, 0.110, x + 0.005, 0.170, "a_hull", 2)
        a.disc(x, 0.190, r, r * 1.15, "a_tree", 2)
        a.disc(x - r * 0.25, 0.200, r * 0.55, r * 0.6, "a_tree_b", 3)
    a.layer(3)
    a.line([(0.0, 0.300), (0.0, 0.45)], 0.017, "a_rope", 1)
    _house(a, -0.072, 0.104, 0.144, 0.170, "a_brick", "a_roof", "a_door", (2,))
    for x0, x1 in ((-0.030, -0.030), (0.030, 0.030)):
        a.line([(0.0, 0.352), (x0, 0.318)], 0.010, "a_rope", 5)
        a.line([(x0, 0.320), (x1, 0.104)], 0.0085, "a_rope", 5)
    a.line([(-0.074, 0.196), (0.074, 0.196)], 0.0085, "a_rope", 6)
    a.disc(0.0, 0.354, 0.014, 0.012, "a_rope", 6)
    a.flat([(0.010, 0.0), (0.090, 0.0), (0.0, 0.104), (-0.038, 0.104)], "a_road", 1)
    # The people of the house, out on the path, looking up.
    for x, h, c in ((0.052, 0.062, "a_dark"), (0.074, 0.056, "a_door_b"), (0.090, 0.036, "a_door")):
        a.flat([(x - h * 0.17, 0.046), (x + h * 0.17, 0.046), (x + h * 0.09, 0.046 + h * 0.80), (x - h * 0.09, 0.046 + h * 0.80)], c, 7)
        a.disc(x - 0.001, 0.046 + h * 0.90, h * 0.10, h * 0.12, "a_hull", 7, 8)
    return a.done()


def _sitter(a, x, z, h, coat, face="s_face", hat=False, up=1, arm=0.40, wide=1.0, legs=True):
    """A man standing for a photograph, h high from his boots."""
    s = h * wide
    if legs:
        a.flat([(x - s * 0.085, z), (x - s * 0.015, z), (x - s * 0.005, z + h * 0.46), (x - s * 0.095, z + h * 0.46)], "s_dark", up)
        a.flat([(x + s * 0.015, z), (x + s * 0.085, z), (x + s * 0.095, z + h * 0.46), (x + s * 0.005, z + h * 0.46)], "s_dark", up)
    a.flat([(x - s * 0.105, z + h * 0.40), (x + s * 0.105, z + h * 0.40), (x + s * 0.135, z + h * 0.80), (x + s * 0.045, z + h * 0.85), (x - s * 0.045, z + h * 0.85), (x - s * 0.135, z + h * 0.80)], coat, up + 1)
    for d in (-1, 1):
        a.line([(x + d * s * 0.125, z + h * 0.79), (x + d * s * 0.155, z + h * (0.79 - arm * 0.5)), (x + d * s * 0.140, z + h * (0.79 - arm))], s * 0.052, coat, up + 2)
        a.disc(x + d * s * 0.140, z + h * (0.775 - arm), s * 0.026, s * 0.030, face, up + 2, 7)
    a.disc(x, z + h * 0.915, h * 0.050, h * 0.066, face, up + 2, 10)
    if hat:
        a.rect(x - h * 0.072, z + h * 0.945, x + h * 0.072, z + h * 0.960, "s_dark", up + 3)
        a.flat([(x - h * 0.048, z + h * 0.955), (x + h * 0.048, z + h * 0.955), (x + h * 0.040, z + h * 1.005), (x - h * 0.040, z + h * 1.005)], "s_dark", up + 3)
    else:
        a.disc(x, z + h * 0.945, h * 0.054, h * 0.040, "s_dark", up + 3, 9, 0.0, PI)


def picture_gang():
    """The rigging gang in front of their winch, brown with age. Somebody has blacked out one man's face."""
    a = Art("picture_gang", 0.50, 0.38, "ebony", mount="mount")
    a.all("mount")
    x, z0, z1 = 0.192, 0.062, 0.318
    a.rect(-x, z0, x, z1, "s_pale")
    a.rect(-x, z0, x, z0 + 0.045, "s_light", 2)
    a.layer(2)
    # The drum they work, side on, and its frame.
    a.disc(-0.055, 0.205, 0.086, 0.086, "s_mid", 1, 22)
    a.disc(-0.055, 0.205, 0.070, 0.070, "s_light", 2, 22)
    for r in (0.062, 0.050, 0.038):
        a.disc(-0.055, 0.205, r, r, "s_mid" if r != 0.050 else "s_light", 3 if r == 0.062 else 4 if r == 0.050 else 5, 20)
    a.flat([(-0.170, z0 + 0.03), (-0.150, z0 + 0.03), (-0.050, 0.212), (-0.062, 0.212)], "s_deep", 6)
    a.flat([(0.060, z0 + 0.03), (0.040, z0 + 0.03), (-0.062, 0.212), (-0.048, 0.212)], "s_deep", 6)
    a.line([(-0.055, 0.291), (0.192, 0.304)], 0.007, "s_deep", 3)
    a.layer(6)
    for x_, h, coat, hat in ((-0.154, 0.190, "s_mid", True), (-0.097, 0.180, "s_deep", False), (-0.040, 0.194, "s_mid", True), (0.018, 0.176, "s_deep", True), (0.076, 0.188, "s_mid", False), (0.138, 0.190, "s_deep", False)):
        _sitter(a, x_, z0 + 0.014, h, coat, hat=hat)
    a.layer(4)
    rnd = random.Random("ink")
    cx, cz = 0.138, z0 + 0.014 + 0.190 * 0.915
    for i in range(10):
        b = rnd.uniform(-0.35, 0.35) + (0.55 if i % 2 else -0.45)
        r = rnd.uniform(0.016, 0.026)
        ox, oz = rnd.uniform(-0.005, 0.005), rnd.uniform(-0.007, 0.007)
        a.line([(cx + ox - r * math.cos(b), cz + oz - r * math.sin(b)), (cx + ox + r * math.cos(b), cz + oz + r * math.sin(b))], 0.0050, "a_dark", 1 + i % 2)
    # A coil at his feet, and a corner of the print torn away.
    for r, c in ((0.024, "s_deep"), (0.015, "s_light"), (0.009, "s_deep")):
        a.disc(0.066, z0 + 0.018, r, r * 0.45, c, 1 if r == 0.024 else 2 if r == 0.015 else 3, 14)
    a.flat([(-x - 0.002, z1 + 0.002), (-x + 0.040, z1 + 0.002), (-x + 0.026, z1 - 0.012), (-x + 0.012, z1 - 0.018), (-x - 0.002, z1 - 0.036)], "mount", 1)
    return a.done()


def picture_couple():
    """Two people who lived here, in their good clothes, in an oval."""
    a = Art("picture_couple", 0.34, 0.44, "gilt")
    a.all("s_deep")
    a.disc(0.0, 0.225, 0.118, 0.160, "s_mid", 1, 30)
    a.disc(-0.010, 0.250, 0.085, 0.110, "s_light", 2, 24)
    a.layer(2)
    # Him, then her a little before him.
    a.flat([(-0.100, 0.100), (0.030, 0.085), (0.026, 0.190), (-0.012, 0.216), (-0.052, 0.216), (-0.088, 0.190)], "s_dark", 1)
    a.flat([(-0.046, 0.214), (-0.018, 0.214), (-0.032, 0.166)], "s_scratch", 2)
    a.line([(-0.032, 0.212), (-0.032, 0.172)], 0.008, "s_dark", 3)
    a.rect(-0.043, 0.206, -0.021, 0.232, "s_face", 3)
    a.disc(-0.032, 0.258, 0.026, 0.034, "s_face", 4, 14)
    a.disc(-0.032, 0.274, 0.029, 0.024, "s_dark", 5, 12, 0.0, PI)
    a.line([(-0.046, 0.245), (-0.032, 0.249), (-0.018, 0.245)], 0.006, "s_dark", 5)
    a.layer(5)
    a.flat([(-0.012, 0.086), (0.098, 0.106), (0.088, 0.160), (0.058, 0.188), (0.026, 0.188), (0.000, 0.160)], "s_pale", 1)
    a.disc(0.042, 0.222, 0.033, 0.040, "s_dark", 1, 14)
    a.rect(0.033, 0.180, 0.051, 0.206, "s_face", 2)
    a.disc(0.042, 0.222, 0.023, 0.030, "s_face", 3, 14)
    a.disc(0.042, 0.240, 0.025, 0.017, "s_dark", 4, 10, 0.0, PI)
    a.disc(0.042, 0.176, 0.006, 0.007, "s_dark", 3, 8)
    for x, z in ((-0.041, 0.262), (-0.023, 0.262), (0.034, 0.225), (0.050, 0.225)):
        a.disc(x, z, 0.0034, 0.0030, "s_dark", 5, 6)
    # The mount, cut to an oval: a ring of card in front of them.
    a.layer(5)
    n = 32
    y = a.back - a.step * (a.n + 1)
    ring = [(0.118 * math.cos(TAU * i / n), 0.225 + 0.160 * math.sin(TAU * i / n)) for i in range(n)]
    for i in range(n):
        q = []
        for (x, z) in (ring[i], ring[(i + 1) % n]):
            k = min(a.x / max(1e-6, abs(x)), (a.z1 - 0.225) / max(1e-6, abs(z - 0.225)) if z > 0.225 else (0.225 - a.z0) / max(1e-6, abs(z - 0.225)))
            q.append(((x, z), (x * k, 0.225 + (z - 0.225) * k)))
        a.flat([q[0][0], q[1][0], q[1][1], q[0][1]], "mount", 1)
    a.disc(-a.x, a.z0, 0.012, 0.012, "mount")
    for sx in (-1, 1):
        for z in (a.z0, a.z1):
            a.flat([(sx * a.x, z), (sx * a.x * 0.60, z), (sx * a.x * 0.80, 0.225 + (z - 0.225) * 0.80), (sx * a.x, 0.225 + (z - 0.225) * 0.60)], "mount", 1.4)
    p = a.p
    p.tube([(x * 1.01, y - 0.0012, 0.225 + (z - 0.225) * 1.01) for x, z in ring], 0.0024, "gilt", 5, closed=True)
    return a.done()


def picture_sea():
    a = Art("picture_sea", 0.56, 0.34, "oak_dark")
    a.all("a_low")
    a.rect(-0.3, 0.215, 0.3, 0.34, "a_day")
    for i, (x, z, r) in enumerate(((-0.160, 0.260, 0.070), (-0.100, 0.272, 0.050), (0.130, 0.245, 0.080), (0.200, 0.258, 0.046))):
        a.disc(x, z, r, r * 0.30, "a_cloud", 1.6 + 0.4 * (i % 2))
    a.layer(2)
    a.rect(-0.3, 0.0, 0.3, 0.132, "a_sea")
    a.layer()
    # The ship.
    a.flat([(-0.090, 0.128), (0.084, 0.128), (0.112, 0.156), (0.050, 0.150), (-0.070, 0.152), (-0.108, 0.162)], "a_hull")
    for x, top in ((-0.052, 0.285), (0.014, 0.300), (0.068, 0.268)):
        a.line([(x, 0.150), (x, top)], 0.004, "a_dark")
        for k in range(3):
            z0 = 0.160 + (top - 0.170) * k / 3
            z1 = 0.160 + (top - 0.170) * (k + 0.90) / 3
            w = 0.029 - 0.005 * k
            a.flat([(x - w, z0), (x - w * 0.2, z0 + 0.005), (x + w, z0), (x + w * 0.86, z1), (x - w * 0.80, z1)], "a_sail", 2)
    a.flat([(0.070, 0.262), (0.150, 0.166), (0.082, 0.170)], "a_sail", 1)
    a.layer(2)
    for i, (z, c) in enumerate(((0.128, "a_sea"), (0.104, "a_sea_b"), (0.078, "a_sea"), (0.052, "a_sea_b"))):
        pts = [(-0.3, 0.0)] + [(-0.3 + 0.6 * k / 24, z + (0.007 + 0.002 * i) * math.sin(k * 1.35 + i * 1.7)) for k in range(25)] + [(0.3, 0.0)]
        for k in range(1, 25):
            a.flat([(pts[k][0], 0.0), (pts[k + 1][0], 0.0), pts[k + 1], pts[k]], c, 1)
        for k in range(24):
            if math.sin(k * 1.35 + i * 1.7) > 0.72:
                a.line([(pts[k + 1][0] - 0.012, pts[k + 1][1] - 0.001), (pts[k + 1][0] + 0.012, pts[k + 1][1] - 0.003)], 0.0040, "a_foam", 1.6)
        a.layer()
    return a.done()


def picture_fruit():
    a = Art("picture_fruit", 0.40, 0.34, "gilt")
    a.all("a_wall")
    a.flat([(-0.2, 0.0), (0.2, 0.0), (0.2, 0.126), (-0.2, 0.118)], "a_cloth")
    a.flat([(-0.2, 0.118), (-0.060, 0.121), (-0.110, 0.034), (-0.2, 0.034)], "a_low", 2)
    a.layer(2)
    a.flat([(0.052, 0.104), (0.110, 0.104), (0.128, 0.150), (0.120, 0.200), (0.098, 0.226), (0.102, 0.254), (0.060, 0.254), (0.066, 0.226), (0.042, 0.200), (0.034, 0.150)], "a_jug")
    a.flat([(0.060, 0.120), (0.070, 0.120), (0.058, 0.196), (0.046, 0.186)], "a_foam", 2)
    a.line([(0.104, 0.240), (0.140, 0.226), (0.142, 0.180), (0.122, 0.160)], 0.009, "a_jug")
    a.layer(2)
    for x, z, r, c in ((-0.108, 0.180, 0.027, "a_red"), (-0.060, 0.186, 0.030, "a_gold"), (-0.012, 0.178, 0.026, "a_red"), (-0.084, 0.212, 0.024, "a_pear"), (-0.036, 0.214, 0.023, "a_plum")):
        a.disc(x, z, r, r, c, 1)
        a.disc(x - r * 0.3, z + r * 0.35, r * 0.28, r * 0.22, "a_low", 2, 8)
        a.layer()
    a.flat([(-0.144, 0.180), (0.022, 0.180), (0.004, 0.136), (-0.030, 0.112), (-0.092, 0.112), (-0.126, 0.136)], "a_brick_b")
    a.line([(-0.146, 0.180), (0.024, 0.180)], 0.008, "a_brick", 2)
    for x, z in ((0.062, 0.082), (0.084, 0.074), (0.074, 0.094)):
        a.disc(x, z, 0.012, 0.012, "a_plum", 2)
    a.disc(-0.030, 0.076, 0.024, 0.023, "a_red", 2)
    return a.done()


def picture_city():
    """The city by night, and over its roofs the wheel tower of the lift, taller than the church."""
    a = Art("picture_city", 0.44, 0.40, "oak_dark")
    a.all("a_night")
    a.rect(-0.3, 0.0, 0.3, 0.200, "a_night_b")
    a.disc(-0.118, 0.300, 0.030, 0.030, "a_moon", 1, 18)
    a.disc(-0.106, 0.306, 0.026, 0.026, "a_night", 2, 18)
    for x, z in ((-0.050, 0.330), (0.010, 0.280), (0.150, 0.330), (0.170, 0.250), (-0.170, 0.240), (-0.040, 0.250)):
        a.disc(x, z, 0.0032, 0.0032, "a_moon", 1, 6)
    a.layer(2)
    # The tower: two raking legs, cross braces, the wheel.
    a.line([(0.036, 0.100), (0.072, 0.300)], 0.009, "a_dark")
    a.line([(0.150, 0.100), (0.096, 0.300)], 0.009, "a_dark")
    for k in range(4):
        z0, z1 = 0.150 + 0.038 * k, 0.188 + 0.038 * k
        l = lambda z: 0.036 + 0.036 * (z - 0.1) / 0.2
        r = lambda z: 0.150 - 0.054 * (z - 0.1) / 0.2
        a.line([(l(z0), z0), (r(z1), z1)], 0.0036, "a_dark")
        a.line([(r(z0), z0), (l(z1), z1)], 0.0036, "a_dark")
        a.line([(l(z1), z1), (r(z1), z1)], 0.0046, "a_dark")
    a.disc(0.084, 0.318, 0.034, 0.034, "a_dark", 1, 18)
    a.disc(0.084, 0.318, 0.026, 0.026, "a_night_b", 2, 18)
    for k in range(4):
        d = PI * k / 4
        a.line([(0.084 - 0.030 * math.cos(d), 0.318 - 0.030 * math.sin(d)), (0.084 + 0.030 * math.cos(d), 0.318 + 0.030 * math.sin(d))], 0.0036, "a_dark", 3)
    a.line([(0.117, 0.318), (0.121, 0.100)], 0.0030, "a_dark", 1)
    a.layer(3)
    # The church, then two rows of roofs, a window lit here and there.
    a.rect(-0.080, 0.100, -0.050, 0.210, "a_dark")
    a.flat([(-0.084, 0.210), (-0.046, 0.210), (-0.065, 0.272)], "a_dark")
    rnd = random.Random("roofs")
    for row, (z, c, lit) in enumerate(((0.150, "a_roof", 0.25), (0.112, "a_dark", 0.45))):
        a.layer()
        x = -0.215 - 0.02 * row
        while x < 0.21:
            w, h = rnd.uniform(0.040, 0.062), rnd.uniform(-0.012, 0.018)
            a.flat([(x, 0.0), (x + w, 0.0), (x + w, z + h), (x + w * 0.5, z + h + w * 0.42), (x, z + h)], c)
            if rnd.random() < 0.5:
                a.rect(x + w * 0.68, z + h, x + w * 0.80, z + h + w * 0.44, c)
            for k in range(2):
                if rnd.random() < lit:
                    a.rect(x + w * (0.20 + 0.36 * k), z + h - 0.022, x + w * (0.38 + 0.36 * k), z + h - 0.008, "a_lit", 2)
            x += w + 0.002
        a.layer()
    a.rect(-0.3, 0.0, 0.3, 0.052, "a_night")
    return a.done()


def picture_child():
    """A child's drawing somebody thought worth a frame: home, on its strings, the family at the windows, and what is
    underneath it."""
    a = Art("picture_child", 0.34, 0.30, "deal")
    a.all("a_paper")
    rnd = random.Random("wax")

    def wax(pts, c, wide=0.0042, up=1):
        a.line([(x + rnd.uniform(-0.0015, 0.0015), z + rnd.uniform(-0.0015, 0.0015)) for x, z in pts], wide, c, up)
    for x0, x1 in ((-0.050, -0.066), (0.046, 0.060)):
        wax([(x0, 0.216), ((x0 + x1) / 2, 0.245), (x1, 0.275)], "a_wax")
    # The house, coloured in by somebody in a hurry.
    for i in range(9):
        x = -0.052 + 0.0125 * i
        wax([(x, 0.142), (x + 0.004, 0.194)], "a_wax_r", 0.0054)
    a.layer()
    wax([(-0.058, 0.138), (0.056, 0.140), (0.055, 0.196), (-0.057, 0.196), (-0.058, 0.138)], "a_wax")
    wax([(-0.068, 0.195), (0.000, 0.232), (0.068, 0.196)], "a_wax_b", 0.0066)
    for x in (-0.032, 0.022):
        a.rect(x - 0.015, 0.154, x + 0.015, 0.184, "a_paper", 1)
        wax([(x - 0.015, 0.154), (x + 0.015, 0.154), (x + 0.015, 0.184), (x - 0.015, 0.184), (x - 0.015, 0.154)], "a_wax", 0.0032, 2)
        a.disc(x, 0.173, 0.0058, 0.0058, "a_wax", 2, 9)
        a.disc(x, 0.173, 0.0036, 0.0036, "a_paper", 3, 8)
        wax([(x, 0.167), (x, 0.155)], "a_wax", 0.0028, 2)
        wax([(x - 0.008, 0.166), (x, 0.162), (x + 0.008, 0.166)], "a_wax", 0.0026, 2)
    # Underneath: a black scribble, gone over and over, and its long arms.
    a.layer(2)
    a.disc(0.004, 0.078, 0.034, 0.024, "a_wax", 1, 15)
    for i in range(12):
        b = TAU * i / 12 * 2.4
        wax([(0.004 + 0.038 * math.cos(b), 0.078 + 0.028 * math.sin(b)), (0.004 - 0.036 * math.cos(b + 0.7), 0.078 - 0.027 * math.sin(b + 0.7))], "a_wax", 0.0036, 2)
    for s in (-1, 1):
        for x, z, x2, z2 in ((0.058, 0.118, 0.050, 0.140), (0.092, 0.104, 0.098, 0.150), (0.098, 0.074, 0.122, 0.044), (0.066, 0.048, 0.082, 0.040)):
            wax([(0.004 + s * 0.026, 0.080), (0.004 + s * x, z), (0.004 + s * x2, z2)], "a_wax", 0.0046, 1)
    for x in (-0.006, 0.014):
        a.disc(x, 0.083, 0.0052, 0.0052, "a_paper", 3, 9)
    # A yellow sun in the corner all the same.
    a.disc(-0.118, 0.246, 0.017, 0.016, "a_gold", 1, 12)
    for k in range(7):
        b = -PI * 0.5 + 0.42 * k
        wax([(-0.118 + 0.022 * math.cos(b), 0.246 + 0.021 * math.sin(b)), (-0.118 + 0.033 * math.cos(b), 0.246 + 0.031 * math.sin(b))], "a_gold", 0.0040)
    return a.done()


def _china(name, w, seed):
    """A crockery shelf for a kitchen wall, w wide: plates stood along the back, one gone; cups on hooks below."""
    p = Piece(name)
    rnd = random.Random(seed)
    d, h = 0.200, 0.330
    y1, y0, z = d / 2, -d / 2, 0.150
    p.slab((-w / 2, y0, 0.128), (w / 2, y1, z), "deal", 0.004)
    p.slab((-w / 2 + 0.03, y1 - 0.016, 0.030), (w / 2 - 0.03, y1, 0.130), "deal", 0.004)
    p.slab((-w / 2 + 0.004, y0 + 0.052, z - 0.002), (w / 2 - 0.004, y0 + 0.060, z + 0.010), "deal", 0.002)
    for x in (-w / 2 + 0.10, w / 2 - 0.10):
        p.tube([(x, y1 - 0.020, 0.012), (x, y1 - 0.020, 0.122), (x, y0 + 0.040, 0.122)], 0.0070, "iron", 6, 0.012, 3)
        p.tube([(x, y1 - 0.022, 0.030), (x, y1 - 0.050, 0.046), (x, y1 - 0.104, 0.082), (x, y0 + 0.050, 0.118)], 0.0055, "iron", 6, 0.02, 3)

    def plate(x, r, rim, lean=77):
        q = T(x, y1 - 0.052, z + 0.006 + r * math.sin(math.radians(lean))) @ R(lean, "X")
        p.lathe([(0.0, 0.0), (r * 0.50, 0.0), (r * 0.97, r * 0.14), (r, r * 0.18), (r * 0.54, r * 0.075), (0.0, r * 0.065)], "chinaware", 18, q)
        nrm = (q.to_3x3() @ Vector((0, 0, 1)))
        for e, up, thick in ((0.86, 0.150, 0.0042), (0.56, 0.086, 0.0024)):
            p.ring(q @ Vector((0, 0, r * up)), nrm, r * e, thick, rim, 20, 5, 0.5)
        for k in range(5):
            b = TAU * k / 5
            p.lathe([(0.0, r * 0.066), (r * 0.09, r * 0.070), (0.0, r * 0.085)], rim, 6, q @ T(r * 0.26 * math.cos(b), r * 0.26 * math.sin(b), 0))

    def cup(x, y, at, tip=None):
        q = T(x, y, at) @ (tip if tip else R(rnd.uniform(-60, 60), "Z"))
        p.lathe([(0.0, 0.0), (0.020, 0.0), (0.024, 0.006), (0.037, 0.052), (0.034, 0.052), (0.021, 0.010), (0.0, 0.010)], "chinaware", 13, q)
        nrm = (q.to_3x3() @ Vector((0, 0, 1)))
        p.ring(q @ Vector((0, 0, 0.050)), nrm, 0.0362, 0.0026, "delft", 14, 5)
        p.ring(q @ Vector((0, 0, 0.030)), nrm, 0.0305, 0.0014, "delft", 14, 4)
        p.tube([(0.032, 0, 0.040), (0.054, 0, 0.040), (0.050, 0, 0.018), (0.027, 0, 0.014)], 0.0040, "chinaware", 6, 0.008, 3, xf=q)
    n = int((w - 0.34) / 0.165)
    gap = 2 if seed == "a" else 1
    for i in range(n):
        x = -w / 2 + 0.105 + 0.165 * i
        if i == gap:
            # One is missing: a cup lies in its place.
            continue
        plate(x, (0.088, 0.080, 0.090, 0.084, 0.088)[i % 5], "delft")
    x = w / 2 - 0.185
    p.lathe([(0.0, 0.0), (0.036, 0.0), (0.040, 0.006), (0.058, 0.050), (0.056, 0.080), (0.038, 0.118), (0.036, 0.142), (0.046, 0.164), (0.042, 0.163), (0.031, 0.140), (0.0, 0.060)], "crock", 15, T(x, 0.012, z))
    p.tube([(x + 0.038, 0.012, z + 0.140), (x + 0.082, 0.012, z + 0.136), (x + 0.086, 0.012, z + 0.076), (x + 0.055, 0.012, z + 0.050)], 0.0070, "crock", 7, 0.016, 4)
    for k in range(4):
        p.lathe([(0.0, 0.0), (0.024, 0.0), (0.028, 0.004), (0.050, 0.026), (0.047, 0.026), (0.026, 0.008), (0.0, 0.008)], "chinaware" if k != 1 else "delft", 14, T(w / 2 - 0.058 + 0.002 * (k % 2), -0.004, z + 0.011 * k))
    cup(-w / 2 + 0.105 + 0.165 * gap, -0.012, z + 0.037, R(90, "X") @ R(40, "Z"))
    # Cups on hooks along the front edge, hanging by their handles.
    m = int((w - 0.30) / 0.125)
    for i in range(m):
        x = -w / 2 + 0.17 + 0.125 * i
        p.tube([(x, y0 + 0.055, 0.130), (x, y0 + 0.055, 0.114), (x, y0 + 0.044, 0.104), (x, y0 + 0.036, 0.112)], 0.0022, "brass", 5, 0.004, 2)
        if (i + (seed == "b")) % 3 != 1:
            cup(x, y0 + 0.046, 0.056, R(rnd.uniform(-14, 14), "Z") @ R(rnd.uniform(-97, -84), "Y") @ T(0, 0, -0.026))
    return finish(p, (w, d, h))


def china_a():
    return _china("china_a", 0.90, "a")


def china_b():
    return _china("china_b", 1.12, "b")


def picture_profile():
    """Somebody's grandmother cut out of black paper, in an oval."""
    a = Art("picture_profile", 0.32, 0.40, "ebony")
    a.all("mount")
    a.disc(0.0, 0.200, 0.112, 0.146, "s_mid", 1, 30)
    a.disc(0.0, 0.200, 0.106, 0.140, "a_paper", 2, 30)
    a.layer(2)
    # The bust, the neck, the face looking left, the hair and its knot.
    a.flat([(-0.074, 0.098), (0.080, 0.098), (0.070, 0.128), (0.044, 0.148), (0.020, 0.158), (-0.022, 0.156), (-0.050, 0.140)], "a_dark", 1)
    a.flat([(-0.022, 0.150), (0.024, 0.152), (0.026, 0.205), (-0.012, 0.196)], "a_dark", 2)
    a.flat([(0.030, 0.196), (0.044, 0.236), (0.034, 0.272), (0.004, 0.290), (-0.026, 0.280), (-0.040, 0.258), (-0.041, 0.246), (-0.055, 0.226),
            (-0.045, 0.220), (-0.048, 0.212), (-0.043, 0.207), (-0.045, 0.200), (-0.038, 0.192), (-0.036, 0.182), (-0.018, 0.180)], "a_dark", 3)
    a.disc(0.052, 0.268, 0.021, 0.019, "a_dark", 2, 12)
    a.disc(0.002, 0.268, 0.040, 0.027, "a_dark", 2, 14)
    # A collar and a comb, the only paper left white.
    a.line([(-0.026, 0.156), (-0.004, 0.148), (0.024, 0.158)], 0.004, "a_paper", 4)
    a.line([(0.030, 0.284), (0.044, 0.254)], 0.003, "a_paper", 4)
    return a.done()


def picture_moths():
    """A case of moths, pinned: five, and a pin with none."""
    a = Art("picture_moths", 0.46, 0.34, "oak_dark", rail=0.030)
    a.all("a_paper")
    for i, (x, z, k, c, c2) in enumerate(((-0.122, 0.224, 1.15, "a_wall", "a_road"), (0.004, 0.222, 0.95, "a_hill", "a_low"), (0.124, 0.226, 1.10, "a_roof_b", "a_brick"),
                                          (-0.128, 0.108, 0.90, "a_roof", "a_kerb"), (0.122, 0.106, 1.20, "a_plum", "a_road"))):
        for d in (-1, 1):
            q = lambda pts: [(x + d * u * k, z + v * k) for u, v in pts]
            a.flat(q([(0.002, -0.006), (0.030, -0.012), (0.036, -0.030), (0.022, -0.042), (0.006, -0.030)]), c2, 1)
            a.flat(q([(0.002, 0.010), (0.034, 0.034), (0.050, 0.032), (0.046, 0.006), (0.030, -0.010), (0.002, -0.008)]), c, 2)
            a.flat(q([(0.038, 0.030), (0.047, 0.029), (0.043, 0.006), (0.036, 0.000)]), c2, 3)
            a.disc(x + d * 0.027 * k, z + 0.012 * k, 0.0062 * k, 0.0062 * k, c2, 3, 9)
            a.disc(x + d * 0.027 * k, z + 0.012 * k, 0.0030 * k, 0.0030 * k, "a_dark", 4, 7)
            a.line(q([(0.002, 0.018), (0.010, 0.030), (0.018, 0.034)]), 0.0016, "a_dark", 3)
        a.disc(x, z - 0.006 * k, 0.0056 * k, 0.026 * k, "a_dark", 4, 10)
        a.disc(x, z, 0.0022, 0.0022, "s_scratch", 5, 6)
    # The sixth place: its pin, and the paper a little paler where one was.
    a.disc(-0.002, 0.104, 0.034, 0.024, "a_cloth", 1, 16)
    a.disc(-0.002, 0.104, 0.0030, 0.0030, "a_dark", 2, 7)
    return a.done()


def picture_fern():
    """A fern, pressed and drawn, with its root."""
    a = Art("picture_fern", 0.32, 0.46, "deal")
    a.all("a_cloud")
    stem = lambda t: (-0.030 + 0.050 * t + 0.030 * math.sin(t * 2.6), 0.092 + 0.290 * t)
    a.line([stem(i / 12) for i in range(13)], 0.0042, "a_tree", 3)
    for i in range(12):
        t = 0.14 + 0.068 * i
        x, z = stem(t)
        long = 0.088 * math.sin(PI * (0.22 + 0.76 * (i + 1) / 13)) + 0.008
        for d in (-1, 1):
            u, v = d * math.cos(0.42), math.sin(0.42)
            w = 0.0085
            a.flat([(x, z), (x + u * long * 0.35 - v * d * w, z + v * long * 0.35 + abs(u) * w), (x + u * long, z + v * long), (x + u * long * 0.35 + v * d * w, z + v * long * 0.35 - abs(u) * w)],
                   "a_tree_b" if (i + (d > 0)) % 2 else "a_grass", 1 + 0.4 * (i % 2))
    for x1, z1 in ((-0.066, 0.066), (-0.040, 0.054), (-0.014, 0.062), (0.010, 0.074)):
        a.line([(-0.030, 0.096), ((x1 - 0.030) / 2 - 0.004, 0.082), (x1, z1)], 0.0026, "a_rope", 2)
    return a.done()


def picture_light():
    """A lighthouse on its rock, lit."""
    a = Art("picture_light", 0.36, 0.46, "gilt")
    a.all("a_jug")
    a.rect(-0.2, 0.0, 0.2, 0.225, "a_day")
    a.layer()
    a.flat([(0.016, 0.352), (-0.2, 0.420), (-0.2, 0.330)], "a_low", 1)
    a.flat([(0.040, 0.352), (0.2, 0.400), (0.2, 0.328)], "a_low", 1)
    a.rect(-0.2, 0.0, 0.2, 0.150, "a_sea", 1)
    a.layer(1)
    a.flat([(-0.076, 0.070), (0.150, 0.070), (0.128, 0.120), (0.082, 0.146), (0.030, 0.156), (-0.020, 0.148), (-0.050, 0.110)], "a_roof_b", 1)
    a.flat([(-0.076, 0.070), (0.040, 0.070), (0.012, 0.128), (-0.020, 0.140), (-0.050, 0.110)], "a_roof", 2)
    side = lambda z: 0.034 - 0.013 * (z - 0.150) / 0.180
    for k in range(5):
        z0, z1 = 0.150 + 0.036 * k, 0.186 + 0.036 * k
        a.flat([(0.028 - side(z0), z0), (0.028 + side(z0), z0), (0.028 + side(z1), z1), (0.028 - side(z1), z1)], "a_red" if k % 2 else "a_cream", 3)
    a.rect(0.022, 0.150, 0.036, 0.176, "a_dark", 4)
    a.rect(0.024, 0.236, 0.032, 0.248, "a_dark", 4)
    a.rect(-0.002, 0.328, 0.058, 0.335, "a_dark", 4)
    a.rect(0.012, 0.335, 0.044, 0.368, "a_lit", 4)
    a.line([(0.028, 0.335), (0.028, 0.368)], 0.003, "a_dark", 5)
    a.flat([(0.006, 0.368), (0.050, 0.368), (0.028, 0.392)], "a_red", 5)
    a.layer(3)
    for i, (z, c) in enumerate(((0.092, "a_sea_b"), (0.066, "a_sea"))):
        pts = [(-0.2 + 0.4 * j / 16, z + 0.006 * math.sin(j * 1.35 + i * 2)) for j in range(17)]
        a.flat([(-0.2, 0.0), (0.2, 0.0)] + pts[::-1], c, 1 + i)
        for j in range(2 + i, 16, 4):
            a.line([(pts[j][0] - 0.012, pts[j][1] - 0.002), (pts[j][0] + 0.010, pts[j][1] - 0.003)], 0.0036, "a_foam", 2.5 + i)
    return a.done()


PICTURES = (picture_street, picture_roped, picture_gang, picture_couple, picture_sea, picture_fruit, picture_city, picture_child,
            picture_profile, picture_moths, picture_fern, picture_light)


PIECES = {f.__name__: (f, 512) for f in (armchair, hearth, drawers, cabinet, sideboard, wardrobe, wardrobe_wide, shelf, sink, toilet, hooks, desk, lockers, tool_wall, coal_bin, drying_rack, under_stair)}
PIECES["workbench"] = (bench, 512)
PIECES.update({f.__name__: (f, 1024) for f in (hearth, shelf, lockers, wardrobe, wardrobe_wide)})
PIECES.update({f.__name__: (f, 512) for f in (*PICTURES, china_a, china_b)})

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
