"""The hoist: an iron frame, a crate on a chain, the winch that hauls it, the pit under it and the riders' tags.

Looks only. Frames (client/recreation/hoist_view.gd stands them): the frame's and the pit's back is on the wall at y = 0
and they come out along -Y (Godot +Z), the floor at z = 0, the middle at x = 0; the notches are on the post at +x (the
right hand of who stands in front). The crate hangs from its origin, its foot 0.55 m under it, and runs up between the
frame's front and back beams at y = CRATE_Y. The winch's origin is the middle of its shaft, which lies along y; it stands
at (WINCH_X, CRATE_Y, WINCH_Z) and turns about y, one turn for a notch (its drum's girth is a notch's 0.35 m). A link is
0.10 m from the next, along z; a tag's origin is its hole.
Out: godot/assets/props/hoist/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/hoist/build_hoist.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, run  # noqa: E402
from shapes import R, T  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "hoist")
PI = math.pi
TAU = math.tau

W, H, D = 1.9, 2.75, 0.9          # the frame, over all
POST = 0.08                       # an angle iron's leg
IRON = 0.011                      # and its thickness
CEILING = 3.17
CRATE_Y = -0.47
NOTCHES = (0.55, 0.90, 1.25, 1.60, 1.95, 2.30)
WINCH_X, WINCH_Z = -0.66, 1.02
CRATE_W, CRATE_H = 0.62, 0.55

kit.PAINTS.update({
    "iron": ("#3f4a47", 0.10, 0.55, "#6b4a33", 0.45),
    "iron_edge": ("#4a5652", 0.10, 0.60, "#7a5236", 0.50),
    "rivet": ("#55605c", 0.08, 0.30, "#8a8f90", 0.40),
    "brass": ("#b08a45", 0.09, 0.35, "#6f5228", 0.25),
    "bare": ("#7d8586", 0.10, 0.30, "#6b4a33", 0.35),
    "cable": ("#5b5f5e", 0.12, 0.0, "#2f2b27", 0.40),
    "grip": ("#6b4a2c", 0.12, 0.35, "#a58b62", 0.20),
    "red": ("#7c2b22", 0.10, 0.55, "#4c5355", 0.30),
    "plank_a": ("#7d5f3c", 0.13, 0.35, "#4a3a28", 0.40),
    "plank_b": ("#6f5335", 0.13, 0.35, "#4a3a28", 0.45),
    "plank_c": ("#87694a", 0.13, 0.35, "#4a3a28", 0.35),
    "batten": ("#5f4629", 0.12, 0.40, "#8a6d48", 0.40),
    "void": ("#0b0b0a", 0.02, 0.0, "#0b0b0a", 0.0),
    "kerb": ("#5a5f59", 0.10, 0.55, "#8d8f86", 0.50),
    "tag": ("#e9e6dc", 0.04, 0.35, "#a8a498", 0.20),
    "tag_rim": ("#b9b6aa", 0.04, 0.20, "#8a867a", 0.20),
    "rope": ("#9a8259", 0.14, 0.0, "#6b5636", 0.40),
})


def done(p):
    return finish(p, None, False)


def rivet(p, x, y, z, turn, r=0.010, paint="rivet"):
    """A domed head standing out of a face; turn: None up, "f" to the front (-y), "l" to -x, "r" to +x, "b" to +y."""
    q = {None: R(0, "Z"), "f": R(90, "X"), "b": R(-90, "X"), "l": R(-90, "Y"), "r": R(90, "Y")}[turn]
    p.lathe([(r, -0.001), (r * 0.92, r * 0.35), (r * 0.5, r * 0.62), (0.0, r * 0.70)], paint, 8, T(x, y, z) @ q, True, False)


def angle(p, a, b, u, v, leg=POST, t=IRON, paint="iron"):
    """An angle iron from a to b (along one axis): two legs, along unit axis steps u and v from the corner line."""
    for w, o in ((u, v), (v, u)):
        lo = [min(a[i], b[i]) + min(0.0, w[i] * leg, o[i] * t) for i in range(3)]
        hi = [max(a[i], b[i]) + max(0.0, w[i] * leg, o[i] * t) for i in range(3)]
        p.slab(lo, hi, paint, 0.0018)


def bar(p, a, b, w, t, along, paint="iron_edge"):
    """A flat bar from a to b lying in a plane whose normal is the axis `along` ("x" or "y")."""
    d = [b[i] - a[i] for i in range(3)]
    n = math.sqrt(sum(c * c for c in d))
    c = [(a[i] + b[i]) / 2 for i in range(3)]
    if along == "y":
        q = T(*c) @ R(-math.degrees(math.atan2(d[2], d[0])), "Y")
        p.box((0, 0, 0), (n, t, w), paint, 0.0012, 1, q)
    else:
        q = T(*c) @ R(math.degrees(math.atan2(d[2], d[1])), "X")
        p.box((0, 0, 0), (t, n, w), paint, 0.0012, 1, q)


def prism(p, pts, y0, y1, paint):
    """A flat plate cut to the outline pts (x, z), counter-clockwise seen from the front (-y), from y0 (front) to y1."""
    n = len(pts)
    v = [(x, y0, z) for x, z in pts] + [(x, y1, z) for x, z in pts]
    f = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    f += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    p.add(v, f, paint)


def frame():
    p = Piece("frame")
    X, Y = W / 2, -D
    # Four posts of angle iron, their corners outward, on bolted feet.
    for sx in (-1, 1):
        for y, sy in ((Y, 1), (0.0, -1)):
            angle(p, (sx * X, y, 0.0), (sx * X, y, H), (-sx, 0, 0), (0, sy, 0))
            fx, fy = sx * (X - 0.055), y + sy * 0.06
            p.box((fx, fy, 0.007), (0.15, 0.115, 0.014), "iron_edge", 0.003)
            for k in (-1, 1):
                rivet(p, fx + k * 0.055 * sx, fy + sy * 0.035, 0.014, None, 0.011, "bare")
    # The head: channels all round, corner plates and their rivets.
    for y, sy in ((Y, 1), (0.0, -1)):
        # (Each iron 2 mm proud of the one it crosses: faces in one plane would bake black and flicker.)
        angle(p, (-X, y - 0.002, H), (X, y - 0.002, H), (0, 0, -1), (0, sy, 0))
        for sx in (-1, 1):
            f, t = ("f", y - 0.006) if sy > 0 else ("b", y + 0.006)
            a = (sx * X, H)
            pts = [(a[0], a[1]), (a[0], a[1] - 0.24), (a[0] - sx * 0.075, a[1] - 0.24), (a[0] - sx * 0.24, a[1] - 0.075), (a[0] - sx * 0.24, a[1])]
            pts = pts if sx < 0 else pts[::-1]
            if sy > 0:
                prism(p, pts, y - 0.006, y, "iron_edge")
                # The top right plate carries the lamp: its rivets keep clear of it.
                for rx, rz in ((0.04, 0.215), (0.20, 0.04), (0.145, 0.04), (0.125, 0.125)) if sx < 0 else ((0.04, 0.222), (0.205, 0.035)):
                    rivet(p, a[0] - sx * rx, t, a[1] - rz, f)
    for sx in (-1, 1):
        o = sx * (X + 0.002)
        angle(p, (o, Y - 0.004, H + 0.002), (o, 0.0, H + 0.002), (0, 0, -1), (-sx, 0, 0), POST - 0.004)
        # Each side: a rail at the knee, and a cross of flat bar over it, bolted where it crosses.
        angle(p, (o, Y - 0.002, 0.42), (o, 0.0, 0.42), (0, 0, -1), (-sx, 0, 0), 0.055, 0.008)
        inner = sx * (X - IRON - 0.004)
        for z0, z1 in ((0.46, 1.52), (1.60, 2.64)):
            bar(p, (inner, Y + 0.05, z0), (inner, -0.05, z1), 0.034, 0.006, "x")
            bar(p, (inner - sx * 0.006, Y + 0.05, z1), (inner - sx * 0.006, -0.05, z0), 0.034, 0.006, "x")
            rivet(p, inner - sx * 0.009, Y / 2, (z0 + z1) / 2, "l" if sx > 0 else "r", 0.012)
        angle(p, (o, Y - 0.002, 1.59), (o, 0.0, 1.59), (0, 0, -1), (-sx, 0, 0), 0.055, 0.008)
        for y in (Y + 0.035, -0.035):
            for z in (0.39, 1.56, 0.80, 2.05, 2.40):
                rivet(p, sx * (X + (0.002 if z in (0.39, 1.56) else 0.0)), y, z, "r" if sx > 0 else "l", 0.0085)
    # The back: two rails and one long cross, behind the crate's way.
    for z in (0.42, 1.59):
        angle(p, (-X, -0.001, z + 0.003), (X, -0.001, z + 0.003), (0, 0, -1), (0, -1, 0), 0.053, 0.008)
    bar(p, (-X + 0.05, -0.018, 0.46), (X - 0.05, -0.018, 1.53), 0.040, 0.006, "y")
    bar(p, (-X + 0.05, -0.025, 1.53), (X - 0.05, -0.025, 0.46), 0.040, 0.006, "y")
    bar(p, (-X + 0.05, -0.018, 1.63), (X - 0.05, -0.018, 2.66), 0.040, 0.006, "y")
    bar(p, (-X + 0.05, -0.025, 2.66), (X - 0.05, -0.025, 1.63), 0.040, 0.006, "y")
    for z in (0.995, 2.145):
        rivet(p, 0.0, -0.028, z, "f", 0.014)
    # The measure: a brass strip up the front of the right post, a pointed tooth at each notch, a short nick between.
    x0, x1 = X - 0.066, X - 0.014
    p.slab((x0, Y - 0.004, 0.36), (x1, Y, 2.46), "brass", 0.001)
    for z in NOTCHES:
        tooth = [(x0 - 0.052, z), (x0 + 0.004, z - 0.026), (x1 + 0.006, z - 0.026), (x1 + 0.006, z + 0.026), (x0 + 0.004, z + 0.026)]
        prism(p, tooth, Y - 0.011, Y - 0.003, "brass")
        rivet(p, (x0 + x1) / 2 + 0.006, Y - 0.011, z, "f", 0.009, "bare")
        if z < 2.2:
            for k in (1, 2, 3, 4):
                p.slab((x0, Y - 0.0065, z + 0.07 * k - 0.002), (x0 + (0.026 if k != 2 else 0.026), Y - 0.004, z + 0.07 * k + 0.002), "iron", 0.0)
    # The winch's two cheeks on the left posts, their bearings, the pawl that rides the toothed wheel.
    for y0, y1 in ((-0.846, -0.834), (-0.066, -0.054)):
        cheek = [(-X + 0.012, 0.76), (-X + 0.075, 0.76), (WINCH_X + 0.045, WINCH_Z - 0.05), (WINCH_X + 0.06, WINCH_Z), (WINCH_X + 0.045, WINCH_Z + 0.05), (-X + 0.075, 1.28), (-X + 0.012, 1.28)]
        prism(p, cheek, y0, y1, "iron_edge")
        for z in (0.80, 0.88, 1.16, 1.24):
            rivet(p, -X + 0.045, y0, z, "f", 0.010)
        p.lathe([(0.044, 0.0), (0.044, 0.010), (0.034, 0.016), (0.0165, 0.016)], "bare", 16, T(WINCH_X, y0, WINCH_Z) @ R(90, "X"))
    # (Its tip rides 2 mm over the teeth: the wheel turns under it through every angle.)
    pawl = [(WINCH_X - 0.145, 1.225), (WINCH_X - 0.118, 1.215), (WINCH_X - 0.022, 1.190), (WINCH_X - 0.030, 1.212), (WINCH_X - 0.118, 1.243), (WINCH_X - 0.140, 1.245)]
    prism(p, pawl, -0.822, -0.806, "red")
    p.lathe([(0.013, 0.0), (0.013, 0.036), (0.0, 0.036)], "bare", 10, T(WINCH_X - 0.130, -0.800, 1.230) @ R(90, "X"))
    # The winch's cable, up past the frame into the ceiling, and the two collars there.
    p.tube([(WINCH_X - 0.058, CRATE_Y, WINCH_Z), (WINCH_X - 0.058, CRATE_Y, CEILING)], 0.0065, "cable", 6)
    for x, r in ((0.0, 0.085), (WINCH_X - 0.058, 0.045)):
        prof = [(r * 0.55, 0.0), (r * 0.62, -0.040), (r, -0.034), (r * 1.05, -0.014), (r * 1.9, -0.012), (r * 1.9, 0.0)]
        p.lathe([(a, z) for a, z in reversed(prof)][::-1][::-1], "iron_edge", 20, T(x, CRATE_Y, CEILING), True, False)
        for k in range(4):
            a = TAU * (k + 0.5) / 4
            p.lathe([(0.0, -0.007), (0.005, -0.006), (0.009, 0.001)], "rivet", 8, T(x + math.cos(a) * r * 1.5, CRATE_Y + math.sin(a) * r * 1.5, CEILING - 0.012), True, False)
    # The bell for the top notch, on a bracket at the head of the left post.
    bx, by, bz = -X + 0.30, Y - 0.075, H - 0.055
    p.tube([(bx, Y, H - 0.03), (bx, by, H - 0.03)], 0.008, "iron_edge", 8)
    p.lathe([(0.070, -0.105), (0.074, -0.098), (0.060, -0.075), (0.050, -0.040), (0.040, -0.016), (0.020, -0.003), (0.0, 0.0)], "brass", 20, T(bx, by, bz + 0.012), True, False)
    p.lathe([(0.0, -0.022), (0.034, -0.026), (0.044, -0.045), (0.054, -0.078), (0.064, -0.098), (0.070, -0.105)], "brass", 20, T(bx, by, bz + 0.012), True, False)
    p.lathe([(0.0, -0.128), (0.012, -0.122), (0.015, -0.112), (0.010, -0.102), (0.004, -0.095), (0.004, -0.02)], "iron", 10, T(bx, by, bz + 0.012))
    return done(p)


def winch():
    """What a haul turns: the shaft, the cable drum, the toothed wheel and the crank in front."""
    p = Piece("winch")
    f = R(90, "X")                     # z of a lathe to the front (-y)
    p.lathe([(0.016, -0.445), (0.016, 0.52), (0.012, 0.525), (0.0, 0.525)], "bare", 12, f)
    # The drum: its girth is a notch. Laid cable on it, two flanges.
    r = 0.35 / TAU
    prof = [(0.020, -0.30), (0.095, -0.30), (0.098, -0.296), (0.098, -0.286), (0.095, -0.282), (r - 0.004, -0.282)]
    n = 26
    for k in range(n):
        z = -0.27 + 0.54 * k / (n - 1)
        prof += [(r - 0.004, z - 0.010), (r + 0.003, z)]
    prof += [(r - 0.004, 0.282), (0.095, 0.282), (0.098, 0.286), (0.098, 0.296), (0.095, 0.30), (0.020, 0.30)]
    p.lathe(prof[:6], "iron_edge", 20, f, True, False)
    p.lathe(prof[5:-5], "cable", 14, f, True, False)
    p.lathe(prof[-6:], "iron_edge", 20, f, True, False)
    # The toothed wheel, inside the front cheek: 16 slanted teeth.
    teeth = []
    for k in range(16):
        a = TAU * k / 16
        for da, rr in ((0.0, 0.168), (0.05, 0.166), (0.33, 0.140)):
            teeth.append((math.cos(a + da) * rr, math.sin(a + da) * rr))
    prism(p, teeth, -0.353, -0.337, "iron_edge")
    p.lathe([(0.052, 0.352), (0.050, 0.362), (0.017, 0.362)], "bare", 16, f, True, False)
    for k in range(5):
        a = TAU * k / 5
        p.lathe([(0.023, 0.3535), (0.0, 0.3535)], "void", 12, T(math.cos(a) * 0.092, 0, math.sin(a) * 0.092) @ f, True, False)
    # The crank: a forged arm, a square boss with its nut, a turned wooden grip.
    p.box((0, -0.478, 0), (0.062, 0.030, 0.062), "iron_edge", 0.006, 2)
    p.lathe([(0.021, 0.492), (0.021, 0.505), (0.0, 0.505)], "bare", 6, f, False)
    p.add([(x * (0.021 if z < 0.1 else 0.014), -0.478 + y * 0.010, z) for z in (0.020, 0.200) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))],
          [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], "red")
    p.lathe([(0.0, 0.462), (0.024, 0.463), (0.026, 0.478), (0.024, 0.493), (0.0, 0.494)], "red", 14, T(0, 0, 0.200) @ f)
    p.lathe([(0.012, 0.492), (0.017, 0.498), (0.021, 0.530), (0.020, 0.565), (0.017, 0.592), (0.010, 0.600), (0.0, 0.600)], "grip", 14, T(0, 0, 0.200) @ f)
    return done(p)


def crate():
    p = Piece("crate")
    h, z0, z1 = CRATE_W / 2, -CRATE_H, -0.105
    tone = ("plank_a", "plank_b", "plank_c")
    # What shows between the planks is dark.
    p.slab((-h + 0.034, -h + 0.034, z0 + 0.02), (h - 0.034, h - 0.034, z1 - 0.02), "void")
    rows, gap = 4, 0.010
    ph = (z1 - z0 - gap * (rows - 1)) / rows
    for side in range(4):
        q = R(90 * side, "Z")
        for k in range(rows):
            a = z0 + k * (ph + gap)
            sag = (p.rng.random() - 0.5) * 0.006
            p.box((0, -h + 0.024, a + ph / 2), (CRATE_W - 0.052, 0.018, ph + sag), tone[(k * 2 + side) % 3], 0.003, 1, q @ R((p.rng.random() - 0.5) * 0.8, "Y"))
        # The frame of battens on each side: top, foot, and a slant between.
        for z in (z0 + 0.036, z1 - 0.036):
            p.box((0, -h + 0.0085, z), (CRATE_W - 0.09, 0.016, 0.062), "batten", 0.003, 1, q)
        L, hgt = CRATE_W - 0.13, (z1 - z0) - 0.15
        p.box((0, 0, 0), (math.hypot(L, hgt), 0.0145, 0.056), "batten", 0.003, 1, q @ T(0, -h + 0.0085, (z0 + z1) / 2) @ R(-math.degrees(math.atan2(hgt, L)) * (1 if side % 2 == 0 else -1), "Y"))
        for sx in (-1, 1):
            for z in (z0 + 0.036, z1 - 0.036):
                for dx in (0.10, 0.16):
                    p.lathe([(0.0055, 0.0), (0.004, 0.002), (0.0, 0.0025)], "bare", 6, q @ T(sx * (h - dx), -h + 0.0005, z) @ R(90, "X"))
    # Corner posts shod in iron, top and foot.
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box((sx * (h - 0.024), sy * (h - 0.024), (z0 + z1) / 2), (0.047, 0.047, z1 - z0), "batten", 0.004)
            for z in (z0 + 0.035, z1 - 0.035):
                p.box((sx * (h - 0.0245), sy * (h - 0.0245), z), (0.053, 0.053, 0.074), "iron_edge", 0.004)
    # The lid, and the pointer at the crate's foot that reads the brass measure.
    for k in range(5):
        w = (CRATE_W - 0.012) / 5
        p.box((-h + 0.006 + w * (k + 0.5), 0, z1 + 0.008), (w - 0.007, CRATE_W - 0.012, 0.017), tone[(k + 1) % 3], 0.003)
    for sy in (-1, 1):
        p.box((0, sy * 0.19, z1 + 0.022), (CRATE_W - 0.05, 0.06, 0.014), "batten", 0.003)
    prism(p, [(h - 0.02, z0), (h + 0.082, z0 + 0.001), (h - 0.02, z0 + 0.034)], -h - 0.004, -h + 0.004, "brass")
    # The sling: an eye at each corner, four rods to one ring under the chain.
    for sx in (-1, 1):
        for sy in (-1, 1):
            a = (sx * (h - 0.05), sy * (h - 0.05), z1 + 0.030)
            p.box((a[0], a[1], z1 + 0.018), (0.056, 0.056, 0.008), "iron_edge", 0.002)
            p.tube([a, (sx * 0.020, sy * 0.020, -0.022)], 0.0072, "bare", 6)
            p.lathe([(0.013, -0.008), (0.015, 0.0), (0.010, 0.010), (0.0, 0.013)], "bare", 8, T(*a))
    p.ring((0, 0, -0.012), (0, 1, 0), 0.026, 0.0085, "bare", 16, 7)
    return done(p)


def link():
    """One link, 0.10 m from the next: its wire ends lie inside its neighbours'."""
    p = Piece("link")
    half, r, wire = 0.0375, 0.0195, 0.0075
    pts = []
    for k in range(5):
        a = PI * k / 4
        pts.append((math.cos(a) * r, 0, half + math.sin(a) * r))
    for k in range(5):
        a = PI + PI * k / 4
        pts.append((math.cos(a) * r, 0, -half + math.sin(a) * r))
    p.tube(pts, wire, "bare", 6, 0.0, 4, True)
    return done(p)


