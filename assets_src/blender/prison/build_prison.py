"""The prison's cells and its shop, modelled by hand from numbers: old, state-issue, kept clean by nobody in particular.

Looks only. Every cell piece is made in one frame, the cell's own (client/prison_view.gd _cell): x runs along the back
wall from the middle of the doorway, the back wall's face is y = 0 and a piece comes out from it towards -Y (Godot's
+Z). So all of them hang from one point, and three of the eight cells are the mirror of the rest.
The shop's pieces are one window wide (WIDE), their front to the customer at -Y: the counter and its window stand on
the glass line, the shelves against the tellers' back wall.
Out: godot/assets/props/prison/<name>.glb. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/prison/build_prison.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "godot", "assets", "props", "prison")
PI = math.pi

kit.PAINTS.update({
    "iron": ("#8d9694", 0.07, 0.65, "#5c4433", 0.45),
    "iron_dark": ("#4a5150", 0.07, 0.55, "#8c7a66", 0.35),
    "locker": ("#7f8f86", 0.06, 0.60, "#4f463c", 0.45),
    "locker_dark": ("#46504b", 0.06, 0.50, "#7d8a83", 0.35),
    "stainless": ("#b9bfbe", 0.10, 0.15, "#8e8b80", 0.45),
    "stain": ("#8c7a5a", 0.20, 0.0, "#8c7a5a", 0.40),
    "hole": ("#17191a", 0.05, 0.0, "#17191a", 0.0),
    # The bunk's cloth is dull on purpose: at lights out a sleeper's own near light falls on it from half a metre, and
    # paler it glowed white.
    "ticking": ("#77766a", 0.12, 0.0, "#77766a", 0.55),
    "seam": ("#6f7a80", 0.08, 0.0, "#6f7a80", 0.30),
    "linen": ("#9d9886", 0.08, 0.0, "#9d9886", 0.45),
    "wool": ("#565d5b", 0.18, 0.0, "#565d5b", 0.25),
    "wool_line": ("#a8573f", 0.12, 0.0, "#a8573f", 0.20),
    "tin": ("#8f9695", 0.10, 0.30, "#5e6361", 0.20),
    "book": ("#8a4636", 0.08, 0.20, "#c9b795", 0.20),
    "pages": ("#d9cfae", 0.05, 0.0, "#d9cfae", 0.20),
    "photo": ("#a39a83", 0.10, 0.0, "#a39a83", 0.10),
    "brass": ("#d0a253", 0.07, 0.25, "#8a6a34", 0.25),
    "brass_dark": ("#8f6c33", 0.08, 0.30, "#c39a54", 0.30),
    "oak": ("#70492a", 0.16, 0.30, "#a5784a", 0.35),
    "oak_dark": ("#4d3220", 0.16, 0.25, "#80593a", 0.35),
    "deal": ("#b08a5c", 0.14, 0.20, "#8a6740", 0.25),
    "felt": ("#a8b3a2", 0.08, 0.0, "#a8b3a2", 0.25),
    "card_cream": ("#d8cdae", 0.05, 0.0, "#d8cdae", 0.10),
    "ink_dim": ("#7d7768", 0.05, 0.0, "#7d7768", 0.0),
    "glow_green": ("#8fce72", 0.05, 0.0, "#8fce72", 0.0),
    "glow_blue": ("#6fa9cf", 0.05, 0.0, "#6fa9cf", 0.0),
    "juice": ("#d08a2e", 0.08, 0.0, "#d08a2e", 0.05),
    "bottle": ("#6b4a28", 0.08, 0.0, "#6b4a28", 0.05),
    "salts": ("#d9dcd6", 0.05, 0.0, "#d9dcd6", 0.05),
    "toy_red": ("#b5503f", 0.06, 0.30, "#8f8f8a", 0.10),
    "toy_yellow": ("#d3a944", 0.06, 0.30, "#8f8f8a", 0.10),
    "bulb": ("#cfd6da", 0.04, 0.0, "#cfd6da", 0.0),
    "cork": ("#a98458", 0.14, 0.0, "#a98458", 0.10),
})

# client/prison_view.gd's numbers, in the cell's frame.
BUNK = (-0.89, 1.11, 0.02, 0.82)   # x from, x to, out from the wall from, to
LOCK_X, LOCK_W, LOCK_D, LOCK_H = 1.57, 0.62, 0.45, 1.80
WASH_X = 2.63
SHELF_X, SHELF_Z = 0.66, 1.45
TOWEL_X = 2.15
WIDE = 1.965


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


OUTWARD = R(90, "X")


def done(p):
    return finish(p, centre=False)


def bolt(p, x, y, z, xf_turn=None, r=0.011, paint="iron_dark"):
    q = T(x, y, z) @ (xf_turn or Matrix())
    p.lathe([(r, -0.004), (r, 0.004), (r * 0.7, 0.008), (0.0, 0.009)], paint, 6, q)


# --- a cell -------------------------------------------------------------------------------------------------------


def bunk():
    """The bunk: angle iron bolted to the floor, a strap deck, a thin tufted mattress, a pillow with a dent in it and a
    grey blanket folded at the foot by somebody who has been told how."""
    p = Piece("bunk")
    x0, x1, d0, d1 = BUNK
    y0, y1 = -d1, -d0  # front, back
    for x in (x0 + 0.030, x1 - 0.030):
        for y in (y0 + 0.030, y1 - 0.030):
            p.slab((x - 0.022, y - 0.022, 0.012), (x + 0.022, y + 0.022, 0.40), "iron", 0.004)
            p.slab((x - 0.030, y - 0.030, 0.0), (x + 0.030, y + 0.030, 0.014), "iron_dark", 0.004)
        # A hoop at each end, low enough to look over.
        p.tube([(x, y0 + 0.035, 0.36), (x, y0 + 0.035, 0.660), (x, y1 - 0.035, 0.660), (x, y1 - 0.035, 0.36)], 0.0155, "iron", 9, 0.07, 5)
        for k in (0.30, 0.50, 0.70):
            y = y0 + (y1 - y0) * k
            p.tube([(x, y, 0.40), (x, y, 0.655)], 0.0085, "iron", 6)
    # The frame round the deck, and its straps.
    for y in (y0 + 0.012, y1 - 0.012):
        p.slab((x0 + 0.055, y - 0.010, 0.385), (x1 - 0.055, y + 0.010, 0.455), "iron", 0.004)
    for x in (x0 + 0.030, x1 - 0.030):
        p.slab((x - 0.010, y0 + 0.055, 0.390), (x + 0.010, y1 - 0.055, 0.450), "iron", 0.004)
    n = 13
    for i in range(n):
        x = x0 + 0.12 + (x1 - x0 - 0.24) * i / (n - 1)
        p.slab((x - 0.022, y0 + 0.024, 0.430), (x + 0.022, y1 - 0.024, 0.437), "iron_dark")
    for j in range(3):
        y = y0 + (y1 - y0) * (j + 1) / 4
        p.slab((x0 + 0.045, y - 0.018, 0.4385), (x1 - 0.045, y + 0.018, 0.4455), "iron_dark")
    # The mattress: flat, tired, hollowed where people lie, its piping coming round the edge.
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    a, b = (x1 - x0) / 2 - 0.055, (y1 - y0) / 2 - 0.040
    nx, ny = 22, 10

    def top(u, v):
        edge = (1 - abs(u) ** 14) * (1 - abs(v) ** 10)
        lie = 0.016 * math.exp(-((u + 0.12) / 0.55) ** 2 - (v / 0.62) ** 2)
        tuft = sum(0.010 * math.exp(-(((u - tx) * a / 0.050) ** 2 + ((v - ty) * b / 0.050) ** 2)) for tx in (-0.75, -0.25, 0.25, 0.75) for ty in (-0.45, 0.45))
        return 0.470 + 0.078 * edge ** 0.35 - lie - tuft

    verts, faces = [], []
    for i in range(nx + 1):
        for j in range(ny + 1):
            u, v = 2 * i / nx - 1, 2 * j / ny - 1
            verts.append((mx + u * a, my + v * b, top(u, v)))
    for i in range(nx):
        for j in range(ny):
            k = i * (ny + 1) + j
            faces.append((k, k + ny + 1, k + ny + 2, k + 1))
    m = len(verts)
    rim = [i * (ny + 1) for i in range(nx + 1)] + [nx * (ny + 1) + j for j in range(1, ny + 1)] + [i * (ny + 1) + ny for i in range(nx - 1, -1, -1)] + [j for j in range(ny - 1, 0, -1)]
    for k in rim:
        x, y, z = verts[k]
        verts.append((x, y, 0.4600))
    L = len(rim)
    for i in range(L):
        faces.append((rim[(i + 1) % L], rim[i], m + i, m + (i + 1) % L))
    p.add(verts, faces, "ticking", True)
    for z in (0.468, 0.530):
        p.tube([(mx - a, my - b, z), (mx + a, my - b, z), (mx + a, my + b, z), (mx - a, my + b, z)], 0.0065, "seam", 7, 0.045, 4, closed=True)
    # The pillow at the head, dented; the blanket at the foot in three folds, a red line woven near its edge.
    p.pillow((0.40, 0.585, 0.115), "linen", (12, 14), 0.40, T(x0 + 0.300, my, 0.585) @ R(4, "Z"), 0.38, 2)
    bx, w = x1 - 0.310, 0.205
    for k, (dz, dx, dy) in enumerate(((0.0, 0.0, 0.0), (0.030, 0.006, -0.008), (0.059, -0.005, 0.006))):
        secs = []
        for i in range(7):
            u = i / 6
            y = my - 0.300 + 0.600 * u + dy
            sag = 0.004 * math.sin(3 * u * PI + k)
            secs.append([Vector((bx + dx + q, y, 0.556 + dz + sag + r)) for q, r in rounded(w * 2 * (0.985 if i in (0, 6) else 1.0), 0.029, 0.0135, 3)])
        p.loft(secs, "wool")
    p.slab((bx + w * 0.55, my - 0.296, 0.6285), (bx + w * 0.66, my + 0.302, 0.6335), "wool_line", 0.001)
    return done(p)


def locker():
    """The locker beside the bunk, where a player keeps what must still be there in the morning: one tall door with
    pressed vents, a hasp and a brass handle."""
    p = Piece("locker")
    x0, x1, d, h = LOCK_X - LOCK_W / 2, LOCK_X + LOCK_W / 2, LOCK_D, LOCK_H
    p.slab((x0, -d, 0.07), (x1, -0.002, h), "locker", 0.008, 2)
    p.slab((x0 + 0.02, -d + 0.025, 0.0), (x1 - 0.02, -0.01, 0.08), "locker_dark")
    # The door stands proud, a dark line round it; a stiffening panel pressed into its middle.
    p.slab((x0 + 0.022, -d - 0.004, 0.100), (x1 - 0.022, -d + 0.010, h - 0.030), "locker_dark")
    p.slab((x0 + 0.030, -d - 0.020, 0.108), (x1 - 0.030, -d - 0.001, h - 0.038), "locker", 0.006, 2)
    p.slab((x0 + 0.085, -d - 0.026, 0.42), (x1 - 0.085, -d - 0.016, 1.36), "locker", 0.0045, 2)
    # Vents: a pressed hood over each dark slot.
    for z in (0.215, 0.265, 0.315, 1.530, 1.580, 1.630):
        p.box((LOCK_X, -d - 0.0205, z), (0.270, 0.004, 0.016), "hole")
        p.box((0, 0, 0), (0.300, 0.018, 0.006), "locker", 0.0015, xf=T(LOCK_X, -d - 0.026, z + 0.012) @ R(28, "X"))
    # Hinges on the bunk's side, the handle and hasp on the other.
    for z in (0.28, 0.93, 1.56):
        p.lathe([(0.009, -0.050), (0.009, 0.050)], "iron_dark", 8, T(x0 + 0.026, -d - 0.018, z))
    hx = LOCK_X + 0.205
    p.slab((hx - 0.026, -d - 0.030, 0.915), (hx + 0.026, -d - 0.018, 1.085), "brass_dark", 0.006, 2)
    p.tube([(hx, -d - 0.026, 0.945), (hx, -d - 0.062, 0.955), (hx, -d - 0.062, 1.045), (hx, -d - 0.026, 1.055)], 0.0095, "brass", 9, 0.018, 4)
    p.slab((hx - 0.018, -d - 0.028, 1.140), (x1 - 0.004, -d - 0.018, 1.180), "iron_dark", 0.003)
    p.ring((hx + 0.012, -d - 0.036, 1.160), (1, 0, 0), 0.014, 0.0045, "iron", 14, 6)
    # A card holder with nothing in it, and a dent where a boot went in.
    p.slab((LOCK_X - 0.070, -d - 0.024, 1.425), (LOCK_X + 0.070, -d - 0.017, 1.475), "locker_dark", 0.002)
    p.slab((LOCK_X - 0.058, -d - 0.0265, 1.433), (LOCK_X + 0.058, -d - 0.020, 1.467), "card_cream", 0.001)
    # On top: a cardboard box somebody was told to clear.
    q = T(LOCK_X - 0.06, -0.21, h) @ R(-7, "Z")
    p.slab((-0.17, -0.13, 0.0), (0.17, 0.13, 0.145), "cork", 0.005, 1, q)
    p.slab((-0.178, -0.138, 0.110), (0.178, 0.138, 0.158), "cork", 0.005, 1, q)
    return done(p)


def wash():
    """The washstand: one steel unit, the basin over the pan, and the mirror over both, gone soft at its edges."""
    p = Piece("wash")
    x = WASH_X
    # The column behind, screwed to the wall.
    p.slab((x - 0.195, -0.085, 0.10), (x + 0.195, -0.002, 1.02), "stainless", 0.010, 2)
    for z in (0.17, 0.95):
        for s in (-1, 1):
            bolt(p, x + s * 0.165, -0.085, z, OUTWARD, 0.010)
    # The pan: a body narrowing to its foot, a wide lip, the dark of its bowl.
    secs = []
    for z, w, l, back in ((0.0, 0.25, 0.36, -0.10), (0.05, 0.24, 0.34, -0.10), (0.16, 0.26, 0.38, -0.08), (0.30, 0.35, 0.46, -0.06), (0.385, 0.37, 0.50, -0.05)):
        secs.append([Vector((x + a, back - l / 2 + b, z)) for a, b in rounded(w, l, min(w, l) * 0.42, 5)])
    p.loft(secs, "stainless")
    cy = -0.05 - 0.25
    ring = [[Vector((x + a * k, cy + b * k, z)) for a, b in rounded(0.385, 0.515, 0.165, 6)] for k, z in ((0.99, 0.380), (1.0, 0.402), (0.93, 0.412), (0.72, 0.408), (0.64, 0.380))]
    p.loft(ring, "stainless", caps=False)
    p.loft([[Vector((x + a * k, cy + b * k, z)) for a, b in rounded(0.385, 0.515, 0.165, 6)] for k, z in ((0.665, 0.386), (0.50, 0.350), (0.20, 0.325))], "stain")
    # The basin: a deep lip, a round bowl, a drain, a push tap each side of the spout.
    secs = []
    for z, w, l in ((0.72, 0.24, 0.17), (0.78, 0.34, 0.24), (0.88, 0.40, 0.30), (0.905, 0.405, 0.305)):
        secs.append([Vector((x + a, -0.065 - l / 2 + b, z)) for a, b in rounded(w, l, min(w, l) * 0.30, 4)])
    p.loft(secs, "stainless")
    by = -0.065 - 0.170
    p.lathe([(0.122, -0.003), (0.126, 0.004), (0.118, 0.009), (0.106, 0.004), (0.104, -0.003)], "stainless", 22, T(x, by, 0.905), caps=False)
    p.lathe([(0.110, -0.006), (0.108, 0.0020), (0.0, 0.0020)], "stain", 20, T(x, by, 0.905))
    p.lathe([(0.018, -0.004), (0.018, 0.0045), (0.0, 0.005)], "hole", 10, T(x, by, 0.905))
    p.tube([(x, -0.070, 0.985), (x, -0.150, 1.000), (x, -0.165, 0.965)], 0.011, "stainless", 9, 0.025, 4)
    for s in (-1, 1):
        p.lathe([(0.020, -0.006), (0.020, 0.004), (0.014, 0.006), (0.014, 0.020), (0.0, 0.023)], "stainless", 14, T(x + s * 0.085, -0.085, 0.985) @ OUTWARD)
    p.lathe([(0.026, -0.004), (0.026, 0.006), (0.0, 0.010)], "stainless", 14, T(x + 0.13, -0.085, 0.60) @ OUTWARD)
    # Paper on a wire, half gone; a rust run under the basin.
    p.tube([(x - 0.115, -0.086, 0.640), (x - 0.115, -0.140, 0.640), (x - 0.225, -0.140, 0.640)], 0.004, "iron_dark", 5, 0.010, 2)
    p.lathe([(0.018, -0.045), (0.043, -0.045), (0.043, 0.045), (0.018, 0.045)], "linen", 14, T(x - 0.175, -0.140, 0.640) @ R(90, "Y"))
    p.slab((x - 0.013, -0.0875, 0.44), (x + 0.013, -0.082, 0.70), "stain", 0.001)
    # The mirror: polished plate in a rolled frame.
    p.slab((x - 0.165, -0.010, 1.305), (x + 0.165, -0.002, 1.695), "iron_dark", 0.004)
    p.slab((x - 0.148, -0.017, 1.322), (x + 0.148, -0.008, 1.678), "stainless", 0.003, 1)
    for sx in (-1, 1):
        for z in (1.318, 1.682):
            bolt(p, x + sx * 0.152, -0.010, z, OUTWARD, 0.007)
    return done(p)


def shelf():
    """The shelf over the bunk's foot and what its owner is allowed: a tin mug, a paperback, a photograph turned to the
    wall; and the towel on its hook by the locker."""
    p = Piece("shelf")
    x, z = SHELF_X, SHELF_Z
    p.slab((x - 0.23, -0.142, z - 0.012), (x + 0.23, -0.0025, z + 0.012), "iron", 0.004, 2)
    p.slab((x - 0.23, -0.148, z + 0.004), (x + 0.23, -0.138, z + 0.026), "iron", 0.003)
    for s in (-0.18, 0.18):
        p.slab((x + s - 0.016, -0.010, z - 0.125), (x + s + 0.016, -0.002, z - 0.010), "iron_dark", 0.002)
        p.tube([(x + s, -0.012, z - 0.112), (x + s, -0.115, z - 0.018)], 0.0065, "iron_dark", 6)
    q = T(x - 0.105, -0.072, z + 0.013)
    p.lathe([(0.031, 0.0), (0.035, 0.004), (0.036, 0.083), (0.039, 0.087), (0.034, 0.087), (0.033, 0.030), (0.0, 0.028)], "tin", 16, q)
    p.tube([(-0.034, 0, 0.070), (-0.060, 0, 0.064), (-0.060, 0, 0.026), (-0.034, 0, 0.018)], 0.0042, "tin", 6, 0.014, 3, xf=q)
    # The paperback leaning, its pages gone brown.
    b = T(x + 0.075, -0.075, z + 0.012) @ R(-9, "Y")
    p.slab((0.0, -0.055, 0.0), (0.0035, 0.055, 0.175), "book", 0.001, 1, b)
    p.slab((0.0045, -0.052, 0.003), (0.0225, 0.050, 0.171), "pages", 0.001, 1, b)
    p.slab((0.0235, -0.055, 0.0), (0.027, 0.055, 0.175), "book", 0.001, 1, b)
    f = T(x + 0.175, -0.052, z + 0.012) @ R(-12, "X")
    p.slab((-0.045, -0.006, 0.0), (0.045, 0.006, 0.115), "oak", 0.003, 1, f)
    p.slab((-0.034, -0.0085, 0.012), (0.034, -0.004, 0.103), "photo", 0.0, 1, f)
    # The towel, over its hook, hanging in folds.
    h = T(TOWEL_X, 0, 0)
    p.slab((-0.022, -0.008, 1.275), (0.022, -0.002, 1.335), "iron_dark", 0.002, 1, h)
    p.tube([(0, -0.006, 1.320), (0, -0.046, 1.310), (0, -0.050, 1.334)], 0.0055, "iron_dark", 6, 0.012, 3, xf=h)
    rows = []
    for i in range(8):
        u = i / 7
        zz = 1.318 - 0.410 * u
        w = 0.110 + 0.150 * min(1.0, u * 2.4) ** 0.6
        ring = []
        for k in range(15):
            t = k / 14 * 2 - 1
            ring.append(Vector((t * w / 2, -0.030 - 0.010 * math.cos(t * 7.0 + 0.6) * min(1.0, 0.35 + u) - 0.009, zz - 0.012 * t * t * (1 - u))))
        for k in range(15):
            t = 1 - k / 14 * 2
            ring.append(Vector((t * w / 2, -0.030 - 0.010 * math.cos(t * 7.0 + 0.6) * min(1.0, 0.35 + u) + 0.005, zz - 0.012 * t * t * (1 - u))))
        rows.append(ring)
    p.loft(list(reversed(rows)), "felt", xf=h)
    return done(p)


# --- the shop -----------------------------------------------------------------------------------------------------


def counter():
    """One window's width of the counter, and the brass round its glass: panelled oak, a foot rail, a worn brass top
    with a dish for the money, a pad and a pen on a chain. The next one along meets it at the mullions."""
    p = Piece("counter")
    w = WIDE / 2
    # (Two windows' ends meet at a mullion: each part stops at its own hair short of it, and each hidden back lies at
    # its own depth, so no two faces share a plane.)
    p.slab((-w, 0.0, 0.0), (w, 0.6, 1.0), "oak")
    p.slab((-w + 0.0045, -0.014, 0.012), (w - 0.0045, 0.020, 0.125), "oak_dark")
    for s in (-1, 1):
        # Half a pilaster at each end: two windows make one.
        p.slab((s * (w - 0.0015), -0.030, 0.003), (s * (w - 0.070), 0.030, 0.965), "oak_dark", 0.0)
        p.slab((s * (w - 0.018), -0.036, 0.20), (s * (w - 0.052), -0.024, 0.90), "brass_dark", 0.004)
        cx = s * 0.455
        p.slab((cx - 0.405, -0.011, 0.190), (cx + 0.405, 0.010, 0.905), "oak_dark", 0.004)
        p.slab((cx - 0.350, -0.024, 0.250), (cx + 0.350, 0.005, 0.845), "oak", 0.012, 2)
    p.slab((-w + 0.006, -0.036, 0.925), (w - 0.006, 0.040, 0.985), "oak_dark", 0.0)
    # The foot rail on its brackets.
    p.tube([(-w, -0.085, 0.165), (w, -0.085, 0.165)], 0.019, "brass", 10)
    for x in (-0.62, 0.62):
        p.tube([(x, -0.010, 0.120), (x, -0.085, 0.120), (x, -0.085, 0.150)], 0.012, "brass_dark", 8, 0.025, 4)
    # The top: a rolled front edge, its middle worn bright.
    outline = [(-0.100, 1.018), (-0.092, 1.004), (-0.075, 1.000), (0.620, 1.000), (0.620, 1.060), (-0.075, 1.060), (-0.092, 1.056), (-0.100, 1.042)]
    n = len(outline)
    verts = [(-w + 0.003, y, z) for y, z in outline] + [(w - 0.003, y, z) for y, z in outline]
    p.add(verts, [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)], "brass")
    # The money dish under the glass: a rim, a dark hollow.
    ring = [[Vector((a * k, 0.250 + b * k, z)) for a, b in rounded(0.340, 0.230, 0.070, 5)] for k, z in ((1.02, 1.058), (1.0, 1.069), (0.94, 1.070), (0.90, 1.062))]
    p.loft(ring, "brass_dark", caps=False)
    p.loft([[Vector((a * k, 0.250 + b * k, z)) for a, b in rounded(0.340, 0.230, 0.070, 5)] for k, z in ((0.60, 1.0625), (0.91, 1.0645))], "brass_dark")
    # A pad of slips and a pen nobody has managed to steal.
    q = T(0.52, 0.060, 1.060) @ R(9, "Z")
    p.slab((-0.060, -0.085, 0.0), (0.060, 0.085, 0.022), "card_cream", 0.002, 1, q)
    for i in range(3):
        p.box((-0.008, 0.045 - i * 0.030, 0.0226), (0.075 - 0.014 * i, 0.007, 0.0012), "ink_dim", xf=q)
    p.tube([(0.665, 0.115, 1.069), (0.725, -0.010, 1.069)], [0.0065, 0.0045], "hole", 7)
    p.lathe([(0.020, 0.0), (0.020, 0.006), (0.010, 0.012), (0.0, 0.013)], "brass_dark", 12, T(0.80, 0.170, 1.060))
    pts = [(0.80 - 0.135 * t, 0.170 - 0.055 * t + 0.022 * math.sin(t * 9), 1.0655) for t in [i / 12 for i in range(13)]]
    p.tube(pts, 0.0035, "brass_dark", 5)
    # The brass round the glass: half a mullion at each end, a rail under it with the slot, the round speaking grille.
    gy = 0.300
    for s in (-1, 1):
        p.slab((s * (w - 0.0015), gy - 0.036, 1.055), (s * (w - 0.036), gy + 0.036, 2.430), "brass", 0.0)
        p.slab((s * (w - 0.030), gy - 0.020, 1.165), (s * (w - 0.052), gy + 0.020, 2.410), "brass_dark", 0.004)
        p.slab((s * (w - 0.036), gy - 0.022, 1.128), (s * 0.24, gy + 0.022, 1.152), "brass", 0.004)
    p.slab((-0.24, gy - 0.026, 1.140), (0.24, gy + 0.026, 1.162), "brass", 0.005)
    p.slab((-w + 0.003, gy - 0.042, 2.416), (w - 0.003, gy + 0.042, 2.482), "brass", 0.0)
    g = T(0, gy, 1.58) @ OUTWARD
    p.lathe([(0.105, -0.020), (0.112, -0.012), (0.112, 0.012), (0.105, 0.020), (0.090, 0.020), (0.086, 0.010), (0.086, -0.010), (0.090, -0.020), (0.105, -0.020)], "brass", 24, g, caps=False)
    for i in range(5):
        z = -0.060 + i * 0.030
        h = math.sqrt(0.090 ** 2 - z * z)
        p.tube([(-h, gy, 1.58 + z), (h, gy, 1.58 + z)], 0.0055, "brass_dark", 6)
    return done(p)


def bottle(p, x, y, z, r, h, glass, cap, label="card_cream"):
    q = T(x, y, z)
    p.lathe([(r * 0.92, 0.0), (r, 0.006), (r, h * 0.62), (r * 0.42, h * 0.80), (r * 0.38, h * 0.93), (0.0, h * 0.93)], glass, 12, q)
    p.lathe([(r * 0.50, h * 0.91), (r * 0.50, h), (0.0, h + 0.002)], cap, 9, q)
    p.lathe([(r + 0.0002, h * 0.150), (r + 0.0032, h * 0.165), (r + 0.0032, h * 0.495), (r + 0.0002, h * 0.510)], label, 12, q, caps=False)


def carcase(p, w, d, h, shelves):
    p.slab((-w, -d, 0.0), (-w + 0.030, -0.003, h), "oak_dark", 0.003)
    p.slab((w - 0.030, -d, 0.0), (w, -0.003, h), "oak_dark", 0.003)
    p.slab((-w + 0.030, -0.020, 0.05), (w - 0.030, -0.004, h - 0.01), "deal")
    p.slab((-w - 0.015, -d - 0.015, h), (w + 0.015, -0.002, h + 0.035), "oak_dark", 0.006)
    p.slab((-w + 0.020, -d + 0.030, 0.0), (w - 0.020, -d + 0.050, 0.075), "oak_dark")
    for z in shelves:
        p.slab((-w + 0.030, -d + 0.006, z - 0.024), (w - 0.030, -0.022, z), "deal", 0.003)


def stock():
    """The shop's shelves behind the wire: what the money is for, and only a little of each."""
    p = Piece("stock")
    w, d, h = 0.84, 0.34, 1.95
    levels = (0.085, 0.62, 1.02, 1.36, 1.68)
    carcase(p, w, d, h, levels)
    # Amber juice in a row, one gap. Jars of salts beside it.
    for i in range(7):
        if i != 4:
            bottle(p, -0.70 + i * 0.115, -0.20 + 0.012 * math.sin(i * 2.2), 1.02, 0.040, 0.215, "juice", "hole")
    for i in range(5):
        bottle(p, 0.26 + (i % 3) * 0.150, -0.235 + (i // 3) * 0.125, 1.02, 0.048, 0.150, "salts", "tin")
    # Glow sticks standing in a tin, more of them in a flat box; markers in a mug.
    q = T(-0.58, -0.19, 1.36)
    p.lathe([(0.070, 0.0), (0.072, 0.120), (0.068, 0.120), (0.066, 0.020), (0.0, 0.018)], "tin", 16, q)
    for i in range(7):
        a = i * 2.4
        p.tube([(0.030 * math.cos(a), 0.030 * math.sin(a), 0.022), (0.055 * math.cos(a), 0.055 * math.sin(a), 0.225 + 0.012 * (i % 3))], 0.0085, "glow_green" if i % 3 else "glow_blue", 7, xf=q)
    p.slab((-0.40, -0.30, 1.360), (-0.06, -0.10, 1.435), "cork", 0.004)
    p.slab((-0.375, -0.302, 1.375), (-0.085, -0.299, 1.420), "card_cream")
    q = T(0.10, -0.20, 1.36)
    p.lathe([(0.042, 0.0), (0.045, 0.105), (0.041, 0.105), (0.039, 0.012), (0.0, 0.010)], "salts", 14, q)
    for i, c in enumerate(("toy_red", "hole", "glow_blue", "toy_yellow", "hole")):
        a = i * 1.35
        p.tube([(0.016 * math.cos(a), 0.016 * math.sin(a), 0.014), (0.034 * math.cos(a), 0.034 * math.sin(a), 0.165)], 0.0075, c, 7, xf=q)
    # Flashbulbs, boxed, one box open.
    for i in range(3):
        x = 0.30 + i * 0.165
        p.slab((x, -0.285, 1.360), (x + 0.150, -0.130, 1.455 if i != 1 else 1.415), "card_cream" if i % 2 else "cork", 0.003)
    for i in range(3):
        for j in range(2):
            p.lathe([(0.010, 0.0), (0.012, 0.012), (0.022, 0.030), (0.020, 0.048), (0.0, 0.058)], "bulb", 9, T(0.492 + i * 0.044, -0.240 + j * 0.062, 1.414))
    # The toys: a tin man wound up and waiting, a duck, a spare key.
    q = T(-0.46, -0.20, 0.62) @ R(14, "Z")
    p.slab((-0.070, -0.045, 0.085), (0.070, 0.045, 0.225), "toy_red", 0.012, 2, q)
    p.slab((-0.050, -0.040, 0.235), (0.050, 0.040, 0.320), "tin", 0.012, 2, q)
    for s in (-1, 1):
        p.slab((s * 0.018, -0.045, 0.0), (s * 0.062, 0.045, 0.090), "tin", 0.008, 2, q)
        p.tube([(s * 0.074, 0, 0.205), (s * 0.110, -0.012, 0.175), (s * 0.106, -0.050, 0.120)], 0.013, "tin", 8, 0.02, 3, xf=q)
        p.lathe([(0.013, -0.002), (0.013, 0.004), (0.0, 0.006)], "hole", 10, q @ T(s * 0.022, -0.040, 0.285) @ OUTWARD)
    p.lathe([(0.020, 0.0), (0.008, 0.012), (0.008, 0.040), (0.0, 0.042)], "toy_yellow", 9, q @ T(0, 0, 0.318))
    p.tube([(0.066, 0, 0.150), (0.120, 0, 0.150)], 0.006, "brass", 7, xf=q)
    d2 = T(0.02, -0.20, 0.62) @ R(-28, "Z")
    secs = []
    for i in range(9):
        t = i / 8
        r = 0.062 * math.sin(PI * (0.12 + 0.80 * t)) ** 0.7
        secs.append([Vector((-0.095 + 0.19 * t, r * math.cos(k * PI / 6), 0.075 + 0.030 * t ** 2 + r * 0.85 * math.sin(k * PI / 6))) for k in range(12)])
    p.loft(secs, "toy_yellow", xf=d2)
    p.lathe([(0.0, -0.040), (0.028, -0.028), (0.041, 0.0), (0.030, 0.028), (0.0, 0.041)], "toy_yellow", 12, d2 @ T(-0.074, 0, 0.142))
    p.slab((-0.148, -0.018, 0.128), (-0.104, 0.018, 0.142), "juice", 0.005, 1, d2)
    for i in range(3):
        p.slab((0.28 + i * 0.012, -0.30 + i * 0.015, 0.620 + i * 0.105), (0.66 - i * 0.02, -0.08, 0.722 + i * 0.105), "cork" if i % 2 == 0 else "card_cream", 0.004)
    # Sacks and a crate at the bottom, nearly empty shelf at the top.
    p.slab((-0.72, -0.30, 0.086), (-0.18, -0.06, 0.40), "oak", 0.006)
    for z in (0.170, 0.290):
        p.slab((-0.725, -0.306, z), (-0.175, -0.298, z + 0.075), "cork", 0.002)
    p.pillow((0.46, 0.24, 0.36), "ticking", (10, 10), 0.35, T(0.42, -0.175, 0.255), 0.4, 7)
    p.slab((-0.10, -0.27, 1.68), (0.30, -0.07, 1.80), "cork", 0.004)
    bottle(p, -0.55, -0.18, 1.68, 0.050, 0.200, "bottle", "hole")
    return done(p)


def files():
    """Behind the other two windows: everybody's record, on cards. A drawer left out, a stack nobody has filed."""
    p = Piece("files")
    w, d, h = 0.84, 0.34, 1.95
    p.slab((-w, -d, 0.10), (w, -0.003, h), "oak", 0.004)
    p.slab((-w + 0.03, -d + 0.03, 0.0), (w - 0.03, -0.01, 0.11), "oak_dark")
    p.slab((-w - 0.015, -d - 0.022, h), (w + 0.015, -0.002, h + 0.035), "oak_dark", 0.006)
    cols, rows = 6, 7
    cw, ch = (2 * w - 0.06) / cols, (h - 0.10 - 0.08) / rows
    for i in range(cols):
        for j in range(rows):
            x0, z0 = -w + 0.03 + i * cw, 0.14 + j * ch
            out = 0.16 if (i, j) == (4, 4) else (0.035 if (i, j) in ((1, 5), (2, 2)) else 0.0)
            y = -d - 0.016 - out
            p.slab((x0 + 0.010, y, z0 + 0.010), (x0 + cw - 0.010, -d + 0.004 if out == 0.0 else y + 0.018, z0 + ch - 0.010), "oak_dark" if (i + j) % 7 == 3 else "oak", 0.006)
            if out:
                p.slab((x0 + 0.020, y + 0.019, z0 + 0.020), (x0 + cw - 0.020, -d - 0.001, z0 + ch - 0.045), "card_cream" if out > 0.1 else "oak_dark")
                if out > 0.1:
                    for k in range(5):
                        p.slab((x0 + 0.026 + 0.004 * (k % 2), y + 0.030 + k * 0.026, z0 + 0.03), (x0 + cw - 0.026, y + 0.034 + k * 0.026, z0 + ch - 0.025 + 0.008 * (k % 3)), "card_cream" if k % 2 else "pages")
            cx = x0 + cw / 2
            p.slab((cx - 0.050, y - 0.004, z0 + ch * 0.60), (cx + 0.050, y + 0.002, z0 + ch * 0.60 + 0.046), "brass_dark", 0.002)
            p.slab((cx - 0.042, y - 0.0065, z0 + ch * 0.60 + 0.007), (cx + 0.042, y - 0.002, z0 + ch * 0.60 + 0.039), "card_cream", 0.0)
            p.box((cx, y - 0.010, z0 + ch * 0.34), (0.060, 0.022, 0.013), "brass", 0.004)
    for i in range(4):
        q = T(-0.46 + 0.006 * i, -0.20, h + 0.036 + i * 0.030) @ R((3, -6, 2, 9)[i], "Z")
        p.slab((-0.11, -0.075, 0.0), (0.11, 0.075, 0.028), "card_cream" if i % 2 else "cork", 0.003, 1, q)
    return done(p)


def stool():
    """The teller's stool. Nobody has sat on it in a while."""
    p = Piece("stool")
    p.lathe([(0.0, 0.690), (0.175, 0.690), (0.182, 0.705), (0.178, 0.732), (0.150, 0.746), (0.0, 0.740)], "oak", 20)
    p.lathe([(0.026, 0.13), (0.026, 0.690)], "iron_dark", 10)
    for i in range(4):
        a = PI / 4 + i * PI / 2
        c, s = math.cos(a), math.sin(a)
        p.tube([(c * 0.020, s * 0.020, 0.26), (c * 0.115, s * 0.115, 0.170), (c * 0.190, s * 0.190, 0.012)], 0.014, "iron_dark", 8, 0.05, 4)
        p.lathe([(0.022, 0.0), (0.022, 0.014), (0.0, 0.016)], "hole", 9, T(c * 0.190, s * 0.190, 0))
    p.ring((0, 0, 0.300), (0, 0, 1), 0.140, 0.010, "iron_dark", 22, 7)
    for i in range(4):
        a = PI / 4 + i * PI / 2
        p.tube([(math.cos(a) * 0.02, math.sin(a) * 0.02, 0.300), (math.cos(a) * 0.140, math.sin(a) * 0.140, 0.300)], 0.007, "iron_dark", 6)
    return done(p)


PIECES = {f.__name__: (f, 1024) for f in (bunk, counter, stock)}
PIECES.update({f.__name__: (f, 512) for f in (locker, wash, shelf, files)})
PIECES.update({f.__name__: (f, 256) for f in (stool,)})

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
