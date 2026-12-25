"""The Recreation Room's machines as fitted steel furniture: the payroll machine's case and its lever; the card table,
its dealer's cabinet, and the carriage and arm that deal; the wheel, what it hangs on, its pegs, and its number desk.

Looks only: what a machine does, prints, pays and lights is client/recreation/*.gd, which stands these pieces and keeps
its own reels, cards, lamps and moving parts. Frames: a case's front face is y = 0 and it goes back along +Y (whoever
plays it stands on the -Y side), the floor at z = 0, the middle at x = 0. The lever's origin is its pivot, its arm up +Z.
The table top lies flat, its felt just under z = 0 and its middle at 0, 0 (twenty_one_view.gd tilts it); the carriage's
origin is on its beam, the arm's the middle of its rod. The wheel's body and a peg have the wheel's middle for origin,
the painted face at y = 0; the mount has it too, with the wall at y = 0; the flap hangs from its pivot; the desk stands
on the floor under the middle of its board.
Nothing here has a word on it. Out: godot/assets/props/recreation/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/recreation/build_recreation.py \
      -- [--only a,b] [--draft] [--shots DIR]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
for d in (os.path.join(HERE, "..", "clinic"), "C:/new_game/assets_src/blender/clinic"):
    if os.path.exists(os.path.join(d, "kit.py")):
        sys.path.insert(0, d)
        break
import kit  # noqa: E402
from kit import Piece, finish, rounded, run  # noqa: E402
from shapes import R, T  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "recreation")

# The payroll machine, as payroll_view.gd has it.
W, H, D = 1.5, 2.3, 0.7
PAINT = 0.45                       # green under, cream over
WIN_Y, WIN_W, WIN_H = 1.12, 1.06, 0.34
WIN_BACK = 0.44                    # the reels' recess, from the front face
CARD_Y, CARD_W, CARD_H = 1.66, 0.98, 0.30
CORNER = 0.055
# The lever's travel, degrees towards who pulls it from straight up: at rest, and all the way down (payroll_view.gd
# LEVER_TILT, PULL_ANGLE). TAIL: how far under its pivot the finger is that runs between the plate's two stops.
REST, DOWN = math.degrees(0.35), math.degrees(0.35 + 1.05)
TAIL = 0.111

# The card table, as twenty_one_view.gd has it: heights over the floor, y from the cabinet's glass (its z -0.5).
TW, TH, TDEEP = 1.86, 1.955, 0.47
SILL, HEAD = 1.245, 1.875          # the glazed opening
TOP_D = 1.0                        # the table top, front to back
BEAM_Y, BEAM_Z = -0.14, 1.58

# The wheel, as wheel_view.gd has it: distances from its middle; the painted face stands WHEEL_OUT off the wall.
R_OUT, R_IN, R_PEG = 0.95, 0.19, 0.925
WHEEL_OUT = 0.26
SEGS = 24
DESK_W, DESK_D, DESK_Z, DESK_TILT = 1.9, 0.44, 0.98, 0.75

kit.PAINTS.update({
    "felt": ("#569f75", 0.10, 0.0, "#6a9c79", 0.35),
    "back": ("#2f3f37", 0.08, 0.20, "#1d2622", 0.40),
    "card_back": ("#47594f", 0.05, 0.20, "#d3c9a3", 0.15),
    "rubber": ("#1f2020", 0.08, 0.0, "#4a4742", 0.25),
    "cream": ("#d3c9a3", 0.07, 0.45, "#6d6552", 0.30),
    "cream_edge": ("#c8bd96", 0.07, 0.65, "#5f594c", 0.35),
    "green": ("#546b5e", 0.09, 0.50, "#3a4039", 0.40),
    "green_edge": ("#5d7568", 0.09, 0.65, "#3a4039", 0.40),
    "steel": ("#7b8486", 0.09, 0.40, "#4a4a44", 0.35),
    "steel_lit": ("#959d9d", 0.08, 0.50, "#565650", 0.30),
    "steel_dark": ("#3b4345", 0.09, 0.45, "#6d6a5e", 0.35),
    "void": ("#101313", 0.03, 0.0, "#101313", 0.0),
    "brass": ("#b08a45", 0.09, 0.40, "#5f4826", 0.30),
    "brass_worn": ("#c8a55c", 0.08, 0.55, "#6f5228", 0.25),
    "leather": ("#4a3020", 0.12, 0.0, "#241710", 0.40),
    "bare": ("#8b9392", 0.10, 0.30, "#5a4638", 0.30),
})


def done(p):
    return finish(p, None, False)


FACE = {"f": R(90, "X"), "l": R(-90, "Y"), "r": R(90, "Y"), "u": R(0, "Z")}


def screw(p, x, y, z, turn="f", r=0.011, paint="bare"):
    """A slotted head, standing out of a face to the front, the left, the right or up."""
    q = T(x, y, z) @ FACE[turn]
    p.lathe([(r, -0.001), (r, 0.002), (r * 0.72, r * 0.45), (0.0, r * 0.52)], paint, 10, q, True, False)
    p.box((0, 0, r * 0.52), (r * 1.5, r * 0.22, 0.0012), "void", 0.0, 1, q @ R(37.0 * (int(abs(x * 977 + z * 613)) % 5), "Z"))


def outline(x0, x1, y0, y1, left, right, n=5):
    """A case's plan, counter-clockwise from above: its front corners rounded (left, right: which), its back ones square."""
    r = CORNER
    out = []
    if left:
        out += [(x0 + r - r * math.cos(math.radians(90 * k / n)), y0 + r - r * math.sin(math.radians(90 * k / n))) for k in range(n + 1)]
    else:
        out += [(x0, y0)]
    if right:
        out += [(x1 - r + r * math.sin(math.radians(90 * k / n)), y0 + r - r * math.cos(math.radians(90 * k / n))) for k in range(n + 1)]
    else:
        out += [(x1, y0)]
    return out + [(x1, y1), (x0, y1)]


def column(p, plan, z0, z1, paint):
    p.loft([[(x, y, z0) for x, y in plan], [(x, y, z1) for x, y in plan]], paint, False)


