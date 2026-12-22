"""The lift car's fittings, modelled by hand from numbers: what is screwed to its walls and ceiling.

Looks only. Every piece keeps off what a player reads or uses (client/lift.gd: the screens, the notices, the hold
button, the indicator, the floor paint; tests/test_lift_look.gd holds each). A piece is made standing on the wall it
is for: the wall's face is y = 0 and the piece comes out towards -Y (Godot's +Z); x runs along the wall. Pieces for a
wall keep their real height over the floor; pieces for the ceiling are made round the origin.
Out: godot/assets/props/lift/<name>.glb. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/lift/build_lift.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, run  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "props", "lift")
PI = math.pi

kit.PAINTS.update({
    "case": ("#8b9390", 0.06, 0.55, "#9aa0a0", 0.35),
    "case_dark": ("#565d5e", 0.06, 0.50, "#7f8686", 0.30),
    "plate": ("#c3c7c4", 0.10, 0.30, "#6b5a44", 0.30),
    "bar": ("#cfd1cd", 0.08, 0.20, "#7d7364", 0.25),
    "black": ("#1d1f20", 0.06, 0.15, "#4c5052", 0.10),
    "cable": ("#3a3d3f", 0.05, 0.0, "#3a3d3f", 0.10),
    "bake": ("#a8794f", 0.10, 0.20, "#9a8a70", 0.20),
    "cone": ("#2a2623", 0.12, 0.0, "#2a2623", 0.10),
    "ivory": ("#d8cfae", 0.05, 0.10, "#8d8468", 0.35),
    "hazard": ("#d9a838", 0.08, 0.50, "#7d7f7c", 0.30),
})

# client/lift.gd's numbers.
FACES = (1.2, 1.2 * 70 / 138, 2.14)
DAY = (2.8, 2.8 * 44 / 172, 1.36)
RAIL_OFF, RAIL_R = 0.06, 0.019


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


OUTWARD = R(90, "X")  # a lathe's axis turned to come out of the wall


def done(p):
    return finish(p, centre=False)


def screw(p, x, z, y=0.0, r=0.0075):
    q = T(x, y, z) @ OUTWARD
    p.lathe([(r, 0.0), (r * 0.8, 0.0035), (0.0, 0.0045)], "bar", 8, q)
    p.box((0, 0, 0.0046), (r * 1.3, r * 0.28, 0.001), "black", xf=q @ R(37 * (x + z) * 10, "Z"))


def cable(p, pts, r=0.011, clips=()):
    p.tube(pts, r, "cable", 7, 0.05, 4)
    for x, z in clips:
        p.slab((x - 0.026, -0.024, z - 0.008), (x + 0.026, 0.0, z + 0.008), "plate", 0.004)


def knob(p, x, y, z, r=0.017, turn=30, paint="black"):
    q = T(x, y, z) @ OUTWARD
    p.lathe([(r * 1.35, 0.0), (r * 1.35, 0.003), (r, 0.004), (r * 0.86, 0.020), (0.0, 0.022)], paint, 14, q)
    p.box((0, r * 0.45, 0.022), (r * 0.22, r * 0.9, 0.003), "ivory", xf=q @ R(turn, "Z"))


def screens():
    """The two screens' cases on the back wall. Their glass is the game's own: nothing comes in front of it."""
    p = Piece("screens")
    w, h, c = FACES
    x0, x1, z0, z1, g = -w / 2, w / 2, c - h / 2, c + h / 2, 0.003
    # The faces' set: a deep steel case, a hood over it, its works on a strip down the right.
    # (Shallow at the sides and foot: deeper, it hid the edge of a face from beside it or crouched under it.)
    p.slab((x0 - 0.055, -0.055, z0 - g), (x0 - g, 0, z1 + g), "case", 0.010, 2)
    p.slab((x1 + g, -0.055, z0 - g), (x1 + 0.135, 0, z1 + g), "case", 0.010, 2)
    p.slab((x0 - 0.055, -0.055, z0 - 0.055), (x1 + 0.135, 0, z0 - g), "case", 0.010, 2)
    p.slab((x0 - 0.055, -0.100, z1 + g), (x1 + 0.135, 0, 2.492), "case", 0.010, 2)
    p.slab((x0 - 0.050, -0.165, z1 + 0.012), (x1 + 0.012, -0.090, z1 + 0.028), "case_dark", 0.006, 2)
    for x in (x0 - 0.040, x1 - 0.006):
        p.slab((x - 0.008, -0.160, z1 + 0.008), (x + 0.006, -0.086, z1 + 0.034), "case_dark", 0.004)
    kx = x1 + 0.070
    for i, (z, t) in enumerate(((2.355, 20), (2.285, -70), (2.215, 140))):
        knob(p, kx, -0.055, z, 0.018 if i else 0.022, t)
    p.lathe([(0.011, 0.0), (0.011, 0.004), (0.007, 0.010), (0.0, 0.011)], "red", 10, T(kx, -0.055, 2.145) @ OUTWARD)
    for i in range(6):
        p.box((kx, -0.0555, 1.920 + i * 0.022), (0.080, 0.004, 0.010), "black")
    p.slab((x0 + 0.04, -0.059, z0 - 0.042), (x0 + 0.16, -0.054, z0 - 0.020), "case_dark", 0.002)
    # The day's: long and shallow, its foot as thin as the odds under it allow.
    w, h, c = DAY
    dx, dz0, dz1 = w / 2, c - h / 2, c + h / 2
    for s in (-1, 1):
        p.slab((s * (dx + g), -0.062, dz0 - g), (s * (dx + 0.060), 0, dz1 + g), "case", 0.010, 2)
        for z in (dz0 + 0.06, c, dz1 - 0.06):
            screw(p, s * (dx + 0.031), z, -0.062)
    p.slab((-dx - 0.060, -0.062, dz1 + g), (dx + 0.060, 0, dz1 + 0.052), "case", 0.010, 2)
    p.slab((-dx - 0.060, -0.042, dz0 - 0.036), (dx + 0.060, 0, dz0 - g), "case", 0.008, 2)
    for i in range(14):
        p.box((-0.52 + i * 0.080, -0.0625, dz1 + 0.028), (0.050, 0.004, 0.011), "black")
    for x in (-1.25, -0.80, 0.80, 1.25):
        screw(p, x, dz1 + 0.028, -0.062)
    # Straps between the two, and the cables: up to the ceiling, and from one set to the other.
    for x in (-0.42, 0.42):
        p.slab((x - 0.035, -0.022, dz1 + 0.046), (x + 0.035, -0.002, 1.785), "plate", 0.003)
    cable(p, [(1.18, -0.030, dz1 + 0.05), (1.18, -0.016, dz1 + 0.13), (1.18, -0.016, 2.496)], 0.013, ((1.18, 1.95), (1.18, 2.36)))
    # (Off the lining's seams, a metre apart: along one, a cable reads as a crack.)
    cable(p, [(x1 + 0.130, -0.030, 1.93), (0.82, -0.018, 1.93), (0.87, -0.016, 1.87), (0.87, -0.030, dz1 + 0.05)], 0.010)
    cable(p, [(x1 + 0.130, -0.030, 2.03), (0.80, -0.016, 2.03), (0.87, -0.014, 2.12), (0.87, -0.014, 2.496)], 0.008, ((0.87, 2.30),))
    return done(p)


def speaker():
    """The announcer's loudspeaker: a baked enamel box, its cone behind five slats, a corner knocked."""
    p = Piece("speaker")
    r, d = 0.135, 0.085
    p.slab((-0.175, -d + 0.012, -0.175), (0.175, 0, 0.175), "bake", 0.018, 3)
    # The round mouth: a raised ring, the cone sunk in it.
    q = T(0, -d + 0.010, 0) @ OUTWARD
    p.lathe([(r + 0.020, 0.0), (r + 0.018, 0.012), (r + 0.002, 0.014), (r - 0.004, 0.003)], "case_dark", 28, q)
    p.lathe([(0.0, 0.006), (0.030, 0.0065), (0.040, 0.0035), (r - 0.012, 0.0045), (r - 0.002, 0.0055)], "cone", 24, q)
    for i in range(5):
        z = -0.084 + i * 0.042
        half = math.sqrt(max(0.0, (r + 0.006) ** 2 - z * z))
        p.slab((-half, -d - 0.006, z - 0.0075), (half, -d + 0.002, z + 0.0075), "case_dark", 0.003, 1)
    for x in (-0.152, 0.152):
        for z in (-0.152, 0.152):
            screw(p, x, z, -d + 0.012, 0.009)
    cable(p, [(0.0, -0.030, 0.170), (0.0, -0.016, 0.215), (0.0, -0.016, 0.356)], 0.010, ((0.0, 0.275),))
    return done(p)


