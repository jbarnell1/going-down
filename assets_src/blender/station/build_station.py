"""The generating station's control room, its service cabinet, what hangs and stands on its landing, its turbine and crane.

Looks only. Frames: +Z up, the front along -Y (Godot +Z), the wall at y = 0. A switchboard bay is BAY wide, BOARD_H tall and
stands out no further than PROUD (client/station_floor_dress.gd); a desk section is DESK_W wide, its slope from DESK_TOP at
the wall to DESK_FRONT, all of it under the wired glass's sill. The cabinet keeps the flat places the game puts its lettered
plate, its stripes, its lamp and its fuse on (client/station_view.gd). Hook and card slot: origin on the wall behind their
middle. The table's top is at 0.9.
Nothing here looks lit, and nothing on it is a word. Out: godot/assets/props/station/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/station/build_station.py \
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

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "station")
PI, TAU = math.pi, math.tau

BAY, BOARD_H, PROUD = 1.15, 2.0, 0.16
FACE = -0.105                     # the front of a bay's sheets
DESK_W, DESK_TOP, DESK_FRONT, DESK_D = 1.2, 0.96, 0.78, 0.135

kit.PAINTS.update({
    "sheet": ("#617c69", 0.15, 0.50, "#6b4a33", 0.80),
    "sheet_b": ("#597261", 0.16, 0.55, "#6b4a33", 0.85),
    "frame": ("#4c6153", 0.12, 0.70, "#6b4a33", 0.50),
    "plinth": ("#2c322e", 0.12, 0.50, "#5b4030", 0.55),
    "shade": ("#3e5045", 0.08, 0.0, "#46594d", 0.20),
    "seam": ("#191c1a", 0.05, 0.0, "#191c1a", 0.0),
    "bakelite": ("#201d1b", 0.08, 0.25, "#3a332d", 0.25),
    "bakelite_red": ("#5e241c", 0.10, 0.25, "#33150f", 0.30),
    "brass": ("#a08446", 0.10, 0.40, "#57583c", 0.35),
    "copper": ("#9a5c38", 0.12, 0.40, "#4f6a58", 0.40),
    "steel": ("#7e8482", 0.10, 0.45, "#6b4a33", 0.40),
    "dial": ("#c9c4ae", 0.05, 0.0, "#c9c4ae", 0.18),
    "dial_old": ("#b3a983", 0.08, 0.0, "#b3a983", 0.30),
    "ink": ("#1b1a18", 0.02, 0.0, "#1b1a18", 0.0),
    "ink_red": ("#8f2c20", 0.03, 0.0, "#8f2c20", 0.0),
    "line": ("#b0b096", 0.06, 0.35, "#617c69", 0.20),
    "line_red": ("#8c4a3a", 0.08, 0.40, "#617c69", 0.20),
    "ivory": ("#bdb48f", 0.06, 0.20, "#8f8560", 0.25),
    "glass": ("#33403b", 0.05, 0.0, "#33403b", 0.15),
    "cloth": ("#6d624a", 0.12, 0.0, "#6d624a", 0.30),
    "wire_red": ("#6f2f24", 0.10, 0.0, "#6f2f24", 0.25),
    "wire_black": ("#1d1d1f", 0.06, 0.0, "#1d1d1f", 0.15),
    "soot": ("#1c1b18", 0.10, 0.0, "#1c1b18", 0.0),
    "grey": ("#7c827f", 0.12, 0.70, "#6b4530", 0.55),
    "grey_dark": ("#5f6563", 0.12, 0.60, "#6b4530", 0.55),
    "yellow": ("#d2a528", 0.10, 0.75, "#6f4f2c", 0.45),
    "porcelain": ("#c4c0b2", 0.05, 0.10, "#8d8876", 0.35),
    "wood": ("#7a5532", 0.18, 0.45, "#4b341f", 0.45),
    "wood_dark": ("#573a22", 0.18, 0.45, "#36240f", 0.45),
    "board_dark": ("#2c211a", 0.14, 0.40, "#4a3524", 0.35),
    "board_edge": ("#3d2b1d", 0.16, 0.50, "#5b4029", 0.35),
    "cast": ("#a3a59c", 0.10, 0.45, "#5f4632", 0.30),
    "iron": ("#3a3f3e", 0.10, 0.60, "#6b4530", 0.45),
    "card": ("#cfc7a6", 0.05, 0.0, "#cfc7a6", 0.25),
    "bed": ("#4a5a4e", 0.14, 0.75, "#5f4431", 0.60),
    "bed_dark": ("#2f3833", 0.12, 0.60, "#4d3a2b", 0.55),
    "case": ("#5f7a67", 0.14, 0.75, "#6b4a33", 0.65),
    "rim": ("#6d7a69", 0.16, 0.95, "#6b4a33", 0.75),
    "hollow": ("#121412", 0.06, 0.0, "#121412", 0.0),
    "blade": ("#b9bbb0", 0.10, 0.35, "#7d5a3c", 0.40),
    "blade_b": ("#968e7b", 0.16, 0.75, "#7a4f30", 0.55),
    "blade_torn": ("#7d6a55", 0.16, 0.70, "#5c3820", 0.40),
    "blade_far": ("#767568", 0.14, 0.60, "#5c3f2a", 0.60),
    "drum": ("#4d4f4a", 0.12, 0.60, "#5a3b26", 0.55),
    "disc": ("#8b8c83", 0.12, 0.50, "#6b4530", 0.55),
    "shaft": ("#85857b", 0.12, 0.55, "#6b4a33", 0.65),
    "stud": ("#90928a", 0.10, 0.50, "#6b4530", 0.35),
    "wheel_red": ("#7d2c20", 0.12, 0.70, "#4a3a30", 0.40),
    "lagging": ("#a39c84", 0.12, 0.30, "#6d6450", 0.60),
    "band": ("#6f736c", 0.08, 0.30, "#5a4636", 0.40),
    "crane": ("#a9842f", 0.12, 0.90, "#5f4530", 0.55),
    "crane_dark": ("#6f5a2c", 0.12, 0.80, "#4d3a2b", 0.55),
    "rope": ("#4a4438", 0.12, 0.0, "#4a4438", 0.20),
})


def done(p):
    return finish(p, None, False)


def fore(x, y, z):
    """A lathe's z becomes the front (-Y)."""
    return T(x, y, z) @ R(90, "X")


def screw(p, x, y, z, r=0.006, paint="steel"):
    p.lathe([(r, 0.0), (0.0, r * 0.55)], paint, 6, fore(x, y, z), True, False)


def strip(p, x0, z0, x1, z1, y, paint, out=0.0025):
    p.slab((x0, y - out, z0), (x1, y + 0.001, z1), paint)


def bar(p, a, b, w, paint, h=0.002):
    """A painted line from a to b, w across, h in front of the plane y = a[1]: two triangles."""
    ax, y, az = a
    bx, _, bz = b
    L = math.hypot(bx - ax, bz - az)
    u, v = -(bz - az) / L * w / 2, (bx - ax) / L * w / 2
    y -= h
    p.add([(ax - u, y, az - v), (bx - u, y, bz - v), (bx + u, y, bz + v), (ax + u, y, az + v)], [(0, 1, 2, 3)], paint)


def flat(p, x0, z0, x1, z1, y, paint):
    p.add([(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)], [(0, 1, 2, 3)], paint)


def dial(p, x, z, r, at, y=FACE, face="dial", ticks=9, rim="bakelite", red=False):
    """A round instrument: a rim, its sunk face, its ticks, and a needle at `at` (0 the low stop, 1 the high one)."""
    n = 32 if r > 0.15 else 18
    p.lathe([(r, 0.0), (r * 0.99, 0.019), (r * 0.875, 0.021), (r * 0.850, 0.005)], rim, n, fore(x, y, z), False, False)
    p.lathe([(r * 0.86, 0.005), (0.0, 0.005)], face, n, fore(x, y, z), False, False)
    lo, hi = math.radians(225), math.radians(-45)
    for k in range(ticks):
        a = lo + (hi - lo) * k / (ticks - 1)
        c, s = math.cos(a), math.sin(a)
        big = k % 2 == 0
        r0, r1 = r * (0.60 if big else 0.68), r * 0.78
        bar(p, (x + c * r0, y - 0.005, z + s * r0), (x + c * r1, y - 0.005, z + s * r1), r * (0.050 if big else 0.032), "ink_red" if red and k >= ticks - 2 else "ink", 0.0008)
    a = lo + (hi - lo) * at
    c, s = math.cos(a), math.sin(a)
    bar(p, (x - c * r * 0.20, y - 0.009, z - s * r * 0.20), (x + c * r * 0.72, y - 0.009, z + s * r * 0.72), r * 0.050, "ink", 0.0014)
    p.lathe([(r * 0.115, 0.005), (0.0, 0.0135)], "ink", 8, fore(x, y, z), True, False)
    flat(p, x - r * 0.30, z - r * 0.56, x + r * 0.30, z - r * 0.40, y - 0.0060, "ink")


def edge_meter(p, x, z, at, y=FACE):
    """A tall narrow meter: a dark case, a cream scale, a pointer."""
    p.slab((x - 0.040, y - 0.020, z - 0.120), (x + 0.040, y + 0.001, z + 0.120), "bakelite", 0.005)
    p.slab((x - 0.026, y - 0.0212, z - 0.100), (x + 0.026, y - 0.018, z + 0.100), "dial_old")
    for k in range(9):
        q = z - 0.084 + 0.021 * k
        flat(p, x - 0.022, q - 0.0012, x + (0.002 if k % 2 == 0 else -0.008), q + 0.0012, y - 0.0220, "ink")
    q = z - 0.084 + 0.168 * at
    p.slab((x - 0.004, y - 0.0235, q - 0.0024), (x + 0.025, y - 0.021, q + 0.0024), "ink_red")