def grown(e, z, w=W, d=D):
    """A whole case's plan (w wide, d deep) let out by e on the front and the sides, at height z."""
    k = (w + 2 * e) / w
    return [(x * k, y - e if y < d - 0.001 else d, z) for x, y in outline(-w / 2, w / 2, 0.0, d, True, True)]


def frame_ring(p, cz, w, h, rows, r, paint, n=4, xf=None):
    """A frame round an opening w by h centred on (0, cz): rows of (out from the opening's edge, y), closed on itself."""
    k = 4 * (n + 1)
    verts, faces = [], []
    for o, y in rows:
        verts += [(a, y, cz + b) for a, b in rounded(w + 2 * o, h + 2 * o, max(r + o, 0.002), n)]
    m = len(rows)
    for i in range(m):
        j = (i + 1) % m
        for a in range(k):
            b = (a + 1) % k
            faces.append((i * k + a, i * k + b, j * k + b, j * k + a))
    p.add(verts, faces, paint, False, xf)


def case():
    p = Piece("payroll_case")
    lo, hi = WIN_Y - WIN_H / 2, WIN_Y + WIN_H / 2
    # A steel skirting set back under the case, on four levelling feet.
    p.slab((-W / 2 + 0.05, 0.05, 0.025), (W / 2 - 0.05, D - 0.02, 0.10), "steel_dark", 0.004)
    for sx in (-1, 1):
        for y in (0.10, D - 0.08):
            p.lathe([(0.034, 0.0), (0.034, 0.012), (0.014, 0.018), (0.014, 0.03)], "bare", 10, T(sx * 0.64, y, 0))
    # The green base: a rolled foot, the walls, and the steel belt where the two paints meet.
    p.loft([grown(0.0, 0.085), grown(0.010, 0.092), grown(0.012, 0.115), grown(0.0, 0.128)], "green_edge", False)
    p.loft([grown(0.0, 0.127), grown(0.0, PAINT - 0.018)], "green", False)
    p.loft([grown(0.001, PAINT - 0.020), grown(0.011, PAINT - 0.012), grown(0.011, PAINT + 0.012), grown(0.001, PAINT + 0.020)], "steel", False)
    # The cream case in one skin to the eye: under the window, beside it, over it, and a shoulder that rolls in to the top.
    p.loft([grown(0.0, PAINT + 0.018), grown(0.0, lo)], "cream", False)
    for sx in (-1, 1):
        a, b = sorted((sx * WIN_W / 2, sx * W / 2))
        column(p, outline(a, b, 0.0, D, sx < 0, sx > 0), lo, hi, "cream")
    column(p, [(-WIN_W / 2, WIN_BACK), (WIN_W / 2, WIN_BACK), (WIN_W / 2, WIN_BACK + 0.05), (-WIN_W / 2, WIN_BACK + 0.05)], lo, hi, "void")
    column(p, [(-WIN_W / 2, WIN_BACK + 0.05), (WIN_W / 2, WIN_BACK + 0.05), (WIN_W / 2, D), (-WIN_W / 2, D)], lo, hi, "cream")
    p.loft([grown(0.0, hi), grown(0.0, 2.11)], "cream", False)
    p.loft([grown(0.001, 2.108), grown(0.009, 2.114), grown(0.009, 2.134), grown(0.001, 2.140)], "steel", False)
    p.loft([grown(0.0, 2.138), grown(0.0, 2.200), grown(-0.006, 2.232), grown(-0.022, 2.262), grown(-0.050, 2.285), grown(-0.085, H)], "cream", True)
    # The recess the reels turn in: dark lining, and the two fins between the reels.
    p.slab((-WIN_W / 2 + 0.001, 0.004, lo - 0.001), (WIN_W / 2 - 0.001, WIN_BACK, lo + 0.010), "steel_dark")
    p.slab((-WIN_W / 2 + 0.001, 0.004, hi - 0.010), (WIN_W / 2 - 0.001, WIN_BACK, hi + 0.001), "steel_dark")
    for sx in (-1, 1):
        x = sx * (WIN_W / 2 - 0.005)
        p.slab((x - 0.006, 0.004, lo), (x + 0.006, WIN_BACK, hi), "steel_dark")
        p.box((sx * 0.17, 0.112, WIN_Y), (0.020, 0.215, WIN_H - 0.018), "steel_dark", 0.004)
    # The window's steel surround: two steps down to the glass, screwed at its corners.
    frame_ring(p, WIN_Y, WIN_W, WIN_H, [(0.0, 0.006), (0.0, -0.004), (0.014, -0.010), (0.018, -0.018), (0.050, -0.018), (0.062, -0.008), (0.062, 0.006)], 0.006, "steel_lit")
    for sx in (-1, 1):
        for sz in (-1, 1):
            screw(p, sx * (WIN_W / 2 + 0.034), -0.018, WIN_Y + sz * (WIN_H / 2 + 0.034), "f", 0.009, "bare")
    # The result card's holder: a deep rim, so the lit card sits back in it.
    frame_ring(p, CARD_Y, CARD_W + 0.004, CARD_H + 0.004, [(0.0, 0.006), (0.0, -0.030), (0.008, -0.036), (0.030, -0.036), (0.044, -0.022), (0.044, 0.006)], 0.008, "steel_dark")
    for sx in (-1, 1):
        for sz in (-1, 1):
            screw(p, sx * (CARD_W / 2 + 0.021), -0.036, CARD_Y + sz * (CARD_H / 2 + 0.021), "f", 0.007, "bare")
    # Louvres over the card, for the lamps' heat: hooded slots.
    for i in range(4):
        z = 1.925 + 0.038 * i
        p.slab((-0.34, -0.002, z - 0.007), (0.34, 0.004, z + 0.004), "void")
        p.loft([[(-0.352, 0.004, z + 0.003), (0.352, 0.004, z + 0.003), (0.352, 0.004, z + 0.020), (-0.352, 0.004, z + 0.020)],
                [(-0.345, -0.016, z - 0.004), (0.345, -0.016, z - 0.004), (0.345, -0.013, z + 0.001), (-0.345, -0.013, z + 0.001)]], "cream_edge", False)
    # The seams: the front is a panel screwed to the case, low where hands and feet have worn it.
    for sx in (-1, 1):
        for z in (0.53, 0.86, 1.42, 2.06):
            screw(p, sx * 0.665, 0.0, z)
        for z in (0.17, 0.385):
            screw(p, sx * 0.665, 0.0, z)
    # The cash door in the base, left of the tray for who stands there: hinges, a handleless leaf, one keyhole.
    x0, x1, z0, z1 = 0.335, 0.625, 0.155, 0.405
    p.box(((x0 + x1) / 2, -0.003, (z0 + z1) / 2), (x1 - x0, 0.010, z1 - z0), "green_edge", 0.003)
    for z in (0.20, 0.36):
        p.tube([(x1 + 0.004, -0.006, z - 0.026), (x1 + 0.004, -0.006, z + 0.026)], 0.008, "bare", 8)
    p.lathe([(0.017, 0.0), (0.017, 0.004), (0.013, 0.007), (0.0, 0.007)], "brass", 14, T(x0 + 0.045, -0.008, 0.28) @ FACE["f"], True, False)
    p.box((x0 + 0.045, -0.0155, 0.279), (0.003, 0.002, 0.012), "void")
    # The coin chute: a hooded mouth over the tray.
    p.slab((-0.15, -0.004, 0.330), (0.15, 0.004, 0.390), "void")
    p.loft([[(-0.175, 0.002, 0.388), (0.175, 0.002, 0.388), (0.175, 0.002, 0.424), (-0.175, 0.002, 0.424)],
            [(-0.168, -0.040, 0.376), (0.168, -0.040, 0.376), (0.168, -0.034, 0.386), (-0.168, -0.034, 0.386)]], "steel", False)
    for sx in (-1, 1):
        p.loft([[(sx * 0.160, 0.002, 0.322), (sx * 0.160, 0.002, 0.392), (sx * 0.160, -0.036, 0.384), (sx * 0.160, -0.006, 0.322)],
                [(sx * 0.172, 0.002, 0.322), (sx * 0.172, 0.002, 0.392), (sx * 0.172, -0.036, 0.384), (sx * 0.172, -0.006, 0.322)]], "steel", False)
    # The tray: a pressed steel scoop with a rolled lip, its floor where the coins lie (0.21), worn bright inside.
    fl = [(-0.255, 0.0), (0.255, 0.0), (0.255, -0.140), (0.215, -0.184), (-0.215, -0.184), (-0.255, -0.140)]
    p.loft([[(x, y, 0.190) for x, y in fl[::-1]], [(x, y, 0.2095) for x, y in fl[::-1]]], "bare", False)
    wall = [(-0.262, 0.004), (-0.262, -0.142), (-0.218, -0.189), (0.218, -0.189), (0.262, -0.142), (0.262, 0.004)]
    top = [0.300, 0.292, 0.268, 0.268, 0.292, 0.300]
    for i in range(5):
        a, b = wall[i], wall[i + 1]
        n = (b[1] - a[1], a[0] - b[0])
        l = math.hypot(*n)
        o = (n[0] / l * 0.007, n[1] / l * 0.007)
        ring = lambda q, zt: [(q[0], q[1], 0.186), (q[0] + o[0], q[1] + o[1], 0.186), (q[0] + o[0], q[1] + o[1], zt), (q[0], q[1], zt)]
        p.loft([ring(a, top[i]), ring(b, top[i + 1])], "steel_lit", False)
    p.tube([(x, y, z) for (x, y), z in zip(wall, top)], 0.0085, "bare", 8, 0.02, 3)
    # Under the tray, two pressed brackets carry it.
    for sx in (-1, 1):
        x = sx * 0.17
        p.loft([[(x - 0.010, 0.002, 0.135), (x - 0.010, 0.002, 0.187), (x - 0.010, -0.150, 0.187), (x - 0.010, -0.145, 0.176)],
                [(x + 0.010, 0.002, 0.135), (x + 0.010, 0.002, 0.187), (x + 0.010, -0.150, 0.187), (x + 0.010, -0.145, 0.176)]], "steel_dark", False)
    # The lever's quadrant on the case's side (the left hand of who plays): a cast plate, screwed on, with a raised arc
    # worn bright along the lever's travel and a stop at each end of it, where the lever's finger comes to rest.
    # (Which side that is in the game: payroll_view.gd LEVER_X; here the player's left is -x.)
    sx, y0, z0 = -1, 0.06, 1.10
    q = T(sx * W / 2, y0, z0) @ R(-90, "Y")
    plate = [(a, b) for a, b in rounded(0.36, 0.25, 0.06, 4)]
    p.loft([[(a + 0.01, b + 0.075, -0.002) for a, b in plate], [(a + 0.01, b + 0.075, 0.012) for a, b in plate],
            [((a + 0.01) * 0.97, b * 0.96 + 0.075, 0.018) for a, b in plate]], "steel_dark", False, True, q)
    p.lathe([(0.052, 0.014), (0.052, 0.030), (0.044, 0.036), (0.0, 0.036)], "steel", 16, q, True, False)
    span = [math.radians(REST - 16.0 + (DOWN - REST + 32.0) * k / 12) for k in range(13)]
    p.loft([[(-r * math.cos(t), r * math.sin(t), z) for r, z in ((TAIL - 0.013, 0.016), (TAIL + 0.013, 0.016), (TAIL + 0.010, 0.026), (TAIL - 0.010, 0.026))] for t in span], "bare", False, True, q)
    for t in (REST - 12.0, DOWN + 12.0):
        p.box((-TAIL, 0, 0.039), (0.030, 0.016, 0.046), "steel_dark", 0.004, 1, q @ R(-t, "Z"))
    for a, b in ((-0.145, 0.0), (0.165, 0.0), (-0.145, 0.15), (0.165, 0.15)):
        screw(p, sx * (W / 2 + 0.018), y0 + b, z0 + a, "l", 0.008, "bare")
    # The duty lamp's foot on the top, its two sockets and its cage (the bulb is the game's: it lies between them).
    p.box((0, 0.20, H + 0.010), (0.25, 0.19, 0.024), "steel_dark", 0.005)
    p.box((0, 0.20, H + 0.036), (0.19, 0.14, 0.036), "steel", 0.006)
    for sx in (-1, 1):
        p.lathe([(0.030, 0.0), (0.030, 0.012), (0.024, 0.018)], "brass", 12, T(sx * 0.090, 0.20, H + 0.12) @ FACE["l" if sx > 0 else "r"])
        p.box((sx * 0.090, 0.20, H + 0.082), (0.014, 0.036, 0.070), "steel_dark", 0.003)
    for x in (-0.045, 0.0, 0.045):
        p.tube([(x, 0.145, H + 0.05), (x, 0.145, H + 0.172), (x, 0.255, H + 0.172), (x, 0.255, H + 0.05)], 0.0045, "steel_dark", 6, 0.045, 3)
    for y in (0.145, 0.255):
        p.tube([(-0.070, y, H + 0.112), (0.070, y, H + 0.112)], 0.0040, "steel_dark", 6)
    # A conduit out of the top at the back corner and across to the wall behind (0.70 m off): the machine is wired in.
    p.tube([(0.60, D - 0.06, H - 0.04), (0.60, D - 0.06, H + 0.16), (0.60, D + 0.690, H + 0.16)], 0.014, "steel", 8, 0.05, 4)
    p.lathe([(0.032, 0.0), (0.032, 0.010), (0.020, 0.018), (0.014, 0.018)], "bare", 12, T(0.60, D + 0.695, H + 0.16) @ R(90, "X"))
    p.lathe([(0.030, 0.0), (0.030, 0.012), (0.020, 0.022), (0.014, 0.022)], "bare", 12, T(0.60, D - 0.06, H - 0.016))
    return done(p)


