"""The Playroom's playthings: three big toys older than the room they stand in, of painted tin and turned wood.

The wind-up has a moon for a face and its key for a nose, and tin ducks in a ring on top. The marble run is a night
painted on a board, with four wheels to turn. The chimes are a pull-along toy grown to a table's size.
Measures are client/dangers/playthings_view.gd's. Front at -Y here (the game's +z), feet at z 0, the wall at y 0.
The lamps, the marble's rails, ball and lever, and the chimes' key and studs are the game's. Nothing has a word on it.
Out: godot/assets/props/playthings/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/playthings/build_playthings.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
for d in ("clinic", "playroom"):
    sys.path.insert(0, os.path.join(HERE, "..", d))
import kit  # noqa: E402
from mathutils import Matrix  # noqa: E402
from build_playroom import R, T, disc, plate, star  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "playthings")
PI = math.pi

kit.PAINTS.update({
    "tin_red": ("#b1392f", 0.08, 0.70, "#8c8b84", 0.50),
    "tin_blue": ("#2f5f93", 0.08, 0.70, "#8c8b84", 0.50),
    "tin_green": ("#3f8257", 0.08, 0.70, "#8c8b84", 0.45),
    "tin_yellow": ("#dcae3f", 0.08, 0.70, "#8a7a56", 0.50),
    "tin_cream": ("#e6d9b4", 0.06, 0.60, "#8a7a62", 0.50),
    "moon": ("#ecdca8", 0.05, 0.55, "#8d7a5a", 0.45),
    "cheek": ("#d2705c", 0.06, 0.30, "#8d7a5a", 0.35),
    "line": ("#2c2626", 0.05, 0.10, "#5a4c40", 0.20),
    "night": ("#38568a", 0.10, 0.35, "#4a4a48", 0.45),
    "hill": ("#43707a", 0.10, 0.25, "#4a4a48", 0.40),
    "hill_far": ("#4a6a96", 0.10, 0.25, "#4a4a48", 0.40),
    "cloud": ("#8194b6", 0.08, 0.20, "#4a4a48", 0.35),
    "wood": ("#a87d48", 0.14, 0.40, "#6e5230", 0.45),
    "wood_dark": ("#6f4f30", 0.14, 0.35, "#45311f", 0.45),
    "brass": ("#b59a55", 0.09, 0.45, "#6b5630", 0.40),
    "track": ("#e6decb", 0.04, 0.30, "#a59a80", 0.40),
    "pale": ("#eeeade", 0.04, 0.35, "#bdb7a6", 0.40),
    "rope": ("#c8b48c", 0.12, 0.0, "#8a7a56", 0.35),
    "inside": ("#1b1a1d", 0.05, 0.0, "#1b1a1d", 0.0),
})


def done(p):
    return finish(p, None, False)


def shape(p, outline, at, paint, t=0.004, xf=None):
    """A painted shape laid on a front, a hair proud of it: `at` its middle (x, y, z)."""
    q = T(*at)
    plate(p, outline, t, paint, (xf @ q) if xf else q)


def oval(rx, rz, n=18):
    return [(x * rx, z * rz) for x, z in disc(1.0, n)]


def arc(p, c, r, a0, a1, w, paint, y, n=10):
    """A drawn curve of width w on a front at depth y, from angle a0 to a1 in degrees."""
    pts = [(c[0] + r * math.cos(math.radians(a0 + (a1 - a0) * k / n)), y, c[1] + r * math.sin(math.radians(a0 + (a1 - a0) * k / n))) for k in range(n + 1)]
    p.tube(pts, w, paint, 6)


def duck(p, xf, paint):
    """A stamped tin duck, facing +X, its foot at the origin."""
    body = [(-0.062, 0.002), (-0.052, 0.020), (-0.020, 0.032), (0.022, 0.030), (0.044, 0.016), (0.050, 0.0)]
    secs = []
    for x, r in body:
        secs.append([(x, 0.8 * r * math.cos(2 * PI * k / 10), 0.055 + r * math.sin(2 * PI * k / 10) + (0.016 if x < -0.04 else 0.0)) for k in range(10)])
    p.loft(secs, paint, True, True, xf)
    p.lathe([(0.0, -0.024), (0.017, -0.017), (0.024, 0.0), (0.017, 0.017), (0.0, 0.024)], paint, 10, xf @ T(0.040, 0, 0.098))
    p.loft([[(0.060, y, 0.094 + z) for y, z in ((-0.011, 0), (0, -0.005), (0.011, 0), (0, 0.006))], [(0.084, y, 0.092 + z) for y, z in ((-0.008, 0), (0, -0.002), (0.008, 0), (0, 0.002))]], "tin_yellow", False, True, xf)
    for s in (-1, 1):
        p.lathe([(0.0055, 0.0), (0.0, 0.004)], "line", 6, xf @ T(0.050, s * 0.019, 0.104) @ R(-90 * s, "X"), True, False)


def windup():
    p = Piece("windup")
    w, d, y0 = 1.20, 0.70, -0.35
    # The foot, on four turned balls, and the tin chest with its rolled edges.
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.lathe([(0.020, 0.0), (0.050, 0.012), (0.060, 0.045), (0.046, 0.080), (0.030, 0.090)], "wood_dark", 14, T(sx * 0.50, y0 + sy * 0.26, 0))
    ring = lambda a, b, r, z: [(x, y0 + y, z) for x, y in rounded(a, b, r, 4)]
    p.loft([ring(w, d, 0.09, 0.085), ring(w, d, 0.09, 0.150), ring(w - 0.05, d - 0.05, 0.08, 0.175)], "tin_blue")
    p.loft([ring(1.06, 0.58, 0.07, z) for z in (0.17, 0.93)], "tin_red")
    for z in (0.190, 0.910):
        p.tube([(x, y, z) for x, y, _ in ring(1.068, 0.588, 0.074, 0)], 0.013, "tin_yellow", 8, closed=True)
    p.loft([ring(1.10, 0.62, 0.08, 0.93), ring(w, d, 0.10, 0.955), ring(w, d, 0.10, 0.985), ring(w - 0.04, d - 0.04, 0.09, 0.995)], "tin_blue")
    front = y0 - 0.29
    # Diamonds down both sides of the front, stars at the ends.
    for sx in (-1, 1):
        for k in range(4):
            z = 0.28 + 0.18 * k
            shape(p, [(0, 0.080), (-0.045, 0), (0, -0.080), (0.045, 0)], (sx * 0.455, front - 0.004, z), "tin_cream" if k % 2 else "tin_yellow")
        shape(p, star(0.13), (0, 0, 0), "tin_yellow", 0.004, T(sx * 0.534, y0, 0.55) @ R(90 * sx, "Z"))
    # The moon: a bowed tin face round the key's hole, its eyes half shut.
    m = (0.0, 0.62)
    p.lathe([(0.335, 0.0), (0.335, 0.010), (0.318, 0.020), (0.290, 0.017), (0.200, 0.030), (0.0, 0.038)], "moon", 40, T(m[0], front, m[1]) @ R(90, "X"))
    p.tube([(0.326 * math.cos(2 * PI * k / 36), front - 0.015, m[1] + 0.326 * math.sin(2 * PI * k / 36)) for k in range(36)], 0.011, "tin_yellow", 8, closed=True)
    for s in (-1, 1):
        q = T(s * 0.150, front - 0.030, 0.735) @ R(-7 * s, "Z")
        shape(p, oval(0.062, 0.050), (0, 0, 0), "pale", 0.010, q)
        shape(p, [(x, min(z, 0.004)) for x, z in oval(0.028, 0.034)], (-0.012 * s, -0.004, -0.004), "line", 0.010, q)
        shape(p, [(x, max(z, 0.002)) for x, z in oval(0.066, 0.054)], (0, -0.006, 0.0), "moon", 0.010, q)
        p.tube([(-0.064, -0.008, 0.002), (0.0, -0.011, -0.001), (0.064, -0.008, 0.002)], 0.0045, "line", 6, xf=q)
        for k in range(3):
            p.tube([(s * (0.020 + 0.018 * k), -0.009, 0.0), (s * (0.028 + 0.022 * k), -0.012, -0.022)], 0.003, "line", 5, xf=q)
        arc(p, (s * 0.150, 0.735), 0.090, 62, 118, 0.006, "line", front - 0.026)
        shape(p, oval(0.050, 0.044), (s * 0.205, front - 0.030, 0.560), "cheek", 0.010)
    arc(p, (0.0, 0.600), 0.150, 208, 332, 0.0085, "line", front - 0.033, 14)
    for s in (-1, 1):
        arc(p, (s * 0.150, 0.522), 0.026, 90 - 80 * s, 90 + 60 * s, 0.006, "line", front - 0.028, 6)
    p.lathe([(0.070, 0.026), (0.070, 0.044), (0.052, 0.052), (0.040, 0.044), (0.040, 0.030)], "brass", 22, T(0, front, 0.75) @ R(90, "X"), True, False)
    p.lathe([(0.041, 0.043), (0.0, 0.043)], "inside", 16, T(0, front, 0.75) @ R(90, "X"), False, False)
    # On top: a round stage with six ducks going round it in the open, for whoever works it looks down on them, and in the
    # middle a turned post with a small striped parasol, that hides neither ducks nor face from there.
    el = lambda rx, ry, z, n=40, wob=0.0: [(rx * math.cos(2 * PI * k / n), y0 + ry * math.sin(2 * PI * k / n), z - (wob if k % 2 else 0.0)) for k in range(n)]
    p.loft([el(0.54, 0.29, 0.990), el(0.54, 0.29, 1.012), el(0.525, 0.28, 1.018)], "tin_green")
    p.tube([(x, y, 1.018) for x, y, _ in el(0.40, 0.19, 0.0)], 0.007, "brass", 6, closed=True)
    big = Matrix.Scale(1.45, 4)
    for k in range(6):
        a = 2 * PI * (k + 0.5) / 6
        x, y = 0.40 * math.cos(a), y0 + 0.19 * math.sin(a)
        p.tube([(x, y, 1.014), (x, y, 1.060 + 0.030 * (k % 2))], 0.008, "brass", 7)
        duck(p, T(x, y, 1.022 + 0.030 * (k % 2)) @ R(math.degrees(math.atan2(0.19 * math.cos(a), -0.40 * math.sin(a))), "Z") @ big, "tin_cream" if k % 2 else "tin_yellow")
    p.lathe([(0.034, 1.014), (0.028, 1.09), (0.040, 1.11), (0.028, 1.13), (0.026, 1.24)], "tin_red", 14, T(0, y0, 0), True, False)
    n = 32
    rim, up, top = el(0.230, 0.135, 1.205, n, 0.014), el(0.230, 0.135, 1.222, n), el(0.060, 0.036, 1.286, n)
    for paint, odd in (("tin_red", 0), ("tin_cream", 1)):
        v, f = [], []
        for k in range(n):
            if (k // 2) % 2 != odd:
                continue
            j, b = (k + 1) % n, len(v)
            v += [rim[k], rim[j], up[j], up[k], top[j], top[k], (0.0, y0, 1.298), (0.0, y0, 1.212)]
            f += [(b, b + 1, b + 2, b + 3), (b + 3, b + 2, b + 4, b + 5), (b + 5, b + 4, b + 6), (b + 1, b, b + 7)]
        p.add(v, f, paint, False)
    # The bar the game's three lamps sit on, in cups.
    p.tube([(-0.20, -0.28, 1.280), (0.20, -0.28, 1.280)], 0.012, "brass", 8)
    p.tube([(0.0, -0.28, 1.280), (0.0, y0 + 0.02, 1.262)], 0.010, "brass", 7)
    for k in (-1, 0, 1):
        p.lathe([(0.0, 1.278), (0.030, 1.284), (0.040, 1.298)], "brass", 12, T(k * 0.16, -0.28, 0), False, False)
    return done(p)


def windup_key():
    """The key: a stem and a bow of two rings, big enough for both hands. Its origin is where it turns."""
    p = Piece("windup_key")
    p.tube([(0, 0.060, 0), (0, -0.085, 0)], 0.026, "brass", 14)
    p.lathe([(0.026, 0.0), (0.040, 0.006), (0.040, 0.020), (0.026, 0.026)], "brass", 14, T(0, -0.050, 0) @ R(90, "X"), True, False)
    p.box((0, -0.100, 0), (0.090, 0.034, 0.070), "brass", 0.010, 2)
    for s in (-1, 1):
        p.tube([(s * (0.115 + 0.075 * math.cos(2 * PI * k / 20)), -0.100, 0.080 * math.sin(2 * PI * k / 20)) for k in range(20)], 0.0175, "brass", 9, closed=True)
    return done(p)


def marble():
    p = Piece("marble")
    f = -0.24
    # A foot, two posts, a board between them, and a crest cut like a cloud with a star on it.
    p.box((0, -0.150, 0.045), (1.40, 0.300, 0.090), "wood_dark", 0.014, 2)
    p.slab((-0.655, f, 0.09), (0.655, -0.020, 1.735), "night", 0.004)
    for s in (-1, 1):
        p.box((s * 0.677, -0.130, 0.92), (0.046, 0.236, 1.68), "wood", 0.010, 2)
        p.lathe([(0.022, 1.755), (0.034, 1.766), (0.034, 1.776), (0.018, 1.786), (0.026, 1.796), (0.0, 1.800)], "tin_red", 14, T(s * 0.677, -0.130, 0))
    p.box((0, -0.130, 1.750), (1.32, 0.236, 0.030), "wood", 0.008, 2)
    # The painted night: far hills, near hills, a moon, clouds, stars, kept to where no wheel or rail is.
    def hills(z, amp, freq, ph, paint, y, low=0.12):
        k = 24
        top = [(-0.650 + 1.300 * i / k, z + amp * math.sin(freq * i / k * PI + ph)) for i in range(k + 1)]
        v = [(x, y, h) for x, h in top] + [(x, y, low) for x, _ in top] + [(x, f + 0.002, h) for x, h in top]
        n = k + 1
        p.add(v, [(i + n, i + 1 + n, i + 1, i) for i in range(k)] + [(i, i + 1, i + 1 + 2 * n, i + 2 * n) for i in range(k)], paint, False)
    hills(0.56, 0.060, 3.1, 0.4, "hill_far", f - 0.002)
    hills(0.36, 0.050, 4.3, 2.0, "hill", f - 0.004)
    shape(p, oval(0.095, 0.095, 24), (0.44, f - 0.003, 1.565), "moon", 0.003)
    for x, z, k in ((-0.50, 1.30, 0.8), (0.50, 0.96, 0.9), (-0.52, 0.70, 0.7)):
        shape(p, [(a * (0.115 + 0.018 * math.cos(5 * i * PI / 9)) * k, b * (0.045 + 0.012 * math.cos(5 * i * PI / 9)) * k) for i, (a, b) in enumerate(disc(1.0, 18))], (x, f - 0.003, z), "cloud", 0.003)
    for x, z, r in ((-0.10, 1.60, 0.020), (0.12, 1.42, 0.016), (-0.56, 1.52, 0.018), (0.02, 1.10, 0.015), (0.55, 1.33, 0.020), (-0.12, 0.80, 0.015), (0.12, 0.74, 0.013), (-0.58, 1.02, 0.015)):
        shape(p, star(r, 0.42), (x, f - 0.003, z), "tin_yellow", 0.003)
    # Where each wheel sits: a brass ring let into the board.
    for x, z in ((-0.32, 1.55), (0.32, 1.24), (-0.32, 0.93), (0.32, 0.62)):
        p.ring((x, f - 0.002, z), (0, 1, 0), 0.139, 0.006, "brass", 32, 6)
    # The funnel the ball drops from, the bell, the tray that catches it, and the lever's plate at the right.
    p.lathe([(0.030, 1.700), (0.034, 1.720), (0.066, 1.764), (0.072, 1.764), (0.040, 1.716), (0.036, 1.698)], "brass", 18, T(0, f - 0.080, 0), True, False)
    p.box((0, f - 0.030, 1.722), (0.050, 0.070, 0.014), "brass", 0.003)
    p.lathe([(0.078, 0.0), (0.075, 0.010), (0.058, 0.034), (0.030, 0.048), (0.0, 0.051)], "brass", 24, T(0, f - 0.030, 0.270) @ R(90, "X"), True, False)
    p.lathe([(0.012, 0.0), (0.012, 0.045)], "wood_dark", 10, T(0, f + 0.004, 0.270) @ R(90, "X"), False, False)
    p.lathe([(0.013, 0.050), (0.010, 0.059), (0.0, 0.061)], "tin_red", 10, T(0, f - 0.030, 0.270) @ R(90, "X"), True, False)
    p.slab((-0.660, -0.298, 0.088), (0.660, -0.286, 0.130), "tin_red", 0.004)
    p.slab((-0.660, -0.290, 0.088), (0.660, f, 0.096), "tin_green")
    p.box((0.655, f - 0.010, 1.000), (0.070, 0.024, 0.150), "brass", 0.008, 2)
    p.box((0.655, f - 0.023, 1.020), (0.014, 0.004, 0.090), "inside")
    return done(p)


def marble_turn():
    """A turned wooden wheel with a bent run on its face, from its top to its right; four pegs to turn it by."""
    p = Piece("marble_turn")
    r = 0.13
    p.lathe([(0.050, -0.060), (0.118, -0.060), (r, -0.050), (r, -0.010), (0.122, 0.0), (0.0, 0.0)], "tin_red", 32, R(90, "X"), True)
    p.lathe([(0.104, 0.0), (0.104, 0.003), (0.0, 0.003)], "tin_cream", 28, R(90, "X"), False, False)
    bend = lambda q, k: (r - q * math.cos(k), r - q * math.sin(k))
    n = 10
    # The run: a floor and two lips, open towards the player.
    for q, w, h in ((r, 0.034, 0.012), (r - 0.021, 0.009, 0.030), (r + 0.021, 0.009, 0.030)):
        secs = []
        for i in range(n + 1):
            a = PI / 2 * i / n
            (x0, z0), (x1, z1) = bend(q - w / 2, a), bend(q + w / 2, a)
            secs.append([(x0, 0.0, z0), (x1, 0.0, z1), (x1, -h, z1), (x0, -h, z0)])
        p.loft(secs, "track", False)
    for a in (180, 225, 270):
        x, z = 0.095 * math.cos(math.radians(a)), 0.095 * math.sin(math.radians(a))
        p.lathe([(0.012, 0.0), (0.012, 0.018), (0.008, 0.024), (0.0, 0.025)], "wood", 10, T(x, 0, z) @ R(90, "X"), True, False)
    p.lathe([(0.016, 0.0), (0.014, 0.008), (0.0, 0.010)], "brass", 12, T(-0.020, 0, -0.020) @ R(90, "X"), True, False)
    return done(p)


def chimes():
    p = Piece("chimes")
    y0 = -0.25
    # Two axles with their wheels, four turned legs, a stretcher.
    for sx in (-1, 1):
        x = sx * 0.55
        p.tube([(x, -0.035, 0.115), (x, -0.465, 0.115)], 0.014, "brass", 9)
        for y in (-0.055, -0.445):
            q = T(x, y, 0.115) @ R(90, "X")
            p.lathe([(0.030, -0.026), (0.096, -0.026), (0.115, -0.016), (0.115, 0.016), (0.096, 0.026), (0.030, 0.026)], "tin_red", 26, q, True)
            p.lathe([(0.062, -0.028), (0.062, 0.028)], "tin_yellow", 20, q, False)
            p.lathe([(0.018, -0.036), (0.018, 0.036)], "brass", 10, q, False)
        for y in (-0.120, -0.380):
            p.lathe([(0.026, 0.085), (0.036, 0.120), (0.026, 0.155), (0.022, 0.300), (0.034, 0.350), (0.040, 0.420), (0.034, 0.490), (0.022, 0.540), (0.024, 0.690), (0.038, 0.715), (0.038, 0.745)], "tin_cream", 14, T(x, y, 0))
        p.box((x, y0, 0.150), (0.060, 0.340, 0.040), "wood_dark", 0.008, 2)
    p.tube([(-0.55, y0, 0.150), (0.55, y0, 0.150)], 0.018, "wood_dark", 10)
    # The trough: a long tin boat, round at both ends, dark inside, with two padded rails for the bars.
    boat = lambda a, b, r, z: [(x, y0 + y, z) for x, y in rounded(a, b, r, 6)]
    p.loft([boat(1.18, 0.32, 0.14, 0.740), boat(1.32, 0.44, 0.19, 0.775), boat(1.38, 0.48, 0.21, 0.830), boat(1.38, 0.48, 0.21, 0.890)], "tin_green")
    p.loft([boat(1.32, 0.42, 0.18, 0.8905), boat(1.32, 0.42, 0.18, 0.8915)], "inside", False)
    p.tube([(x, y, 0.892) for x, y, _ in boat(1.35, 0.45, 0.195, 0)], 0.014, "tin_yellow", 8, closed=True)
    for y in (-0.185, -0.375):
        p.box((0.10, y, 0.903), (1.08, 0.022, 0.026), "rope", 0.006, 2)
    # Scallops of paint along the front, a dot in each.
    for k in range(9):
        x = -0.48 + 0.12 * k
        half = [(a, min(0.0, b)) for a, b in oval(0.058, 0.060, 20)]
        shape(p, half, (x, y0 - 0.2405, 0.878), "tin_cream", 0.004)
        shape(p, oval(0.012, 0.012, 10), (x, y0 - 0.2425, 0.846), "tin_red", 0.004)
    # The board at the back that the small lamps stand on.
    p.slab((-0.62, -0.060, 0.885), (0.62, -0.012, 0.992), "tin_blue", 0.010, 2)
    p.slab((-0.64, -0.070, 0.988), (0.64, -0.004, 1.000), "tin_yellow", 0.004)
    # The turned post for its own key at the left, and the pull cord with its ball at the right.
    p.lathe([(0.060, 0.890), (0.060, 0.905), (0.034, 0.915), (0.030, 0.930), (0.044, 0.942), (0.0, 0.946)], "wood", 16, T(-0.60, -0.28, 0))
    p.ring((0.694, y0, 0.800), (0, 1, 0), 0.014, 0.0035, "brass", 12, 5)
    p.tube([(0.690, y0, 0.788), (0.682, y0 - 0.010, 0.62), (0.690, y0 - 0.006, 0.40), (0.678, y0 - 0.012, 0.31)], 0.0055, "rope", 6, 0.06, 3)
    p.lathe([(0.0, -0.032), (0.022, -0.023), (0.022, 0.023), (0.0, 0.032)], "tin_red", 12, T(0.677, y0 - 0.012, 0.285))
    return done(p)


def chimes_bar():
    """One bar, pale: the game gives it its colour and its length."""
    p = Piece("chimes_bar")
    sec = lambda y, g: [(x, y, z) for x, z in ((-0.120 + g, -0.024 + g), (-0.108, -0.030 + g), (0.108, -0.030 + g), (0.120 - g, -0.024 + g), (0.120 - g, 0.016 - g), (0.098 - g, 0.030 - g), (-0.098 + g, 0.030 - g), (-0.120 + g, 0.016 - g))]
    p.loft([sec(-0.170, 0.006), sec(-0.162, 0.0), sec(0.162, 0.0), sec(0.170, 0.006)], "pale", False)
    for y in (-0.110, 0.110):
        p.lathe([(0.017, 0.028), (0.017, 0.033), (0.010, 0.037), (0.0, 0.037)], "pale", 12, T(0, y, 0), True, False)
    return done(p)


PIECES = {"windup_key": (windup_key, 256), "marble_turn": (marble_turn, 256), "chimes_bar": (chimes_bar, 128), "windup": (windup, 1024), "marble": (marble, 1024), "chimes": (chimes, 1024)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