def grip(p, x, z, turn=0.0, y=FACE, big=True):
    """A pistol-grip switch: its round plate, two marks, and the handle that stands out of it."""
    r = 0.046 if big else 0.034
    p.lathe([(r, 0.0), (r * 0.95, 0.006), (0.0, 0.006)], "ivory", 14, fore(x, y, z), False, False)
    for a in (-40, 40):
        c, s = math.sin(math.radians(a)), math.cos(math.radians(a))
        bar(p, (x + c * r * 0.62, y - 0.006, z + s * r * 0.62), (x + c * r * 0.86, y - 0.006, z + s * r * 0.86), 0.004, "ink", 0.0008)
    m = fore(x, y - 0.006, z) @ R(turn, "Z")
    k = r / 0.046
    p.lathe([(0.016 * k, 0.0), (0.012 * k, 0.018)], "bakelite", 8, m, True, False)
    p.tube([(0, 0.020 * k, 0.020), (0, 0.0, 0.023), (0, -0.030 * k, 0.022), (0, -0.058 * k, 0.017)], [0.007 * k, 0.012 * k, 0.010 * k, 0.012 * k], "bakelite", 6, xf=m)


def button(p, x, z, paint="bakelite", y=FACE, r=0.011):
    p.lathe([(r * 1.4, 0.0), (r * 1.1, 0.010), (0.0, 0.013)], paint, 8, fore(x, y, z), True, False)


def label(p, x, z, w=0.09, h=0.022, y=FACE, paint="ivory"):
    """A blank engraved plate on two pins."""
    p.slab((x - w / 2, y - 0.0025, z - h / 2), (x + w / 2, y + 0.001, z + h / 2), paint)


def relay(p, x, z, y=FACE, w=0.13, h=0.17):
    """A protection relay: a black case with a window, a copper disc and its coil behind it."""
    p.slab((x - w / 2, y - 0.024, z - h / 2), (x + w / 2, y + 0.001, z + h / 2), "bakelite", 0.006)
    p.slab((x - w / 2 + 0.012, y - 0.0252, z - h / 2 + 0.034), (x + w / 2 - 0.012, y - 0.022, z + h / 2 - 0.012), "glass")
    p.lathe([(0.030, 0.0), (0.030, 0.0015), (0.0, 0.0018)], "copper", 12, fore(x, y - 0.0250, z + 0.020), False, False)
    p.slab((x - 0.005, y - 0.0285, z - 0.008), (x + 0.005, y - 0.025, z + 0.052), "steel")
    for s in (-1, 1):
        p.lathe([(0.0075, 0.0), (0.0, 0.007)], "brass", 6, fore(x + s * (w / 2 - 0.018), y - 0.024, z - h / 2 + 0.017), True, False)
    p.slab((x - 0.018, y - 0.0252, z - h / 2 + 0.011), (x + 0.018, y - 0.022, z - h / 2 + 0.024), "ivory")


def louvres(p, x0, x1, z0, n, y=FACE, step=0.046):
    """Few and broad, their shadow no darker than it need be: fine ones crawl when they are seen from across the room."""
    for k in range(n):
        z = z0 + step * k
        p.add([(x0, y, z), (x1, y, z), (x1, y - 0.010, z + 0.004), (x0, y - 0.010, z + 0.004), (x0, y, z + 0.032), (x1, y, z + 0.032)],
              [(0, 1, 2, 3), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)], "sheet_b")
        p.slab((x0 + 0.004, y - 0.0006, z - 0.007), (x1 - 0.004, y + 0.001, z), "shade")


def sheet(p, z0, z1, paint="sheet", x0=-BAY / 2 + 0.022, x1=BAY / 2 - 0.022, screws=True):
    p.slab((x0, FACE, z0), (x1, FACE + 0.012, z1), paint, 0.004)
    if screws:
        nz = 3 if z1 - z0 > 0.5 else 2
        for x in (x0 + 0.016, x1 - 0.016):
            for k in range(nz):
                screw(p, x, FACE, z0 + 0.018 + (z1 - z0 - 0.036) * k / (nz - 1))


def carcase(p, back=True):
    """What every bay has: the plinth, the dark behind the seams, half a pillar at each side, and the cornice."""
    hw = BAY / 2
    p.slab((-hw, -0.094, 0.0), (hw, 0.0, 0.10), "plinth", 0.0)
    p.slab((-hw, -0.100, 0.094), (hw, 0.0, 0.106), "frame", 0.0)
    if back:
        p.slab((-hw, FACE + 0.010, 0.10), (hw, 0.0, 1.93), "seam")
    for s in (-1, 1):
        p.slab((s * hw, -0.112, 0.10), (s * (hw - 0.016), -0.09 if back else 0.0, 1.93), "frame", 0.003)
    p.slab((-hw, -0.116, 1.925), (hw, 0.0, 1.950), "frame", 0.0)
    p.slab((-hw, -0.106, 1.950), (hw, 0.0, 1.980), "sheet_b", 0.0)
    p.slab((-hw, -0.128, 1.980), (hw, 0.0, BOARD_H), "frame", 0.0)


LOW, MID, TOP = (0.122, 0.700), (0.712, 1.225), (1.237, 1.915)


def board_gen():
    """The generator's bay: the great dial in the middle, two beside it, the wheel, and the bus the others hang on."""
    p = Piece("board_gen")
    carcase(p)
    sheet(p, *LOW, "sheet_b")
    sheet(p, *MID)
    sheet(p, *TOP)
    dial(p, 0.0, 1.615, 0.205, 0.0, ticks=21, rim="brass", red=True)
    for s in (-1, 1):
        dial(p, s * 0.375, 1.700, 0.105, 0.0, ticks=11)
        label(p, s * 0.375, 1.560)
        button(p, s * 0.335, 1.475, "bakelite_red" if s < 0 else "bakelite")
        button(p, s * 0.415, 1.475)
    label(p, 0.0, 1.370, 0.17, 0.030)
    strip(p, -BAY / 2 + 0.022, 1.286, BAY / 2 - 0.022, 1.304, FACE, "line_red")
    # The bus drops to the machine: a ring, and the wheel that opened the steam to it.
    strip(p, -0.006, 1.237, 0.006, 1.290, FACE, "line_red")
    strip(p, -0.006, 1.165, 0.006, 1.225, FACE, "line_red")
    p.lathe([(0.150, 0.0), (0.150, 0.005), (0.138, 0.007), (0.0, 0.007)], "ivory", 24, fore(0, FACE, 0.985), False, False)
    for k in range(12):
        a = TAU * k / 12
        bar(p, (0.112 * math.cos(a), FACE - 0.007, 0.985 + 0.112 * math.sin(a)), (0.134 * math.cos(a), FACE - 0.007, 0.985 + 0.134 * math.sin(a)), 0.005, "ink", 0.0008)
    p.ring((0, FACE - 0.036, 0.985), (0, 1, 0), 0.108, 0.0105, "bakelite", 24, 6)
    for k in range(4):
        a = TAU * (k + 0.35) / 4
        p.tube([(0, FACE - 0.022, 0.985), (0.055 * math.cos(a), FACE - 0.026, 0.985 + 0.055 * math.sin(a)), (0.106 * math.cos(a), FACE - 0.036, 0.985 + 0.106 * math.sin(a))], 0.0068, "steel", 5)
    p.lathe([(0.024, 0.005), (0.022, 0.030), (0.012, 0.036), (0.0, 0.037)], "brass", 14, fore(0, FACE, 0.985))
    for s in (-1, 1):
        grip(p, s * 0.385, 1.060, s * 25)
        label(p, s * 0.385, 1.140)
        edge_meter(p, s * 0.235, 1.000, 0.0)
        grip(p, s * 0.385, 0.890, 0, big=False)
    label(p, 0.0, 0.770, 0.13, 0.024)
    louvres(p, -0.40, 0.40, 0.200, 4)
    louvres(p, -0.40, 0.40, 0.470, 4)
    return done(p)


def feeder(p, x, k, thrown):
    """One line out: down off the bus, through its breaker's flag to its switch and its arrow."""
    strip(p, x - 0.005, 1.237, x + 0.005, 1.290, FACE, "line")
    strip(p, x - 0.005, 1.130, x + 0.005, 1.225, FACE, "line")
    p.box((0, 0, 0), (0.040, 0.005, 0.040), "bakelite_red" if thrown else "line", 0.0, xf=T(x, FACE - 0.002, 1.120) @ R(45, "Y"))
    grip(p, x, 1.010, 40 if thrown else -40)
    strip(p, x - 0.005, 0.860, x + 0.005, 0.940, FACE, "line")
    p.add([(x - 0.020, FACE - 0.0025, 0.862), (x + 0.020, FACE - 0.0025, 0.862), (x, FACE - 0.0025, 0.828)], [(0, 2, 1)], "line")
    label(p, x, 0.790, 0.105, 0.030)


def board_feed():
    """Four lines out to the city: a dial, a breaker and a switch each. One had tripped."""
    p = Piece("board_feed")
    carcase(p)
    sheet(p, *LOW, "sheet_b")
    sheet(p, *MID)
    sheet(p, *TOP)
    strip(p, -BAY / 2 + 0.022, 1.286, BAY / 2 - 0.022, 1.304, FACE, "line_red")
    for k in range(4):
        x = -0.390 + 0.260 * k
        dial(p, x, 1.780, 0.088, 0.0 if k != 2 else 1.0, ticks=9, face="dial_old" if k == 1 else "dial", red=True)
        dial(p, x, 1.545, 0.088, 0.0, ticks=9, face="dial_old" if k in (0, 3) else "dial")
        label(p, x, 1.420, 0.105)
        feeder(p, x, k, k == 2)
    for s in (-1, 1):
        # Two doors below, each with a turned latch.
        x0, x1 = (-0.52, -0.012) if s < 0 else (0.012, 0.52)
        p.slab((x0, FACE - 0.007, 0.150), (x1, FACE + 0.001, 0.672), "sheet", 0.003)
        p.lathe([(0.018, 0.007), (0.018, 0.011), (0.0, 0.012)], "steel", 12, fore(s * 0.060, FACE, 0.430), False, False)
        p.slab((s * 0.060 - 0.006, FACE - 0.022, 0.400), (s * 0.060 + 0.006, FACE - 0.011, 0.460), "steel", 0.003)
        for z in (0.215, 0.610):
            p.lathe([(0.007, -0.026), (0.007, 0.026)], "steel", 8, T(s * 0.524, FACE - 0.007, z), True, True)
    return done(p)


