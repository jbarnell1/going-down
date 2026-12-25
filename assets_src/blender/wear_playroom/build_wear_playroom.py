"""What has torn, burst, dropped or worked loose on the deeper Playrooms: pads, foam, balls, streamers, a speaker.

Looks only. Three kinds, each with its own zero (x, out, up; `out` is Godot +Z):
  from the ceiling   its top at up = 0, hanging down;
  on a wall          its back at out = 0; a pad's pieces are 1 m wide and stretched to the pad they stand on;
  on the floor       standing on up = 0 with its back to a wall at out = 0.
client/wear_playroom.gd bakes the triangles into the floor's own prop meshes: no draw, no texture.
Out: godot/assets/props/wear_playroom/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/wear_playroom/build_wear_playroom.py \
      -- [--only a,b] [--shots DIR]
"""
import math
import os
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kit  # noqa: E402
from kit import PAL_A, PAL_B, TAU, place  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "wear_playroom")
LIMITS = {"ceiling_down": 0.54, "wall_out": 0.125, "floor_up": 0.149, "floor_out": 0.215}
PAINTS = {
    "void": "#1d1a17", "void_beam": "#3a332b", "tile": "#c9c7bd", "tile_back": "#a8987a", "crumb": "#c4b99d", "tee": "#a9aba6", "tee_rust": "#7d5338",
    "foam": "#d2ab58", "foam_old": "#b98a3f", "foam_low": "#8f6a33", "ply": "#a58358", "ply_low": "#7b6040", "batten": "#c09a68", "cloth": "#c8c4b4", "cloth_low": "#a19c8c",
    "board": "#d8d5c9", "board_core": "#e6e1d2", "board_low": "#7a6d5a", "wool": "#d6bd7c", "wool_low": "#ab9155", "wool_side": "#c4aa6a", "stud": "#a37f55",
    "red": "#c06a5e", "yellow": "#d9bd66", "blue": "#7d9fca", "green": "#84b684", "string": "#8d8a80", "plate": "#dedbd0", "plate_low": "#b9b5a6", "white": "#cfcdc4",
    "grille": "#8b8c88", "cone": "#4a4642", "wire": "#55524e", "rubber_red": "#a84d49", "rubber_yellow": "#cfa646",
}
FADED = ["red", "yellow", "blue", "green"]


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


# --- from the ceiling (a tile is 0.6 m) ---------------------------------------------------------------------------------

T = 0.3


def opening(p, bent=True):
    """Where a tile was: dark, a joist crossing up in it, the grid's rails round it, the one at +out gone."""
    p.flat([(-T, -T, -0.003), (T, -T, -0.003), (T, T, -0.003), (-T, T, -0.003)], "void")
    p.flat([(-T, -0.08, -0.0045), (T, -0.03, -0.0045), (T, 0.05, -0.0045), (-T, 0.0, -0.0045)], "void_beam")
    w = 0.026
    p.bar([(-T, -T - w / 2, -0.008), (-T, T + w / 2, -0.008)], w, 0.016, "tee", (1, 0, 0))
    p.bar([(T, -T - w / 2, -0.008), (T, T + w / 2, -0.008)], w, 0.016, "tee", (1, 0, 0))
    p.bar([(-T, -T, -0.0085), (T, -T, -0.0085)], w, 0.017, "tee", (0, 1, 0))
    if not bent:
        p.bar([(-T, T, -0.0085), (T, T, -0.0085)], w, 0.017, "tee", (0, 1, 0))


def tile_swing(p):
    """A tile hanging by one side, two corners broken off it, its rail bent down beside it."""
    opening(p)
    out = [(-0.28, 0.0), (0.28, 0.0), (0.282, -0.20), (0.284, -0.37), (0.215, -0.40), (0.20, -0.46), (0.135, -0.475), (0.10, -0.545), (-0.165, -0.55), (-0.19, -0.50), (-0.28, -0.475)]
    a = math.radians(68)
    p.slab(out, 0.020, place(0, -T + 0.035, -0.012, math.pi - a, 0, 0.03), "tile", "tile_back", "crumb")
    path = [(T, T, -0.010), (0.15, T + 0.002, -0.026), (-0.02, T - 0.012, -0.080), (-0.15, T - 0.035, -0.175), (-0.215, T - 0.055, -0.275)]
    p.bar(path, 0.028, 0.012, "tee", (0, 1, 0))
    p.bar([(x, y, z + 0.016) for x, y, z in path[:4]], 0.010, 0.024, "tee_rust", (0, 1, 0))


