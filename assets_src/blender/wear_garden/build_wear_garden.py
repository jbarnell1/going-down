"""What has died, dropped or worked loose in the deeper Arboretums: the hedges' bare wood, boughs, roots, pieces of the
painted sky and the pipes under it, a gardener's leavings, and what grows on the trunks.

Looks only. Four kinds, each with its own zero (x, out, up; `out` is Godot +Z):
  before a hedge     its back at out = 0, the hedge's own line;
  on the ground      standing on up = 0 with its back to a hedge at out = 0;
  on a trunk         round the trunk's middle, front at +out; a trunk is TRUNK thick there;
  from the sky       its top at up = 0, hanging down.
client/wear_garden.gd bakes the triangles into a few meshes of its own: no texture.
Out: godot/assets/props/wear_garden/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/wear_garden/build_wear_garden.py \
      -- [--only a,b] [--shots DIR]
"""
import math
import os
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "wear_playroom"))
import kit  # noqa: E402
from kit import TAU, place  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "wear_garden")
LIMITS = {"ceiling_down": 1.05, "wall_out": 0.140, "floor_up": 0.149, "floor_out": 0.215, "trunk_out": 0.25}
## A trunk's radius at breast height as the models take it (the game's are 0.105 to 0.129).
TRUNK = 0.108
PAINTS = {
    "bark": "#8d7a62", "bark_low": "#66543f", "wood": "#a5885e", "wood_low": "#8a6e4a", "rot": "#3b2c20", "twig": "#a3927a", "twig_low": "#7c6b55", "leaf": "#7a5230", "leaf_low": "#5e3d24",
    "root": "#8a7459", "root_top": "#ab9672", "moss": "#5a6a34", "sky": "#4c61a0", "sky_low": "#3d5088", "board": "#a39678", "board_low": "#7d7158", "edge": "#c0b494", "batten": "#8c7650",
    "clay": "#bd6d47", "clay_low": "#7d4630", "soil": "#3a2d22", "zinc": "#8b9292", "zinc_low": "#6a7070", "rust": "#96592f", "pipe": "#a09a92", "pipe_low": "#78726a", "plank": "#ab9c80", "plank_low": "#7f725b",
    "fungus": "#a98c63", "fungus_rim": "#c0aa80", "fungus_low": "#765c3c", "void": "#14110e",
}


def leaf(p, at, size, way, paint):
    """One dead leaf: a folded diamond (the garden draws both sides of every face)."""
    m = place(*at, *way)
    a, b, c, d = [m @ Vector(q) for q in ((-size, 0, 0), (0, size * 0.42, size * 0.16), (size, 0, 0), (0, -size * 0.42, size * 0.16))]
    first = len(p.f)
    p.add([a, b, c, d], [[0, 1, 2], [0, 2, 3]], paint)
    p.open |= set(range(first, len(p.f)))


# --- before a hedge ------------------------------------------------------------------------------------------------------

def twigs_bare(p):
    """The bare wood inside a dead hedge: low stems fanning out and forking, a few leaves that have not dropped."""
    r = p.r
    for x, lean, up in ((-0.58, 0.17, 0.86), (-0.12, -0.20, 1.10), (0.02, 0.15, 1.02), (0.50, -0.14, 1.18), (0.60, 0.13, 0.80)):
        y = r.uniform(0.045, 0.075)
        pts = [(x, y, 0.0), (x + lean * 0.4, y + 0.015, up * 0.34), (x + lean * 1.3, y + r.uniform(-0.01, 0.02), up * 0.70), (x + lean * 2.0, y + r.uniform(-0.01, 0.03), up)]
        p.tube(pts, [0.019, 0.015, 0.010, 0.003], ["twig_low", "twig", "twig"], 3, False)
        for k, s in ((0.30, -1), (0.62, 1)):
            i = min(2, int(k * 3))
            a = Vector(pts[i]).lerp(Vector(pts[i + 1]), k * 3 - i)
            d = Vector((s * r.uniform(0.28, 0.42), r.uniform(-0.02, 0.035), r.uniform(0.06, 0.24)))
            p.tube([a, a + d * 0.55 + Vector((0, 0, 0.05)), a + d], [0.009, 0.006, 0.002], "twig", 3, False)
            if r.random() < 0.6:
                leaf(p, a + d * 0.9, 0.045, (r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(0, 6)), r.choice(["leaf", "leaf_low"]))