def trace(p, x0, x1, z0, z1, y, seed, end):
    """What the pen drew: quiet for days, then a night of it, then a flat line to the end of the paper."""
    rnd = random.Random(seed)
    pts = []
    n = 46
    for i in range(n):
        f = i / (n - 1)
        v = 0.46 + 0.05 * math.sin(f * 9.0) + rnd.uniform(-0.02, 0.02)
        if f > 0.50:
            v += rnd.uniform(-1, 1) * min(1.0, (f - 0.50) / 0.10) * 0.40
        if f > end:
            v = 0.045
        pts.append((x0 + (x1 - x0) * f, z0 + (z1 - z0) * max(0.03, min(0.97, v))))
    for a, b in zip(pts, pts[1:]):
        bar(p, (a[0], y, a[1]), (b[0], y, b[1]), 0.0036, "ink_red", 0.0008)


def recorder(p, x, z, w, h, seed, end):
    p.slab((x - w / 2, FACE - 0.030, z - h / 2), (x + w / 2, FACE + 0.001, z + h / 2), "bakelite", 0.007)
    fx, fz = w / 2 - 0.024, h / 2 - 0.024
    p.slab((x - fx, FACE - 0.0312, z - fz), (x + fx, FACE - 0.028, z + fz), "card")
    y = FACE - 0.0312
    for k in range(1, 8):
        q = z - fz + 2 * fz * k / 8
        flat(p, x - fx, q - 0.0007, x + fx, q + 0.0007, y - 0.0004, "line_red" if k == 4 else "ivory")
    for k in range(1, 12):
        q = x - fx + 2 * fx * k / 12
        flat(p, q - 0.0007, z - fz, q + 0.0007, z + fz, y - 0.0005, "ivory")
    trace(p, x - fx, x + fx * 0.86, z - fz, z + fz, y - 0.0002, seed, end)
    # The pen's arm, fallen to its stop, and the door's hinge and catch.
    p.tube([(x + fx * 0.86, y - 0.004, z - fz + 0.010), (x + fx * 0.97, y - 0.005, z + fz * 0.4), (x + fx * 0.90, y - 0.004, z + fz)], 0.0020, "steel", 5)
    for s in (-1, 1):
        p.lathe([(0.0048, -0.016), (0.0048, 0.016)], "brass", 7, T(x - w / 2 + 0.003, FACE - 0.030, z + s * h * 0.30))
    p.slab((x + w / 2 - 0.013, FACE - 0.036, z - 0.014), (x + w / 2 - 0.004, FACE - 0.029, z + 0.014), "brass", 0.002)


def board_rec():
    """The recorders: two rolls of paper that kept the last night, three tall meters, a block of blank windows."""
    p = Piece("board_rec")
    carcase(p)
    sheet(p, *LOW, "sheet_b")
    sheet(p, *MID)
    sheet(p, *TOP)
    recorder(p, -0.215, 1.690, 0.560, 0.330, "night", 0.86)
    recorder(p, -0.215, 1.375, 0.560, 0.220, "after", 0.79)
    for k, at in enumerate((0.0, 0.0, 0.93)):
        edge_meter(p, 0.215 + 0.120 * k, 1.735, at)
        label(p, 0.215 + 0.120 * k, 1.585, 0.070, 0.018)
    # Blank windows, three by four: one hangs open, two have lost their pane.
    p.slab((0.140, FACE - 0.016, 1.285), (0.530, FACE + 0.001, 1.535), "bakelite", 0.004)
    for i in range(4):
        for j in range(3):
            x, z = 0.190 + 0.0965 * i, 1.330 + 0.080 * j
            gone = (i, j) in ((1, 0), (3, 2))
            p.slab((x - 0.041, FACE - 0.0172, z - 0.033), (x + 0.041, FACE - 0.014, z + 0.033), "seam" if gone else ("dial_old" if (i + j) % 3 else "ivory"))
    strip(p, -BAY / 2 + 0.022, 1.242, BAY / 2 - 0.022, 1.260, FACE, "line_red")
    for k in range(6):
        x = -0.430 + 0.172 * k
        grip(p, x, 1.090, (-40, -40, 40, -40, 0, -40)[k], big=False)
        label(p, x, 1.160, 0.075, 0.018)
        for j in range(2):
            button(p, x - 0.024 + 0.048 * j, 0.985, "bakelite_red" if j else "bakelite", r=0.009)
    p.slab((-0.470, FACE - 0.010, 0.755), (0.470, FACE + 0.001, 0.915), "frame", 0.003)
    for k in range(14):
        for j in range(2):
            p.lathe([(0.0085, 0.0104), (0.0, 0.0125)], "brass", 6, fore(-0.422 + 0.065 * k, FACE, 0.800 + 0.070 * j), False, False)
    for a, b in ((1, 4), (6, 7), (9, 12)):
        # Cords left in the plug board.
        x0, x1 = -0.422 + 0.065 * a, -0.422 + 0.065 * b
        q = FACE - 0.012
        for x in (x0, x1):
            p.lathe([(0.0068, 0.012), (0.0068, 0.030), (0.004, 0.034), (0.0, 0.034)], "bakelite_red", 8, fore(x, FACE, 0.870))
        p.tube([(x0, q - 0.020, 0.866), (x0 + 0.01, q - 0.024, 0.80), ((x0 + x1) / 2, q - 0.018, 0.70 - 0.012 * (b - a)), (x1 - 0.01, q - 0.024, 0.80), (x1, q - 0.020, 0.866)], 0.0042, "cloth", 5, 0.05, 3)
    p.slab((-0.50, FACE - 0.007, 0.150), (0.50, FACE + 0.001, 0.560), "sheet", 0.003)
    for s in (-1, 1):
        p.tube([(s * 0.36 - 0.05, FACE - 0.007, 0.36), (s * 0.36 - 0.05, FACE - 0.030, 0.36), (s * 0.36 + 0.05, FACE - 0.030, 0.36), (s * 0.36 + 0.05, FACE - 0.007, 0.36)], 0.005, "steel", 7, 0.010, 3)
    return done(p)


def board_burnt():
    """The relays' bay again: one of them has burnt, and the paint over it with it."""
    return board_relay("board_burnt")


def board_relay(name="board_relay"):
    """Nine relays and their test blocks."""
    burnt = name == "board_burnt"
    p = Piece(name)
    carcase(p)
    sheet(p, *LOW, "sheet_b")
    sheet(p, *MID)
    sheet(p, *TOP)
    # The scorch climbs from the burnt one.
    rnd = random.Random("burnt")
    for lay, (k, paint) in enumerate(((1.0, "plinth"), (0.66, "soot")) if burnt else ()):
        m, ring, y = 26, [], FACE - 0.0006 * (lay + 1)
        cx, cz = 0.300, 1.500
        verts = [(cx, y, cz)]
        for i in range(m):
            a = TAU * i / m
            up = max(0.0, math.sin(a))
            r = k * (0.115 + 0.215 * up ** 1.5) * rnd.uniform(0.86, 1.10)
            verts.append((cx + r * math.cos(a) * 0.95, y, cz + r * math.sin(a)))
        p.add(verts, [(0, 1 + (i + 1) % m, 1 + i) for i in range(m)][::1], paint)
    for i in range(3):
        for j in range(3):
            x, z = -0.330 + 0.315 * i, 1.790 - 0.215 * j
            if burnt and (i, j) == (2, 1):
                # Its case is off: the frame, a black coil, two ends of wire.
                p.slab((x - 0.065, FACE - 0.006, z - 0.085), (x + 0.065, FACE + 0.001, z + 0.085), "soot", 0.002)
                p.lathe([(0.022, 0.0), (0.022, 0.050)], "soot", 12, T(x - 0.01, FACE - 0.026, z - 0.030))
                p.slab((x + 0.022, FACE - 0.030, z - 0.050), (x + 0.032, FACE - 0.004, z + 0.056), "soot")
                p.tube([(x - 0.02, FACE - 0.020, z + 0.020), (x - 0.03, FACE - 0.044, z + 0.052), (x - 0.055, FACE - 0.036, z + 0.030)], 0.0028, "copper", 5, 0.01, 3)
                p.tube([(x + 0.02, FACE - 0.010, z - 0.050), (x + 0.03, FACE - 0.036, z - 0.090), (x + 0.02, FACE - 0.030, z - 0.150)], 0.0028, "wire_black", 5, 0.01, 3)
                continue
            relay(p, x, z)
    for i in range(6):
        x = -0.4125 + 0.165 * i
        p.slab((x - 0.056, FACE - 0.014, 1.055), (x + 0.056, FACE + 0.001, 1.135), "bakelite")
        for k in range(4):
            p.lathe([(0.0068, 0.0142), (0.0, 0.021)], "brass", 5, fore(x - 0.039 + 0.026 * k, FACE, 1.095), True, False)
        label(p, x, 1.170, 0.080, 0.018)
    for s in (-1, 1):
        dial(p, s * 0.360, 0.890, 0.082, 0.0 if s < 0 else 0.42, ticks=9)
    for k in range(3):
        grip(p, -0.150 + 0.150 * k, 0.890, (0, 40, 0)[k])
    label(p, 0.0, 0.775, 0.300, 0.026)
    louvres(p, -0.42, -0.05, 0.200, 8)
    louvres(p, 0.05, 0.42, 0.200, 8)
    return done(p)