def button_panel():
    """The panel round the hold button (which is the game's own, at 1.15 m): dead buttons, a key switch, a grille."""
    p = Piece("button_panel")
    c = 1.22
    p.slab((-0.162, -0.007, c - 0.432), (0.162, 0, c + 0.432), "case_dark", 0.004)
    p.slab((-0.150, -0.015, c - 0.420), (0.150, -0.002, c + 0.420), "plate", 0.005, 2)
    for x in (-0.132, 0.132):
        for z in (c - 0.400, c, c + 0.400):
            screw(p, x, z, -0.015)
    # A collar round the hold button's plate, and a guard under it.
    for s in (-1, 1):
        p.slab((s * 0.074, -0.030, 1.046), (s * 0.088, -0.012, 1.254), "case_dark", 0.004, 2)
    p.slab((-0.088, -0.030, 1.256), (0.088, -0.012, 1.270), "case_dark", 0.004, 2)
    p.slab((-0.088, -0.036, 1.030), (0.088, -0.012, 1.044), "case_dark", 0.004, 2)
    for row in range(3):
        for col in range(2):
            q = T(-0.060 + col * 0.120, -0.015, 1.385 + row * 0.082) @ OUTWARD
            # (Each part's hidden back is sunk to its own depth: no two in one plane.)
            p.lathe([(0.031, -0.004), (0.031, 0.005), (0.026, 0.009), (0.024, 0.004)], "bar", 18, q)
            deep = 0.003 if (row, col) == (1, 0) else 0.012  # one stays pushed in
            p.lathe([(0.0225, -0.008), (0.0225, deep), (0.018, deep + 0.0035), (0.0, deep + 0.004)], "ivory" if (row, col) != (1, 0) else "black", 16, q)
    # The key switch, its key long gone.
    q = T(-0.070, -0.015, 0.965) @ OUTWARD
    p.lathe([(0.024, 0.0), (0.024, 0.006), (0.017, 0.010), (0.0, 0.011)], "bar", 16, q)
    p.box((0, 0, 0.0112), (0.004, 0.018, 0.0015), "black", xf=q @ R(25, "Z"))
    p.slab((-0.112, -0.018, 0.995), (-0.028, -0.014, 1.012), "ivory", 0.001)
    for i in range(4):
        p.box((0.045, -0.0152, 0.850 + i * 0.028), (0.130, 0.004, 0.011), "black")
    return done(p)