def wool_sag(p):
    """A tile gone and the wool that lay on it bulging down through the grid, torn at its low end."""
    opening(p)
    cols, rows = 6, 6
    g = []
    for i in range(rows):
        s = i / (rows - 1)
        r = []
        for j in range(cols):
            u = j / (cols - 1) * 2 - 1
            wide = 0.27 * (1.0 - 0.18 * math.sin(math.pi * s))
            y = -0.27 + 0.47 * s
            z = -0.012 - 0.37 * smooth(s * 1.05) * (1 - 0.35 * abs(u) ** 2) - (0.10 * s if s > 0.8 else 0) * (0.5 + 0.5 * math.sin(j * 2.4))
            r.append((u * wide + p.r.uniform(-0.008, 0.008), y + p.r.uniform(-0.006, 0.006) + 0.05 * u * s, z + p.r.uniform(-0.007, 0.007)))
        g.append(r)
    p.sheet(g, 0.055, "wool", "wool_side", "wool", -1)
    path = [(-T, T, -0.010), (-0.16, T, -0.018), (-0.05, T - 0.004, -0.060), (0.05, T - 0.014, -0.140), (0.115, T - 0.03, -0.245)]
    p.bar(path, 0.028, 0.012, "tee", (0, 1, 0))
    p.bar([(x, y, z + 0.016) for x, y, z in path[:4]], 0.010, 0.026, "tee_rust", (0, 1, 0))
    p.slab([(-T + 0.013, -T + 0.013), (-0.09, -T + 0.013), (-0.13, -0.225), (-0.20, -0.19), (-T + 0.013, -0.12)], 0.018, place(0, 0, -0.026), "tile_back", "tile", "crumb")


def streamer(p):
    """Two paper streamers put up for a party: one sags right across, twisted; the other has come down at one end and curls."""
    def twist(k, off):
        return lambda i: (0.15 * math.sin(i * k + off), math.cos(i * k + off), math.sin(i * k + off))
    a, b = (-0.85, -0.03, -0.004), (0.85, 0.05, -0.004)
    n = 22
    path = []
    for i in range(n + 1):
        t = i / n
        k = 1 - (2 * t - 1) ** 2
        path.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t + 0.03 * math.sin(t * 9), -0.006 - 0.30 * k ** 0.85))
    p.ribbon(path, twist(0.62, 0.3), 0.075, PAL_A, PAL_A)
    # The other: along the ceiling a little, then straight down, its end rolled up on itself.
    path = [(-0.80, 0.09, -0.006), (-0.66, 0.095, -0.05), (-0.50, 0.10, -0.085), (-0.34, 0.10, -0.10), (-0.20, 0.10, -0.12), (-0.105, 0.10, -0.17), (-0.07, 0.10, -0.24), (-0.075, 0.105, -0.31), (-0.055, 0.11, -0.38), (-0.075, 0.115, -0.445)]
    for i in range(8):
        g = -0.4 + i * 0.75
        r = 0.045 - 0.0035 * i
        path.append((-0.035 - math.cos(g) * r, 0.118 + 0.002 * i, -0.468 - math.sin(g) * r))
    p.ribbon(path, lambda i: (0.12 * math.sin(i * 0.8), 1.0, 0.22 * math.sin(i * 0.8)), 0.075, PAL_B, PAL_B)
    for x, y in ((-0.85, -0.03), (0.85, 0.05), (-0.80, 0.09)):
        p.slab([(-0.045, -0.032), (0.045, -0.026), (0.040, 0.030), (-0.042, 0.034)], 0.006, place(x, y, -0.007, 0, 0, 0.4 * x), "cloth", "cloth", "cloth_low")


def balloons(p):
    """What is left of a bunch of balloons: two burst skins, one that has only shrunk, on their strings."""
    p.slab([(-0.06, -0.05), (0.05, -0.055), (0.06, 0.045), (-0.05, 0.05)], 0.006, place(0, 0, -0.007, 0, 0, 0.3), "cloth", "cloth", "cloth_low")
    ends = [(-0.13, 0.04, -0.20), (0.15, -0.05, -0.29), (0.02, 0.09, -0.235)]
    for e, bow in zip(ends, (-0.03, 0.04, 0.03)):
        p.tube([(0, 0, -0.006), (e[0] * 0.45 + bow, e[1] * 0.5, e[2] * 0.5), e], 0.0055, "string", 3, caps=False)

    def rag(at, paint, lobes, long, turn):
        x, y, z = at
        p.tube([(x, y, z + 0.012), (x, y, z - 0.012), (x, y, z - 0.030)], [0.010, 0.017, 0.012], paint, 5)
        for k in range(lobes):
            g = turn + TAU * k / lobes
            d = Vector((math.cos(g), math.sin(g), 0))
            s = Vector((-d.y, d.x, 0))
            L = long * (1.0, 0.62, 0.84, 0.5)[k % 4]
            rows = []
            for i, (o, w, h) in enumerate(((0.008, 0.016, 0.02), (0.044, 0.050, 0.14), (0.050, 0.054, 0.62), (0.044, 0.010, 1.0))):
                m = Vector((x, y, z - 0.012)) + d * o + Vector((0, 0, -h * L))
                rows.append([m - s * w * (1.1 if i != 2 else 0.8) + d * 0.012, m - d * 0.008, m + s * w * (0.9 if i != 2 else 1.3) + d * 0.014])
            p.sheet(rows, 0.006, paint, paint, paint)

    rag(ends[0], "rubber_red", 2, 0.20, 0.4)
    rag(ends[1], PAL_B, 3, 0.215, 1.5)
    # The shrunken one: a wrinkled drop, lighter where it is stretched.
    x, y, z = ends[2]
    prof = [(0.010, 0.0), (0.030, -0.018), (0.070, -0.050), (0.098, -0.105), (0.100, -0.150), (0.078, -0.200), (0.038, -0.232)]
    rings = []
    for i, (r, h) in enumerate(prof):
        rings.append([Vector((x + math.cos(TAU * k / 10) * r * (1 + (0.11 if k % 2 else -0.05) * (1 if i in (1, 2, 5) else 0.35)), y + math.sin(TAU * k / 10) * r * (1 + (0.11 if k % 2 else -0.05) * (1 if i in (1, 2, 5) else 0.35)), z + h)) for k in range(10)])
    p.loft(rings, "rubber_yellow", (False, True))


