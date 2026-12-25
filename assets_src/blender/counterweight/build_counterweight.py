"""The Hanging Ward's counterweight: a coal yard's platform scale, its sandbags, the post the rope climbs, the pulley it
runs over, and the netted bundle of somebody's household that hangs on its other end.

Looks only. Frames: the front is -Y (the game's +z), the floor at z = 0, the middle at 0, 0. The bundle's origin is the
hook it hangs from and it hangs down -Z; the pulley's is the beam over it. The ropes are the game's.
Nothing here has a word on it. Out: godot/assets/props/counterweight/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/counterweight/build_counterweight.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
for d in (os.path.join(HERE, "..", "clinic"), "C:/new_game/assets_src/blender/clinic"):
    if os.path.exists(os.path.join(d, "kit.py")):
        sys.path.insert(0, d)
        break
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402
from shapes import R, T  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "counterweight")

kit.PAINTS.update({
    "iron": ("#3f4442", 0.12, 0.55, "#6e4129", 0.45),
    "iron_red": ("#6e3427", 0.12, 0.75, "#3a2a22", 0.50),
    "tread": ("#565c5a", 0.12, 0.70, "#8d918a", 0.45),
    "tread_worn": ("#7d827d", 0.10, 0.60, "#4a4a44", 0.35),
    "bare": ("#8b9392", 0.10, 0.30, "#5a4638", 0.35),
    "brass": ("#a98645", 0.10, 0.45, "#5f4826", 0.35),
    "timber": ("#5b4632", 0.18, 0.50, "#2f241a", 0.45),
    "sack": ("#8f7d5c", 0.13, 0.25, "#57482f", 0.45),
    "sack_dark": ("#6f5f44", 0.12, 0.20, "#453722", 0.45),
    "twine": ("#b09b6b", 0.10, 0.0, "#6b5a38", 0.35),
    "net": ("#7b6a49", 0.12, 0.0, "#42361f", 0.45),
    "leather": ("#6a3d25", 0.12, 0.45, "#2f1c12", 0.40),
    "leather_dark": ("#3d271b", 0.10, 0.40, "#7a5a3c", 0.30),
    "wool": ("#7d2f2c", 0.14, 0.0, "#4a1f1e", 0.35),
    "wool_pale": ("#c2b48f", 0.12, 0.0, "#8a7a58", 0.35),
    "enamel_blue": ("#5b7c93", 0.06, 0.60, "#2f2b27", 0.40),
    "void": ("#101110", 0.03, 0.0, "#101110", 0.0),
})


def done(p):
    return finish(p, None, False)


def bolt(p, x, y, z, r=0.012, xf=None, paint="bare"):
    q = (xf @ T(x, y, z)) if xf else T(x, y, z)
    p.lathe([(r, -0.002), (r, r * 0.55), (r * 0.7, r * 0.8), (0.0, r * 0.8)], paint, 6, q, False, False)


def plate():
    """The scale: an iron frame let down on four feet, a tread plate on it with its middle worn bright by boots."""
    p = Piece("plate")
    s = 0.55
    # The pit frame: angle iron all round, its corners bolted, a dark gap to the plate.
    for k in range(4):
        q = R(90 * k, "Z")
        p.slab((-s, -s, 0.0), (s, -s + 0.012, 0.074), "iron", 0.002, 1, q)
        p.slab((-s, -s, 0.0), (s - 0.07, -s + 0.070, 0.010), "iron", 0.002, 1, q)
        for x in (-0.36, 0.0, 0.36):
            bolt(p, x, -s + 0.042, 0.010, 0.011, q)
        p.box((s - 0.045, -s + 0.045, 0.040), (0.066, 0.066, 0.076), "iron_red", 0.006, 1, q)
        bolt(p, s - 0.045, -s + 0.045, 0.078, 0.014, q)
    p.slab((-s + 0.012, -s + 0.012, 0.030), (s - 0.012, s - 0.012, 0.036), "void")
    # The plate, chamfered where the corner blocks stand, with a raised lattice for boots and a worn round in the middle.
    e, c = s - 0.020, 0.085
    oct_ = lambda g, z: [(x, y, z) for x, y in ((-e + c + g, -e + g), (e - c - g, -e + g), (e - g, -e + c + g), (e - g, e - c - g), (e - c - g, e - g), (-e + c + g, e - g), (-e + g, e - c - g), (-e + g, -e + c + g))]
    p.loft([oct_(0.0, 0.050), oct_(0.0, 0.088), oct_(0.006, 0.094)], "tread", False)
    n = 9
    for i in range(n):
        for j in range(n):
            x, y = (i - (n - 1) / 2) * 0.108, (j - (n - 1) / 2) * 0.108
            if abs(x) + abs(y) > 0.80:
                continue
            worn = math.hypot(x, y) < 0.27
            h = 0.0025 if worn else 0.0045
            q = T(x, y, 0.094) @ R(45 if (i + j) % 2 else -45, "Z")
            a, b = 0.034, 0.011
            p.add([(-a, 0, -0.001), (0, -b, -0.001), (a, 0, -0.001), (0, b, -0.001), (-a * 0.6, 0, h), (0, -b * 0.4, h), (a * 0.6, 0, h), (0, b * 0.4, h)],
                  [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "tread_worn" if worn else "tread", False, q)
    # The yoke at the back that the rope takes hold of: two cheeks, a pin, a ring.
    for sx in (-1, 1):
        p.loft([[(sx * 0.055 - 0.007, y, z) for y, z in prof] if k == 0 else [(sx * 0.055 + 0.007, y, z) for y, z in prof]
                for k in (0, 1) for prof in [((e - 0.13, 0.090), (e - 0.004, 0.090), (e - 0.004, 0.150), (e - 0.040, 0.185), (e - 0.075, 0.185))]], "iron_red", False)
    p.tube([(-0.075, e - 0.055, 0.158), (0.075, e - 0.055, 0.158)], 0.011, "bare", 10)
    p.ring((0, e - 0.055, 0.196), (1, 0, 0), 0.040, 0.0085, "bare", 18, 6)
    return done(p)


def bag():
    """A sandbag: a slumped sack, stitched along its side, its neck choked with twine."""
    p = Piece("bag")
    rnd = random.Random("bag")
    rows = []
    n = 16
    lumps = [(rnd.uniform(-0.8, 0.8), rnd.uniform(0, 2 * math.pi), rnd.uniform(-1, 1)) for _ in range(9)]
    prof = [(-0.225, 0.55), (-0.205, 0.80), (-0.15, 0.96), (-0.06, 1.0), (0.04, 0.99), (0.12, 0.92), (0.175, 0.74), (0.205, 0.46), (0.222, 0.27)]
    for x, k in prof:
        row = []
        for a in range(n):
            t = 2 * math.pi * a / n
            d = 1.0 + 0.045 * sum(s * math.exp(-((x / 0.25 - u) ** 2) * 6 - (1 - math.cos(t - v)) * 3) for u, v, s in lumps)
            y = 0.168 * k * d * math.copysign(abs(math.cos(t)) ** 0.80, math.cos(t))
            up = math.sin(t)
            z = 0.100 + (0.098 * k * d * up if up > 0 else -0.098 * min(1.0, k * 1.12) * abs(up) ** 0.45)
            row.append((x, y, max(0.0, z)))
        rows.append(row)
    p.loft(rows, "sack", True)
    # The choked neck and its ruffle.
    ruffle = lambda x, r, w: [(x + (0.006 * (-1) ** a), (r + w * (-1) ** a) * math.cos(2 * math.pi * a / n), 0.100 + (r + w * (-1) ** a) * math.sin(2 * math.pi * a / n) * 0.8) for a in range(n)]
    p.loft([ruffle(0.215, 0.045, 0.0), ruffle(0.232, 0.026, 0.002), ruffle(0.250, 0.040, 0.007), ruffle(0.275, 0.060, 0.013)], "sack_dark", True)
    for x in (0.228, 0.236):
        p.ring((x, 0, 0.100), (1, 0, 0.1 if x < 0.23 else -0.1), 0.029, 0.0045, "twine", 14, 5)
    p.tube([(0.230, -0.030, 0.100), (0.225, -0.055, 0.070), (0.236, -0.080, 0.020), (0.250, -0.100, 0.006)], 0.0038, "twine", 5, 0.02, 2)
    # The stitching along the front.
    for i in range(11):
        x = -0.17 + 0.030 * i
        k = 0.93 if i in (0, 1, 9, 10) else 1.0
        p.box((x, -0.168 * k - 0.0015, 0.100), (0.017, 0.006, 0.005), "twine")
    return done(p)


def sheave(p, c, r, w, paint="iron", rim="bare", n=22):
    """A grooved wheel turning about X, its middle at c."""
    q = T(*c) @ R(90, "Y")
    p.lathe([(r * 0.30, -w * 0.62), (r * 0.62, -w * 0.30), (r * 0.80, -w * 0.30), (r * 0.86, -w * 0.5), (r, -w * 0.5), (r, -w * 0.34), (r * 0.84, 0.0), (r, w * 0.34), (r, w * 0.5),
             (r * 0.86, w * 0.5), (r * 0.80, w * 0.30), (r * 0.62, w * 0.30), (r * 0.30, w * 0.62)], paint, n, q, False)
    p.tube([(c[0] - w * 1.05, c[1], c[2]), (c[0] + w * 1.05, c[1], c[2])], r * 0.17, rim, 10)


def pulley():
    """What the rope runs over: a strap round the beam's bolt, two iron cheeks, a grooved wheel (its middle 0.29 down)."""
    p = Piece("pulley")
    p.box((0, 0, -0.008), (0.16, 0.12, 0.016), "iron_red", 0.004)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bolt(p, sx * 0.056, sy * 0.038, -0.016, 0.011, None, "bare")
    p.lathe([(0.0, -0.105), (0.022, -0.100), (0.026, -0.085), (0.020, -0.060), (0.018, -0.014)], "iron", 12)
    p.box((0, 0, -0.118), (0.086, 0.060, 0.034), "iron_red", 0.007, 2)
    for sx in (-1, 1):
        x = sx * 0.036
        ring = [(0.030 * math.copysign(1, math.cos(a)) + 0.045 * math.cos(a), -0.290 + 0.150 * math.sin(a)) for a in [2 * math.pi * (k + 0.5) / 16 for k in range(16)]]
        sec = [[(x + d, y, z) for y, z in ring] for d in (-0.006, 0.006)]
        p.loft(sec, "iron_red", False)
        p.lathe([(0.026, 0.0), (0.026, 0.008), (0.018, 0.013), (0.0, 0.013)], "bare", 12, T(sx * 0.042, 0, -0.290) @ R(90 * sx, "Y"), False, False)
    sheave(p, (0, 0, -0.290), 0.130, 0.050)
    p.tube([(-0.040, 0, -0.428), (0.040, 0, -0.428)], 0.009, "bare", 8)
    return done(p)