def rail_bracket():
    """One bracket of a side rail: a rosette on the wall, an arm bending up under the bar. The bar's height is z = 0."""
    p = Piece("rail_bracket")
    q = T(0, 0, -0.045) @ OUTWARD
    p.lathe([(0.036, 0.0), (0.036, 0.005), (0.028, 0.009), (0.015, 0.011), (0.0, 0.011)], "plate", 16, q)
    for a in (90, 210, 330):
        screw(p, 0.027 * math.cos(math.radians(a)), -0.045 + 0.027 * math.sin(math.radians(a)), -0.006, 0.0055)
    p.tube([(0, -0.004, -0.045), (0, -RAIL_OFF, -0.045), (0, -RAIL_OFF, -0.012)], 0.0105, "bar", 9, 0.030, 5)
    p.slab((-0.026, -RAIL_OFF - 0.012, -0.0215), (0.026, -RAIL_OFF + 0.012, -0.0145), "bar", 0.003)
    return done(p)


def rail_end():
    """A side rail's end: the bar bends back into the wall. It joins the straight bar at x = 0."""
    p = Piece("rail_end")
    p.tube([(-0.004, -RAIL_OFF, 0), (0.060, -RAIL_OFF, 0), (0.060, -0.003, 0)], RAIL_R, "bar", 12, 0.045, 6)
    p.lathe([(0.038, 0.0), (0.038, 0.004), (0.026, 0.010), (0.0, 0.010)], "plate", 16, T(0.060, 0, 0) @ OUTWARD)
    # The collar over the joint.
    p.lathe([(RAIL_R - 0.001, -0.014), (RAIL_R + 0.003, -0.012), (RAIL_R + 0.003, 0.012), (RAIL_R - 0.001, 0.014)], "plate", 14, T(0, -RAIL_OFF, 0) @ R(90, "Y"))
    return done(p)