def tag():
    """A stamped tag, pale so that the view can tint it; its hole is the origin."""
    p = Piece("tag")
    w, top, low, cut = 0.030, 0.012, -0.088, 0.013
    out = [(-w, low + 0.004), (-w + 0.004, low), (w - 0.004, low), (w, low + 0.004), (w, top - cut), (w - cut, top), (-w + cut, top), (-w, top - cut)]
    prism(p, out, -0.0025, 0.0025, "tag")
    for s in (1, -1):
        q = R(0 if s > 0 else 180, "Z")
        p.lathe([(0.0085, 0.0024), (0.0080, 0.0042), (0.0048, 0.0042)], "tag_rim", 12, q @ R(90, "X"), True, False)
        p.lathe([(0.0048, 0.0032), (0.0, 0.0032)], "void", 12, q @ R(90, "X"), True, False)
        for a, b in (((-w + 0.005, low + 0.005), (w - 0.005, low + 0.0075)), ((-w + 0.005, -0.0205), (w - 0.005, -0.018))):
            p.slab((a[0], -0.0035, a[1]), (b[0], -0.002, b[1]), "tag_rim", 0.0, 1, q)
    return done(p)


def pit():
    """A kerb of worn plate round a black well."""
    p = Piece("pit")
    x, y0, y1, t, h = 0.405, CRATE_Y - 0.352, CRATE_Y + 0.352, 0.075, 0.105
    # Both closed all round: an open skin's faces can end up turned away.
    p.slab((-x - 0.004, y0 - 0.004, 0.0), (x + 0.004, y1 + 0.004, 0.006), "void")
    # Each side: a sloped outer face, a flat top, a dark face down into the well.
    o = t + 0.02
    ring = lambda e, z: [(-x - e, y0 - e, z), (x + e, y0 - e, z), (x + e, y1 + e, z), (-x - e, y1 + e, z)]
    rows = [ring(min(o, 0.075), 0.0), ring(0.066, h - 0.010), ring(0.058, h), ring(0.006, h), ring(0.0, h - 0.006), ring(0.0, 0.0)]
    # One closed skin, its faces wound outward; finish() joins nothing, so the rows share their corners here.
    skin = {}
    verts = [p.bm.verts.new(v) for row in rows for v in row]
    for i in range(len(rows)):
        j = (i + 1) % len(rows)
        paint = "void" if i >= 4 else ("iron_edge" if i in (1, 3) else "kerb")
        m = skin.setdefault(paint, p._mat(paint))
        for k in range(4):
            l = (k + 1) % 4
            f = p.bm.faces.new([verts[i * 4 + k], verts[i * 4 + l], verts[j * 4 + l], verts[j * 4 + k]])
            f.material_index = m
    # Corner straps and bolts on the top, and tread bars across the front one where feet stand.
    for sx in (-1, 1):
        for y, sy in ((y0, -1), (y1, 1)):
            p.box((sx * (x + 0.032), y + sy * 0.032, h + 0.002), (0.085, 0.085, 0.006), "iron_edge", 0.002)
            rivet(p, sx * (x + 0.032), y + sy * 0.032, h + 0.005, None, 0.011, "bare")
    for k in range(13):
        p.box((-0.33 + 0.055 * k, y0 - 0.032, h + 0.0015), (0.030, 0.006, 0.004), "bare", 0.001, 1, T(0, 0, 0))
    return done(p)


PIECES = {"tag": (tag, 128), "link": (link, 64), "crate": (crate, 512), "winch": (winch, 512), "pit": (pit, 512), "frame": (frame, 1024)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
