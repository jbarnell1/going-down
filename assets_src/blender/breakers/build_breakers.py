"""The breakers: an open steel switch box with four knife switches, and the records cabinet a magnet holds shut.

Looks only. Frames (client/dangers/breakers_view.gd stands them): the box's and the cabinet's back is on the wall at y = 0
and they come out along -Y (Godot +Z), their foot at z = 0, their middle at x = 0. A lever's origin is its pivot and it
points straight up when it is on; the view turns it about x, 130 degrees over towards the room, for off: its two copper
blades leave the jaws at JAW_Z. The cabinet is hollow, its shelf's top at SHELF. Its magnet sits in the fixed header over
the door; the view draws the pilot lamp in the collar at LAMP. The door's origin is its hinge at the foot of the cabinet's left
front edge, and it opens outwards about z.
Out: godot/assets/props/breakers/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/breakers/build_breakers.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, finish, run  # noqa: E402
from shapes import R, T, ball  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "breakers")
PI = math.pi
TAU = math.tau

# The box (metres), its pivots and the jaws the blades close into.
W, D, H = 0.92, 0.20, 1.00
SWITCHES = (-0.30, -0.10, 0.10, 0.30)
PIVOT_Y, PIVOT_Z = -0.15, 0.42
BLADE_X, JAW_Z = 0.024, PIVOT_Z + 0.165
BOARD = -0.090                    # the slate's face
# The cabinet, its header (the magnet's) and its door.
CW, CD, CH = 0.84, 0.50, 1.62
HEAD = 1.46
SHELF = 0.92
LAMP = (0.33, -0.55, 1.54)
DOOR_H = 1.45

kit.PAINTS.update({
    "hammer": ("#5d6a62", 0.12, 0.60, "#7a5236", 0.45),
    "hammer_in": ("#46504b", 0.10, 0.25, "#6b4a33", 0.45),
    "slate": ("#2b2f31", 0.10, 0.30, "#54595b", 0.25),
    "copper": ("#a8623a", 0.10, 0.40, "#5a3522", 0.35),
    "copper_dark": ("#74452c", 0.10, 0.25, "#3c2418", 0.40),
    "brass": ("#a98645", 0.09, 0.35, "#6f5228", 0.30),
    "porcelain": ("#d9d4c3", 0.04, 0.20, "#8a7a58", 0.30),
    "bakelite": ("#241a16", 0.08, 0.40, "#5a4030", 0.10),
    "grip_red": ("#8e2a1f", 0.09, 0.45, "#3a1a14", 0.25),
    "cloth_a": ("#6e5a38", 0.14, 0.0, "#4a3a24", 0.35),
    "cloth_b": ("#4f4a44", 0.14, 0.0, "#2f2b27", 0.35),
    "tube": ("#7c8382", 0.10, 0.35, "#6b4a33", 0.40),
    "bolt_yellow": ("#d0a52c", 0.07, 0.45, "#6f6a58", 0.30),
    "bolt_black": ("#1d1c19", 0.05, 0.10, "#6f6a58", 0.05),
    "paper": ("#cfc39a", 0.07, 0.0, "#a08a58", 0.30),
    "putty": ("#8d8c70", 0.08, 0.60, "#6b5238", 0.40),
    "putty_dark": ("#6c6c57", 0.08, 0.35, "#5a4632", 0.45),
    "putty_in": ("#54554a", 0.08, 0.20, "#4a3a2a", 0.45),
    "void": ("#101110", 0.02, 0.0, "#101110", 0.0),
    "chrome": ("#9aa3a3", 0.10, 0.30, "#6b4a33", 0.30),
    "magnet": ("#3a3f42", 0.08, 0.45, "#8a8f90", 0.20),
    "file_a": ("#8a5a3a", 0.10, 0.35, "#c0a880", 0.25),
    "file_b": ("#4d5f52", 0.10, 0.35, "#a8a890", 0.25),
    "file_c": ("#6d6a5a", 0.10, 0.35, "#a8a890", 0.25),
    "wax_red": ("#a8301f", 0.09, 0.45, "#5a1a12", 0.30),
    "wax_dark": ("#6b1c13", 0.08, 0.30, "#3a100b", 0.30),
    "label": ("#d8c99a", 0.06, 0.20, "#8a7348", 0.30),
    "label_black": ("#25211c", 0.06, 0.10, "#6f6a58", 0.10),
    "cap": ("#c9bfa2", 0.07, 0.40, "#7d6a45", 0.35),
    "striker": ("#3b2620", 0.16, 0.10, "#6e4a38", 0.30),
    "tape": ("#c7a24a", 0.08, 0.20, "#7a5f2a", 0.25),
    "board_box": ("#a78c5c", 0.10, 0.35, "#6b5230", 0.25),
})


def done(p):
    return finish(p, None, False)


def prism(p, out, y0, y1, paint, xf=None):
    """A flat outline in x-z, closed, from y0 to y1."""
    n = len(out)
    v = [(x, y0, z) for x, z in out] + [(x, y1, z) for x, z in out]
    f = [(k, (k + 1) % n, (k + 1) % n + n, k + n) for k in range(n)] + [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    p.add(v, f, paint, False, xf)


def screw(p, x, y, z, r=0.007, paint="brass", xf=None):
    q = T(x, y, z) @ R(90, "X")
    p.lathe([(r, 0.0), (r, 0.0028), (0.0, 0.0048)], paint, 7, (xf @ q) if xf is not None else q)


def panel():
    p = Piece("panel")
    hw, t, top = W / 2, 0.016, 0.90
    # The box: back, four sides, a turned lip round the open front.
    p.slab((-hw + t, -0.014, t), (hw - t, -0.002, top - t), "hammer_in")
    for s in (-1, 1):
        p.slab((s * hw, -D + 0.006, 0.0), (s * (hw - t), -0.001, top), "hammer", 0.003)
        p.slab((s * (hw + 0.0), -D, 0.0), (s * (hw - 0.034), -D + 0.012, top), "hammer", 0.004)
    for z0, z1, l0, l1 in ((0.0, t, 0.0, 0.034), (top - t, top, top - 0.034, top)):
        p.slab((-hw + t - 0.002, -D + 0.010, z0), (hw - t + 0.002, -0.001, z1), "hammer", 0.002)
        p.slab((-hw + 0.033, -D + 0.001, l0), (hw - 0.033, -D + 0.011, l1), "hammer", 0.004)
    # What is left of the door: three knuckles of its hinge down the left lip.
    for z in (0.12, 0.45, 0.78):
        p.lathe([(0.0, -0.030), (0.009, -0.030), (0.009, 0.030), (0.0, 0.030)], "tube", 10, T(-hw - 0.001, -D - 0.004, z))
        p.slab((-hw + 0.002, -D - 0.003, z - 0.026), (-hw + 0.028, -D + 0.002, z + 0.026), "tube", 0.001)
    # The slate the switches stand on, on four stand-offs.
    p.slab((-hw + 0.050, BOARD, 0.235), (hw - 0.050, BOARD + 0.024, 0.800), "slate", 0.005)
    for sx in (-1, 1):
        for z in (0.258, 0.777):
            p.lathe([(0.011, 0.0), (0.011, 0.060)], "porcelain", 10, T(sx * (hw - 0.072), BOARD + 0.080, z) @ R(90, "X"))
            screw(p, sx * (hw - 0.072), BOARD, z, 0.011)
    for i, x in enumerate(SWITCHES):
        one_switch(p, i, x)
    # Rails between the switches: a copper bar feeds all four from above.
    p.slab((-0.345, BOARD - 0.014, 0.742), (0.345, BOARD - 0.004, 0.764), "copper", 0.002)
    for x in (-0.345 + 0.02, 0.0, 0.345 - 0.02):
        screw(p, x, BOARD - 0.014, 0.753, 0.008)
    # Cloth-covered cable from every switch down into two conduits through the floor of the box.
    for i, x in enumerate(SWITCHES):
        gx = -0.20 if x < 0 else 0.20
        e = 0.012 * (1 if i % 2 else -1)
        for k, paint in enumerate(("cloth_a", "cloth_b")):
            d = (k - 0.5) * 0.024
            p.tube([(x + d, BOARD - 0.006, 0.392), (x + d, BOARD - 0.022, 0.340), (x + d, BOARD - 0.026, 0.262), (x * 0.82 + gx * 0.18 + d, BOARD - 0.020 - 0.012 * k, 0.190), (gx + e + d * 0.6, BOARD - 0.012 * k, 0.110), (gx + e + d * 0.5, BOARD, 0.012)],
                   [0.0075] * 6, paint, 6, 0.030, 2)
    for gx in (-0.20, 0.20):
        p.lathe([(0.0, 0.0), (0.044, 0.0), (0.044, 0.016), (0.036, 0.022), (0.036, 0.030), (0.0, 0.030)], "tube", 16, T(gx, BOARD, t - 0.002))
    # Two conduits out of the top, bent back into the wall.
    for gx in (-0.20, 0.20):
        conduit(p, gx, -0.085, top)
    # The sign everybody knows: a black bolt on a yellow triangle, on the lip over the switches.
    bolt_sign(p, 0.0, -D, top + 0.012)
    return done(p)


def one_switch(p, i, x):
    """The fixed half of a knife switch: the pivot's cheeks, the jaws, a porcelain fuse over them and a blank tag."""
    # The pivot's foot and cheeks, outside the blades; the pin through them.
    p.slab((x - 0.046, BOARD - 0.012, PIVOT_Z - 0.034), (x + 0.046, BOARD + 0.002, PIVOT_Z + 0.026), "copper_dark", 0.003)
    for s in (-1, 1):
        a = x + s * (BLADE_X + 0.0065)
        p.slab((a, PIVOT_Y - 0.018, PIVOT_Z - 0.018), (a + s * 0.006, BOARD - 0.008, PIVOT_Z + 0.018), "copper", 0.003)
        p.lathe([(0.0, 0.0), (0.010, 0.0), (0.010, 0.005), (0.0, 0.007)], "brass", 6, T(a + s * 0.006, PIVOT_Y, PIVOT_Z) @ R(90 * s, "Y"), False)
        screw(p, x + s * 0.038, BOARD - 0.012, PIVOT_Z - 0.024, 0.006)
    # The jaws: for each blade two springy leaves, open towards the room, flared at their mouths.
    p.slab((x - 0.044, BOARD - 0.012, JAW_Z - 0.026), (x + 0.044, BOARD + 0.002, JAW_Z + 0.026), "copper_dark", 0.003)
    for s in (-1, 1):
        for e in (-1, 1):
            a = x + s * BLADE_X + e * 0.0040
            ring = [(a, BOARD - 0.008), (a, PIVOT_Y - 0.004), (a + e * 0.0055, PIVOT_Y - 0.020), (a + e * 0.0078, PIVOT_Y - 0.020), (a + e * 0.0026, PIVOT_Y - 0.004), (a + e * 0.0026, BOARD - 0.008)]
            p.loft([[(u, v, z) for u, v in ring] for z in (JAW_Z - 0.018, JAW_Z + 0.018)], "copper", False)
    # The fuse: porcelain, ribbed, its brass caps in clips, wired to the rail above.
    q = T(x, BOARD - 0.0195, 0.690)   # behind the grip of a lever that is on
    rib = [(0.0, -0.040), (0.0125, -0.040), (0.0125, -0.028)]
    p.lathe(rib + [(0.0, -0.028)], "brass", 10, q)
    p.lathe([(0.0, 0.028), (0.0125, 0.028), (0.0125, 0.040), (0.0, 0.040)], "brass", 10, q)
    body = [(0.0, -0.029)]
    for k in range(4):
        z = -0.029 + 0.058 * k / 3
        body += [(0.0145, max(z - 0.005, -0.029)), (0.0145, min(z + 0.005, 0.029))] + ([(0.0115, z + 0.0095)] if k < 3 else [])
    p.lathe(body + [(0.0, 0.029)], "porcelain", 10, q)
    for z in (-0.034, 0.034):
        p.slab((x - 0.016, BOARD - 0.017, 0.690 + z - 0.005), (x + 0.017, BOARD + 0.001, 0.690 + z + 0.005), "copper", 0.002)
    # A paper tag on a string, whatever was written on it long gone; one has only its string left.
    q = T(x + 0.040, BOARD - 0.004, 0.520) @ R((-7, 5, 11, -4)[i], "Y")
    p.tube([(-0.006, -0.004, 0.052), (0.0, -0.005, 0.026), (0.0, -0.003, 0.0)], [0.0014] * 3, "cloth_a", 5, 0.0, 4, False, q)
    if i != 2:
        prism(p, [(-0.014, -0.052), (0.014, -0.052 if i else -0.040), (0.014, -0.006), (0.007, 0.002), (-0.007, 0.002), (-0.014, -0.006)], -0.0035, -0.0015, "paper", q)


