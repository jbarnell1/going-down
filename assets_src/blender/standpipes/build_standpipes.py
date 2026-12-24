"""The standpipes: a cast-iron garden standpipe, its valve wheel, and the pump chest three of them hold shut.

Looks only. Frames (client/dangers/standpipes_view.gd stands them): +Z up, the front along -Y (Godot +Z). The pipe stands
on 0 about its own axis, its valve's axle at AXLE and the mouth of its spout at MOUTH. The wheel's origin is on its axle and
it turns about y. The chest's back is at y = 0, its shelf's top at SHELF; three pipes climb its front from thick to thin,
as the lid's drawing has them. The lid's origin is its hinge, on the chest's top back edge, and its top is flat and bare
where the view draws the sign. The padlock's origin is in the middle of its shackle; it hangs in the chest's staple at LOCK.
Out: godot/assets/props/standpipes/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/standpipes/build_standpipes.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, run  # noqa: E402
from shapes import R, T, ball  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "standpipes")
PI, TAU = math.pi, math.tau

TALL = 1.05                       # the standpipe
AXLE = (0.0, -0.09, 0.92)
MOUTH = (0.0, -0.17, 0.62)
W, D, H = 0.80, 0.50, 0.72        # the chest without its lid
LID = 0.06
SHELF = 0.49
LOCK = (0.0, -D - 0.03, 0.62)

kit.PAINTS.update({
    "cast": ("#737a58", 0.14, 0.75, "#7a4528", 0.60),
    "cast_dark": ("#45472f", 0.12, 0.45, "#6b3c24", 0.60),
    "rust": ("#6f3f26", 0.22, 0.30, "#3f2618", 0.55),
    "rust_wet": ("#4e2f1f", 0.18, 0.15, "#26261a", 0.55),
    "brass": ("#a98645", 0.10, 0.40, "#5a6248", 0.40),
    "wheel": ("#9a3324", 0.12, 0.80, "#5a3524", 0.45),
    "head": ("#b23a28", 0.12, 0.70, "#5f3524", 0.45),
    "cream": ("#d8cfae", 0.10, 0.60, "#7a5236", 0.45),
    "stone": ("#77766a", 0.14, 0.20, "#4b5338", 0.60),
    "moss": ("#56663a", 0.20, 0.0, "#39472a", 0.40),
    "plate": ("#575a3c", 0.13, 0.80, "#6e4129", 0.55),
    "plate_in": ("#474736", 0.10, 0.20, "#5a3a26", 0.55),
    "lid": ("#45472f", 0.12, 0.45, "#5e3a26", 0.40),
    "rivet": ("#6c6b52", 0.08, 0.80, "#6e4129", 0.40),
    "shackle": ("#7d8382", 0.10, 0.40, "#6b4a33", 0.40),
    "void": ("#0e0f0e", 0.02, 0.0, "#0e0f0e", 0.0),
})


def done(p):
    return finish(p, None, False)


def up(x, y, z):
    return T(x, y, z)


def fore(x, y, z):
    """A lathe's z becomes the front (-Y)."""
    return T(x, y, z) @ R(90, "X")


def bolt(p, xf, r=0.011, h=0.008, paint="rivet"):
    p.lathe([(r, 0.0), (r, h), (0.0, h * 1.25)], paint, 6, xf, False)


def rivet(p, x, y, z, front=True, r=0.0085, xf=None):
    m = fore(x, y, z) if front else up(x, y, z)
    p.lathe([(r, 0.0), (r * 0.75, r * 0.45), (0.0, r * 0.65)], "rivet", 8, (xf @ m) if xf is not None else m)