def board_open():
    """The bay somebody was in the middle of: its sheets are off, one leans at its foot, its looms hang out."""
    p = Piece("board_open")
    carcase(p, False)
    hw = BAY / 2
    p.slab((-hw + 0.012, -0.006, 0.10), (hw - 0.012, 0.0, 1.93), "seam")
    for s in (-1, 1):
        p.slab((s * (hw - 0.016), -0.100, 0.10), (s * (hw - 0.030), 0.0, 1.93), "frame")
    sheet(p, 1.700, 1.915)
    for k in range(3):
        dial(p, -0.340 + 0.340 * k, 1.808, 0.080, 0.0, ticks=9)
    # The rails, their terminal strips, and a tag on every wire that somebody had got to.
    for z in (1.600, 1.180, 0.780):
        p.slab((-hw + 0.030, -0.040, z - 0.014), (hw - 0.030, -0.022, z + 0.014), "steel", 0.0)
    for z, n in ((1.440, 16), (1.020, 16)):
        p.slab((-0.440, -0.030, z - 0.034), (0.440, -0.006, z + 0.034), "bakelite", 0.003)
        for k in range(n):
            x = -0.412 + 0.055 * k
            for d in (-0.018, 0.018):
                p.lathe([(0.0068, 0.0304), (0.0, 0.036)], "brass", 5, fore(x, 0, z + d), False, False)
    rnd = random.Random("loom")
    for x0 in (-0.480, 0.470):
        for k in range(6):
            q = x0 + rnd.uniform(-0.028, 0.028)
            y = -0.034 - 0.012 * (k % 3)
            p.tube([(q, y, 0.10), (q + rnd.uniform(-0.01, 0.01), y - 0.004, 0.7), (q + rnd.uniform(-0.01, 0.01), y, 1.2), (q, y, 1.70)], 0.0072, ("wire_black", "cloth", "wire_red")[k % 3], 5)
        for z in (0.45, 0.92, 1.34, 1.60):
            p.ring((x0, -0.050, z), (0, 0, 1), 0.040, 0.0045, "cloth", 10, 4, 2.0)
    for k in range(13):
        # From strip to strip, and some that end in the air.
        x = -0.385 + 0.0642 * k
        z0 = 1.402
        paint = ("wire_black", "wire_red", "cloth", "wire_black")[k % 4]
        if k % 5 == 3:
            e = rnd.uniform(1.10, 1.24)
            p.tube([(x, -0.026, z0 + 0.02), (x + 0.010, -0.066, z0 - 0.05), (x + rnd.uniform(-0.04, 0.05), -0.080, e + 0.06), (x + rnd.uniform(-0.05, 0.06), -0.098, e)], 0.0042, paint, 4, 0.03, 2)
        else:
            p.tube([(x, -0.026, z0 + 0.02), (x, -0.046, z0 - 0.05), (x + rnd.uniform(-0.03, 0.03), -0.056 - 0.01 * (k % 2), 1.20), (x, -0.046, 1.09), (x, -0.026, 1.055)], 0.0042, paint, 4, 0.02, 2)
    # On the lowest rail flat black blocks, all alike: round things in a row here would be taken for fuses, and a crew on
    # this floor is carrying one.
    for k in range(4):
        x = -0.300 + 0.200 * k
        p.slab((x - 0.070, -0.062, 0.742), (x + 0.070, -0.036, 0.818), "bakelite", 0.003)
    # The sheet that was over it, stood on the floor against the plinth: three holes where its dials were.
    lean = T(0.045, -0.150, 0.004) @ R(-2.6, "X")
    p.slab((-0.500, 0.0, 0.0), (0.500, 0.010, 0.690), "sheet", 0.003, 1, lean)
    for k in range(3):
        m = lean @ T(-0.300 + 0.300 * k, 0.0, 0.480) @ R(90, "X")
        p.lathe([(0.084, 0.0004), (0.084, 0.0016), (0.0, 0.0016)], "seam", 22, m, False, False)
    for x in (-0.484, 0.484):
        for z in (0.020, 0.345, 0.670):
            p.lathe([(0.0052, 0.0), (0.0052, 0.0014), (0.0, 0.0014)], "seam", 8, lean @ T(x, 0.0, z) @ R(90, "X"), False, False)
    for k in range(4):
        x = -0.150 + 0.100 * k
        p.slab((x - 0.034, -0.0022, 0.250), (x + 0.034, 0.001, 0.270), "ivory", 0.0, 1, lean)
    return done(p)


# --- the desk -----------------------------------------------------------------------------------------------------------

TILT = math.degrees(math.atan2(DESK_TOP - DESK_FRONT, DESK_D))
SLOPE = T(0.0, -DESK_D / 2, (DESK_TOP + DESK_FRONT) / 2) @ R(TILT, "X")
HALF = math.hypot(DESK_TOP - DESK_FRONT, DESK_D) / 2


def desk_body(p, drawers=False):
    """A section's case: two louvred doors under the slope, or a stack of drawers beside one plain leaf."""
    hw = DESK_W / 2
    e = [(0.0, 0.0), (0.0, DESK_TOP), (-DESK_D, DESK_FRONT), (-DESK_D, 0.075), (-DESK_D + 0.030, 0.075), (-DESK_D + 0.030, 0.0)]
    v = [(-hw, y, z) for y, z in e] + [(hw, y, z) for y, z in e]
    n = len(e)
    p.add(v, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(1, n - 1)] + [(0, 5, 4, 3, 2, 1), (6, 7, 8, 9, 10, 11)], "sheet_b")
    p.slab((-hw, -DESK_D + 0.028, 0.0), (hw, -DESK_D + 0.034, 0.075), "plinth")
    # A nosing along the front edge, a bead along the back.
    p.tube([(-hw, -DESK_D, DESK_FRONT), (hw, -DESK_D, DESK_FRONT)], 0.0085, "frame", 6)
    p.slab((-hw, -0.012, DESK_TOP - 0.004), (hw, 0.0, DESK_TOP + 0.008), "frame", 0.002)
    if drawers:
        a, b, y = -hw + 0.020, 0.180, -DESK_D - 0.007
        for z0, z1 in ((0.115, 0.345), (0.355, 0.545), (0.555, 0.735)):
            p.slab((a, y - 0.006, z0), (b, -DESK_D + 0.001, z1), "sheet", 0.004)
            z = z1 - 0.062
            p.slab(((a + b) / 2 - 0.085, y - 0.0085, z - 0.022), ((a + b) / 2 + 0.085, y - 0.005, z + 0.020), "shade")
            p.loft([[((a + b) / 2 + x, y - 0.006, z + 0.022), ((a + b) / 2 + x, y - 0.017, z + 0.014), ((a + b) / 2 + x, y - 0.017, z - 0.010), ((a + b) / 2 + x, y - 0.0135, z - 0.010), ((a + b) / 2 + x, y - 0.0135, z + 0.010), ((a + b) / 2 + x, y - 0.006, z + 0.017)] for x in (-0.075, 0.075)], "steel", False)
        p.slab((b + 0.014, y, 0.115), (hw - 0.020, -DESK_D + 0.001, 0.735), "sheet", 0.003)
        p.slab((b + 0.070, y - 0.0030, 0.560), (hw - 0.076, y + 0.001, 0.655), "steel", 0.0015)
        p.slab((b + 0.080, y - 0.0040, 0.570), (hw - 0.086, y, 0.645), "dial_old")
        for x, z in ((b + 0.034, 0.135), (hw - 0.040, 0.135), (b + 0.034, 0.715), (hw - 0.040, 0.715)):
            screw(p, x, y, z, 0.007)
        return
    # Two doors.
    for s in (-1, 1):
        a, b = (-hw + 0.020, -0.008) if s < 0 else (0.008, hw - 0.020)
        p.slab((a, -DESK_D - 0.007, 0.115), (b, -DESK_D + 0.001, 0.735), "sheet", 0.003)
        louvres(p, a + 0.09, b - 0.09, 0.180, 3, -DESK_D - 0.007)
        p.lathe([(0.013, 0.0), (0.013, 0.005), (0.0, 0.006)], "steel", 10, fore(s * 0.045, -DESK_D - 0.007, 0.560), False, False)
        p.slab((s * 0.045 - 0.0045, -DESK_D - 0.018, 0.535), (s * 0.045 + 0.0045, -DESK_D - 0.011, 0.585), "steel", 0.002)


def on(x, v, n=0.0):
    """A place on the slope: x along, v up it from its middle, n out of it."""
    return SLOPE @ T(x, v, n)


def mark(p, m, x, y, z, w, h, paint):
    """A painted oblong lying z above the frame m."""
    p.add([(x - w / 2, y - h / 2, z), (x + w / 2, y - h / 2, z), (x + w / 2, y + h / 2, z), (x - w / 2, y + h / 2, z)], [(0, 1, 2, 3)], paint, False, m)


def knob(p, x, v, paint="bakelite", turn=0.0):
    p.lathe([(0.020, 0.0), (0.0, 0.0025)], "ivory", 10, on(x, v), False, False)
    p.lathe([(0.013, 0.001), (0.011, 0.016), (0.0, 0.016)], paint, 9, on(x, v), False, False)
    mark(p, on(x, v) @ R(turn, "Z"), 0, 0.006, 0.0165, 0.0026, 0.009, "ivory")


def toggle(p, x, v, up=True):
    p.lathe([(0.0088, 0.0), (0.0, 0.006)], "steel", 6, on(x, v), False, False)
    p.tube([(0, 0, 0.005), (0, 0.010 if up else -0.010, 0.021)], [0.0026, 0.0042], "steel", 5, xf=on(x, v))


def lever(p, x, at):
    """A quadrant: a slotted plate up the slope and a lever with a ball in it."""
    p.box((0, 0, 0.0015), (0.058, 0.176, 0.003), "bakelite", xf=on(x, 0.0))
    mark(p, on(x, 0.0), 0.0, 0.0, 0.0034, 0.009, 0.150, "seam")
    for k in range(7):
        mark(p, on(x, 0.0), 0.018, -0.066 + 0.022 * k, 0.0034, 0.013 if k % 3 == 0 else 0.007, 0.0018, "ivory")
    v = -0.060 + 0.120 * at
    p.tube([(0, v, 0.0), (0, v + 0.004, 0.022)], 0.0042, "steel", 5, xf=on(x, 0.0))
    ball(p, (0, v + 0.005, 0.027), 0.0100, "bakelite_red", xf=on(x, 0.0), seg=8, rows=5)


def small_dial(p, x, v, r, at):
    m = on(x, v)
    p.lathe([(r, 0.0), (r * 0.98, 0.011), (r * 0.86, 0.012), (r * 0.84, 0.004)], "bakelite", 16, m, False, False)
    p.lathe([(r * 0.85, 0.004), (0.0, 0.004)], "dial_old", 16, m, False, False)
    for k in range(7):
        a = math.radians(225 - 45 * k)
        mark(p, m @ R(math.degrees(a), "Z"), r * 0.68, 0, 0.0048, r * 0.20, r * 0.05, "ink")
    mark(p, m @ R(225 - 270 * at, "Z"), r * 0.28, 0, 0.0075, r * 0.80, r * 0.055, "ink")
    p.lathe([(r * 0.13, 0.004), (0.0, 0.0095)], "ink", 6, m, True, False)