def speaker_hang(p):
    """The speaker dropped out of its hole, down on its two wires, face to the floor and askew."""
    n = 12
    p.flat([(math.cos(TAU * i / n) * 0.16, math.sin(TAU * i / n) * 0.16, -0.003) for i in range(n)], "void")
    rings = [[Vector((math.cos(TAU * i / n) * r * (1 + (0.10 if i in (3, 4, 9) else 0)), math.sin(TAU * i / n) * r, z)) for i in range(n)] for r, z in ((0.158, -0.002), (0.163, -0.012), (0.185, -0.010), (0.190, -0.001))]
    p.loft(rings, "crumb", (False, False))
    m = place(0.035, 0.02, -0.40, 0.42, -0.30, 0.2)
    q = lambda r, z, k=n: [m @ Vector((math.cos(TAU * i / k) * r, math.sin(TAU * i / k) * r, z)) for i in range(k)]
    p.loft([q(0.035, 0.085), q(0.055, 0.080), q(0.060, 0.045), q(0.135, 0.012), q(0.190, 0.010), q(0.195, -0.004), q(0.180, -0.012), q(0.150, -0.012), q(0.145, -0.002)],
           ["wire", "wire", "cone", "cone", "white", "white", "white", "grille"], (True, True), "wire")
    p.loft([q(0.143, -0.004), q(0.060, 0.012), q(0.045, -0.006)], ["cone", "grille"], (False, True), "grille")
    for x, s in ((-0.02, -1), (0.03, 1)):
        top = Vector((x, 0.01 * s, -0.002))
        end = m @ Vector((0.03 * s, 0.0, 0.085))
        p.tube([top, top + Vector((0.035 * s, 0.02, -0.09)), top.lerp(end, 0.6) + Vector((-0.045 * s, 0.03, 0)), end], 0.0065, "rubber_red" if s > 0 else "wire", 4, caps=False)


# --- on a wall ----------------------------------------------------------------------------------------------------------

def upright(x, out, up, turn=0.0):
    """A plane standing on the wall: outline (x, up), its thickness coming out."""
    return Matrix.Translation((x, out, up)) @ Matrix.Rotation(turn, 4, "Y") @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def pad_torn(p):
    """A wall pad (1 by 0.8 m, its middle at zero) ripped along the top: the cover hangs down over itself, cloth side out,
    the foam under it bitten out to the board."""
    w, h = 0.485, 0.40
    p.slab([(-w, -h), (w, -h), (w, h), (-w, h)], 0.012, upright(0, 0.0, 0), "ply", "ply", "ply_low")
    # The foam that is left in the top half, ragged along its bites.
    left = [(-w + 0.02, -0.10), (-0.05, -0.13), (-0.035, -0.02), (-0.105, 0.03), (-0.085, 0.10), (-0.165, 0.135), (-0.14, 0.215), (-0.20, 0.265), (-0.17, h - 0.02), (-w + 0.02, h - 0.02)]
    p.slab(left, 0.034, upright(0, 0.012, 0), "foam", "foam", "foam_old")
    right = [(0.10, -0.13), (w - 0.02, -0.10), (w - 0.02, h - 0.03), (0.33, h - 0.015), (0.295, 0.27), (0.215, 0.285), (0.20, 0.17), (0.125, 0.14), (0.145, 0.02)]
    p.slab(right, 0.030, upright(0, 0.012, 0), "foam", "foam", "foam_old")
    for x, z, s in ((0.03, 0.20, 0.034), (-0.02, 0.33, 0.026), (0.07, 0.06, 0.024)):
        p.slab([(math.cos(TAU * i / 5 + z * 9) * s * p.r.uniform(0.7, 1.2), math.sin(TAU * i / 5 + z * 9) * s * p.r.uniform(0.6, 1.1)) for i in range(5)], 0.018, upright(x, 0.012, z), "foam_old", "foam_old", "foam_low")
    # The cover that still holds: the bottom, up the two sides, a shred at the top corner.
    p.slab([(-w - 0.004, -h), (w + 0.004, -h), (w + 0.004, 0.10), (w - 0.035, 0.03), (w - 0.05, -0.07), (0.15, -0.115), (-0.12, -0.09), (-w + 0.05, -0.105), (-w + 0.03, 0.14), (-w - 0.004, 0.22)], 0.006, upright(0, 0.046, 0), PAL_A, PAL_A, "cloth")
    p.slab([(w - 0.115, h), (w - 0.085, h - 0.075), (w - 0.03, h - 0.055), (w + 0.004, h - 0.16), (w + 0.004, h)], 0.006, upright(0, 0.044, 0), PAL_A, PAL_A, "cloth")
    # The flap: folded over at the tear, hanging in front, its cloth back outwards, its free edge curled to the paint.
    cols = 8
    rows = []
    prof = [(0.050, -0.100), (0.068, -0.070), (0.090, -0.085), (0.098, -0.140), (0.094, -0.215), (0.100, -0.290), (0.112, -0.335), (0.106, -0.362), (0.092, -0.350)]
    for i, (o, z) in enumerate(prof):
        s = i / (len(prof) - 1)
        r = []
        for j in range(cols):
            u = j / (cols - 1)
            x = -0.40 + 0.80 * u + 0.05 * s * math.sin(2.0 + u * 2)
            fall = (0.72 + 0.28 * math.sin(0.6 + u * 2.6) + 0.07 * math.sin(u * 17)) if i > 2 else 1.0
            r.append((x, o + 0.007 * math.sin(u * 11 + i * 0.7) * min(1, i / 3), -0.10 + (z + 0.10) * fall))
        rows.append(r)
    p.sheet(rows, 0.007, PAL_A, lambda i, j: "cloth" if i < 7 else PAL_A, "cloth_low")