def pipe():
    p = Piece("pipe")
    # A square stone sunk in the ground, moss along one side, and the foot bolted to it.
    p.slab((-0.130, -0.130, 0.0), (0.130, 0.130, 0.046), "stone", 0.010, 2)
    rnd = random.Random("moss")
    for i in range(16):
        a = rnd.uniform(0.5, 3.6)
        q = max(abs(math.cos(a)), abs(math.sin(a)))
        ball(p, (0.112 * math.cos(a) / q, 0.112 * math.sin(a) / q, 0.045), [rnd.uniform(0.016, 0.034) * f for f in (1.1, 1.0, 0.32)], "moss", seg=9, rows=5)
    p.lathe([(0.096, 0.044), (0.096, 0.058), (0.090, 0.064), (0.066, 0.068), (0.058, 0.090), (0.053, 0.120)], "cast", 24)
    for k in range(6):
        a = TAU * (k + 0.5) / 6
        bolt(p, up(0.080 * math.cos(a), 0.080 * math.sin(a), 0.062))
    # The barrel: three cast bands, a slight taper, a socket under the head.
    prof = [(0.052, 0.110), (0.050, 0.250), (0.058, 0.254), (0.062, 0.264), (0.058, 0.274), (0.050, 0.278), (0.049, 0.500), (0.060, 0.506), (0.064, 0.520),
            (0.064, 0.544), (0.060, 0.558), (0.049, 0.564), (0.049, 0.790), (0.062, 0.798), (0.070, 0.812), (0.070, 0.828)]
    p.lathe(prof, "cast", 24, None, True, False)
    # The head: an octagonal chamber, its lid with a domed cap and an acorn.
    p.lathe([(0.070, 0.826), (0.068, 0.840), (0.068, 0.960), (0.074, 0.966), (0.074, 0.980), (0.060, 0.990), (0.044, 1.004), (0.024, 1.014), (0.013, 1.018), (0.011, 1.024),
             (0.016, 1.030), (0.016, 1.037), (0.009, 1.045), (0.0, 1.050)], "head", 24)
    # A cream band round the shoulder, so that a lamp finds it among the trees.
    p.lathe([(0.0700, 0.796), (0.0735, 0.800), (0.0735, 0.832), (0.0700, 0.836)], "cream", 24, None, True, False)
    p.lathe([(0.0745, 0.964), (0.0765, 0.967), (0.0765, 0.979), (0.0745, 0.982)], "cream", 24, None, True, False)
    for k in range(8):
        a = TAU * (k + 0.5) / 8
        p.lathe([(0.0055, 0.0), (0.0055, 0.112)], "head", 6, up(0.068 * math.cos(a), 0.068 * math.sin(a), 0.844), True, False)
    # The valve's bonnet: a flange on the head, a gland nut, the stem the wheel is on.
    p.lathe([(0.044, 0.050), (0.044, 0.066), (0.040, 0.070), (0.026, 0.071), (0.026, 0.078)], "cast_dark", 20, fore(0, 0, AXLE[2]))
    for k in range(4):
        a = TAU * (k + 0.5) / 4
        bolt(p, fore(0.034 * math.cos(a), -0.066, AXLE[2] + 0.034 * math.sin(a)), 0.0065, 0.006)
    p.lathe([(0.019, 0.070), (0.019, 0.084), (0.0, 0.085)], "brass", 6, fore(0, 0, AXLE[2]), False)
    p.lathe([(0.0075, 0.080), (0.0075, 0.106), (0.0, 0.107)], "shackle", 10, fore(0, 0, AXLE[2]))
    # The spout: a neck out of the middle band, over and down, a lipped mouth, and a hook to hang a pail on.
    z = MOUTH[2]
    p.lathe([(0.036, 0.040), (0.036, 0.058), (0.030, 0.064)], "cast_dark", 16, fore(0, 0, z + 0.064))
    p.tube([(0, -0.050, z + 0.064), (0, -0.095, z + 0.074), (0, -0.138, z + 0.080), (0, MOUTH[1], z + 0.052), (0, MOUTH[1], z + 0.006)], [0.024, 0.023, 0.023, 0.023, 0.024], "cast", 14, 0.034, 5, False, False)
    p.ring((0, MOUTH[1], z + 0.006), (0, 0, 1), 0.0235, 0.0065, "cream", 18, 8)
    p.lathe([(0.0, z + 0.012), (0.021, z + 0.012)], "void", 14, up(0, MOUTH[1], 0), False, False)
    p.tube([(0, -0.130, z + 0.100), (0, -0.142, z + 0.122), (0, -0.160, z + 0.118), (0, -0.166, z + 0.104)], [0.0045] * 4, "shackle", 6, 0.008, 3)
    # Where it has dripped for years: a wet hollow in the stone.
    p.lathe([(0.032, 0.0462), (0.026, 0.0466), (0.0, 0.0466)], "rust_wet", 14, up(0.0, -0.100, 0.0), False, False)
    return done(p)