def post():
    """The post beside the scale: a timber on an iron shoe, strapped, a wheel in its head, a cleat with a spare turn."""
    p = Piece("post")
    p.box((0, 0, 0.008), (0.30, 0.30, 0.016), "iron", 0.004)
    for sx in (-1, 1):
        for sy in (-1, 1):
            bolt(p, sx * 0.115, sy * 0.115, 0.016, 0.015)
    p.loft([[(a, b, z) for a, b in rounded(w, w, 0.010, 2)] for z, w in ((0.012, 0.146), (0.150, 0.146), (0.158, 0.138))], "iron_red", False)
    p.loft([[(a, b, z) for a, b in rounded(0.120, 0.120, 0.012, 2)] for z in (0.10, 2.10)], "timber", False)
    for z in (0.72, 1.40):
        p.loft([[(a, b, z + d) for a, b in rounded(0.130, 0.130, 0.014, 2)] for d in (-0.020, 0.020)], "iron", False)
        for sx in (-1, 1):
            bolt(p, 0, 0, 0, 0.010, T(sx * 0.030, -0.065, z) @ R(90, "X"))
    # The head: two cheeks bolted through the timber, the wheel between them.
    for sx in (-1, 1):
        x = sx * 0.066
        ring = [(-0.062, 1.86), (0.062, 1.86), (0.062, 2.12), (0.050, 2.20)] + [(0.085 * math.cos(a), 2.20 + 0.10 * math.sin(a)) for a in [math.radians(v) for v in (25, 55, 90, 125, 155)]] + [(-0.050, 2.20), (-0.062, 2.12)]
        p.loft([[(x + d, y, z) for y, z in ring] for d in (-0.007, 0.007)], "iron_red", False)
        for z in (1.92, 2.05):
            bolt(p, 0, 0, 0, 0.013, T(sx * 0.073, 0, z) @ R(90 * sx, "Y"))
        p.lathe([(0.024, 0.0), (0.024, 0.008), (0.0, 0.012)], "bare", 12, T(sx * 0.073, 0, 2.205) @ R(90 * sx, "Y"), False, False)
    sheave(p, (0, 0, 2.205), 0.085, 0.050, n=18)
    # The cleat on the front with a figure of eight of old rope on it.
    q = T(0, -0.060, 1.12)
    p.box((0, -0.012, 0), (0.040, 0.024, 0.070), "iron", 0.005, 1, q)
    p.tube([(0, -0.034, -0.105), (0, -0.040, -0.050), (0, -0.040, 0.050), (0, -0.034, 0.105)], [0.007, 0.012, 0.012, 0.007], "bare", 8, xf=q)
    for k in range(3):
        s = 0.010 * k
        pts = []
        for i in range(20):
            t = 2 * math.pi * i / 20
            pts.append((0.030 * math.sin(2 * t), -0.030 - s - 0.010 * math.cos(t) ** 2, (0.066 - 0.004 * k) * math.sin(t)))
        p.tube(pts, 0.0065, "twine", 6, closed=True, xf=q)
    p.tube([(0.018, -0.040, -0.040), (0.026, -0.030, -0.120), (0.022, -0.026, -0.260), (0.030, -0.028, -0.330)], 0.0065, "twine", 6, 0.04, 2, xf=q)
    return done(p)