def conduit(p, x, y, z, up=0.072):
    """A steel conduit out of a flat top at z, bent back into the wall."""
    p.lathe([(0.0, 0.0), (0.040, 0.0), (0.040, 0.014), (0.031, 0.018), (0.031, 0.024), (0.0, 0.024)], "tube", 8, T(x, y, z - 0.002), False)
    p.tube([(x, y, z + 0.004), (x, y, z + up), (x, 0.004, z + up)], [0.024] * 3, "tube", 14, 0.045, 7)


def bolt_sign(p, x, y, z):
    """A black bolt on a yellow triangle, on a front face at y, its middle at (x, z). The box and the cabinet both have it."""
    r = 0.070
    tri = [(math.cos(math.radians(a)) * r + x, math.sin(math.radians(a)) * r + z) for a in (-150, -30, 90)]
    prism(p, tri, y - 0.006, y + 0.002, "bolt_yellow")
    b = [(0.012, 0.036), (-0.017, -0.002), (-0.003, -0.002), (-0.011, -0.029), (0.017, 0.009), (0.003, 0.009)]
    prism(p, [(u * 0.95 + x, v * 0.95 + z) for u, v in b], y - 0.0085, y - 0.004, "bolt_black")


def lever():
    """The moving half: two copper blades, the bar that ties them, a turned grip. Pivot at the origin, up is on."""
    p = Piece("lever")
    for s in (-1, 1):
        x = s * BLADE_X
        out = [(-0.013, -0.012), (0.013, -0.012), (0.015, 0.0), (0.012, 0.150), (0.012, 0.205), (-0.012, 0.205), (-0.012, 0.150), (-0.015, 0.0)]
        n = len(out)
        v = [(x - 0.0030, y, z) for y, z in out] + [(x + 0.0030, y, z) for y, z in out]
        p.add(v, [(k, (k + 1) % n, (k + 1) % n + n, k + n) for k in range(n)] + [tuple(reversed(range(n))), tuple(range(n, 2 * n))], "copper")
    p.lathe([(0.0, -0.029), (0.0065, -0.029), (0.0065, 0.029), (0.0, 0.029)], "brass", 10, R(90, "Y"))
    p.box((0, 0, 0.205), (0.076, 0.034, 0.026), "bakelite", 0.006, 2)
    for s in (-1, 1):
        screw(p, s * BLADE_X, -0.017, 0.205, 0.0055)
    p.lathe([(0.0, 0.216), (0.012, 0.216), (0.012, 0.230), (0.0, 0.230)], "brass", 12)
    p.lathe([(0.0, 0.228), (0.013, 0.229), (0.017, 0.238), (0.0165, 0.262), (0.0185, 0.290), (0.0205, 0.315), (0.0175, 0.333), (0.010, 0.340), (0.0, 0.340)], "grip_red", 16)
    return done(p)