def valve():
    """The wheel: a round rim with ten finger swells, five bent spokes, a hub and its nut."""
    p = Piece("valve")
    p.ring((0, 0, 0), (0, 1, 0), 0.0840, 0.0100, "wheel", 40, 9)
    for k in range(10):
        a = TAU * (k + 0.5) / 10
        ball(p, (0.0865 * math.cos(a), 0.0, 0.0865 * math.sin(a)), (0.0125, 0.0112, 0.0125), "wheel", seg=9, rows=6)
    for k in range(5):
        a = TAU * (k + 0.25) / 5
        c, s = math.cos(a), math.sin(a)
        p.tube([(0.012 * c, 0.004, 0.012 * s), (0.046 * c, 0.010, 0.046 * s), (0.083 * c, 0.0, 0.083 * s)], [0.0085, 0.0070, 0.0080], "wheel", 7, 0.020, 3)
    p.lathe([(0.019, -0.012), (0.021, -0.006), (0.021, 0.010), (0.016, 0.015), (0.0, 0.015)], "wheel", 18, fore(0, 0, 0))
    p.lathe([(0.0115, 0.013), (0.0115, 0.022), (0.0, 0.024)], "brass", 6, fore(0, 0, 0), False)
    return done(p)


def chest():
    p = Piece("chest")
    hw, t = W / 2, 0.014
    # Four feet, a floor, four plates, a folded lip round the top.
    for sx in (-1, 1):
        for y in (-0.05, -D + 0.05):
            p.lathe([(0.030, 0.0), (0.030, 0.012), (0.018, 0.018), (0.018, 0.050)], "cast_dark", 10, up(sx * (hw - 0.055), y, 0.0))
    z0 = 0.045
    p.slab((-hw + t, -D + t, z0), (hw - t, -t, z0 + 0.012), "plate_in")
    p.slab((-hw, -D, z0), (hw, -D + t, H - 0.002), "plate", 0.003)
    p.slab((-hw, -t, z0), (hw, 0.0, H - 0.002), "plate", 0.003)
    for sx in (-1, 1):
        p.slab((sx * hw, -D + 0.002, z0), (sx * (hw - t), -0.002, H - 0.002), "plate", 0.003)
    e = 0.026
    for a, b in (((-hw + 0.002, -D + 0.002, H - 0.010), (hw - 0.002, -D + e, H)), ((-hw + 0.002, -e, H - 0.010), (hw - 0.002, -0.002, H)),
                 ((-hw + 0.002, -D + e, H - 0.0101), (-hw + e, -e, H - 0.0001)), ((hw - e, -D + e, H - 0.0101), (hw - 0.002, -e, H - 0.0001))):
        p.slab(a, b, "plate_in", 0.002)
    # Angle iron up the corners and round the foot, riveted.
    for sx in (-1, 1):
        for y, d in ((-D, -1), (0.0, 1)):
            if d < 0:
                p.slab((sx * (hw + 0.004), y - 0.005, z0 - 0.004), (sx * (hw - 0.042), y + 0.002, H - 0.012), "plate", 0.002)
            p.slab((sx * (hw + 0.005), y, z0 - 0.004), (sx * (hw - 0.002), y - d * 0.042, H - 0.012), "plate", 0.002)
        for k in range(8):
            z = 0.085 + 0.082 * k
            rivet(p, sx * (hw - 0.020), -D - 0.004, z)
        for k in range(8):
            for y in (-D + 0.024, -0.024):
                p.lathe([(0.0085, 0.0), (0.0064, 0.0038), (0.0, 0.0055)], "rivet", 8, T(sx * (hw + 0.004), y, 0.085 + 0.082 * k) @ R(90 * sx, "Y"))
    p.slab((-hw + 0.040, -D - 0.005, z0 - 0.004), (hw - 0.040, -D + 0.002, z0 + 0.034), "plate", 0.002)
    for k in range(9):
        rivet(p, -0.32 + 0.08 * k, -D - 0.004, z0 + 0.015)
    # The shelf the things lie on.
    p.slab((-hw + t, -D + t, SHELF - 0.012), (hw - t, -t, SHELF), "plate_in")
    # Three pipes up the front into their collars, thick to thin, as the lid has them.
    for x, r in ((-0.215, 0.040), (0.0, 0.023), (0.185, 0.011)):
        y, top = -D - r * 0.72 - 0.004, 0.430
        p.lathe([(r, 0.0), (r, top)], "rust", 16 if r > 0.02 else 10, up(x, y, 0.0), True, False)
        p.lathe([(r + 0.012, 0.0), (r + 0.012, 0.010), (r + 0.002, 0.016)], "cast_dark", 16, up(x, y, 0.0), True, False)
        # The collar: a boss on the plate that the pipe turns into.
        ball(p, (x, y, top), r * 1.06, "rust", seg=14, rows=8)
        p.lathe([(r + 0.016, 0.0), (r + 0.016, 0.008), (r + 0.004, 0.013), (r * 1.02, 0.020), (r * 1.02, r * 0.72 + 0.006)], "cast_dark", 18, fore(x, -D, top), True, False)
        for k in range(4):
            a = TAU * (k + 0.5) / 4
            bolt(p, fore(x + (r + 0.009) * math.cos(a), -D - 0.008, top + (r + 0.009) * math.sin(a)), 0.0048, 0.004)
        # A saddle holding it, half way.
        p.ring((x, y, 0.235), (0, 0, 1), r + 0.0015, 0.0045, "rivet", 18, 6, 2.2)
        for s in (-1, 1):
            p.slab((x + s * (r - 0.002), -D - 0.006, 0.225), (x + s * (r + 0.026), -D + 0.001, 0.245), "rivet", 0.002)
            rivet(p, x + s * (r + 0.015), -D - 0.005, 0.235, r=0.0055)
    # The staple the lock hangs in, on its plate.
    p.slab((-0.050, -D - 0.006, LOCK[2] - 0.055), (0.050, -D + 0.001, LOCK[2] + 0.045), "cast_dark", 0.003)
    for sx in (-1, 1):
        for sz in (-0.042, 0.032):
            rivet(p, sx * 0.038, -D - 0.005, LOCK[2] + sz, r=0.0065)
    p.tube([(0.0, -D - 0.002, LOCK[2] + 0.012), (0.0, -D - 0.036, LOCK[2] + 0.012), (0.0, -D - 0.036, LOCK[2] + 0.036), (0.0, -D - 0.002, LOCK[2] + 0.036)], [0.005] * 4, "shackle", 8, 0.010, 3)
    # Moss where the foot has stood in the wet.
    rnd = random.Random("foot")
    for k in range(16):
        ball(p, (rnd.uniform(-0.36, 0.36), -D - 0.003, z0 + rnd.uniform(-0.006, 0.010)), [rnd.uniform(0.014, 0.030) * f for f in (1.5, 0.25, 0.6)], "moss", seg=8, rows=5)
    return done(p)