def pad_bare(p):
    """A wall pad gone but for its frame: battens on the board, one sprung, foam where the glue was, a strip of cover."""
    w, h = 0.485, 0.40
    p.slab([(-w, -h), (w, -h), (w, h), (-w, h)], 0.010, upright(0, 0.0, 0), "ply_low", "ply_low", "ply_low")
    d = 0.026
    for z in (-h + 0.025, h - 0.025):
        p.bar([(-w, 0.010 + d / 2, z), (w, 0.010 + d / 2, z)], 0.050, d, "batten", (0, 0, 1))
    for x in (-w + 0.025, -0.15, w - 0.025):
        p.bar([(x, 0.010 + d / 2, -h + 0.05), (x + 0.004, 0.010 + d / 2, h - 0.05)], 0.050, d, "batten", (1, 0, 0))
    # The sprung one: held at its foot, snapped above, leaning out.
    p.bar([(0.17, 0.010 + d / 2, -h + 0.05), (0.172, 0.024, -0.12), (0.182, 0.028, 0.02)], 0.050, d, "batten", (1, 0, 0))
    p.bar([(0.15, 0.052, 0.085), (0.215, 0.048, 0.22), (0.262, 0.036, h - 0.055)], 0.050, d, "batten", (1, 0, -0.35))
    p.add([(0.157, 0.030, 0.02), (0.183, 0.050, 0.060), (0.207, 0.030, 0.02), (0.182, 0.016, 0.018)], [[0, 1, 2], [0, 3, 1], [3, 2, 1], [0, 2, 3]], "foam")
    for pts, deep in (([(-0.44, -0.35), (-0.18, -0.35), (-0.18, -0.29), (-0.235, -0.255), (-0.26, -0.17), (-0.33, -0.20), (-0.375, -0.09), (-0.44, -0.05)], 0.024),
                      ([(-0.12, 0.35), (0.10, 0.35), (0.06, 0.30), (-0.01, 0.315), (-0.05, 0.235), (-0.125, 0.20)], 0.021),
                      ([(-0.33, 0.35), (-0.18, 0.35), (-0.18, 0.12), (-0.215, 0.19), (-0.25, 0.23), (-0.265, 0.30)], 0.022),
                      ([(0.43, -0.35), (0.43, 0.04), (0.395, -0.03), (0.37, -0.15), (0.32, -0.19), (0.30, -0.27), (0.22, -0.30), (0.21, -0.35)], 0.024),
                      ([(-0.09, -0.35), (0.09, -0.35), (0.05, -0.30), (-0.03, -0.315)], 0.018)):
        p.slab(pts, deep, upright(0, 0.010, 0), "foam", "foam", "foam_low")
    # The strip of cover, stapled at the top corner, turning as it hangs.
    rows = []
    for i in range(8):
        s = i / 7
        x, o, z = -w + 0.05 + 0.10 * s ** 1.5, 0.044 + 0.030 * math.sin(s * 2.8), h - 0.012 - 0.62 * s
        g = 0.2 + 1.3 * s
        hw = 0.058 * (1 - 0.45 * s) + 0.010 * math.sin(i * 2.1)
        rows.append([(x - math.cos(g) * hw, max(0.041, o - math.sin(g) * hw * 0.35), z + 0.03 * math.sin(i)), (x, o + 0.004, z), (x + math.cos(g) * hw, o + math.sin(g) * hw * 0.35, z - 0.02)])
    p.sheet(rows, 0.007, PAL_A, "cloth", "cloth")