def lever():
    """The arm (0.52 m to the knob's middle), cast at the hub, slim at the neck, a turned brass ball worn by hands. Its
    shaft goes into the plate's boss; under the hub a finger with a pin runs along the plate's arc between the stops."""
    p = Piece("payroll_lever")
    side = R(-90, "Y")
    p.lathe([(0.030, -0.034), (0.046, -0.028), (0.046, 0.022), (0.036, 0.034), (0.016, 0.040), (0.0, 0.041)], "steel_dark", 18, side)
    p.lathe([(0.021, -0.052), (0.021, -0.030)], "bare", 14, side)
    p.loft([[(a + 0.024, b, z) for a, b in rounded(0.012, d, 0.004, 2)] for z, d in ((-TAIL - 0.010, 0.014), (-0.070, 0.022), (-0.020, 0.036))], "steel_dark", False)
    p.lathe([(0.0055, -0.050), (0.0070, -0.046), (0.0070, -0.028)], "bare", 8, T(0, 0, -TAIL) @ side)
    p.loft([[(a, b, z) for a, b in rounded(w, d, min(w, d) * 0.45, 3)] for z, w, d in
            ((0.0, 0.034, 0.060), (0.06, 0.030, 0.046), (0.16, 0.024, 0.032), (0.32, 0.020, 0.024), (0.455, 0.019, 0.019))], "steel_lit", True)
    p.lathe([(0.0125, 0.445), (0.019, 0.450), (0.022, 0.458), (0.019, 0.466), (0.013, 0.470), (0.013, 0.480)], "brass", 16)
    p.lathe([(0.0, 0.475)] + [(0.045 * math.sin(math.radians(a)), 0.52 - 0.045 * math.cos(math.radians(a))) for a in range(18, 180, 18)] + [(0.0, 0.565)], "brass_worn", 18)
    return done(p)