def binder(p, x, y, z, w, h, d, paint, lean=0.0):
    q = T(x, y, z) @ R(lean, "Y")
    p.slab((0.0, -d, 0.0), (w, 0.0, h), paint, 0.004, 1, q)
    p.slab((w * 0.18, -d - 0.0014, h * 0.55), (w * 0.82, -d + 0.002, h * 0.80), "paper", 0.0, 1, q)
    p.lathe([(0.0, 0.0), (w * 0.24, 0.0), (w * 0.24, 0.0015), (0.0, 0.0015)], "void", 10, q @ T(w * 0.5, -d, h * 0.22) @ R(90, "X"))


def cabinet():
    p = Piece("cabinet")
    hw, t, f = CW / 2, 0.018, -CD
    for s in (-1, 1):
        p.slab((s * hw, f + 0.001, 0.0), (s * (hw - t), 0.0, CH), "putty", 0.004)
        p.slab((s * (hw - t), f + 0.002, 0.060), (s * (hw - 0.040), f + 0.016, HEAD), "putty_dark", 0.002)
    p.slab((-hw + t, -0.012, 0.0), (hw - t, -0.001, CH - 0.004), "putty_in")
    p.slab((-hw + t - 0.002, f + 0.004, CH - t), (hw - t + 0.002, -0.002, CH), "putty", 0.004)
    # The plinth, the floor over it, three shelves with a turned lip.
    p.slab((-hw + t - 0.002, f + 0.030, 0.0), (hw - t + 0.002, f + 0.046, 0.060), "putty_dark")
    for z, y in ((0.062, f + 0.012), (0.500, f + 0.060), (SHELF, f + 0.050), (1.285, f + 0.060)):
        p.slab((-hw + t - 0.002, y, z - 0.014), (hw - t + 0.002, -0.010, z), "putty_in", 0.002)
        p.slab((-hw + t - 0.001, y - 0.002, z - 0.030), (hw - t + 0.001, y + 0.004, z - 0.001), "putty_dark", 0.001)
    # The header: a fixed plate, the magnet's box on it, the lamp's collar, its cable over the top and down the back corner.
    p.slab((-hw + t - 0.002, f + 0.002, HEAD), (hw - t + 0.002, f + 0.016, CH - t + 0.002), "putty", 0.002)
    p.slab((0.205, f - 0.036, HEAD + 0.014), (0.385, f + 0.006, CH - 0.014), "magnet", 0.005, 2)
    p.slab((0.222, f - 0.030, HEAD + 0.004), (0.292, f - 0.006, HEAD + 0.018), "chrome", 0.002)
    lx, ly, lz = LAMP
    p.lathe([(0.046, 0.0), (0.046, 0.008), (0.042, 0.015), (0.0365, 0.015), (0.0365, 0.004), (0.0, 0.004)], "chrome", 20, T(lx, f - 0.035, lz) @ R(90, "X"))
    for x in (0.217, 0.268):
        for z in (HEAD + 0.030, CH - 0.026):
            screw(p, x, f - 0.036, z, 0.0055, "chrome")
    p.tube([(0.225, f - 0.012, CH - 0.018), (0.225, f - 0.012, CH + 0.012), (0.225, f + 0.040, CH + 0.012), (0.205, -0.180, CH + 0.010), (0.205, -0.120, CH + 0.012)], [0.0085] * 5, "cloth_b", 8, 0.022, 4)
    # Fed as the switch box is, and under the same sign: the two belong together.
    conduit(p, 0.205, -0.085, CH, 0.085)
    bolt_sign(p, 0.300, f, CH + 0.018)
    # A plate where a name was: an empty card frame.
    p.slab((-0.075, f - 0.003, HEAD + 0.048), (0.075, f + 0.004, HEAD + 0.104), "chrome", 0.002)
    p.slab((-0.066, f - 0.0042, HEAD + 0.056), (0.066, f - 0.001, HEAD + 0.096), "paper")
    # What nobody came back for: binders, a box, a slumped row. The middle shelf is kept clear for what the view stands there.
    z = 0.500
    for k, (w, h, paint) in enumerate(((0.052, 0.310, "file_a"), (0.052, 0.310, "file_a"), (0.060, 0.310, "file_b"), (0.052, 0.310, "file_c"), (0.052, 0.310, "file_a"))):
        binder(p, -0.396 + 0.056 * k + (0.008 if k > 2 else 0.0), -0.035, z, w, h, 0.270, paint)
    binder(p, -0.095, -0.035, z + 0.004, 0.052, 0.300, 0.270, "file_b", 17)
    p.slab((0.130, -0.360, z), (0.375, -0.050, z + 0.135), "board_box", 0.004)
    p.slab((0.124, -0.367, z + 0.105), (0.381, -0.043, z + 0.150), "board_box", 0.004)
    p.slab((0.205, -0.3692, z + 0.035), (0.300, -0.355, z + 0.085), "paper")
    z = 0.062
    for k, paint in enumerate(("board_box", "board_box")):
        q = T(-0.215 + 0.40 * k, -0.230, z) @ R((-4, 6)[k], "Z")
        p.slab((-0.165, -0.150, 0.0), (0.165, 0.150, 0.225), paint, 0.005, 1, q)
        p.slab((-0.171, -0.156, 0.180), (0.171, 0.156, 0.240), paint, 0.005, 1, q)
        p.slab((-0.050, -0.1525, 0.060), (0.050, -0.147, 0.120), "paper", 0.0, 1, q)
    z = 1.285
    for k in range(3):
        q = T(0.170, -0.235, z + 0.022 * k) @ R((3, -8, 5)[k], "Z")
        p.slab((-0.150, -0.110, 0.0), (0.150, 0.110, 0.020), ("file_c", "file_a", "file_b")[k], 0.004, 1, q)
        p.slab((-0.146, -0.112, 0.004), (0.146, 0.0, 0.016), "paper", 0.0, 1, q)
    # Hinge knuckles on the left front edge.
    for z in (0.200, 0.740, 1.280):
        p.lathe([(0.0, -0.034), (0.008, -0.034), (0.008, 0.034), (0.0, 0.034)], "chrome", 10, T(-hw - 0.003, f + 0.004, z))
    return done(p)