def pad_low(p):
    """A pad of the low band (1 m wide, 1.08 tall, standing on the floor) split under its top: the cover has slid down and
    bellies out over the foam that slipped with it; above, the bare board."""
    w, top = 0.49, 1.075
    p.slab([(-w, 0.0), (w, 0.0), (w, top), (-w, top)], 0.008, upright(0, 0.0, 0), "ply", "ply", "ply_low")
    p.bar([(-w, 0.019, top - 0.022), (w, 0.019, top - 0.022)], 0.044, 0.022, "batten", (0, 0, 1))
    # Foam stuck to the board above the slide.
    p.slab(p.ragged([(-w + 0.01, 0.55), (-0.18, 0.55), (-0.24, 0.80), (-0.30, 0.96), (-w + 0.01, 1.0)], 0.16, 0.022), 0.026, upright(0, 0.008, 0), "foam", "foam", "foam_old")
    p.slab(p.ragged([(0.22, 0.55), (w - 0.01, 0.55), (w - 0.01, 0.86), (0.36, 0.90)], 0.12, 0.022), 0.024, upright(0, 0.008, 0), "foam", "foam", "foam_old")
    for x, z, s in ((-0.06, 0.84, 0.040), (0.10, 0.93, 0.030), (0.03, 0.72, 0.034)):
        p.slab([(math.cos(TAU * i / 6 + x * 9) * s * p.r.uniform(0.7, 1.2), math.sin(TAU * i / 6 + x * 9) * s * p.r.uniform(0.6, 1.1)) for i in range(6)], 0.014, upright(x, 0.008, z), "foam_old", "foam_old", "foam_low")
    # The cover: its torn edge rolled over at the top, a belly low down, tucked in at the skirting.
    cols = 7
    prof = [(0.034, 0.53), (0.058, 0.62), (0.086, 0.61), (0.070, 0.52), (0.066, 0.43), (0.088, 0.29), (0.106, 0.17), (0.090, 0.06), (0.030, 0.002)]
    rows = []
    for i, (o, z) in enumerate(prof):
        r = []
        for j in range(cols):
            u = j / (cols - 1) * 2 - 1
            edge = 1 - abs(u) ** 6
            sag = (0.10 * (1 - u * u) - 0.05 * math.sin(u * 4.1 + 0.8)) * smooth((z - 0.12) / 0.45)
            fold = 0.008 * math.sin(u * 13 + z * 7) * smooth(z / 0.3)
            r.append((u * (w + 0.002), 0.012 + (o - 0.012) * (0.45 + 0.55 * edge) + fold * edge, z - sag))
        rows.append(r)
    p.sheet(rows, 0.008, lambda i, j: "cloth" if i < 2 else PAL_A, "cloth_low", "cloth", -1)
    # Foam looking out over the roll.
    for x, z, s in ((-0.17, 0.53, 0.060), (0.03, 0.47, 0.052), (0.24, 0.56, 0.045)):
        p.lump((x, 0.040, z), s, "foam", 6, 0.62, "foam_low")
    for v in p.v:
        v.y = min(v.y, 0.121)


def flags_down(p):
    """The end of a string of flags still on its nail, the rest hanging down the wall."""
    pts = [Vector(q) for q in ((-0.50, 0.012, 0.0), (-0.44, 0.022, -0.14), (-0.33, 0.026, -0.30), (-0.19, 0.026, -0.40), (-0.02, 0.028, -0.47), (0.13, 0.028, -0.56), (0.24, 0.026, -0.70), (0.30, 0.024, -0.88), (0.315, 0.022, -1.06))]
    p.tube(pts, 0.007, "string", 4)
    p.tube([(-0.50, 0.0, 0.005), (-0.50, 0.034, 0.012)], 0.010, "wire", 6)
    p.tube([(-0.50, 0.018, 0.004), (-0.535, 0.022, -0.06), (-0.522, 0.024, -0.15)], 0.0055, "string", 3)
    spots = [0.8, 1.9, 2.95, 3.7, 4.75, 5.85, 7.1]
    for k, s in enumerate(spots):
        if k == 3:
            continue   # one is lost
        i = int(s)
        a = pts[i].lerp(pts[i + 1], s - i)
        t = (pts[i + 1] - pts[i]).normalized()
        a0, a1 = a - t * 0.092, a + t * 0.092
        lean = 0.35 * math.sin(k * 1.9)
        tip = a + Vector((lean * 0.09, 0.012 + 0.010 * (k % 2), -0.235 * (0.9 if k != 5 else 0.55)))
        mid = (a0 + a1 + tip) / 3 + Vector((0, 0.016, 0))
        c = FADED[(k * 3) % 4]
        q = [a0, a1, tip, mid]
        back = [v - Vector((0, 0.008, 0)) for v in q]
        p.add(q + back, [[0, 1, 3], [1, 2, 3], [2, 0, 3], [5, 4, 7], [6, 5, 7], [4, 6, 7], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 4, 0]], c)