def sky_board(p):
    """A piece of the painted sky that came down and stands against the hedge: blue on its face, paint gone at the break."""
    m = place(0.0, 0.125, 0.045, math.radians(94), 0, 0) @ place(0, 0, 0, 0, 0, math.radians(7))   # its face is its under side
    face = p.ragged([(-0.62, 0.0), (0.56, -0.02), (0.60, 0.26), (0.22, 0.44), (-0.16, 0.74), (-0.58, 0.88)], 0.20, 0.030)
    p.slab(face, 0.016, m, "board_low", "sky", "edge")
    # Where the paint has let go: bare board with a pale edge, a hair proud of the face.
    # One long tongue of it from the broken side down, so that no two spots ever sit like eyes.
    for poly in ([(-0.10, 0.62), (0.20, 0.38), (0.50, 0.25), (0.40, 0.16), (0.10, 0.23), (-0.16, 0.42), (-0.30, 0.44), (-0.26, 0.60)],):
        q = p.ragged(poly, 0.14, 0.02)
        p.flat([m @ Vector((u, v, -0.0015)) for u, v in q], "board", (0, 1, 0))
    # The batten it hung by, still on its back.
    p.bar([m @ Vector((-0.72, 0.30, 0.030)), m @ Vector((0.10, 0.22, 0.030)), m @ Vector((0.74, 0.155, 0.028))], 0.055, 0.022, "batten", m.to_3x3() @ Vector((0, 1, 0)))


def sprinkler_down(p):
    """A length of the pipe from under the roof, fallen end down against the hedge, its small heads still on it."""
    a, b = Vector((-0.72, 0.075, 0.03)), Vector((0.66, 0.060, 1.02))
    bend = a.lerp(b, 0.62) + Vector((0.05, 0.0, -0.07))
    p.tube([a, a.lerp(bend, 0.5), bend, b], 0.030, ["pipe_low", "pipe", "pipe"], 6, True, "void")
    way = (b - a).normalized()
    for k in (0.24, 0.58, 0.88):
        c = a.lerp(bend, k / 0.62) if k < 0.62 else bend.lerp(b, (k - 0.62) / 0.38)
        p.tube([c - way * 0.045, c + way * 0.045], 0.041, "pipe_low", 6)
        d = Vector((way.z * 0.75, 0.10, -way.x * 0.75)).normalized()
        p.tube([c, c + d * 0.085, c + d * 0.095], [0.013, 0.013, 0.034], "rust", 5)
    p.tube([b - way * 0.02, b + Vector((-0.02, 0.0, 0.14)), b + Vector((-0.10, 0.012, 0.26))], 0.008, "rust", 4)   # the rod it hung on


def trellis_broken(p):
    """A lattice for a climber, down at one end, slats gone, the climber dead on it."""
    g = -0.24
    m = place(0.0, 0.040, 0.46, 0, 0, 0)

    def q(u, v, d=0.0):
        return m @ Vector((u * math.cos(g) - v * math.sin(g), d, u * math.sin(g) + v * math.cos(g)))
    for v in (-0.30, 0.02, 0.33):
        p.bar([q(-0.62, v), q(0.62 if v < 0.3 else 0.20, v)], 0.034, 0.014, "plank" if v > 0 else "plank_low", (0, 1, 0))
    for u, lo, hi in ((-0.56, -0.34, 0.40), (-0.22, -0.34, 0.38), (0.12, -0.10, 0.40), (0.50, -0.34, 0.08)):
        p.bar([q(u, lo, 0.016), q(u, hi, 0.016)], 0.034, 0.014, "plank", (0, 1, 0))
    p.bar([q(0.13, -0.10, 0.028), q(0.27, -0.26, 0.050), q(0.36, -0.44, 0.052)], 0.034, 0.012, "plank_low", (0, 1, 0))   # one hangs by its nail
    path = [(-0.40, 0.050, 0.0), (-0.36, 0.080, 0.22), (-0.16, 0.055, 0.42), (-0.20, 0.080, 0.62), (0.06, 0.060, 0.78), (0.17, 0.075, 0.90)]
    p.tube(path, [0.016, 0.014, 0.012, 0.010, 0.007, 0.003], "twig", 4, False)
    p.tube([path[2], (0.06, 0.085, 0.47), (0.25, 0.060, 0.42)], [0.010, 0.007, 0.003], "twig", 3, False)
    for a, s in (((-0.33, 0.09, 0.30), 0.05), ((-0.10, 0.09, 0.52), 0.055), ((0.16, 0.09, 0.45), 0.045), ((0.05, 0.085, 0.75), 0.05)):
        leaf(p, a, s, (p.r.uniform(0.6, 1.6), p.r.uniform(-0.5, 0.5), p.r.uniform(0, 3)), "leaf")