def load():
    """Somebody's household, netted for a move that never ended: a suitcase, a rolled rug, bedding, a kettle, in a cargo
    net gathered to an iron ring."""
    p = Piece("load")
    zc = -0.60
    # What is in it, packed tight: bedding fills the middle, the hard things press out against the net.
    p.pillow((0.46, 0.42, 0.42), "wool_pale", (9, 9), 0.32, T(0.02, 0.04, zc - 0.04) @ R(12, "Y"), 0.10, 1)
    p.pillow((0.40, 0.38, 0.30), "sack", (8, 8), 0.30, T(-0.03, 0.00, zc + 0.14) @ R(-14, "Y"), 0.12, 2)
    case_ = T(-0.03, -0.135, zc - 0.02) @ R(9, "Y") @ R(-6, "X")
    p.box((0, 0, 0), (0.44, 0.135, 0.32), "leather", 0.014, 2, case_)
    p.box((0, 0, 0.0), (0.446, 0.012, 0.326), "leather_dark", 0.005, 1, case_)
    for sx in (-1, 1):
        p.box((sx * 0.125, 0, 0), (0.030, 0.143, 0.328), "leather_dark", 0.004, 1, case_)
        p.box((sx * 0.125, -0.073, 0.085), (0.040, 0.008, 0.034), "brass", 0.003, 1, case_)
        for sz in (-1, 1):
            p.box((sx * 0.200, 0, sz * 0.140), (0.048, 0.143, 0.048), "leather_dark", 0.010, 1, case_)
    p.tube([(-0.055, 0, 0.158), (-0.045, 0, 0.190), (0.045, 0, 0.190), (0.055, 0, 0.158)], 0.009, "leather_dark", 8, 0.02, 2, xf=case_)
    # The rug, rolled, standing up out of the top behind.
    rug = T(0.10, 0.10, zc - 0.02) @ R(16, "Y") @ R(-8, "X")
    spiral = [(0.012 + 0.00078 * a, 2 * math.pi * a / 12) for a in range(0, 60)]
    p.lathe([(0.078, -0.27), (0.084, -0.26), (0.084, 0.36), (0.078, 0.372), (0.070, 0.368)], "wool", 18, rug, True)
    for z in (-0.20, 0.30, 0.325):
        p.lathe([(0.0850, z), (0.0862, z + 0.004), (0.0862, z + 0.012), (0.0850, z + 0.016)], "wool_pale", 18, rug, True, False)
    p.tube([(r * math.cos(a), r * math.sin(a), 0.372) for r, a in spiral[::2]], 0.0042, "wool_pale", 4, xf=rug)
    # The kettle, spout out, against the side.
    ket = T(0.20, -0.10, zc - 0.13) @ R(-14, "Y") @ R(35, "Z")
    p.lathe([(0.0, -0.070), (0.072, -0.070), (0.084, -0.060), (0.082, -0.020), (0.066, 0.030), (0.040, 0.050), (0.040, 0.056), (0.0, 0.066)], "enamel_blue", 18, ket)
    p.tube([(0.070, 0, -0.035), (0.110, 0, 0.000), (0.128, 0, 0.040)], [0.020, 0.013, 0.010], "enamel_blue", 8, xf=ket)
    p.lathe([(0.008, 0.062), (0.013, 0.076), (0.0, 0.084)], "leather_dark", 8, ket)
    # The net: a bag of diagonal cords, drawn tight round the lot and gathered to the ring; knots where they cross.
    levels = [(-0.105, 0.030), (-0.17, 0.060), (-0.26, 0.135), (-0.36, 0.225), (-0.47, 0.292), (-0.59, 0.318), (-0.71, 0.300), (-0.81, 0.235), (-0.89, 0.130), (-0.935, 0.030)]
    m = 12
    at = lambda i, a: ((levels[i][1] * (1.0 + 0.025 * math.sin(3.1 * a + i))) * math.cos(a) * 1.02, (levels[i][1] * (1.0 + 0.025 * math.cos(2.3 * a + 1.7 * i))) * math.sin(a) * 0.95, levels[i][0])
    for k in range(m):
        for way in (-1, 1):
            pts = [at(i, 2 * math.pi * (k + way * 0.5 * i) / m) for i in range(len(levels))]
            p.tube(pts, 0.0074, "net", 4, caps=False)
    for i in range(1, len(levels) - 1):
        for k in range(m):
            q = at(i, 2 * math.pi * (k + 0.5 * i) / m)
            p.box(q, (0.019, 0.019, 0.017), "net")
    p.lathe([(0.020, -0.955), (0.040, -0.948), (0.044, -0.930), (0.030, -0.912)], "net", 12)
    p.lathe([(0.040, -0.128), (0.044, -0.116), (0.040, -0.098), (0.030, -0.086)], "twine", 14)
    p.lathe([(0.042, -0.112), (0.042, -0.100)], "net", 14)
    p.ring((0, 0, -0.050), (0, 1, 0), 0.040, 0.0085, "bare", 20, 7)
    p.tube([(0.0, 0, 0.0), (0.020, 0, -0.012), (0.018, 0, -0.030), (0.0, 0, -0.020)], 0.007, "bare", 7, 0.01, 2)
    return done(p)


PIECES = {"bag": (bag, 256), "pulley": (pulley, 256), "post": (post, 512), "plate": (plate, 512), "load": (load, 1024)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