def cabinet():
    """The dealer: a green base, a glazed case over it with the shoe and the coin tubes in it, and the table's legs."""
    p = Piece("dealer_cabinet")
    g = lambda e, z: grown(e, z, TW, TDEEP)
    p.slab((-TW / 2 + 0.05, 0.05, 0.0), (TW / 2 - 0.05, TDEEP - 0.02, 0.10), "steel_dark", 0.004)
    p.loft([g(0.0, 0.085), g(0.010, 0.092), g(0.012, 0.115), g(0.0, 0.128)], "green_edge", False)
    p.loft([g(0.0, 0.127), g(0.0, 1.095)], "green", False)
    p.loft([g(0.001, 1.092), g(0.010, 1.100), g(0.010, 1.120), g(0.001, 1.128)], "steel", False)
    p.loft([g(0.0, 1.127), g(0.0, SILL)], "cream", False)
    # Two pressed panels in the base, screwed, and the grille its works breathe through.
    for sx in (-1, 1):
        p.box((sx * 0.46, -0.003, 0.60), (0.78, 0.010, 0.74), "green_edge", 0.004)
        for x in (-0.355, 0.355):
            for z in (0.265, 0.935):
                screw(p, sx * 0.46 + x, -0.008, z)
        for i in range(5):
            p.slab((sx * 0.46 - 0.20, -0.0095, 0.33 + 0.035 * i), (sx * 0.46 + 0.20, -0.006, 0.343 + 0.035 * i), "void")
    # The case: two cheeks, a back, a head; hollow, so the shoe stands in its own dark.
    for sx in (-1, 1):
        a, b = sorted((sx * (TW / 2 - 0.075), sx * TW / 2))
        column(p, outline(a, b, 0.0, TDEEP, sx < 0, sx > 0), SILL, HEAD, "cream")
    x = TW / 2 - 0.075
    p.slab((-x, TDEEP - 0.05, SILL), (x, TDEEP, HEAD), "back")
    p.loft([g(0.0, HEAD), g(0.0, 1.895), g(-0.008, 1.922), g(-0.028, 1.945), g(-0.055, TH)], "cream", True)
    p.slab((-x, 0.006, SILL - 0.002), (x, TDEEP - 0.05, SILL + 0.010), "steel_dark")
    # The glazing: a steel frame, two bars, and the wires in the glass.
    frame_ring(p, (SILL + HEAD) / 2, 2 * x - 0.03, HEAD - SILL - 0.03, [(0.0, 0.010), (0.0, -0.008), (0.022, -0.014), (0.032, -0.006), (0.032, 0.010)], 0.012, "steel_lit")
    for i in range(2, 12, 2):   # nine millimetres wide: any thinner and the game's picture breaks them into dashes
        w = -x + 2 * x * i / 12
        if i in (4, 8):
            p.slab((w - 0.010, -0.008, SILL + 0.012), (w + 0.010, 0.008, HEAD - 0.012), "steel_lit", 0.002)
        else:
            p.slab((w - 0.0045, -0.0022, SILL + 0.012), (w + 0.0045, 0.0022, HEAD - 0.012), "steel")
    for i in range(1, 5):
        z = SILL + (HEAD - SILL) * i / 5
        p.slab((-x + 0.012, -0.0018, z - 0.0045), (x - 0.012, 0.0026, z + 0.0045), "steel")
    # The shoe: a steel box on a wedge, leaning its cards to the slot, a roller over the last of them.
    q = T(0, 0.19, SILL + 0.075) @ R(18, "X")
    p.box((0, 0.015, -0.045), (0.30, 0.26, 0.030), "steel_dark", 0.004, 1, q)
    for sx in (-1, 1):
        p.box((sx * 0.112, 0.0, 0.045), (0.010, 0.25, 0.150), "steel_lit", 0.003, 1, q)
    p.box((0, 0.122, 0.045), (0.224, 0.010, 0.150), "steel_lit", 0.003, 1, q)
    p.box((0, 0.018, 0.028), (0.176, 0.190, 0.110), "card_back", 0.002, 1, q)
    for i in range(6):
        p.box((0, 0.018, -0.018 + 0.018 * i), (0.180, 0.193, 0.0022), "paper", 0.0, 1, q)
    p.tube([(-0.106, -0.092, 0.075), (0.106, -0.092, 0.075)], 0.013, "rubber", 10, xf=q)
    p.box((0, -0.121, -0.005), (0.234, 0.012, 0.040), "brass", 0.003, 1, q)
    # Coin tubes either side, standing in a rack, each filled to its own height.
    for sx in (-1, 1):
        p.slab((sx * 0.51 - 0.245, 0.10, SILL + 0.010), (sx * 0.51 + 0.245, 0.23, SILL + 0.035), "steel_dark", 0.003)
        p.slab((sx * 0.51 - 0.245, 0.215, SILL + 0.30), (sx * 0.51 + 0.245, 0.23, SILL + 0.325), "steel_dark", 0.003)
        for i in range(6):
            cx = sx * 0.51 - 0.20 + 0.08 * i
            tall = (0.21, 0.29, 0.13, 0.25, 0.08, 0.18)[i if sx > 0 else 5 - i]
            p.lathe([(0.026, SILL + 0.034), (0.026, SILL + 0.034 + tall), (0.022, SILL + 0.037 + tall), (0.0, SILL + 0.037 + tall)], "brass" if i % 2 else "brass_worn", 12, T(cx, 0.165, 0), True, False)
            for k in (-1, 1):
                p.slab((cx + k * 0.030 - 0.002, 0.160, SILL + 0.034), (cx + k * 0.030 + 0.002, 0.170, SILL + 0.33), "steel")
            p.lathe([(0.032, SILL + 0.322), (0.032, SILL + 0.332), (0.028, SILL + 0.332), (0.028, SILL + 0.322)], "steel_lit", 12, T(cx, 0.165, 0), True, False)
    # The beam the dealer's arm runs on: two brackets out of the case, a rail with a rack under it.
    for sx in (-1, 1):
        bx = sx * (TW / 2 - 0.08)
        p.loft([[(bx - 0.016, 0.004, BEAM_Z - 0.060), (bx - 0.016, 0.004, BEAM_Z + 0.045), (bx - 0.016, BEAM_Y - 0.024, BEAM_Z + 0.026), (bx - 0.016, BEAM_Y - 0.024, BEAM_Z - 0.026)],
                [(bx + 0.016, 0.004, BEAM_Z - 0.060), (bx + 0.016, 0.004, BEAM_Z + 0.045), (bx + 0.016, BEAM_Y - 0.024, BEAM_Z + 0.026), (bx + 0.016, BEAM_Y - 0.024, BEAM_Z - 0.026)]], "steel_dark", False)
        for z in (-0.038, 0.026):
            screw(p, bx + sx * 0.0165, -0.03, BEAM_Z + z, "r" if sx > 0 else "l", 0.008)
    p.tube([(-TW / 2 + 0.09, BEAM_Y, BEAM_Z), (TW / 2 - 0.09, BEAM_Y, BEAM_Z)], 0.018, "steel_lit", 12)
    for i in range(41):
        p.box((-0.80 + 0.04 * i, BEAM_Y, BEAM_Z - 0.020), (0.018, 0.012, 0.010), "steel_dark")
    # The call lamps' sockets.
    for sx in (-1, 1):
        p.lathe([(0.062, TH - 0.012), (0.062, TH), (0.050, TH + 0.012), (0.034, TH + 0.018), (0.0, TH + 0.018)], "steel_dark", 14, T(sx * (TW / 2 - 0.12), 0.08, 0), True, False)
    # The table's legs: bent tube, a brace back to the cabinet, and a rail across for feet, worn bright in the middle.
    for sx in (-1, 1):
        lx = sx * (TW / 2 - 0.06)
        p.tube([(lx, -0.88, 0.0), (lx, -0.88, 0.795)], 0.024, "steel_dark", 12)
        p.lathe([(0.040, 0.0), (0.040, 0.010), (0.030, 0.026), (0.024, 0.030)], "rubber", 12, T(lx, -0.88, 0))
        p.tube([(lx, -0.88, 0.34), (lx, 0.02, 0.34)], 0.015, "steel_dark", 8)
        p.lathe([(0.030, -0.018), (0.030, 0.018)], "steel_dark", 12, T(lx, -0.88, 0.34))
    p.tube([(-TW / 2 + 0.06, -0.80, 0.34), (-0.52, -0.80, 0.34)], 0.018, "steel", 10)
    p.tube([(-0.525, -0.80, 0.34), (0.525, -0.80, 0.34)], 0.0185, "bare", 10)
    p.tube([(0.52, -0.80, 0.34), (TW / 2 - 0.06, -0.80, 0.34)], 0.018, "steel", 10)
    return done(p)