# --- on the ground against a hedge ---------------------------------------------------------------------------------------

def branch_down(p):
    """A bough torn off a tree: the thick end split and pale, forks, the small wood broken short."""
    p.tube([(-0.74, 0.075, 0.062), (-0.36, 0.105, 0.056), (0.06, 0.080, 0.050), (0.44, 0.115, 0.044), (0.80, 0.100, 0.030)], [0.055, 0.048, 0.038, 0.026, 0.010], ["bark", "bark", "bark", "bark"], 6, True, "wood")
    for a, b, h in ((-0.77, 0.055, 0.075), (-0.80, 0.088, 0.055), (-0.76, 0.098, 0.082)):   # the splintered end
        p.tube([(-0.71, b, h), (a - 0.075, b + 0.008, h + 0.010)], [0.020, 0.002], "wood", 3, False)
    for pts, r in (([(-0.30, 0.105, 0.070), (-0.10, 0.165, 0.110), (0.10, 0.190, 0.100)], [0.024, 0.016, 0.007]), ([(0.16, 0.090, 0.065), (0.34, 0.035, 0.120), (0.56, 0.030, 0.136)], [0.020, 0.012, 0.004]),
                   ([(0.46, 0.115, 0.045), (0.62, 0.180, 0.060), (0.76, 0.200, 0.050)], [0.014, 0.009, 0.003]), ([(-0.52, 0.100, 0.085), (-0.47, 0.110, 0.138)], [0.020, 0.015])):
        p.tube(pts, r, "bark_low", 4, True, "wood")