def grab_bar():
    """A short bar beside the screens, where the old rail ran across the odds under them. Its middle is the origin."""
    p = Piece("grab_bar")
    a = 0.135
    p.tube([(-a, -0.003, 0), (-a, -RAIL_OFF, 0), (a, -RAIL_OFF, 0), (a, -0.003, 0)], RAIL_R, "bar", 12, 0.040, 6)
    for s in (-1, 1):
        q = T(s * a, 0, 0) @ OUTWARD
        p.lathe([(0.038, 0.0), (0.038, 0.004), (0.026, 0.010), (0.0, 0.010)], "plate", 16, q)
        for z in (-1, 1):
            screw(p, s * a, z * 0.030, -0.005, 0.0055)
    return done(p)


def lamp():
    """The ceiling light's frame and louvres, 1.56 m square round the game's own 1.4 m diffuser."""
    p = Piece("lamp")
    o, i, d = 0.78, 0.70, 0.056
    for s in (-1, 1):
        p.slab((s * i, -d, -o), (s * o, 0, o), "case_dark", 0.012, 2)
        p.slab((-i + 0.002, -d, s * i), (i - 0.002, 0, s * o), "case_dark", 0.012, 2)
        for k in (-0.55, 0.0, 0.55):
            screw(p, s * 0.741, k, -d, 0.010)
            screw(p, k, s * 0.741, -d, 0.010)
    n = 6
    for k in range(1, n):
        a = -i + 2 * i * k / n
        p.slab((a - 0.005, -0.058, -i + 0.002), (a + 0.005, -0.026, i - 0.002), "plate")
    for k in range(1, n):
        a = -i + 2 * i * k / n
        for j in range(n):
            # One blade has come off its slot at one end.
            loose = 7.0 if (k, j) == (2, 4) else 0.0
            x = -i + 2 * i * (j + 0.5) / n
            p.box((0, 0, 0), (2 * i / n - 0.012, 0.024, 0.008), "plate", xf=T(x, -0.043 - (0.006 if loose else 0.0), a) @ R(loose, "Z"))
    return done(p)


def hatch():
    """The way out through the roof, painted shut: a bolted lid with a ring handle nobody can reach."""
    p = Piece("hatch")
    a = 0.31
    for s in (-1, 1):
        p.slab((s * a, -0.012, -a), (s * (a + 0.040), 0, a), "plate", 0.004)
        p.slab((-a - 0.040, -0.012, s * a), (a + 0.040, 0, s * (a + 0.040)), "plate", 0.004)
    p.slab((-a + 0.006, -0.020, -a + 0.006), (a - 0.006, 0, a - 0.006), "case", 0.008, 2)
    p.slab((-0.21, -0.026, -0.21), (0.21, -0.018, 0.21), "case", 0.006, 2)
    for s in (-1, 1):
        p.lathe([(0.010, -0.045), (0.010, 0.045)], "bar", 8, T(s * 0.17, -0.020, a - 0.004) @ R(90, "Y"))
        p.slab((s * 0.17 - 0.040, -0.026, a - 0.060), (s * 0.17 + 0.040, -0.018, a - 0.012), "plate", 0.003)
        for t in (-1, 1):
            screw(p, s * 0.255, t * 0.255, -0.020, 0.012)
    p.ring((0, -0.034, -0.225), (0, 1, 0), 0.036, 0.007, "bar", 18, 7)
    p.slab((-0.020, -0.040, -0.205), (0.020, -0.022, -0.180), "bar", 0.004)
    # What is left of a painted border.
    for x0, x1 in ((-0.19, -0.06), (0.02, 0.19)):
        p.slab((x0, -0.0282, 0.150), (x1, -0.0240, 0.172), "hazard")
    return done(p)


PIECES = {"screens": (screens, 1024)}
PIECES.update({f.__name__: (f, 512) for f in (speaker, button_panel, lamp, hatch)})
PIECES.update({f.__name__: (f, 256) for f in (rail_bracket, rail_end, grab_bar)})

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