def table():
    """The table top, flat: felt on a steel pan, a rolled rim, and the brass lip the seats' names stand on."""
    p = Piece("dealer_table")
    w, d = TW / 2, TOP_D / 2
    p.slab((-w + 0.02, -d + 0.02, -0.056), (w - 0.02, d - 0.004, -0.005), "steel_dark", 0.004)
    p.slab((-w + 0.030, -d + 0.028, -0.0055), (w - 0.030, d - 0.010, -0.002), "felt")
    # The rim on three sides: rolled steel, its ends turned down at the front corners.
    for sx in (-1, 1):
        x = sx * (w - 0.012)
        prof = [(-0.020, -0.050), (0.018, -0.050), (0.022, 0.004), (0.014, 0.018), (-0.004, 0.022), (-0.016, 0.014), (-0.018, -0.004)]
        p.loft([[(x + sx * a, y, z) for a, z in prof] for y in (-d + 0.010, -d + 0.045, d)], "steel", False)
        for y in (-0.40, -0.14, 0.12, 0.38):
            screw(p, x + sx * 0.0215, y, -0.026, "r" if sx > 0 else "l", 0.008)
    prof = [(-d - 0.008, -0.052), (-d + 0.030, -0.052), (-d + 0.030, 0.010), (-d + 0.024, 0.0165), (-d + 0.004, 0.0165), (-d - 0.008, 0.004)]
    p.loft([[(x, y, z) for y, z in prof] for x in (-w - 0.004, -0.62, 0.62, w + 0.004)], "brass", False)
    for i in range(5):
        p.box(((i - 2) * 0.46, -d - 0.0085, -0.026), (0.030, 0.004, 0.030), "brass_worn", 0.0015)
        screw(p, (i - 2) * 0.46, -d - 0.010, -0.026, "f", 0.008, "brass_worn")
    # The back edge: a slot the cards come out of, brushed, under a steel nose.
    p.slab((-w + 0.03, d - 0.020, -0.004), (w - 0.03, d + 0.004, 0.010), "steel_lit", 0.003)
    p.slab((-0.13, d - 0.024, -0.0015), (0.13, d - 0.018, 0.007), "void")
    # Two ribs under the pan.
    for sx in (-1, 1):
        p.slab((sx * 0.45 - 0.02, -d + 0.06, -0.080), (sx * 0.45 + 0.02, d - 0.10, -0.054), "steel_dark", 0.003)
    return done(p)