def section_keys(p):
    """The section the machine was run from: two quadrants, three dials, rows of keys."""
    desk_body(p)
    for s in (-1, 1):
        lever(p, s * 0.520, 0.0 if s < 0 else 0.35)
        lever(p, s * 0.440, 0.0)
    for k in range(3):
        small_dial(p, -0.140 + 0.140 * k, 0.046, 0.050, 0.0)
    for k in range(10):
        toggle(p, -0.315 + 0.070 * k, -0.050, k in (1, 4, 5, 8))
    for k in range(5):
        p.box((-0.280 + 0.140 * k, -0.083, 0.001), (0.095, 0.015, 0.002), "ivory", xf=SLOPE)
    for s in (-1, 1):
        knob(p, s * 0.300, 0.065, turn=-30 * s)
        knob(p, s * 0.300, 0.012, turn=60)


def section_watch(p):
    """The section somebody watched it from: one large dial, three long meters lying beside it, a plate whose switches have
    been taken out (its holes capped but two), and drawers under it."""
    desk_body(p, True)
    small_dial(p, -0.030, 0.008, 0.086, 0.0)
    for k in range(3):
        m = on(-0.375, 0.058 - 0.058 * k)
        p.box((0, 0, 0.008), (0.330, 0.046, 0.016), "bakelite", 0.004, xf=m)
        mark(p, m, 0, 0, 0.0164, 0.290, 0.028, "dial_old")
        for i in range(9):
            mark(p, m, -0.128 + 0.032 * i, 0.004 if i % 2 else 0.0, 0.0168, 0.0026, 0.010 if i % 2 else 0.018, "ink")
        mark(p, m, -0.128 + (0.0, 0.0, 0.21)[k], 0.0, 0.0172, 0.0050, 0.026, "ink_red")
    m = on(0.350, 0.006)
    p.box((0, 0, 0.002), (0.420, 0.168, 0.004), "sheet", 0.001, xf=m)
    for i in range(6):
        for v in (-0.042, 0.042):
            q = m @ T(-0.165 + 0.066 * i, v, 0.004)
            if (i, v) in ((2, 0.042), (4, -0.042)):
                p.lathe([(0.016, 0.0003), (0.0, 0.0003)], "seam", 10, q, False, False)
                p.tube([(0.004, 0, -0.002), (0.006, 0.004, 0.014), (0.022, 0.010, 0.020), (0.034, 0.004, 0.010)], 0.0026, "wire_red" if v > 0 else "wire_black", 5, 0.006, 2, xf=q)
            else:
                p.lathe([(0.019, 0.0), (0.017, 0.004), (0.0, 0.005)], "steel", 10, q, False, False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.lathe([(0.006, 0.0), (0.0, 0.003)], "brass", 6, m @ T(sx * 0.198, sy * 0.072, 0.004), False, False)


def face_up(ob, out):
    """A painted mark is one loose flat face, and which side of it is its front is a guess when a piece is finished: those
    that lie along `out` are turned to look that way."""
    bm = kit.bmesh.new()
    bm.from_mesh(ob.data)
    turned = [f for f in bm.faces if all(len(e.link_faces) == 1 for e in f.edges) and f.normal.dot(out) < -0.9]
    kit.bmesh.ops.reverse_faces(bm, faces=turned)
    bm.to_mesh(ob.data)
    bm.free()
    print("turned", len(turned), "marks")
    return ob


def desk_plain():
    """Both plain sections in one piece and one picture, side by side (keys at x -0.6, watch at x 0.6), so that the game
    draws the whole row of them at once: client/station_floor_dress.gd takes it apart at x 0."""
    p = Piece("desk_plain")
    for s, section in ((-1, section_keys), (1, section_watch)):
        had = set(p.bm.verts)
        section(p)
        for v in p.bm.verts:
            if v not in had:
                v.co.x += s * DESK_W / 2
    return face_up(done(p), SLOPE.to_3x3() @ kit.Vector((0, 0, 1)))


def desk_call():
    """The section somebody called from: the telephone lies off its rest, and its cord runs over the edge."""
    p = Piece("desk_call")
    desk_body(p)
    # The dial and the empty rest.
    m = on(-0.300, 0.012)
    p.box((0, 0, 0.003), (0.230, 0.180, 0.006), "bakelite", 0.003, xf=m)
    q = m @ T(0.052, 0.0, 0.006)
    p.lathe([(0.052, 0.0), (0.052, 0.004), (0.046, 0.007), (0.018, 0.007), (0.016, 0.009), (0.0, 0.009)], "steel", 24, q)
    for k in range(10):
        a = math.radians(-40 + 29 * k)
        p.lathe([(0.0066, 0.0072), (0.0, 0.0072)], "ink", 9, q @ T(0.033 * math.cos(a), 0.033 * math.sin(a), 0), False, False)
    for s in (-1, 1):
        p.tube([(-0.062, s * 0.052, 0.004), (-0.062, s * 0.052, 0.018), (-0.062, s * 0.064, 0.024)], 0.0052, "steel", 7, 0.004, 3, xf=m)
    # The handset, on its back along the front edge.
    h = on(0.020, -0.070)
    p.tube([(-0.072, 0.0, 0.010), (-0.030, 0.004, 0.0165), (0.030, 0.004, 0.0165), (0.072, 0.0, 0.010)], [0.011, 0.0090, 0.0090, 0.011], "bakelite", 10, 0.02, 4, xf=h)
    for s in (-1, 1):
        p.lathe([(0.018, 0.0), (0.024, 0.006), (0.024, 0.014), (0.019, 0.017), (0.0, 0.0155)], "bakelite", 16, h @ T(s * 0.078, 0.0, 0.001))
    p.tube([(0.098, -0.070, 0.008), (0.140, -0.088, 0.006), (0.180, -0.108, 0.010)], 0.0036, "cloth", 6, 0.02, 4, xf=SLOPE)
    p.tube([(0.180, -DESK_D - 0.006, DESK_FRONT + 0.004), (0.186, -DESK_D - 0.014, 0.740), (0.196, -DESK_D - 0.013, 0.52), (0.176, -DESK_D - 0.013, 0.34), (0.186, -DESK_D - 0.013, 0.180)], 0.0036, "cloth", 6, 0.03, 4)
    # A pad with its top sheet torn, a pencil; dead keys and two dials beyond them.
    p.box((0, 0, 0.004), (0.110, 0.145, 0.008), "card", 0.001, xf=on(0.050, 0.030) @ R(4, "Z"))
    p.box((0, 0.068, 0.0085), (0.110, 0.012, 0.002), "wire_red", xf=on(0.050, 0.030) @ R(4, "Z"))
    for k in range(5):
        mark(p, on(0.050, 0.030) @ R(4, "Z"), -0.006 - 0.004 * (k % 2), 0.036 - 0.020 * k, 0.0084, 0.080 - 0.018 * (k % 3), 0.0020, "ink")
    p.tube([(0.150, -0.010, 0.0045), (0.176, 0.066, 0.0045)], 0.0036, "yellow", 6, xf=SLOPE)
    for k in range(2):
        small_dial(p, 0.300 + 0.130 * k, 0.040, 0.052, 0.0)
    for k in range(5):
        toggle(p, 0.255 + 0.062 * k, -0.055, k != 3)
    lever(p, 0.550, 0.0)
    return done(p)


# --- the service cabinet and the landing ----------------------------------------------------------------------------------

def cabinet():
    """The marked cabinet. Flat for the game's own plate (z 1.14 to 1.54) and stripes (z 0.06 to 0.18); the fuse goes in its
    clips at z 1.05, y -0.40; the lamp in the ring at x 0.20."""
    p = Piece("cabinet")
    w, d = 0.40, 0.36
    p.slab((-w, -d, 0.0), (w, 0.0, 1.572), "grey", 0.006, 2)
    p.slab((-w - 0.010, -d - 0.010, 1.570), (w + 0.010, 0.0, 1.670), "yellow", 0.006, 2)
    p.tube([(-w - 0.010, -d - 0.010, 1.574), (w + 0.010, -d - 0.010, 1.574)], 0.004, "grey_dark", 6)
    # The door: a pressed leaf on two hinges, a tee handle, a folded edge round it.
    p.slab((-0.362, -d - 0.0015, 0.205), (0.362, -d + 0.001, 0.945), "seam")
    p.slab((-0.355, -d - 0.012, 0.212), (0.355, -d + 0.001, 0.938), "grey", 0.004, 2)
    p.slab((-0.290, -d - 0.0150, 0.280), (0.290, -d - 0.010, 0.870), "grey_dark", 0.0025)
    p.slab((-0.278, -d - 0.0165, 0.292), (0.278, -d - 0.012, 0.858), "grey", 0.002)
    for z in (0.330, 0.820):
        p.lathe([(0.011, -0.040), (0.011, 0.040)], "steel", 10, T(-0.362, -d - 0.010, z))
        for q in (-0.013, 0.013):
            p.lathe([(0.0118, -0.0015), (0.0118, 0.0015)], "grey_dark", 10, T(-0.362, -d - 0.010, z + q))
    p.lathe([(0.030, 0.012), (0.030, 0.018), (0.0, 0.019)], "steel", 16, fore(0.322, -d, 0.575), False, False)
    p.lathe([(0.010, 0.018), (0.009, 0.034)], "steel", 10, fore(0.322, -d, 0.575))
    p.tube([(0.322, -d - 0.036, 0.520), (0.322, -d - 0.040, 0.575), (0.322, -d - 0.036, 0.630)], [0.0085, 0.0105, 0.0085], "steel", 9)
    # The holder: porcelain, two copper clips, a black well behind the fuse, the lamp's ring.
    p.slab((-0.112, -d - 0.014, 0.968), (0.112, -d + 0.001, 1.132), "porcelain", 0.007, 2)
    p.slab((-0.090, -d - 0.0155, 0.992), (0.090, -d - 0.012, 1.108), "seam", 0.0)
    for s in (-1, 1):
        x = s * 0.066
        p.slab((x - 0.013, -d - 0.022, 1.016), (x + 0.013, -d - 0.012, 1.084), "copper", 0.002)
        for q in (-1, 1):
            p.tube([(x, -d - 0.018, 1.05 + q * 0.030), (x, -d - 0.040, 1.05 + q * 0.030), (x, -d - 0.056, 1.05 + q * 0.024), (x, -d - 0.064, 1.05 + q * 0.031)], 0.0055, "copper", 6, 0.008, 3)
        for q in (-1, 1):
            screw(p, s * 0.100, -d - 0.014, 1.05 + q * 0.066, 0.006, "brass")
    p.lathe([(0.046, 0.0), (0.046, 0.008), (0.040, 0.012), (0.033, 0.012), (0.031, 0.004)], "steel", 18, fore(0.200, -d, 1.050), True, False)
    for s in (-1, 1):
        for k in range(6):
            z = 0.42 + 0.055 * k
            p.add([(s * w, -0.29, z), (s * w, -0.07, z), (s * (w + 0.012), -0.07, z + 0.006), (s * (w + 0.012), -0.29, z + 0.006), (s * w, -0.29, z + 0.034), (s * w, -0.07, z + 0.034)],
                  [(0, 1, 2, 3), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)] if s < 0 else [(3, 2, 1, 0), (4, 5, 2, 3), (4, 3, 0), (2, 5, 1)], "grey_dark")
    # The cables go up from its head and into a gland box on the wall: each ends inside a collar, none in the air.
    p.slab((-0.285, -0.020, 1.735), (0.285, 0.0, 1.808), "grey", 0.004, 2)
    for s in (-1, 1):
        for z in (1.747, 1.796):
            screw(p, s * 0.268, -0.020, z, 0.0055)
    for x in (-0.20, 0.0, 0.20):
        p.lathe([(0.040, 1.668), (0.040, 1.680), (0.028, 1.684), (0.028, 1.700)], "steel", 12, T(x, -0.060, 0.0))
        p.tube([(x, -0.060, 1.690), (x, -0.060, 1.7715), (x, -0.015, 1.7715)], 0.020, "wire_black", 9, 0.026, 4)
        p.lathe([(0.033, 0.0), (0.033, 0.010), (0.027, 0.016), (0.0205, 0.016)], "steel", 12, fore(x, -0.0195, 1.7715), True, False)
    return done(p)