def board_hole(p):
    """The wallboard broken in: a jagged rim, a stud and the dark behind it, the wool slumping out over the lower edge."""
    n = 22
    rad = [1.0 + 0.17 * math.sin(3 * TAU * i / n + 0.4) + 0.10 * math.sin(5 * TAU * i / n + 2) + p.r.uniform(-0.12, 0.12) for i in range(n)]
    at = lambda i, k, o: Vector((math.cos(TAU * i / n) * 0.40 * rad[i % n] * k, o, math.sin(TAU * i / n) * 0.29 * rad[i % n] * k))
    lip = [0.016 + 0.014 * max(0.0, math.sin(2 * TAU * i / n + 0.9)) + p.r.uniform(0, 0.006) for i in range(n)]
    p.loft([[at(i, 1.05 + p.r.uniform(0, 0.03) + 3.5 * max(0.0, lip[i] - 0.018), 0.0) for i in range(n)], [at(i, 1.02, lip[i]) for i in range(n)], [at(i, 0.93, lip[i] * 0.8) for i in range(n)], [at(i, 0.90, 0.003) for i in range(n)]],
           ["board", "board_core", "crumb"], (False, False))
    p.flat([at(i, 0.94, 0.0035) for i in range(n)], "void_beam", (0, 1, 0))
    for x, ww in ((0.10, 0.075),):
        zs = [z for z in (0.25, -0.24)]
        p.bar([(x, 0.010, zs[0]), (x, 0.010, zs[1])], ww, 0.013, "stud", (1, 0, 0))
    # A piece of the board still hanging by its paper at the top.
    p.slab([(-0.15, 0.0), (0.00, 0.005), (0.03, -0.09), (-0.02, -0.155), (-0.085, -0.13), (-0.135, -0.165)], 0.014, Matrix.Translation((-0.06, 0.030, 0.235)) @ Matrix.Rotation(0.20, 4, "Y") @ Matrix.Rotation(-0.30, 4, "X") @ upright(0, 0, 0), "board", "board", "board_core")
    rows = []
    prof = [(0.012, 0.05), (0.030, -0.04), (0.052, -0.12), (0.080, -0.20), (0.088, -0.265), (0.070, -0.325), (0.040, -0.345)]
    for i, (o, z) in enumerate(prof):
        r = []
        for j in range(6):
            u = j / 5 * 2 - 1
            r.append((-0.09 + u * 0.19 * (0.80 + 0.24 * math.sin(0.6 + i * 0.42)) + p.r.uniform(-0.006, 0.006), max(0.008, o * (1 - 0.45 * u * u) + p.r.uniform(-0.003, 0.003)), z + 0.045 * u * u * (i / 6) + p.r.uniform(-0.005, 0.005)))
        rows.append(r)
    p.sheet(rows, 0.034, "wool", "wool_low", "wool_low", -1)