def carriage():
    """What runs on the beam: a cast saddle on two rollers, a motor hump behind."""
    p = Piece("dealer_carriage")
    p.box((0, 0, -0.008), (0.120, 0.066, 0.066), "steel_dark", 0.008, 2)
    p.box((0, 0.002, 0.030), (0.088, 0.050, 0.020), "steel", 0.006)
    for sx in (-1, 1):
        p.lathe([(0.022, -0.041), (0.024, -0.037), (0.024, 0.037), (0.022, 0.041)], "steel_lit", 14, T(sx * 0.038, 0, 0.004) @ R(90, "X"))
        p.lathe([(0.007, -0.044), (0.007, 0.044)], "bare", 8, T(sx * 0.038, 0, 0.004) @ R(90, "X"))
    p.lathe([(0.024, 0.0), (0.024, 0.045), (0.018, 0.052), (0.0, 0.052)], "steel", 14, T(0, 0.030, -0.010) @ R(-90, "X"), True, False)
    p.lathe([(0.024, -0.052), (0.024, -0.036)], "brass", 14)
    return done(p)


def arm():
    """The rod that comes down to a card, and the rubber cup that lifts it."""
    p = Piece("dealer_arm")
    p.lathe([(0.0, 0.205), (0.009, 0.205), (0.011, 0.202), (0.011, -0.092)][::-1], "steel_lit", 12, None, False, True)   # so long that it is still in its saddle when it is down
    p.lathe([(0.015, -0.040), (0.017, -0.036), (0.017, -0.012), (0.015, -0.008)], "brass", 12)
    p.lathe([(0.011, -0.088), (0.018, -0.094), (0.018, -0.108), (0.030, -0.124), (0.031, -0.130), (0.026, -0.130), (0.0, -0.118)][::-1], "rubber", 16, None, True, False)
    return done(p)