def roots(p):
    """Roots that have come up out of the ground along the hedge, moss on their backs."""
    for pts, r in (([(-0.78, 0.030, -0.02), (-0.52, 0.075, 0.060), (-0.20, 0.120, 0.030), (0.10, 0.090, 0.074), (0.40, 0.140, 0.020), (0.62, 0.150, -0.03)], [0.022, 0.040, 0.034, 0.036, 0.026, 0.012]),
                   ([(-0.32, 0.020, 0.010), (-0.10, 0.040, 0.092), (0.16, 0.050, 0.052), (0.46, 0.045, 0.080), (0.78, 0.070, -0.02)], [0.034, 0.036, 0.030, 0.028, 0.014]),
                   ([(-0.44, 0.090, 0.045), (-0.62, 0.160, 0.030), (-0.80, 0.175, -0.02)], [0.024, 0.018, 0.008])):
        k = len(p.f)
        p.tube(pts, r, "root", 5, False)
        for i in range(k, len(p.f)):   # what faces up is older and lighter, and one stretch in three has moss on it
            vs = [p.v[j] for j in p.f[i]]
            n = (vs[1] - vs[0]).cross(vs[2] - vs[0]).normalized()
            if abs(n.z) > 0.55 and sum(v.z for v in vs) / 4 > 0.04:
                p.p[i] = "moss" if (i // 5) % 3 == 1 else "root_top"


def pot_broken(p):
    """A big clay pot on its side, a third of it off in pieces, its soil run out."""
    n = 9
    m = place(-0.12, 0.110, 0.075, 0.0, math.radians(86), 0.10)

    def ring(r, z, gone=()):
        return [m @ Vector((math.cos(TAU * i / n + 0.3) * r, math.sin(TAU * i / n + 0.3) * r, z)) for i in range(n)]
    k = len(p.v)
    a, b, c = ring(0.050, -0.15), ring(0.073, 0.09), ring(0.061, 0.075)
    pts, faces = a + b + c, []
    lost = (2, 3)
    for i in range(n):
        j = (i + 1) % n
        if i not in lost:
            faces += [[i, j, n + j, n + i], [n + i, n + j, 2 * n + j, 2 * n + i], [2 * n + i, 2 * n + j, j, i]]
    first = len(p.f)
    p.add(pts, faces, ["clay", "clay_low", "clay_low"] * (len(faces) // 3))
    p.add(a, [list(range(n))[::-1]], "clay_low")
    p.open |= set(range(first, len(p.f)))
    p.rest(k, 0.210)
    for x, y, g, s in ((0.20, 0.165, 0.5, 1.0), (0.33, 0.070, 2.2, 0.8), (0.05, 0.190, 3.9, 0.55)):   # shards, hollow side down
        q = place(x, y, 0.004, 0.16, -0.10, g)
        p.sheet([[q @ Vector((u * 0.075 * s * (1 - 0.35 * i), (i - 0.5) * 0.115 * s, 0.026 * s * (1 - u * u))) for u in (-1, 0, 1)] for i in (0, 1)], 0.010, "clay", "clay_low", "clay")
    k = len(p.v)
    p.loft([[Vector((0.10 + math.cos(TAU * i / 8) * r * 1.5, 0.105 + math.sin(TAU * i / 8) * r * 0.8, z)) for i in range(8)] for r, z in ((0.115, 0.0), (0.080, 0.030), (0.030, 0.046))], "soil", (False, True))


def can_down(p):
    """A watering can on its side, its bottom rusted through."""
    n = 8
    m = place(-0.10, 0.108, 0.072, 0.0, math.radians(90), 0.22)

    def ring(r, z):
        return [m @ Vector((math.cos(TAU * i / n) * r, math.sin(TAU * i / n) * r, z)) for i in range(n)]
    p.loft([ring(0.066, -0.13), ring(0.069, -0.10), ring(0.060, 0.12)], ["rust", "zinc"], (True, True), "rust")
    p.flat([m @ Vector((math.cos(TAU * i / 5) * 0.034 + 0.01, math.sin(TAU * i / 5) * 0.026, -0.132)) for i in range(5)], "void", (-1, 0, 0))
    e = m.to_3x3()
    s = m @ Vector((0.0, 0.055, -0.07))
    p.tube([s, s + Vector((0.18, 0.020, 0.0)) + e @ Vector((0, 0.03, 0)), s + Vector((0.36, 0.025, 0.010))], [0.020, 0.015, 0.011], "zinc_low", 5)
    t = s + Vector((0.36, 0.025, 0.010))
    p.tube([t, t + Vector((0.045, 0.004, 0.0))], [0.014, 0.036], "zinc", 7, True, "zinc_low")
    p.tube([m @ Vector((-0.050, 0.0, 0.11)), m @ Vector((-0.03, -0.060, 0.17)), m @ Vector((0.0, -0.088, 0.08)), m @ Vector((0.0, -0.064, -0.05))], 0.009, "zinc_low", 4)


def sky_bits(p):
    """Small pieces of the painted sky where they fell and broke: some blue side up, some not."""
    for x, y, g, s, up, tilt in ((-0.46, 0.105, 0.4, 1.0, 1, 0.05), (-0.10, 0.125, 2.0, 0.85, 0, -0.06), (0.24, 0.085, 3.4, 1.05, 1, 0.10), (0.55, 0.140, 5.0, 0.6, 1, -0.05), (0.06, 0.055, 1.1, 0.45, 1, 0.3)):
        out = p.ragged([(-0.17 * s, -0.075), (0.10 * s, -0.095 * s), (0.18 * s, 0.03 * s), (0.02 * s, 0.092 * s), (-0.13 * s, 0.070 * s)], 0.13, 0.014)
        k = len(p.v)
        q = place(x, y, 0.012, tilt, tilt * 0.8, g if g < 1.2 else g % math.pi)
        p.slab(out, 0.013, q, "sky" if up else "board", "board_low" if up else "sky_low", "edge")
        p.rest(k, 0.210)
    p.bar([(-0.30, 0.175, 0.030), (0.10, 0.160, 0.036), (0.47, 0.185, 0.012)], 0.040, 0.018, "batten", (0, 1, 0))


def edging_out(p):
    """The board that kept the bed's edge, sprung off its pegs and split along."""
    p.bar([(-0.74, 0.055, 0.060), (-0.20, 0.060, 0.062), (0.12, 0.085, 0.074), (0.40, 0.155, 0.092)], 0.020, 0.112, "plank", (0, 1, 0))
    p.bar([(0.10, 0.052, 0.022), (0.44, 0.050, 0.022), (0.78, 0.075, 0.020)], 0.018, 0.040, "plank_low", (0, 1, 0))
    for x, y, g in ((-0.56, 0.085, 0.05), (0.02, 0.110, -0.16), (0.60, 0.100, 0.40)):
        p.tube([(x, y, 0.0), (x + g * 0.12, y + 0.004, 0.118), (x + g * 0.13, y + 0.004, 0.132)], [0.021, 0.021, 0.012], "wood_low", 4)
    p.tube([(0.36, 0.150, 0.070), (0.56, 0.195, 0.060)], [0.012, 0.002], "wood", 3, False)
    p.tube([(0.37, 0.148, 0.110), (0.50, 0.180, 0.122)], [0.010, 0.002], "wood", 3, False)


# --- on a trunk ----------------------------------------------------------------------------------------------------------

def brackets(p):
    """Shelf fungus, a ladder of it, pale rims and a dark underside."""
    for g, up, s in ((-0.30, 0.44, 1.0), (0.34, 0.60, 0.72), (-0.08, 0.80, 0.86), (0.52, 0.93, 0.50), (-0.50, 1.02, 0.42)):
        n = 7
        c, w = Vector((math.sin(g), math.cos(g), 0)), Vector((math.cos(g), -math.sin(g), 0))
        base = c * (TRUNK - 0.030)

        def arc(r, z, back=0.0):
            return [base + w * math.cos(math.pi * i / (n - 1)) * r * s + c * (math.sin(math.pi * i / (n - 1)) * r * 1.05 * s + back) + Vector((0, 0, up + z * s)) for i in range(n)]
        lo, rim, top = arc(0.085, -0.034), arc(0.150, 0.0), arc(0.085, 0.030, -0.01)
        pts = lo + rim + top
        faces, paints = [], []
        for i in range(n - 1):
            faces += [[i, i + 1, n + i + 1, n + i], [n + i, n + i + 1, 2 * n + i + 1, 2 * n + i]]
            paints += ["fungus_low", "fungus_rim" if i % 2 else "fungus"]
        faces += [list(range(n))[::-1], [2 * n + i for i in range(n)]]
        first = len(p.f)
        p.add(pts, faces, paints + ["fungus_low", "fungus"])
        for f in range(first, len(p.f)):   # wound by hand: a shelf is open at the back, where the trunk is
            vs = [p.v[j] for j in p.f[f]]
            nrm = (vs[1] - vs[0]).cross(vs[2] - vs[0])
            mid = sum(vs, Vector()) / len(vs) - (base + Vector((0, 0, up)))
            if nrm.dot(mid) < 0:
                p.f[f].reverse()
            p.open.add(f)


def bark_peel(p):
    """The bark split down the trunk and curled away, bare rotten wood under it."""
    r0 = TRUNK + 0.020

    def at(g, z, r):
        return Vector((math.sin(g) * r, math.cos(g) * r, z))
    rows = [(0.30, -0.20, 0.15), (0.52, -0.42, 0.36), (0.86, -0.52, 0.44), (1.22, -0.36, 0.40), (1.52, -0.12, 0.20)]
    pts, faces, paints = [], [], []
    for z, a, b in rows:
        pts += [at(a, z, r0), at((a + b) / 2, z, r0 + 0.006), at(b, z, r0)]
    for i in range(len(rows) - 1):
        for j in range(2):
            faces.append([i * 3 + j, i * 3 + j + 1, i * 3 + j + 4, i * 3 + j + 3])
            paints.append(["wood_low", "wood", "wood", "wood_low", "rot", "wood", "wood_low", "wood_low"][i * 2 + j])
    first = len(p.f)
    p.add(pts, faces, paints)
    for f in range(first, len(p.f)):
        vs = [p.v[j] for j in p.f[f]]
        if (vs[1] - vs[0]).cross(vs[2] - vs[0]).dot(Vector((vs[0].x, vs[0].y, 0))) < 0:
            p.f[f].reverse()
        p.open.add(f)
    # The two lips: one stands off, one has come right away and hangs down in a curl.
    p.sheet([[at(b - 0.02, z, r0), at(b + 0.18, z, r0 + 0.040 * k), at(b + 0.26, z + 0.01, r0 + 0.085 * k)] for (z, a, b), k in zip(rows, (0.2, 0.8, 1.2, 0.9, 0.1))], 0.012, "bark", "wood_low", "wood_low")
    p.sheet([[at(a + dx, z + dz, r) for dx in (-0.16, 0.06, 0.22)] for z, a, dz, r in ((0.92, -0.50, 0, r0 + 0.004), (0.70, -0.52, 0, r0 + 0.030), (0.48, -0.50, 0, r0 + 0.066), (0.34, -0.46, 0, r0 + 0.095), (0.33, -0.44, 0.06, r0 + 0.110))], 0.012, "bark_low", "wood_low", "wood_low")


def creeper_dead(p):
    """A climber dead on the trunk: two stems round it, come loose at the top, a few brown leaves."""
    for g0, turn, top, r in ((0.7, -2.3, 1.90, 0.017), (-0.9, 1.7, 1.55, 0.013)):
        pts = []
        for i in range(8):
            k = i / 7
            off = 0.018 + 0.010 * math.sin(i * 2.1) + (0.045 * max(0.0, k - 0.80) / 0.20)
            g = g0 + turn * k + 0.16 * math.sin(i * 1.7)
            pts.append((math.sin(g) * (TRUNK + off), math.cos(g) * (TRUNK + off), 0.02 + top * k))
        p.tube(pts, [r * (1.25 - 0.8 * i / 7) for i in range(8)], "twig", 4, False)
        for i in (2, 3, 5, 6, 7):
            a = Vector(pts[i])
            o = Vector((a.x, a.y, 0)).normalized()
            leaf(p, a + o * 0.035 - Vector((0, 0, 0.03)), 0.052, (1.1 * o.y, 1.1 * o.x, 1.6 + p.r.uniform(-0.5, 0.5)), "leaf" if i % 2 else "leaf_low")


# --- from the sky, twelve metres up ---------------------------------------------------------------------------------------

def sky_flap(p):
    """A board of the sky hanging by one side from its beam, dark where it was, its lining torn."""
    out = p.ragged([(-0.85, -0.02), (0.92, 0.0), (0.80, 0.86), (0.10, 1.02), (-0.74, 0.80)], 0.42, 0.05)
    p.flat([(-0.95, -0.62, -0.004), (0.95, -0.62, -0.004), (0.95, 0.66, -0.004), (-0.95, 0.66, -0.004)], "void")
    p.bar([(-0.95, 0.10, -0.030), (0.95, 0.16, -0.030)], 0.07, 0.05, "batten", (0, 1, 0))
    p.slab(out, 0.022, place(0, -0.60, -0.010, math.radians(-68), 0, 0.03), "board_low", "sky", "edge")
    p.bar([(0.52, 0.62, -0.02), (0.60, 0.44, -0.26), (0.58, 0.30, -0.66)], 0.06, 0.03, "batten", (1, 0, 0))


def sky_strips(p):
    """Two laths and a strip of lining hanging where a joint has let go."""
    p.flat([(-0.80, -0.20, -0.004), (0.70, -0.26, -0.004), (0.84, 0.18, -0.004), (-0.62, 0.26, -0.004)], "void")
    p.bar([(-0.66, 0.0, -0.01), (-0.50, 0.04, -0.38), (-0.12, 0.02, -0.74)], 0.07, 0.022, "batten", (0, 1, 0))
    p.bar([(0.70, 0.05, -0.01), (0.46, 0.02, -0.52)], 0.07, 0.022, "board", (0, 1, 0))
    p.ribbon([(0.10, 0.0, -0.005), (0.14, 0.05, -0.30), (0.08, -0.03, -0.62), (0.16, 0.04, -0.96)], lambda i: (1.0, 0.25 * i, 0), 0.20, "sky_low", "board")


PIECES = {
    "twigs_bare": (twigs_bare, "wall"), "sky_board": (sky_board, "wall"), "sprinkler_down": (sprinkler_down, "wall"), "trellis_broken": (trellis_broken, "wall"),
    "branch_down": (branch_down, "floor"), "roots": (roots, "floor"), "pot_broken": (pot_broken, "floor"), "can_down": (can_down, "floor"), "sky_bits": (sky_bits, "floor"), "edging_out": (edging_out, "floor"),
    "brackets": (brackets, "trunk"), "bark_peel": (bark_peel, "trunk"), "creeper_dead": (creeper_dead, "trunk"),
    "sky_flap": (sky_flap, "ceiling"), "sky_strips": (sky_strips, "ceiling"),
}

if __name__ == "__main__":
    kit.run(PIECES, PAINTS, OUT, LIMITS, sys.argv)