def door():
    """The door under the header. The hinge at the origin; closed it lies along +x, its face at y = -0.022."""
    p = Piece("door")
    w, z0, z1, d = CW - 0.003, 0.014, DOOR_H, 0.022
    p.slab((0.003, -d, z0), (w, -0.001, z1), "putty", 0.004)
    # Two pressed fields, with a rolled edge.
    for a, b in ((0.115, 0.690), (0.760, 1.215)):
        x0, x1 = 0.075, w - 0.075
        for u0, u1, v0, v1 in ((x0, x1, a, a + 0.011), (x0, x1, b - 0.011, b), (x0, x0 + 0.011, a + 0.010, b - 0.010), (x1 - 0.011, x1, a + 0.010, b - 0.010)):
            p.slab((u0, -d - 0.005, v0), (u1, -d + 0.002, v1), "putty", 0.0025)
    # Louvres at the top and the foot of it.
    for a in (1.275, 0.150):
        for k in range(4):
            z = a + 0.026 * k
            for c in (0.27, 0.57):
                ring = [(-d + 0.001, z - 0.008), (-d - 0.009, z - 0.008), (-d - 0.0075, z - 0.005), (-d + 0.001, z + 0.009)]
                p.loft([[(x, y, v) for y, v in ring] for x in (c - 0.105, c + 0.105)], "putty", False)
                p.slab((c - 0.100, -d - 0.0064, z - 0.0094), (c + 0.100, -d - 0.001, z - 0.0078), "void")
    # The handle: a plate, a boss, a lever that points down at the floor, a dead keyhole.
    hx, hz = w - 0.052, 0.900
    p.slab((hx - 0.021, -d - 0.005, hz - 0.085), (hx + 0.021, -d + 0.002, hz + 0.050), "chrome", 0.004, 2)
    p.lathe([(0.0, 0.0), (0.015, 0.0), (0.015, 0.020), (0.011, 0.026), (0.0, 0.026)], "chrome", 14, T(hx, -d - 0.004, hz) @ R(90, "X"))
    p.tube([(hx, -d - 0.022, hz), (hx - 0.030, -d - 0.024, hz), (hx - 0.125, -d - 0.022, hz - 0.004)], [0.0085, 0.0080, 0.0070], "chrome", 10, 0.012, 3)
    p.lathe([(0.0055, 0.0), (0.0, 0.0008)], "void", 10, T(hx, -d - 0.0052, hz - 0.055) @ R(90, "X"))
    # The plate the magnet holds, bolted to the door's top corner under the header.
    p.slab((0.632, -d - 0.012, z1 - 0.060), (0.722, -d + 0.002, z1 - 0.003), "chrome", 0.003)
    for x in (0.648, 0.706):
        screw(p, x, -d - 0.012, z1 - 0.032, 0.006, "magnet")
    # Its inside: a folded edge, two stiffeners, the bolt's rod.
    for u0, u1, v0, v1 in ((0.012, 0.034, z0 + 0.010, z1 - 0.010), (w - 0.034, w - 0.012, z0 + 0.010, z1 - 0.070), (0.034, w - 0.034, z0 + 0.010, z0 + 0.034), (0.034, w - 0.034, z1 - 0.034, z1 - 0.010)):
        p.slab((u0, -0.003, v0), (u1, 0.011, v1), "putty_dark", 0.002)
    for z in (0.500, 0.905):
        p.slab((0.034, -0.003, z - 0.022), (w - 0.034, 0.008, z + 0.022), "putty_dark", 0.002)
    p.slab((hx - 0.030, 0.006, hz - 0.045), (hx + 0.012, 0.016, hz + 0.045), "chrome", 0.003)
    # An old label's ghost and the tape that held it.
    p.slab((0.330, -d - 0.0012, 1.020), (0.510, -d + 0.002, 1.110), "putty_dark", 0.0, 1, T(0, 0, 0))
    for s in (-1, 1):
        p.slab((0.420 + s * 0.085 - 0.018, -d - 0.0024, 1.098), (0.420 + s * 0.085 + 0.018, -d + 0.001, 1.118), "paper", 0.0, 1)
    return done(p)