def lid():
    p = Piece("lid")
    hw, d = W / 2 + 0.010, D + 0.020
    p.slab((-hw, -d, 0.012), (hw, 0.0, LID), "lid", 0.006, 2)
    # Its skirt hangs over the plates; underneath it is hollow and dark.
    p.slab((-hw + 0.024, -d + 0.024, 0.004), (hw - 0.024, -0.024, 0.014), "plate_in")
    p.slab((-hw, -d, 0.001), (hw, -d + 0.008, 0.020), "lid", 0.002)
    # Rivets round the very edge, clear of the drawing (0.68 by 0.40 in the middle).
    for k in range(8):
        x = -hw + 0.030 + (2 * hw - 0.060) * k / 7
        for y in (-0.022, -d + 0.022):
            p.lathe([(0.0080, 0.0), (0.0060, 0.0030), (0.0, 0.0042)], "rivet", 8, up(x, y, LID - 0.0004))
    for k in range(1, 5):
        for sx in (-1, 1):
            p.lathe([(0.0080, 0.0), (0.0060, 0.0030), (0.0, 0.0042)], "rivet", 8, up(sx * (hw - 0.022), -0.022 - (d - 0.044) * k / 5, LID - 0.0004))
    # Two hinge barrels along its back, and the hasp that comes down over the staple.
    for x in (-0.25, 0.25):
        p.lathe([(0.0, -0.055), (0.0095, -0.055), (0.0095, 0.055), (0.0, 0.055)], "cast_dark", 10, T(x, 0.004, 0.006) @ R(90, "Y"))
        p.slab((x - 0.050, -0.012, LID - 0.054), (x + 0.050, 0.004, LID - 0.012), "cast_dark", 0.002)
    p.slab((-0.034, -d - 0.008, 0.004), (0.034, -d + 0.001, 0.046), "cast_dark", 0.003)
    for sx in (-1, 1):
        rivet(p, sx * 0.022, -d - 0.007, 0.030, r=0.006)
        # The hasp's two bars, one each side of the staple, and the bar under it.
        p.slab((sx * 0.012, -d - 0.010, -0.100), (sx * 0.026, -d - 0.004, 0.012), "cast_dark", 0.002)
    p.slab((-0.026, -d - 0.010, -0.116), (0.026, -d - 0.004, -0.098), "cast_dark", 0.002)
    return done(p)