def mount():
    """What the wheel hangs on: a pressed green board, a cast four-armed bearing, the clacker's bracket, the call lamps'
    sockets with their guards, and the hinge down one edge."""
    p = Piece("wheel_mount")
    f = FACE["f"]
    side = 2.0 * R_OUT + 0.2
    pan = lambda e, o, r=0.06: [(a, b, o) for a, b in rounded(side + 2 * e, side + 2 * e, r + e, 4)]
    p.loft([pan(0.0, 0.010), pan(0.0, 0.040), pan(-0.010, 0.050)], "green", False, True, f)
    frame_ring(p, 0.0, side - 0.09, side - 0.09, [(0.0, -0.046), (0.0, -0.058), (0.008, -0.064), (0.034, -0.064), (0.046, -0.054), (0.046, -0.030)], 0.03, "steel")
    # Corner plates, cut to the wheel's round; the upper two carry the lamps.
    h = side / 2 - 0.052
    for sx in (-1, 1):
        for sz in (-1, 1):
            pts = [(h, h), (h - 0.40, h)]
            for k in range(7):
                a = math.radians(67.5 - 45.0 * k / 6)
                pts.append((1.075 * math.cos(a), 1.075 * math.sin(a)))
            pts.append((h, h - 0.40))
            pts = [(sx * a, sz * b) for a, b in pts]
            if sx * sz < 0:
                pts = pts[::-1]
            p.loft([[(a, b, 0.046) for a, b in pts], [(a, b, 0.057) for a, b in pts]], "green_edge", False, True, f)
            for a, b in ((h - 0.03, h - 0.03), (h - 0.33, h - 0.03), (h - 0.03, h - 0.33)):
                screw(p, sx * a, -0.057, sz * b, "f", 0.011)
    c = R_OUT - 0.1
    for sx in (-1, 1):
        q = T(sx * c, 0, c) @ f
        p.lathe([(0.092, 0.055), (0.092, 0.062), (0.078, 0.070), (0.070, 0.072), (0.070, 0.082), (0.0, 0.082)], "steel_dark", 18, q, True, False)
        for a in (0.0, 90.0):
            t = q @ R(45.0 + a, "Z")
            p.tube([(-0.078, 0, 0.066), (-0.074, 0, 0.115), (-0.030, 0, 0.142), (0.030, 0, 0.142), (0.074, 0, 0.115), (0.078, 0, 0.066)], 0.0040, "steel_lit", 6, 0.02, 2, False, False, t)
        p.ring((sx * c, -0.104, c), (0, 1, 0), 0.075, 0.0040, "steel_lit", 18, 5)
    # The bearing: four tapered arms bolted through the board, a housing, the axle.
    for k in range(4):
        q = f @ R(90.0 * k, "Z")
        p.loft([[(a, x, o) for a, o in ((-w, 0.045), (w, 0.045), (w * 0.8, o1), (-w * 0.8, o1))] for x, w, o1 in ((0.93, 0.034, 0.066), (0.55, 0.042, 0.082), (0.08, 0.060, 0.125))][::-1], "steel_dark", False, True, q)
        p.lathe([(0.016, 0.060), (0.016, 0.074), (0.0, 0.076)], "bare", 6, q @ T(0, 0.88, 0), False, False)
    p.lathe([(0.150, 0.048), (0.150, 0.090), (0.125, 0.115), (0.090, 0.140), (0.082, 0.168), (0.060, 0.172)], "steel_dark", 24, f, True, False)
    p.lathe([(0.048, 0.10), (0.048, WHEEL_OUT - 0.050)], "bare", 16, f)
    # The clacker's bracket over the wheel: two cheeks off the board, a cast block, a brass clamp screw at each side.
    prof = [(-0.048, 0.855), (-0.170, 0.992), (-0.318, 1.000), (-0.318, 1.048), (-0.048, 1.048)]
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 0.016, sx * 0.026))
        p.loft([[(x0, y, z) for y, z in prof], [(x1, y, z) for y, z in prof]], "steel_dark", False)
    p.box((0, -0.052, 0.955), (0.13, 0.012, 0.17), "steel_dark", 0.003)
    for sx in (-1, 1):
        for z in (0.895, 1.015):
            screw(p, sx * 0.048, -0.058, z, "f", 0.009)
    p.box((0, -WHEEL_OUT - 0.060, 1.030), (0.120, 0.060, 0.080), "steel_dark", 0.010, 2)
    for sx, d in ((-1, "l"), (1, "r")):
        p.lathe([(0.017, 0.0), (0.017, 0.010), (0.012, 0.016), (0.0, 0.017)], "brass", 12, T(sx * 0.060, -WHEEL_OUT - 0.060, 1.030) @ FACE[d], True, False)
    # The hinge: down the edge nearest the wall, on the side it turns about.
    for z in (-0.78, 0.0, 0.78):
        p.box((side / 2 - 0.004, -0.030, z), (0.012, 0.050, 0.16), "steel_dark", 0.002)
        for k in range(3):
            p.lathe([(0.017, -0.025), (0.017, 0.025)], "steel" if k % 2 else "steel_dark", 10, T(side / 2 + 0.014, -0.022, z + 0.053 * (k - 1)))
        p.lathe([(0.009, 0.075), (0.012, 0.082), (0.010, 0.092), (0.0, 0.095)], "brass", 8, T(side / 2 + 0.014, -0.022, z), True, False)
    return done(p)


def wheel():
    """The turning part, without its painted segments: a dished steel body, a rolled brass rim, the hub."""
    p = Piece("wheel_body")
    f = FACE["f"]
    p.lathe([(0.0, -0.040), (0.10, -0.040), (0.84, -0.040), (0.865, -0.064), (0.970, -0.064), (0.985, -0.054), (0.985, -0.008)], "steel_dark", 72, f, False, False)
    p.lathe([(0.985, -0.012), (0.985, 0.004), (0.980, 0.011), (0.969, 0.014), (0.957, 0.011), (0.951, 0.004), (0.951, -0.004)], "brass", 72, f, True, False)
    p.lathe([(0.952, -0.012), (0.952, -0.003)], "steel_dark", 48, f, False)
    for k in range(8):
        p.box((0, 0.47, -0.050), (0.050, 0.76, 0.022), "steel_dark", 0.004, 1, f @ R(45.0 * k, "Z"))
    p.lathe([(0.10, -0.064), (0.10, -0.040)], "steel_dark", 20, f)
    # Rivets round the rim's edge, one to a segment.
    for k in range(SEGS):
        p.lathe([(0.008, 0.0), (0.006, 0.004), (0.0, 0.005)], "brass_worn", 6, f @ R(360.0 * k / SEGS, "Z") @ T(0, 0.984, -0.032) @ R(-90, "X"), True, False)
    # The hub: a steel flange over the segments' roots, eight bolts, a turned brass boss worn bright in the middle.
    p.lathe([(0.212, -0.002), (0.212, 0.007), (0.204, 0.013), (0.140, 0.013), (0.132, 0.020)], "steel", 36, f, False, False)
    for k in range(8):
        p.lathe([(0.013, 0.012), (0.013, 0.021), (0.010, 0.024), (0.0, 0.024)], "bare", 6, f @ R(45.0 * k + 22.5, "Z") @ T(0, 0.172, 0), False, False)
    p.lathe([(0.134, 0.012), (0.134, 0.028), (0.126, 0.036), (0.108, 0.040), (0.098, 0.048), (0.090, 0.064), (0.074, 0.076), (0.056, 0.080)], "brass", 32, f, True, False)
    p.lathe([(0.058, 0.079), (0.054, 0.088), (0.036, 0.097), (0.0, 0.101)], "brass_worn", 24, f, True, False)
    return done(p)


def peg():
    """One division: a brass strip between two segments and the turned pin at its end that flicks the clacker."""
    p = Piece("wheel_peg")
    p.slab((-0.0036, -0.0032, R_IN + 0.008), (0.0036, 0.001, R_OUT + 0.004), "brass", 0.0012)
    p.lathe([(0.019, 0.0), (0.019, 0.006), (0.013, 0.011)], "brass", 10, T(0, 0, R_PEG) @ FACE["f"], True, False)
    p.lathe([(0.0095, 0.008), (0.0095, 0.058), (0.0130, 0.062), (0.0130, 0.067), (0.0085, 0.071), (0.0, 0.072)], "steel_lit", 10, T(0, 0, R_PEG) @ FACE["f"], True, False)
    return done(p)