def flare():
    """A hand flare on its side, along x: a waxed red tube rolled and crimped at one end, a printed band, and at the other
    a card cap with its striker and the tape that pulls it off. The origin is the middle of the tube; it lies on z = -0.02."""
    p = Piece("flare")
    along = T(0, 0, 0.0026) @ R(90, "Y")
    r = 0.0180
    # The tube, the wax a little thicker where it was dipped; its far end folded in.
    p.lathe([(0.0, -0.121), (0.007, -0.1225), (0.0125, -0.1275), (0.0165, -0.1265), (r, -0.119), (r + 0.0004, -0.080), (r - 0.0003, -0.070), (r, 0.070), (0.0, 0.070)], "wax_red", 18, along)
    for k in range(6):
        a = TAU * k / 6
        p.slab((-0.1240, -0.0012, 0.004), (-0.1205, 0.0012, 0.0125), "wax_dark", 0.0, 1, T(0, 0, 0.0026) @ R(math.degrees(a), "X"))
    # The seam of the rolled paper, and the band: a dark rule each side, three blocks and a flame's shape between.
    p.slab((-0.112, -0.004, r - 0.0012), (0.066, 0.002, r + 0.0008), "wax_dark", 0.0, 1, T(0, 0, 0.0026) @ R(-62, "X"))
    p.lathe([(r - 0.001, -0.058), (r + 0.0007, -0.058), (r + 0.0007, 0.022), (r - 0.001, 0.022)], "label", 18, along)
    for z in (-0.0545, 0.0155):
        p.lathe([(r, z), (r + 0.0013, z), (r + 0.0013, z + 0.003), (r, z + 0.003)], "label_black", 18, along)
    for k in range(3):
        x = -0.040 + 0.013 * k
        for a in (28, 205):
            p.slab((x, -0.0062, r - 0.0016), (x + 0.007, 0.0062, r + 0.0012), "label_black", 0.0, 1, T(0, 0, 0.0026) @ R(a, "X"))
    # The cap over the head: card, a rolled lip, the striker's disc on its end.
    c = r + 0.0030
    p.lathe([(r - 0.001, 0.060), (c + 0.0012, 0.060), (c + 0.0012, 0.0645), (c, 0.0660), (c, 0.108), (c - 0.0022, 0.1115), (0.0135, 0.1115), (0.0135, 0.1095), (0.0, 0.1095)], "cap", 18, along)
    p.lathe([(0.0130, 0.1090), (0.0130, 0.1108), (0.0, 0.1112)], "striker", 14, along)
    # The tape: once round the join, its loose end lifted off the tube.
    p.lathe([(c, 0.0700), (c + 0.0010, 0.0700), (c + 0.0010, 0.0790), (c, 0.0790)], "tape", 18, along)
    lift = [(-0.0040, c + 0.0020), (-0.0130, c + 0.0030), (-0.0235, c + 0.0075), (-0.0330, c + 0.0050)]
    p.loft([[(x, y, z), (x + 0.009, y, z), (x + 0.009, y, z + 0.0012), (x, y, z + 0.0012)] for x, (y, z) in zip((0.0700,) * 4, lift)], "tape", False)
    return done(p)


PIECES = {"flare": (flare, 256), "lever": (lever, 256), "door": (door, 1024), "panel": (panel, 1024), "cabinet": (cabinet, 1024)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