def star_loose(p):
    """A thick foam star that was a decoration, hanging by one point from its nail, another point snapped off."""
    R, r = 0.25, 0.115
    out = []
    for i in range(10):
        g = TAU * i / 10 + math.pi / 2 + 0.34
        k = R if i % 2 == 0 else r
        if i == 6:
            for dg, kk in ((-0.20, 0.150), (-0.02, 0.135), (0.17, 0.160)):
                out.append((math.cos(g + dg) * kk, math.sin(g + dg) * kk))
            continue
        out.append((math.cos(g) * k, math.sin(g) * k))
    m = Matrix.Translation((0, 0.012, 0)) @ Matrix.Rotation(0.10, 4, "X") @ upright(0, 0, 0)
    n = len(out)
    face = [m @ Vector((x * 0.93, z * 0.93, 0.040)) for x, z in out]
    rim = [m @ Vector((x, z, 0.028)) for x, z in out]
    back = [m @ Vector((x, z, 0.0)) for x, z in out]
    mid = m @ Vector((0, 0, 0.052))
    faces = [[i, (i + 1) % n, 3 * n] for i in range(n)] + [[n + i, n + (i + 1) % n, (i + 1) % n, i] for i in range(n)] + [[2 * n + i, 2 * n + (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
    paint = [PAL_B] * n + [PAL_B if i not in (6, 7) else "foam" for i in range(n)] + [PAL_B if i not in (6, 7) else "foam" for i in range(n)]
    p.add(face + rim + back + [mid], faces, paint)
    tip = m @ Vector((out[0][0] * 0.88, out[0][1] * 0.88, 0.03))
    p.tube([(tip.x, 0.0, tip.z), (tip.x, 0.075, tip.z + 0.006)], 0.010, "wire", 6)


# --- on the floor, against a wall ---------------------------------------------------------------------------------------

def ball(p, at, r, paint, tilt=0.0, dent=0.0):
    x, y, z = at
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Rotation(tilt * 2.3, 4, "Y")
    rings = []
    for k in range(1, 5):
        b = math.pi * k / 5
        rr, h = math.sin(b) * r, math.cos(b) * r
        if dent and k <= 2:
            h = min(h, r * (1 - dent) - (0.012 if k == 1 else 0.0))
        rings.append([m @ Vector((math.cos(TAU * i / 8) * rr, math.sin(TAU * i / 8) * rr, h)) for i in range(8)])
    p.loft(rings, paint)


def balls(p):
    """Balls that rolled out of a pit long ago: dull, one trodden flat, one split in two halves."""
    r = 0.071
    for x, y, c, t in ((-0.34, 0.105, PAL_A, 0.4), (-0.17, 0.085, "white", 1.0), (0.235, 0.120, PAL_B, 0.7)):
        ball(p, (x, y, r), r, c, t)
    ball(p, (0.06, 0.128, r * 0.62), r, "yellow", 0.0, 0.72)
    for x, y, tilt, turn in ((0.40, 0.085, 0.35, 0.0), (0.50, 0.140, 2.75, 1.0)):
        m = Matrix.Translation((x, y, 0.062 if tilt < 1 else 0.066)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
        out_, in_ = [], []
        for k in range(1, 4):
            b = math.pi / 2 * k / 3
            for lst, rr in ((out_, r), (in_, r - 0.009)):
                lst.append([m @ Vector((math.cos(TAU * i / 8) * math.sin(b) * rr, math.sin(TAU * i / 8) * math.sin(b) * rr, -math.cos(b) * rr + (0.006 if k == 3 and i % 2 else 0.0))) for i in range(8)])
        p.loft(out_ + in_[::-1], ["green"] * 3 + ["green"] * 2, (True, True), "green")


def foam_heap(p):
    """Foam dug out of the pads, in lumps, with a rag of the cover under it."""
    rows = [[(-0.34 + 0.62 * i / 6, 0.02 + 0.17 * j / 3, 0.006 + 0.016 * abs(math.sin(i * 1.4 + j)) + (0.045 * (i / 6) ** 3 if j == 3 else 0.0)) for j in range(4)] for i in range(7)]
    p.sheet(rows, 0.006, PAL_A, "cloth", "cloth")
    for x, y, s, c in ((-0.22, 0.10, 0.062, "foam"), (-0.06, 0.075, 0.070, "foam"), (0.10, 0.115, 0.056, "foam_old"), (0.25, 0.075, 0.048, "foam"), (0.40, 0.115, 0.036, "foam_old"), (-0.41, 0.12, 0.034, "foam")):
        k = len(p.v)
        p.lump((x, y, 0.0), s, c, 6, 0.58, "foam_low")
        p.rest(k, 0.212)
    k = len(p.v)
    p.lump((0.02, 0.095, 0.0), 0.046, "foam", 6, 0.55, "foam_low")
    for v in p.v[k:]:
        v.z += 0.060
    for x, y in ((-0.50, 0.08), (0.17, 0.185), (0.49, 0.07), (-0.14, 0.19)):
        p.lump((x, y, 0.0), 0.014, "foam_old", 4, 0.6)


def mat_curl(p):
    """A strip torn off a floor mat: the cover on its foam, one end rolled back over itself."""
    path = [(-0.46, 0.012), (-0.30, 0.013), (-0.12, 0.020), (0.05, 0.016), (0.18, 0.020), (0.29, 0.040), (0.355, 0.076), (0.345, 0.115), (0.295, 0.128), (0.255, 0.108)]
    for lo, hi, thick, c, under in ((0.0, 0.0, 0.007, PAL_A, PAL_A), (-0.012, 0.0, 0.017, "foam", "foam_low")):
        rows = []
        for i, (x, z) in enumerate(path):
            a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
            t = Vector((b[0] - a[0], b[1] - a[1])).normalized()
            nx, nz = -t.y, t.x
            r = []
            for j in range(4):
                y = 0.018 + 0.185 * j / 3 + (0.014 * math.sin(i * 1.7 + j) if j in (0, 3) else 0.0) - (0.02 * (i == 0) * (j % 2))
                r.append((x + nx * lo + (0.05 * math.sin(j * 2.2) if i == 0 else 0), y, z + nz * lo))
            rows.append(r)
        p.sheet(rows, thick, c, under, "foam_old" if c == "foam" else PAL_A)
    for x, y, s in ((-0.52, 0.12, 0.020), (0.44, 0.09, 0.026), (0.50, 0.15, 0.015)):
        p.lump((x, y, 0.0), s, "foam", 5, 0.6, "foam_low")


def slide_shard(p):
    """The lip of a slide, broken off: a piece of the chute with its rolled edge, cracked across, and two splinters."""
    def chute(x0, x1, R, a0, a1, m, jag, paint):
        rows = []
        for i in range(5):
            s = i / 4
            row = []
            for j in range(7):
                u = j / 6
                g = a0 + (a1 - a0) * u
                cut = jag * (math.sin(j * 2.7 + 1.0) if i == 4 else (0.6 * math.sin(j * 1.9) if i == 0 else 0))
                row.append(m @ Vector((x0 + (x1 - x0) * s + cut, math.cos(g) * R, math.sin(g) * R)))
            rows.append(row)
        p.sheet(rows, 0.011, paint, paint, "plate")

    k = len(p.v)
    chute(-0.36, 0.10, 0.125, math.pi * 1.02, math.pi * 1.86, place(0, 0.0, 0.0, -0.20), 0.045, PAL_A)
    p.rest(k, 0.212)
    k = len(p.v)
    chute(0.20, 0.42, 0.108, math.pi * 0.16, math.pi * 0.66, place(0, 0.0, 0.0, 0.1, 0.06, 0.10), 0.035, PAL_A)
    p.rest(k, 0.205)
    for x, y, g in ((0.12, 0.17, 0.4), (0.50, 0.10, 1.7), (-0.43, 0.08, 2.4)):
        p.slab([(-0.045, -0.014), (0.030, -0.022), (0.055, 0.004), (-0.010, 0.022)], 0.010, place(x, y, 0.001, 0.10, 0.05, g), PAL_A, PAL_A, "plate")
    p.tube([(0.155, 0.075, 0.012), (0.205, 0.095, 0.012)], 0.011, "tee_rust", 6)


def party_litter(p):
    """Left from a party: a plate, two cups, a paper hat on its side, a streamer that came down."""
    n = 10
    m = place(-0.30, 0.108, 0.020, 0.10, -0.06)
    q = lambda r, z: [m @ Vector((math.cos(TAU * i / n) * r, math.sin(TAU * i / n) * r, z)) for i in range(n)]
    p.loft([q(0.060, -0.004), q(0.100, 0.010), q(0.100, 0.017), q(0.064, 0.004)], ["plate_low", "plate", "plate"], (True, True), "plate")

    def cup(m, r0, r1, h, paint, crush=0.0):
        k = 8
        g = lambda r, z: [m @ Vector((math.cos(TAU * i / k) * r * (1 - crush * (0.6 if i in (1, 2, 5, 6) else -0.15) * (z / h)), math.sin(TAU * i / k) * r * (1 + crush * 0.2), z)) for i in range(k)]
        p.loft([g(r0, 0.0), g(r1, h), g(r1 * 0.88, h - 0.001), g(r0 * 0.86, 0.012)], [paint, "plate", "plate_low"], (True, True), "plate_low")

    k = len(p.v)
    cup(place(-0.075, 0.105, 0.040, math.radians(94), 0, 0.9), 0.030, 0.042, 0.105, PAL_A)
    p.rest(k, 0.210)
    k = len(p.v)
    cup(place(0.10, 0.075, 0.0, 0.0, 0.0, 0.3), 0.030, 0.043, 0.085, PAL_B, 0.55)
    p.rest(k, 0.210)
    # The hat: a paper cone lying down, its point dented.
    m = place(0.235, 0.115, 0.062, 0.0, math.radians(82), -0.12)
    k = len(p.v)
    ring = lambda r, z, b=0.0: [m @ Vector((math.cos(TAU * i / 9) * r + b, math.sin(TAU * i / 9) * r, z)) for i in range(9)]
    p.loft([ring(0.066, 0.0), ring(0.045, 0.075), ring(0.026, 0.135, 0.010), ring(0.006, 0.185, 0.030)], ["yellow", "red", "yellow"], (False, True))
    p.loft([ring(0.0655, 0.001), ring(0.020, 0.10)], "plate_low", (False, True), "cone")
    p.rest(k, 0.210)
    path = []
    for i in range(20):
        s = i / 19
        path.append((-0.47 + 0.98 * s + 0.03 * math.cos(i * 1.25), 0.165 + 0.028 * math.sin(i * 1.25), 0.020 + 0.018 * math.sin(i * 1.25 + 1.2)))
    p.ribbon(path, lambda i: (0.2, 0.5 * math.sin(i * 0.5), 1.0), 0.034, "blue", "blue")


PIECES = {
    "tile_swing": (tile_swing, "ceiling"), "wool_sag": (wool_sag, "ceiling"), "streamer": (streamer, "ceiling"), "balloons": (balloons, "ceiling"), "speaker_hang": (speaker_hang, "ceiling"),
    "pad_torn": (pad_torn, "wall"), "pad_bare": (pad_bare, "wall"), "pad_low": (pad_low, "wall"), "flags_down": (flags_down, "wall"), "board_hole": (board_hole, "wall"), "star_loose": (star_loose, "wall"),
    "balls": (balls, "floor"), "foam_heap": (foam_heap, "floor"), "mat_curl": (mat_curl, "floor"), "slide_shard": (slide_shard, "floor"), "party_litter": (party_litter, "floor"),
}

if __name__ == "__main__":
    kit.run(PIECES, PAINTS, OUT, LIMITS, sys.argv)