def padlock():
    p = Piece("padlock")
    # The shackle through the staple, and a round-shouldered brass body with a keyhole cover.
    pts = [(0.025 * math.cos(a), 0.0, 0.004 + 0.027 * math.sin(a)) for a in [PI * k / 10 for k in range(11)]]
    p.tube([(0.025, 0.0, -0.030)] + pts + [(-0.025, 0.0, -0.030)], [0.0066] * 13, "shackle", 9, 0.0, 1)
    out = []
    for k in range(9):
        a = PI * k / 8
        out.append((0.0425 * math.cos(a), -0.040 + 0.020 * math.sin(a)))
    out += [(-0.0425, -0.075), (-0.030, -0.095), (0.030, -0.095), (0.0425, -0.075)]
    n = len(out)
    rings = [(0.92, 0.0150), (1.0, 0.0115), (1.0, -0.0115), (0.92, -0.0150)]
    v = [(x * s, y, -0.058 + (z + 0.058) * s) for s, y in rings for x, z in out]
    f = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(3) for k in range(n)]
    f += [tuple(reversed(range(n))), tuple(range(3 * n, 4 * n))]
    p.add(v, f, "brass", False)
    p.lathe([(0.013, 0.0145), (0.013, 0.0175), (0.0, 0.0190)], "cast_dark", 14, fore(0.0, 0.0, -0.066))
    p.slab((-0.0035, -0.0195, -0.084), (0.0035, -0.0145, -0.066), "cast_dark", 0.001)
    for sx in (-1, 1):
        p.lathe([(0.0034, 0.0145), (0.0024, 0.0165), (0.0, 0.0170)], "shackle", 7, fore(sx * 0.032, 0.0, -0.047))
    return done(p)


PIECES = {"pipe": (pipe, 1024), "valve": (valve, 512), "chest": (chest, 1024), "lid": (lid, 512), "padlock": (padlock, 256)}

if __name__ == "__main__":
    run(PIECES, OUT)