def flap():
    """The clacker's leather: a thick strap in a brass clamp, thinned and split at the end the pegs have beaten."""
    p = Piece("wheel_flap")
    rows = [(0.010, 0.0175, 0.0045), (-0.060, 0.0175, 0.0045), (-0.100, 0.0170, 0.0040), (-0.120, 0.0140, 0.0030), (-0.125, 0.0100, 0.0022)]
    p.loft([[(-w, -t, z), (w, -t, z), (w, t, z), (-w, t, z)] for z, w, t in rows[::-1]], "leather", False)
    p.box((0, 0, -0.012), (0.046, 0.018, 0.022), "brass", 0.003)
    for sx in (-1, 1):
        screw(p, sx * 0.013, -0.009, -0.012, "f", 0.005, "brass_worn")
    return done(p)


def desk():
    """The number desk: a sloped steel tray (its painted board is the game's) on a folded body and two bolted feet."""
    p = Piece("wheel_desk")
    q = T(0, 0, DESK_Z) @ R(math.degrees(DESK_TILT), "X")
    w, d = DESK_W / 2, DESK_D / 2
    p.slab((-w - 0.018, -d - 0.018, -0.030), (w + 0.018, d + 0.018, -0.0025), "steel_dark", 0.004, 1, q)
    frame_ring(p, 0.0, DESK_W, DESK_D, [(0.0, 0.004), (0.0, -0.006), (0.005, -0.009), (0.019, -0.009), (0.026, -0.002), (0.026, 0.030), (0.016, 0.034)], 0.004, "steel_lit", 3, q @ R(-90, "X"))
    # A brass ledge along the near edge, so no coin slides off; screwed down.
    p.slab((-w - 0.010, -d - 0.021, 0.004), (w + 0.010, -d - 0.004, 0.015), "brass", 0.004, 1, q)
    for i in range(7):
        p.lathe([(0.0055, 0.0), (0.0040, 0.002), (0.0, 0.0024)], "brass_worn", 8, q @ T(-0.9 + 0.3 * i, -d - 0.0125, 0.0148), True, False)
    # The body: one folded sheet, its ends closed by plates let in a little.
    sec = [(-0.128, 0.822), (0.020, 0.700), (0.110, 0.700), (0.172, 0.800), (0.172, 1.098)]
    p.loft([[(x, y, z) for y, z in sec] for x in (-0.90, 0.90)], "green", False)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 0.899, sx * 0.906))
        mid = (sum(a for a, _ in sec) / 5, sum(b for _, b in sec) / 5)
        ins = [(mid[0] + (a - mid[0]) * 0.86, mid[1] + (b - mid[1]) * 0.86) for a, b in sec]
        p.loft([[(x, y, z) for y, z in ins] for x in (x0, x1)], "green_edge", False)
        for y, z in ((-0.070, 0.828), (0.050, 0.735), (0.140, 0.830), (0.140, 1.030)):
            screw(p, sx * 0.906, y, z, "r" if sx > 0 else "l", 0.007)
    # A cream band along the lower fold, screwed: the room's two paints.
    n = T(0, -0.054, 0.761) @ R(39.5 + 90, "X")
    p.box((0, 0, 0.002), (1.74, 0.120, 0.008), "cream", 0.003, 1, n)
    for i in range(6):
        for b in (-0.045, 0.045):
            p.lathe([(0.008, 0.005), (0.006, 0.009), (0.0, 0.010)], "bare", 8, n @ T(-0.80 + 0.32 * i, b, 0), True, False)
    # The feet: tapered columns under the body on bolted plates.
    for sx in (-1, 1):
        x = sx * 0.70
        col = lambda a, b, z: [(x + u, 0.065 + v, z) for u, v in rounded(a, b, 0.018, 3)]
        p.loft([col(0.130, 0.150, 0.012), col(0.105, 0.125, 0.060), col(0.085, 0.100, 0.640), col(0.120, 0.085, 0.705)], "green", False)
        p.box((x, 0.065, 0.007), (0.230, 0.270, 0.014), "steel_dark", 0.004)
        for a in (-0.090, 0.090):
            for b in (-0.108, 0.108):
                p.lathe([(0.013, 0.013), (0.013, 0.022), (0.009, 0.025), (0.0, 0.025)], "bare", 6, T(x + a, 0.065 + b, 0), False, False)
        p.lathe([(0.030, -0.006), (0.030, 0.006), (0.024, 0.012)], "steel", 12, T(x - sx * 0.052, 0.040, 0.170) @ FACE["l" if sx > 0 else "r"], True, False)
    p.tube([(-0.66, 0.040, 0.170), (-0.40, 0.040, 0.170)], 0.0175, "steel", 10)
    p.tube([(-0.405, 0.040, 0.170), (0.405, 0.040, 0.170)], 0.018, "bare", 10)
    p.tube([(0.40, 0.040, 0.170), (0.66, 0.040, 0.170)], 0.0175, "steel", 10)
    # The rail the crew lean on, along the near edge: three brackets, brass ends, bright where the hands go.
    ry, rz = -0.200, 0.796
    p.tube([(-0.93, ry, rz), (-0.62, ry, rz)], 0.0215, "steel", 12)
    p.tube([(-0.625, ry, rz), (0.625, ry, rz)], 0.022, "bare", 12)
    p.tube([(0.62, ry, rz), (0.93, ry, rz)], 0.0215, "steel", 12)
    for sx, k in ((-1, "l"), (1, "r")):
        p.lathe([(0.027, -0.022), (0.029, 0.0), (0.024, 0.010), (0.0, 0.016)], "brass", 14, T(sx * 0.93, ry, rz) @ FACE[k], True, False)
    for x in (-0.80, 0.0, 0.80):
        p.loft([[(a, y, z) for y, z in ((ry, rz - 0.017), (-0.080, 0.775), (-0.110, 0.812), (ry, rz + 0.014))] for a in (x - 0.011, x + 0.011)], "steel_dark", False)
        p.lathe([(0.0275, -0.017), (0.0275, 0.017)], "steel_dark", 12, T(x, ry, rz) @ FACE["r"], True)
    return done(p)


PIECES = {"payroll_lever": (lever, 256), "dealer_arm": (arm, 128), "dealer_carriage": (carriage, 256), "dealer_table": (table, 512),
          "payroll_case": (case, 1024), "dealer_cabinet": (cabinet, 1024),
          "wheel_flap": (flap, 128), "wheel_peg": (peg, 128), "wheel_body": (wheel, 512), "wheel_mount": (mount, 1024),
          "wheel_desk": (desk, 1024)}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    run(PIECES, OUT)