def hook():
    """A coat peg on its moulded board, a blank brass tag over it. It is seen from across the landing: the board is dark, and
    on it a pale cast plate, a long arm and two lower ones spread to the sides, each with a porcelain knob."""
    p = Piece("hook")
    p.slab((-0.150, -0.018, -0.150), (0.150, 0.0, 0.150), "board_edge", 0.006)
    p.slab((-0.126, -0.026, -0.126), (0.126, -0.016, 0.126), "board_dark", 0.004)
    p.slab((-0.034, -0.0285, 0.094), (0.034, -0.024, 0.118), "brass")
    for s in (-1, 1):
        screw(p, s * 0.027, -0.0285, 0.106, 0.0034, "ink")
        screw(p, s * 0.137, -0.018, 0.137, 0.005)
        screw(p, s * 0.137, -0.018, -0.137, 0.005)
    # The cast plate, long and rounded at both ends, two screws in it.
    p.loft([[(x, y, z - 0.012) for x, z in kit.rounded(w, h, w * 0.49, 4)][::-1] for w, h, y in ((0.056, 0.176, -0.025), (0.056, 0.176, -0.031), (0.042, 0.160, -0.036))], "cast", False)
    for z in (0.056, -0.080):
        p.lathe([(0.0065, 0.0), (0.0, 0.0030)], "ink", 6, fore(0, -0.036, z), False, False)

    def knob_on(at, r):
        ball(p, at, (r, r, r * 0.86), "porcelain", seg=10, rows=6)
    # The hat's arm, out and up; the coats' arms, down, out to both sides and up.
    p.tube([(0, -0.032, 0.020), (0, -0.082, 0.006), (0, -0.122, 0.030), (0, -0.123, 0.056)], [0.0125, 0.0105, 0.0090, 0.0080], "cast", 7, 0.030, 3)
    knob_on((0, -0.123, 0.066), 0.0205)
    for s in (-1, 1):
        p.tube([(0, -0.033, -0.040), (s * 0.030, -0.062, -0.074), (s * 0.072, -0.084, -0.066), (s * 0.080, -0.088, -0.034)], [0.0110, 0.0095, 0.0082, 0.0074], "cast", 6, 0.024, 3)
        knob_on((s * 0.080, -0.088, -0.026), 0.0180)
    return done(p)


def card_slot():
    """A time card in its steel pocket: ruled, clocked in all the way down, the last line empty."""
    p = Piece("card_slot")
    p.slab((-0.080, -0.010, -0.150), (0.080, 0.0, 0.150), "grey_dark", 0.004, 2)
    for s in (-1, 1):
        p.slab((s * 0.066, -0.044, -0.140), (s * 0.058, -0.008, 0.030), "grey", 0.002)
    p.slab((-0.066, -0.044, -0.144), (0.066, -0.008, -0.134), "grey", 0.002)
    p.slab((-0.066, -0.046, -0.142), (0.066, -0.040, -0.050), "grey", 0.002)
    p.tube([(-0.066, -0.043, -0.050), (0.066, -0.043, -0.050)], 0.0040, "grey", 7)
    tip = T(0, -0.026, -0.130) @ R(4, "X")
    p.slab((-0.050, -0.0015, 0.0), (0.050, 0.0015, 0.232), "card", 0.0, 1, tip)
    p.slab((-0.046, -0.0022, 0.208), (0.046, -0.001, 0.224), "ink", 0.0, 1, tip)
    for k in range(6):
        z = 0.192 - 0.017 * k
        p.slab((-0.046, -0.0019, z - 0.0006), (0.046, -0.001, z + 0.0006), "ink", 0.0, 1, tip)
        if k < 5:
            for x in (-0.026, 0.020):
                p.slab((x - 0.013, -0.0021, z - 0.0125), (x + 0.010, -0.001, z - 0.0055), "wire_red" if x > 0 else "ink", 0.0, 1, tip)
    for s in (-1, 1):
        screw(p, s * 0.066, -0.010, 0.134, 0.0052)
    return done(p)


def table():
    """The small table by the lift: four boards on an angle-iron frame. Its top is what the cassette lies on."""
    p = Piece("table")
    hx, hy, top = 0.33, 0.25, 0.90
    rnd = random.Random("table")
    for k in range(4):
        y0 = -hy + 0.125 * k
        p.slab((-hx, y0 + 0.0012, top - 0.028), (hx, y0 + 0.1238, top - (0.0006 if k in (0, 3) else 0.0)), "wood" if k % 2 else "wood_dark", 0.0025)
        for s in (-1, 1):
            p.lathe([(0.0060, 0.0), (0.0, 0.0006)], "iron", 8, T(s * (hx - 0.040), y0 + 0.0625 + rnd.uniform(-0.01, 0.01), top - 0.0004), False, False)
    e = 0.026
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * (hx - 0.022), sy * (hy - 0.022)
            p.slab((x, y, 0.0), (x - sx * 0.004, y - sy * e, top - 0.030), "iron")
            p.slab((x, y, 0.0), (x - sx * e, y - sy * 0.004, top - 0.030), "iron")
            p.slab((x + sx * 0.003, y + sy * 0.003, 0.0), (x - sx * 0.030, y - sy * 0.030, 0.006), "iron")
    a, b = hx - 0.022, hy - 0.022
    for z in (top - 0.056, 0.200):
        for s in (-1, 1):
            p.slab((-a, s * b, z), (a, s * (b - 0.004), z + 0.026), "iron")
            p.slab((s * a, -b, z), (s * (a - 0.004), b, z + 0.026), "iron")
    for s in (-1, 1):
        # A brace corner to corner at each end.
        p.tube([(s * (a - 0.004), -b, 0.226), (s * (a - 0.004), b, top - 0.056)], 0.005, "iron", 6)
        p.tube([(s * (a - 0.010), b, 0.226), (s * (a - 0.010), -b, top - 0.056)], 0.005, "iron", 6)
    return done(p)


# --- the turbine hall ------------------------------------------------------------------------------------------------------

TURB_W, TURB_D, TURB_TOP = 1.25, 2.68, 2.50      # half its width, how far it stands out of the end wall, its height
AXIS = 1.40                                       # the shaft's height


def revolve(p, prof, paints, a0=0.0, a1=360.0, n=32, z=AXIS):
    """A closed outline of (radius, y) turned about the shaft from a0 to a1 degrees (0 along +X, 90 up). `paints`: one, or
    one for each side of the outline. A part turn is closed at both ends."""
    full = abs(a1 - a0) >= 359.9
    m = len(prof)
    if isinstance(paints, str):
        paints = [paints] * m
    cols = n if full else n + 1
    verts = []
    for k in range(cols):
        a = math.radians(a0 + (a1 - a0) * k / n)
        verts += [(r * math.cos(a), y, z + r * math.sin(a)) for r, y in prof]
    for paint in dict.fromkeys(paints):
        faces = []
        for k in range(n):
            q = (k + 1) % cols
            faces += [(k * m + i, k * m + (i + 1) % m, q * m + (i + 1) % m, q * m + i) for i in range(m) if paints[i] == paint]
        if not full and paint == paints[0]:
            faces += [tuple(range(m)), tuple(reversed(range((cols - 1) * m, cols * m)))]
        p.add(verts, faces, paint, False)


def blade(p, turn, y, r0, r1, chord, lean, paint, steps=4, bent=0.0, thick=0.16, tip=True):
    """One blade of a wheel: `lean` its angle to the shaft at the root and at the tip, `chord` its breadth at both. Its root is
    open (it stands in the drum), and so is its tip where a band closes the wheel."""
    a = math.radians(turn)
    er, et = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
    verts = []
    for i in range(steps):
        t = i / (steps - 1)
        r = r0 + (r1 - r0) * t
        c = chord[0] + (chord[1] - chord[0]) * t
        b = math.radians(lean[0] + (lean[1] - lean[0]) * t)
        # Along the chord, and across it: the belly stands off to one side.
        u, w = (math.sin(b), -math.cos(b)), (math.cos(b), math.sin(b))
        off = bent * t * t
        for s, h in ((-0.5, 0.0), (0.02, thick), (0.5, 0.0), (0.02, thick * 0.35)):
            q, d = c * (u[0] * s + w[0] * h) + off, c * (u[1] * s + w[1] * h)
            verts.append((er[0] * r + et[0] * q, y + d - abs(off) * 0.6, AXIS + er[1] * r + et[1] * q))
    faces = []
    for i in range(steps - 1):
        for k in range(4):
            l = (k + 1) % 4
            faces.append((i * 4 + k, i * 4 + l, i * 4 + 4 + l, i * 4 + 4 + k))
    if tip:
        faces.append(tuple(range(steps * 4 - 4, steps * 4)))
    p.add(verts, faces, paint, False)


def bolts(p, n, r, y, size, paint, start=0.0, span=360.0, z=AXIS):
    """Hexagon heads in a ring on a face that looks along -Y."""
    for k in range(n):
        a = math.radians(start + span * k / n)
        p.lathe([(size, 0.0), (size * 0.92, size * 0.80), (0.0, size * 0.95)], paint, 6, fore(r * math.cos(a), y, z + r * math.sin(a)), False, False)


def turbine():
    """The stopped engine at the hall's end, seen from the lift: the last wheel's blades face down the hall, the casing's top
    half gone from the three great wheels, the steam end still shut. Origin on the end wall's foot; nothing of it wider than
    TURB_W to a side, further out than TURB_D or higher than TURB_TOP. Three blades of the first wheel have let go."""
    p = Piece("turbine")
    rnd = random.Random("turbine")
    W, D = TURB_W, TURB_D
    # The bed: a cast box with sunk panels, a lip round its head, feet bolted down.
    p.slab((-W + 0.05, -D + 0.05, 0.0), (W - 0.05, -0.002, 0.36), "bed", 0.012, 1)
    p.slab((-W, -D, 0.0), (W, -0.002, 0.060), "bed_dark", 0.010, 1)
    p.slab((-W + 0.015, -D + 0.015, 0.350), (W - 0.015, -0.002, 0.412), "bed", 0.012, 1)
    for x0, x1 in ((-1.09, -0.42), (-0.33, 0.33), (0.42, 1.09)):
        p.slab((x0, -D + 0.040, 0.095), (x1, -D + 0.055, 0.325), "bed_dark")
        p.slab((x0 + 0.030, -D + 0.036, 0.120), (x1 - 0.030, -D + 0.045, 0.300), "bed")
    p.slab((-0.150, -D + 0.032, 0.165), (0.150, -D + 0.040, 0.255), "iron", 0.003)
    for s in (-1, 1):
        for k in range(4):
            y0 = -D + 0.13 + 0.63 * k
            p.slab((s * (W - 0.056), y0, 0.095), (s * (W - 0.040), y0 + 0.52, 0.325), "bed_dark")
            p.slab((s * (W - 0.050), y0 + 0.03, 0.120), (s * (W - 0.036), y0 + 0.49, 0.300), "bed")
        for k in range(6):
            p.lathe([(0.026, 0.0), (0.024, 0.024), (0.0, 0.026)], "iron", 6, T(s * (W - 0.026), -D + 0.16 + 0.46 * k, 0.058), False, False)
    for x in (-0.95, -0.35, 0.35, 0.95):
        p.lathe([(0.026, 0.0), (0.024, 0.024), (0.0, 0.026)], "iron", 6, T(x, -D + 0.026, 0.058), False, False)
    # The lower casing: a deep cradle, thick at its mouth, stepping in toward the steam end, black inside.
    mouth, waist, back = -2.36, -1.62, -1.00
    revolve(p, [(1.045, mouth), (1.150, mouth), (1.150, mouth + 0.120), (1.105, mouth + 0.150), (1.105, waist), (0.965, waist + 0.130), (0.965, back),
                (0.800, back), (0.800, waist + 0.150), (1.045, waist - 0.060)],
            ["rim", "case", "case", "case", "case", "case", "case", "hollow", "hollow", "hollow"], 180, 360, 26)
    for y in (-2.02, -1.80):
        revolve(p, [(1.100, y), (1.145, y), (1.145, y + 0.045), (1.100, y + 0.045)], "case", 184, 356, 24)
    revolve(p, [(0.960, -1.27), (1.010, -1.27), (1.010, -1.225), (0.960, -1.225)], "case", 184, 356, 20)
    # Its split line: a flange down each side with the studs still standing in it, the nuts off.
    for s in (-1, 1):
        p.slab((s * 1.040, mouth, AXIS - 0.085), (s * (W - 0.004), waist + 0.02, AXIS + 0.004), "rim", 0.010, 1)
        p.slab((s * 0.800, waist, AXIS - 0.085), (s * 1.120, back, AXIS + 0.004), "rim", 0.010, 1)
        for k in range(7):
            x, y = s * 1.185, mouth + 0.065 + 0.108 * k
            p.lathe([(0.0165, 0.0), (0.0150, 0.122 + 0.004 * (k % 3)), (0.0, 0.127)], "stud", 6, T(x, y, AXIS), True, False)
            if k in (0, 4) if s > 0 else k == 2:
                p.lathe([(0.034, 0.0), (0.034, 0.030), (0.028, 0.034), (0.017, 0.034)], "steel", 6, T(x, y, AXIS + 0.003), False, False)
        for k in range(4):
            p.lathe([(0.0145, 0.0), (0.0130, 0.106), (0.0, 0.112)], "stud", 6, T(s * 1.055, waist + 0.10 + 0.145 * k, AXIS), True, False)
        # Its feet on the bed.
        for y in (-2.20, -1.30):
            p.slab((s * 0.700, y - 0.10, 0.405), (s * 1.120, y + 0.10, 0.450), "case", 0.006)
            p.add([(s * 0.76, y, 0.44), (s * 1.10, y, 0.44), (s * 1.10, y, 0.88), (s * 0.98, y, 0.88), (s * 0.76, y + 0.05, 0.44), (s * 1.10, y + 0.05, 0.44), (s * 1.10, y + 0.05, 0.88), (s * 0.98, y + 0.05, 0.88)],
                  [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "case")
    # The wheels: the first one great and pale, the next ones less and darker behind it.
    n, y1 = 34, -2.20
    gone = {5: 0.30, 6: 0.0, 7: 0.16}             # what is left of the three that let go
    for k in range(n):
        turn = 8.0 + 360.0 * k / n
        if k in gone:
            if gone[k] > 0.0:
                blade(p, turn, y1, 0.425, 0.425 + 0.59 * gone[k], (0.098, 0.112), (30, 42), "blade_torn", 2)
            continue
        bent = {4: 0.045, 8: -0.085, 9: -0.025}.get(k, 0.0)
        blade(p, turn, y1, 0.425, 1.018, (0.098, 0.158), (28, 63), "blade" if rnd.random() < 0.72 else "blade_b", 3, bent)
    p.tube([(0.77 * math.cos(math.radians(8 + 360 * (k + 0.5) / n)), y1 - 0.012, AXIS + 0.77 * math.sin(math.radians(8 + 360 * (k + 0.5) / n))) for k in range(8, n + 4)], 0.0085, "stud", 4)
    for y, r, count, start in ((-1.84, 0.905, 30, 3.0), (-1.50, 0.785, 28, 9.0), (-1.19, 0.690, 26, 5.0)):
        for k in range(count):
            blade(p, start + 360.0 * k / count, y, 0.415, r, (0.092, 0.132), (32, 56), "blade_far", 2, tip=False)
        revolve(p, [(r - 0.004, y - 0.050), (r + 0.012, y - 0.050), (r + 0.012, y + 0.050), (r - 0.004, y + 0.050)], "blade_b", 0, 360, 26)
    # The drum they stand on; the first wheel's face, dished, with its ring of holes.
    revolve(p, [(0.0001, -2.10), (0.350, -2.10), (0.350, -1.02), (0.0001, -1.02)], "drum", 0, 360, 14)
    for y in (-2.20, -1.84, -1.50, -1.19):
        revolve(p, [(0.330, y - 0.062), (0.432, y - 0.062), (0.432, y + 0.062), (0.330, y + 0.062)], "drum", 0, 360, 20)
    p.lathe([(0.425, 0.0), (0.418, 0.026), (0.372, 0.030), (0.340, 0.004), (0.262, -0.006), (0.236, 0.030), (0.215, 0.044), (0.0, 0.044)], "disc", 34, fore(0, y1 - 0.050, AXIS), False, False)
    for k in range(9):
        a = math.radians(40.0 * k + 10)
        p.lathe([(0.024, 0.0), (0.0, 0.0)], "hollow", 10, fore(0.300 * math.cos(a), y1 - 0.0470, AXIS + 0.300 * math.sin(a)), False, False)
    bolts(p, 17, 0.395, y1 - 0.079, 0.0125, "stud")
    # The shaft's end: a coupling with nothing on it, bolt holes round its face, bright where it ran.
    p.lathe([(0.112, 0.0), (0.112, 0.090), (0.104, 0.094), (0.104, 0.200), (0.198, 0.206), (0.204, 0.214), (0.204, 0.282), (0.196, 0.290), (0.090, 0.290), (0.082, 0.276), (0.0, 0.276)], "shaft", 26, fore(0, y1 - 0.090, AXIS), False, False)
    for k in range(10):
        a = math.radians(36.0 * k)
        p.lathe([(0.0185, 0.0), (0.0, 0.0)], "hollow", 9, fore(0.148 * math.cos(a), y1 - 0.3812, AXIS + 0.148 * math.sin(a)), False, False)
    # The bearing under it: a tapered pedestal on the bed, its lower half round the shaft, the cap off.
    yb0, yb1 = -2.47, -2.32
    p.loft([[(-0.300, yb0 - 0.035, 0.405), (0.300, yb0 - 0.035, 0.405), (0.300, yb1 + 0.0, 0.405), (-0.300, yb1 + 0.0, 0.405)],
            [(-0.215, yb0 - 0.010, 0.700), (0.215, yb0 - 0.010, 0.700), (0.215, yb1, 0.700), (-0.215, yb1, 0.700)],
            [(-0.180, yb0, 1.160), (0.180, yb0, 1.160), (0.180, yb1, 1.160), (-0.180, yb1, 1.160)]], "case", False)
    revolve(p, [(0.108, yb0), (0.198, yb0), (0.198, yb1), (0.108, yb1)], ["brass", "rim", "rim", "rim"], 180, 360, 14)
    for s in (-1, 1):
        p.slab((s * 0.108, yb0, AXIS - 0.050), (s * 0.262, yb1, AXIS), "rim", 0.006)
        p.lathe([(0.0135, 0.0), (0.0135, 0.130), (0.008, 0.138)], "stud", 7, T(s * 0.230, (yb0 + yb1) / 2, AXIS), True, True)
    p.tube([(0.225, yb0 - 0.004, 1.090), (0.330, yb0 + 0.010, 1.060), (0.350, yb0 + 0.020, 0.640), (0.420, yb0 + 0.030, 0.418)], 0.014, "iron", 7, 0.040, 3)
    # The steam end, still shut: a ribbed barrel, its bolted flanges, a neck to the wall.
    revolve(p, [(0.120, back - 0.030), (0.900, back - 0.030), (0.900, back + 0.055), (0.780, back + 0.070), (0.760, -0.600), (0.690, -0.420), (0.690, -0.200), (0.120, -0.200)],
            ["case", "rim", "rim", "case", "case", "case", "case", "case"], 0, 360, 34)
    revolve(p, [(0.300, -0.210), (0.420, -0.210), (0.420, -0.002), (0.300, -0.002)], "case", 0, 360, 14)
    bolts(p, 20, 0.845, back - 0.030, 0.021, "stud", 4, 360)
    for y in (-0.78, -0.62):
        revolve(p, [(0.740, y), (0.800, y), (0.800, y + 0.040), (0.740, y + 0.040)], "case", 0, 360, 30)
    for s in (-1, 1):
        p.slab((s * 0.700, back + 0.02, AXIS - 0.062), (s * 0.905, -0.20, AXIS + 0.062), "rim", 0.010, 1)
        for k in range(5):
            p.lathe([(0.026, 0.0), (0.026, 0.026), (0.012, 0.030), (0.0, 0.054)], "stud", 6, T(s * 0.858, back + 0.105 + 0.145 * k, AXIS + 0.061), False, False)
        p.slab((s * 0.52, -0.86, 0.405), (s * 0.86, -0.30, 0.480), "case", 0.008)
        p.slab((s * 0.60, -0.80, 0.470), (s * 0.80, -0.36, 0.960), "case", 0.012)
    # On its back: the valve chest, three stems with their wheels, and two great steam pipes over to the wall.
    p.slab((-0.420, -0.800, 2.020), (0.420, -0.400, 2.235), "case", 0.016, 2)
    p.slab((-0.445, -0.825, 2.225), (0.445, -0.375, 2.262), "rim", 0.008, 1)
    for k, x in enumerate((-0.270, 0.0, 0.270)):
        p.lathe([(0.050, 0.0), (0.050, 0.026), (0.024, 0.034), (0.020, 0.090), (0.011, 0.096), (0.011, 0.196)], "steel", 10, T(x, -0.600, 2.260), False)
        p.ring((x, -0.600, 2.420 + 0.018 * (k % 2)), (0, 0, 1), 0.085, 0.0100, "wheel_red", 16, 6)
        for q in range(2):
            c, s = math.cos(0.5 + k + q * PI / 2), math.sin(0.5 + k + q * PI / 2)
            p.tube([(x - 0.083 * c, -0.600 - 0.083 * s, 2.420 + 0.018 * (k % 2)), (x + 0.083 * c, -0.600 + 0.083 * s, 2.420 + 0.018 * (k % 2))], 0.0072, "wheel_red", 5)
    for s in (-1, 1):
        p.tube([(s * 0.400, -0.560, 2.120), (s * 0.780, -0.560, 2.120), (s * 0.780, -0.002, 2.120)], 0.112, "lagging", 14, 0.200, 6)
        p.lathe([(0.150, -0.022), (0.150, 0.022)], "rim", 16, T(s * 0.445, -0.560, 2.120) @ R(90, "Y"), False)
        for y in (-0.300, -0.100):
            p.lathe([(0.1155, -0.012), (0.1155, 0.012)], "band", 14, T(s * 0.780, y, 2.120) @ R(90, "X"), False)
    # What the last shift left: a long spanner over two studs.
    m = T(1.170, -1.985, AXIS + 0.012) @ R(97, "Z")
    p.box((0, 0, 0.012), (0.520, 0.034, 0.015), "steel", 0.004, xf=m)
    for s in (-1, 1):
        p.lathe([(0.044, 0.0), (0.044, 0.024), (0.026, 0.024), (0.026, 0.0)], "steel", 12, m @ T(s * 0.275, 0, 0.0), False, False)
    return done(p)


CRANE_W, CRANE_D = 9.0, 1.5          # between the runways' middles; along the hall
CRANE_LO, CRANE_HI = 2.62, 3.14


def crane():
    """The hall's crane, parked: two riveted girders from runway to runway, the carriages that carry them, a trolley with its
    rope wound on the drum: no hook, nothing hangs. Origin on the floor under its middle; the span runs along X."""
    p = Piece("crane")
    hw, lo = CRANE_W / 2, 0.0
    for s in (-1, 1):
        # A girder: a web with flanges, stiffeners outside, a deeper middle than ends.
        y = s * 0.36
        top = 0.330
        for a, b in ((-hw + 0.10, -hw + 1.00), (hw - 1.00, hw - 0.10)):
            deep = (0.130, 0.0) if a < 0 else (0.0, 0.130)
            p.add([(a, y - 0.012, lo + deep[0]), (b, y - 0.012, lo + deep[1]), (b, y - 0.012, top), (a, y - 0.012, top), (a, y + 0.012, lo + deep[0]), (b, y + 0.012, lo + deep[1]), (b, y + 0.012, top), (a, y + 0.012, top)],
                  [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "crane")
            p.add([(a, y - 0.085, lo + deep[0]), (b, y - 0.085, lo + deep[1]), (b, y + 0.085, lo + deep[1]), (a, y + 0.085, lo + deep[0]), (a, y - 0.085, lo + deep[0] + 0.020), (b, y - 0.085, lo + deep[1] + 0.020), (b, y + 0.085, lo + deep[1] + 0.020), (a, y + 0.085, lo + deep[0] + 0.020)],
                  [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "crane_dark")
        p.slab((-hw + 1.00, y - 0.012, lo + 0.010), (hw - 1.00, y + 0.012, top), "crane")
        p.slab((-hw + 1.00, y - 0.085, lo), (hw - 1.00, y + 0.085, lo + 0.020), "crane_dark")
        p.slab((-hw + 0.10, y - 0.085, top - 0.020), (hw - 0.10, y + 0.085, top), "crane")
        p.slab((-hw + 0.10, y - 0.022, top), (hw - 0.10, y + 0.022, top + 0.026), "stud")
        for k in range(15):
            x = -3.36 + 0.48 * k
            # Outside only: nobody sees between the girders.
            p.slab((x - 0.012, y + s * 0.020, lo + 0.020), (x + 0.012, y + s * 0.080, top - 0.020), "crane")
        # The carriage under the runway, on two wheels, a buffer at each end.
        x = s * hw
        p.slab((x - 0.130, -CRANE_D / 2 + 0.05, 0.050), (x + 0.130, CRANE_D / 2 - 0.05, 0.215), "crane", 0.010, 1)
        for q in (-1, 1):
            p.lathe([(0.105, -0.045), (0.105, 0.030), (0.125, 0.034), (0.125, 0.050)], "iron", 14, T(x, q * 0.50, 0.125) @ R(90, "Y"), False)
            p.slab((x - 0.150, q * 0.50 - 0.050, 0.075), (x + 0.150, q * 0.50 + 0.050, 0.175), "crane_dark")
            p.lathe([(0.045, 0.0), (0.045, 0.050), (0.0, 0.056)], "wood_dark", 10, T(x, q * (CRANE_D / 2 - 0.056), 0.130) @ R(-90 * q, "X"), False, False)
    # The trolley: a frame on four wheels, a grooved drum with its rope, the motor and gear box, a bell on top.
    for q in (-1, 1):
        p.slab((-0.560, q * 0.46 - 0.035, 0.372), (0.560, q * 0.46 + 0.035, 0.422), "crane_dark")
        p.slab((q * 0.520 - 0.035, -0.46, 0.372), (q * 0.520 + 0.035, 0.46, 0.422), "crane_dark")
        for x in (-0.42, 0.42):
            p.lathe([(0.052, -0.030), (0.052, 0.030)], "iron", 12, T(x, q * 0.36, 0.376) @ R(90, "X"), False)
        p.slab((-0.400 + 0.0, q * 0.250 - 0.014, 0.372), (0.080, q * 0.250 + 0.014, 0.515), "crane", 0.004)
    prof = []
    for k in range(7):
        y = -0.225 + 0.0643 * k
        prof += [(0.086, y), (0.097, y + 0.032)]
    prof.append((0.088, 0.225))
    p.lathe(prof, "rope", 10, T(-0.160, 0, 0.425) @ R(90, "X"), True)
    p.lathe([(0.062, -0.150), (0.080, -0.130), (0.080, 0.130), (0.062, 0.150)], "crane_dark", 14, T(0.250, 0, 0.440) @ R(90, "X"), True)
    p.slab((0.130, 0.200, 0.372), (0.360, 0.330, 0.512), "crane", 0.010, 1)
    return done(p)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run({"board_gen": (board_gen, 1024), "board_feed": (board_feed, 1024), "board_rec": (board_rec, 1024), "board_relay": (board_relay, 1024), "board_burnt": (board_burnt, 1024), "board_open": (board_open, 1024),
         "desk_plain": (desk_plain, 1024), "desk_call": (desk_call, 1024), "cabinet": (cabinet, 1024), "hook": (hook, 256), "card_slot": (card_slot, 256),
         "table": (table, 512), "turbine": (turbine, 2048), "crane": (crane, 1024)}, OUT)
