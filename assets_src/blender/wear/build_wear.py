"""What has come down, off or loose on the deeper floors: ceiling panels, their grid, a cable, plaster, floor tiles, a
sheet of wallpaper, a light fitting, a pipe.

Looks only. Godot's axes in the comments. Three kinds, each with its own zero:
  from the ceiling   its top at up = 0, hanging down;
  on a wall          its back at out = 0, coming out along Godot +Z, its middle at x = 0 and up = 0;
  on the floor       standing on up = 0 with its back to a wall at out = 0, coming out along Godot +Z.
One material; every corner carries its paint times how open to the air it is (rays, so that a fold or a gap is dark), in
linear light. client/wear.gd bakes the triangles into the floor's own meshes: no draw, no texture. A flat black shape just
under a ceiling is an opening: the ceiling itself is whole.
Out: godot/assets/props/wear/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/wear/build_wear.py \
      -- [--only a,b] [--shots DIR]
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "wear")
TAU = math.tau
# Pale on purpose: the far halls are nearly black, and what is broken there is told by its fresh edges, its bare metal, the
# white of a cable or a lamp. client/wear.gd tones them down for the Annex, which is light.
PAINT = {
    "void": "#0d0c0b", "void_beam": "#2b2620", "tile": "#e4e1d4", "tile_back": "#d8c8a4", "crumb": "#f3eddb", "tee": "#dcded8", "tee_rust": "#a4663c",
    "cable": "#e6e2d4", "cable_grey": "#c2beb0", "copper": "#e58d4a", "plaster": "#e6dec9", "plaster_low": "#b7aa8d", "lath": "#cda670", "lath_low": "#a5814f",
    "lino": "#d3d4bd", "lino_low": "#f1ecdd", "screed": "#c0b8a5", "paper": "#d2bd68", "paper_back": "#efe6ca", "paper_low": "#b9a878",
    "enamel": "#eff0e9", "enamel_low": "#cdd0c8", "tube": "#e3e8e6", "tube_end": "#8d9194", "iron": "#c9c8c1", "lagging": "#eee9da", "lagging_low": "#c9bea2",
    "rust": "#b56c3f", "rust_low": "#7d4729", "wool": "#e2c78a", "wool_low": "#b8985a", "carpet": "#a8834e", "carpet_back": "#dcd3bd", "sheet": "#f4f1e6", "sheet_low": "#cbc6b6",
    "file": "#5d6b78", "file_low": "#3f4a55", "pvc": "#ebe7da", "pvc_low": "#b5b0a1",
}


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(name, k=1.0):
    h = PAINT[name]
    return tuple(min(1.0, lin(int(h[i:i + 2], 16) / 255) * k) for i in (1, 3, 5))


class Piece:
    """Faces with a paint each. Points are (x, out, up)."""

    def __init__(self, seed):
        self.v, self.f, self.p = [], [], []
        self.r = random.Random(seed)

    def add(self, pts, faces, paints):
        base = len(self.v)
        self.v += [Vector(p) for p in pts]
        for i, f in enumerate(faces):
            self.f.append([base + k for k in f])
            self.p.append(paints if isinstance(paints, str) else paints[i])

    def loft(self, rings, paint, caps=(True, True), cap_paint=None):
        n = len(rings[0])
        faces, paints = [], []
        for k in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append([k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i])
                paints.append(paint if isinstance(paint, str) else paint[k])
        if caps[0]:
            faces.append(list(range(n))[::-1])
            paints.append(cap_paint or paints[0])
        if caps[1]:
            faces.append([(len(rings) - 1) * n + i for i in range(n)])
            paints.append(cap_paint or paints[-1])
        self.add([p for r in rings for p in r], faces, paints)

    def slab(self, outline, thick, at, paint, back, edge):
        """A broken flat thing: `outline` in its own plane, `thick` through it, put in place by the matrix `at`."""
        n = len(outline)
        pts = [at @ Vector((u, v, 0)) for u, v in outline] + [at @ Vector((u, v, thick)) for u, v in outline]
        faces = [list(range(n))[::-1], [n + i for i in range(n)]] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
        self.add(pts, faces, [back, paint] + [edge] * n)

    def bar(self, path, w, h, paint, side=None, caps=True):
        """A strip w across and h deep along points; `side`: which way is across."""
        pts = [Vector(p) for p in path]
        rings = []
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            s = Vector(side).normalized() if side else t.cross(Vector((0, 0, 1))).normalized()
            s = (s - t * s.dot(t)).normalized()
            u = s.cross(t).normalized()
            rings.append([p + s * a * w / 2 + u * b * h / 2 for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        self.loft(rings, paint, (caps, caps))

    def tube(self, path, r, paint, n=6, caps=True, cap_paint=None):
        pts = [Vector(p) for p in path]
        rs = r if isinstance(r, (list, tuple)) else [r] * len(pts)
        rings, up = [], None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if up is None:
                up = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            s = t.cross(up).normalized()
            up = s.cross(t).normalized()
            rings.append([p + (s * math.cos(TAU * k / n) + up * math.sin(TAU * k / n)) * rs[i] for k in range(n)])
        self.loft(rings, paint, (caps, caps), cap_paint)

    def ragged(self, pts, step, amp):
        """The outline with its sides cut into steps and pushed in and out."""
        out = []
        for i, a in enumerate(pts):
            b = pts[(i + 1) % len(pts)]
            d = Vector((b[0] - a[0], b[1] - a[1]))
            n = max(1, round(d.length / step))
            nx = Vector((-d.y, d.x)).normalized()
            for k in range(n):
                q = Vector(a[:2]) + d * (k / n) + nx * (self.r.uniform(-amp, amp) if k else 0.0)
                out.append((q.x, q.y))
        return out

    def flat(self, outline, up, paint):
        """An opening's black, facing down."""
        self.add([(x, y, up) for x, y in outline], [list(range(len(outline)))], paint)
        self.p[-1] = paint

    def build(self, name):
        bm = bmesh.new()
        vs = [bm.verts.new((x, -d, z)) for x, d, z in self.v]
        paints = {}
        lay = bm.faces.layers.int.new("paint")
        names = sorted(set(self.p))
        for f, p in zip(self.f, self.p):
            g = bm.faces.new([vs[i] for i in f])
            g[lay] = names.index(p)
        # Outwards for every closed shell; a shell of one face (an opening) looks down.
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.normal_update()
        for g in bm.faces:
            if names[g[lay]] in ("void", "void_beam") and g.normal.z > 0:
                g.normal_flip()
        # How open each corner is: rays over the half sphere of its face.
        tree = BVHTree.FromBMesh(bm)
        rnd = random.Random(5)
        dirs = []
        while len(dirs) < 40:
            d = Vector([rnd.uniform(-1, 1) for _ in range(3)])
            if 0.1 < d.length < 1:
                dirs.append(d.normalized())
        me = bpy.data.meshes.new(name)
        cols = []
        for g in bm.faces:
            mid = g.calc_center_median()
            for l in g.loops:
                p = l.vert.co.lerp(mid, 0.12) + g.normal * 0.002
                hit = 0.0
                for d in dirs:
                    q = d if d.dot(g.normal) > 0 else -d
                    got = tree.ray_cast(p, q, 0.22)
                    if got[0] is not None:
                        hit += 1.0 - got[3] / 0.22
                paint = names[g[lay]]
                k = 1.0 if paint.startswith("void") else 1.0 - 0.65 * min(1.0, hit / len(dirs) * 1.4)
                cols.append(rgb(paint, k) + (1.0,))
        bm.to_mesh(me)
        bm.free()
        at = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        for i, c in enumerate(cols):
            at.data[i].color = c
        me.color_attributes.active_color = at
        m = bpy.data.materials.new("wear")
        m.use_nodes = True
        node = m.node_tree.nodes.new("ShaderNodeVertexColor")
        node.layer_name = "Color"
        b = m.node_tree.nodes["Principled BSDF"]
        m.node_tree.links.new(node.outputs["Color"], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.9
        me.materials.append(m)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def place(x, out, up, rx=0.0, ry=0.0, rz=0.0):
    return Matrix.Translation((x, out, up)) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X")


# --- from the ceiling (a panel is 0.5 m) ----------------------------------------------------------------------------------

T = 0.25


def opening(p, bent_side):
    """Where a panel was: black, a joist crossing up in it, the grid's rails round it, the one at `bent_side` (+out) gone."""
    p.flat([(-T, -T), (T, -T), (T, T), (-T, T)], -0.003, "void")
    p.add([(-T, -0.06, -0.0045), (T, -0.02, -0.0045), (T, 0.05, -0.0045), (-T, 0.01, -0.0045)], [[0, 1, 2, 3]], "void_beam")
    w = 0.034
    p.bar([(-T, -T - w / 2, -0.010), (-T, T + w / 2, -0.010)], w, 0.020, "tee", (1, 0, 0))
    p.bar([(T, -T - w / 2, -0.010), (T, T + w / 2, -0.010)], w, 0.020, "tee", (1, 0, 0))
    p.bar([(-T, -T, -0.0105), (T, -T, -0.0105)], w, 0.021, "tee", (0, 1, 0))
    if not bent_side:
        p.bar([(-T, T, -0.0105), (T, T, -0.0105)], w, 0.021, "tee", (0, 1, 0))


def open_tile():
    """A panel gone: the rail that carried it is torn off at one end and bent down, two bits of the panel still on the edges."""
    p = Piece(11)
    opening(p, True)
    path = [(-T, T, -0.012), (-0.14, T, -0.020), (-0.05, T - 0.004, -0.060), (0.03, T - 0.014, -0.135), (0.085, T - 0.03, -0.235), (0.110, T - 0.045, -0.350)]
    p.bar(path, 0.036, 0.014, "tee", (0, 1, 0))
    p.bar([(x, y, z + 0.018) for x, y, z in path[:5]], 0.012, 0.028, "tee_rust", (0, 1, 0))
    # What is left of the panel, in two corners: one still flat, one let down.
    p.slab([(-T + 0.017, -T + 0.017), (0.045, -T + 0.017), (0.010, -0.185), (-0.055, -0.170), (-0.085, -0.105), (-0.150, -0.085), (-0.165, -0.010), (-T + 0.017, 0.045)], 0.022, place(0, 0, -0.030), "tile_back", "tile", "crumb")
    p.slab([(T - 0.017, T - 0.02), (0.120, T - 0.03), (0.125, 0.165), (0.185, 0.125), (T - 0.017, 0.045)], 0.022, place(0.0, 0, -0.040, 0.16, 0.20), "tile_back", "tile", "crumb")
    # The wire that held the rail.
    p.tube([(0.02, T - 0.03, -0.004), (0.045, T - 0.06, -0.07), (0.035, T - 0.075, -0.15), (0.075, T - 0.09, -0.20)], 0.006, "tee", 4)
    return p


def panel_hang():
    """A panel hanging by one side, a corner broken off it, its rail bent under it."""
    p = Piece(12)
    opening(p, True)
    out = [(-0.232, 0.0), (0.232, 0.0), (0.232, -0.16), (0.236, -0.31), (0.175, -0.335), (0.160, -0.400), (0.085, -0.395), (0.060, -0.485), (-0.232, -0.500)]
    a = math.radians(68)
    p.slab(out, 0.024, place(0, -T + 0.03, -0.014, math.pi - a, 0, 0.03), "tile", "tile_back", "crumb")
    p.bar([(T, T, -0.012), (0.12, T + 0.002, -0.030), (-0.02, T - 0.012, -0.080), (-0.13, T - 0.035, -0.170), (-0.185, T - 0.055, -0.255)], 0.036, 0.014, "tee", (0, 1, 0))
    p.bar([(T, T, -0.006), (0.12, T + 0.002, -0.012), (-0.02, T - 0.012, -0.062), (-0.13, T - 0.035, -0.152)], 0.012, 0.026, "tee_rust", (0, 1, 0))
    # Wool from above, caught on the edge.
    p.slab(p.ragged([(-0.12, -0.06), (0.10, -0.07), (0.13, 0.06), (-0.09, 0.07)], 0.06, 0.012), 0.040, place(0.05, 0.05, -0.045, 0.15, -0.1), "wool", "wool", "wool_low")
    return p


def sag(a, b, drop, n, lean=0.0):
    out = []
    for i in range(n + 1):
        t = i / n
        k = 1 - (2 * t - 1) ** 2
        out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t + lean * k, a[2] + (b[2] - a[2]) * t - drop * (k ** 0.8)))
    return out


def cable_loop():
    """White cables out of two holes in the ceiling: a loop with a junction box on it, a slacker one behind, and a cut end with its copper showing."""
    p = Piece(13)
    for x in (-0.24, 0.25):
        q = [(x + math.cos(TAU * i / 8) * 0.095 * p.r.uniform(0.8, 1.2), math.sin(TAU * i / 8) * 0.085 * p.r.uniform(0.8, 1.2)) for i in range(8)]
        p.flat(q, -0.003, "void")
        for k in range(3):
            g = TAU * k / 3 + p.r.random()
            p.slab([(-0.045, -0.018), (0.038, -0.028), (0.030, 0.026), (-0.026, 0.030)], 0.016, place(x + math.cos(g) * 0.105, math.sin(g) * 0.095, -0.024, 0.3, 0.2, g), "tile_back", "tile", "crumb")
    low = sag((-0.25, 0.0, 0.0), (0.26, 0.01, 0.0), 0.40, 10, 0.03)
    p.tube(low, 0.019, "cable", 5)
    p.tube(sag((-0.22, -0.03, 0.0), (0.235, -0.03, 0.0), 0.27, 8, -0.06), 0.016, "cable_grey", 5)
    end = [(-0.26, 0.035, 0.0), (-0.285, 0.06, -0.10), (-0.275, 0.09, -0.21), (-0.225, 0.11, -0.30), (-0.185, 0.112, -0.365)]
    p.tube(end, 0.018, "cable", 5)
    for dx, dy, dz in ((0.050, 0.016, -0.055), (0.004, -0.010, -0.085), (0.024, 0.045, -0.055)):
        e = Vector(end[-1])
        p.tube([e, e + Vector((dx * 0.4, dy * 0.4, dz * 0.6)), e + Vector((dx, dy, dz))], 0.0080, "copper", 4)
    # The box, its lid hanging open.
    c = Vector(low[6])
    m = place(c.x, c.y, c.z, 0.0, -0.22, 0.15)
    p.slab([(-0.060, -0.045), (0.060, -0.045), (0.060, 0.045), (-0.060, 0.045)], 0.058, m @ Matrix.Translation((0, 0, -0.030)), "enamel", "enamel", "enamel")
    p.slab([(-0.060, 0.0), (0.060, 0.0), (0.060, 0.090), (-0.060, 0.090)], 0.010, m @ place(0, -0.047, -0.030, math.radians(-105)), "enamel_low", "enamel", "enamel")
    return p


def light_hang():
    """A light fitting, dead: one end still on the ceiling, the other down on its wire. A tube gone from it."""
    p = Piece(14)
    long, drop = 1.10, 0.40
    a = math.asin(drop / long)
    m = place(-long / 2, 0, -0.055, 0, a, 0.0)
    q = lambda x, y, z: m @ Vector((x, y, z))

    def prism(x0, x1, ring, paint):
        p.loft([[q(x, y, z) for y, z in ring] for x in (x0, x1)], paint)

    prism(0, long, [(-0.060, -0.012), (0.060, -0.012), (0.060, 0.030), (-0.060, 0.030)], "enamel")
    # Its two white wings, spread and turned down: what one knows it by.
    for s in (-1, 1):
        prism(0.0, long, [(s * 0.058, 0.022), (s * 0.058, 0.002), (s * 0.145, -0.055), (s * 0.158, -0.044)][::s], "enamel")
    for x in (0.03, long - 0.03):
        for y in (-0.034, 0.034):
            prism(x - 0.014, x + 0.014, [(y - 0.014, -0.056), (y + 0.014, -0.056), (y + 0.014, -0.012), (y - 0.014, -0.012)], "tube_end")
    p.tube([q(0.044, 0.034, -0.038), q(long - 0.044, 0.034, -0.038)], 0.015, "tube", 7)
    # The other tube: a broken stump in its holder.
    p.tube([q(0.044, -0.034, -0.038), q(0.22, -0.034, -0.038)], 0.015, "tube", 7, cap_paint="void")
    # The bracket that held, bent; and where the other was, its plate and the wire.
    p.bar([(-long / 2 + 0.05, 0, -0.001), (-long / 2 + 0.05, 0, -0.020), (-long / 2 + 0.075, 0, -0.060)], 0.060, 0.012, "tee", (0, 1, 0))
    px = -long / 2 + long * math.cos(a) - 0.05
    p.slab([(-0.055, -0.045), (0.055, -0.045), (0.055, 0.045), (-0.055, 0.045)], 0.012, place(px + 0.05, 0, -0.013), "tee", "tee", "tee")
    top = Vector((px + 0.05, 0.0, -0.008))
    low = q(long - 0.07, 0.0, 0.028)
    p.tube([top, top + Vector((0.055, 0.012, -0.10)), top + Vector((0.050, 0.022, -0.22)), low.lerp(top, 0.25) + Vector((0.03, 0.01, 0)), low], 0.012, "cable", 5)
    p.tube([top + Vector((0.01, 0.015, 0)), top + Vector((-0.045, 0.05, -0.08)), top + Vector((-0.040, 0.06, -0.16))], 0.009, "copper", 4)
    return p


def pipe_burst():
    """A lagged pipe that comes down through the ceiling, turns, and ends where it burst: the bright iron torn open and
    peeled back, the white lagging ripped off it in a ragged sleeve."""
    p = Piece(15)
    r = 0.046
    p.tube([(-0.26, 0, -0.001), (-0.26, 0, -0.018)], [0.115, 0.108], "enamel_low", 10)
    path = [(-0.26, 0, -0.012), (-0.26, 0, -0.13), (-0.252, 0, -0.170), (-0.225, 0, -0.200), (-0.185, 0, -0.210), (0.08, 0, -0.216)]
    p.tube(path, r, "iron", 9, caps=False)
    # The lagging: whole round the bend, torn open past it, a tongue of it hanging.
    n = 9
    fat = 0.080
    turn = [((-0.26, -0.018), 0.0), ((-0.26, -0.110), 0.0), ((-0.247, -0.175), 0.42), ((-0.200, -0.212), 1.15), ((-0.130, -0.2135), 1.55)]
    rings = []
    for k, ((x, z), g) in enumerate(turn):
        along = Vector((math.sin(g), 0, -math.cos(g)))
        up = Vector((math.cos(g), 0, math.sin(g)))
        ring = []
        for i in range(n):
            u = TAU * i / n
            tear = (0.055 * math.sin(3 * u + 0.7) + p.r.uniform(-0.018, 0.018)) if k == len(turn) - 1 else 0.0
            ring.append(Vector((x, 0, z)) + (up * math.cos(u) + Vector((0, 1, 0)) * math.sin(u)) * fat * p.r.uniform(0.95, 1.05) + along * tear)
        rings.append(ring)
    p.loft(rings, "lagging", (False, False))
    end = Vector((-0.130, 0, -0.2135))
    p.loft([rings[-1], [end + (v - end) * 0.62 for v in rings[-1]]], "lagging_low", (False, False))
    p.bar([(-0.10, 0.02, -0.288), (-0.065, 0.028, -0.335), (-0.070, 0.036, -0.395), (-0.045, 0.034, -0.440)], 0.075, 0.014, "lagging", (0.3, 1, 0))
    p.tube([(-0.262, 0, -0.062), (-0.262, 0, -0.084)], fat * 1.07, "tee", 9)
    # Dark inside, then the torn lips, each a bent plate with a point.
    x0, zc = 0.075, -0.216
    p.add([(x0 - 0.02, math.cos(TAU * i / n) * r * 0.96, zc + math.sin(TAU * i / n) * r * 0.96) for i in range(n)], [list(range(n))], "void_beam")
    lips = 4
    for k in range(lips):
        g0, g1 = TAU * (k + 0.04) / lips, TAU * (k + 0.96) / lips
        gm = (g0 + g1) / 2
        long = (0.125, 0.070, 0.145, 0.095)[k]
        flare = (0.085, 0.030, 0.060, 0.100)[k]
        rows = []
        for t, wide in ((0.0, 1.0), (0.5, 0.94), (1.0, (0.10, 0.62, 0.20, 0.36)[k])):
            rows.append((x0 + long * t * (1 - 0.18 * t), r + flare * t * t, wide))
        top, low = [], []
        for x, rr, wide in rows:
            for g in (gm - (gm - g0) * wide, gm, gm + (g1 - gm) * wide):
                top.append((x, math.cos(g) * rr, zc + math.sin(g) * rr))
                low.append((x + 0.002, math.cos(g) * (rr - 0.011), zc + math.sin(g) * (rr - 0.011)))
        m = len(top)
        faces, paints = [], []
        for i in range(len(rows) - 1):
            for j in range(2):
                c = i * 3 + j
                faces += [[c, c + 1, c + 4, c + 3], [m + c, m + c + 3, m + c + 4, m + c + 1]]
                paints += ["iron", "rust"]
        rim = [0, 3, 6, 7, 8, 5, 2, 1]
        for i in range(len(rim)):
            a, b = rim[i], rim[(i + 1) % len(rim)]
            faces.append([a, b, m + b, m + a])
            paints.append("tee")
        p.add(top + low, faces, paints)
    # The strap that still holds it.
    p.bar([(-0.01, -0.058, -0.004), (-0.01, -0.058, -0.215), (-0.01, -0.030, -0.266), (-0.01, 0.030, -0.266), (-0.01, 0.058, -0.215), (-0.01, 0.058, -0.004)], 0.032, 0.011, "tee_rust", (1, 0, 0))
    return p


def grille_hang():
    """An air duct's mouth, black and square in its tin lip, and its grille hanging from one corner of it by a screw."""
    p = Piece(20)
    a = 0.21
    p.flat([(-a, -a), (a, -a), (a, a), (-a, a)], -0.003, "void")
    w = 0.040
    for s in (-1, 1):
        p.bar([(s * (a + w / 2), -a - w, -0.008), (s * (a + w / 2), a + w, -0.008)], w, 0.016, "tee", (1, 0, 0))
        p.bar([(-a, s * (a + w / 2), -0.0085), (a, s * (a + w / 2), -0.0085)], w, 0.017, "tee", (0, 1, 0))
    # The dust that shows which way the air went, a tongue of it down over the lip.
    p.slab(p.ragged([(-0.10, -0.03), (0.07, -0.03), (0.05, 0.035), (-0.07, 0.03)], 0.06, 0.008), 0.014, place(0.05, a + 0.005, -0.020, 0.2, 0), "sheet_low", "sheet_low", "wool_low")
    # The grille, in its own plane: corner at 0, hanging nearly upright.
    g = 0.375
    h = g / math.sqrt(2)
    m = place(-a - 0.005, -a + 0.01, -0.024, math.radians(9), math.radians(12), math.radians(38)) @ Matrix.Rotation(math.radians(90), 4, "X") @ Matrix.Rotation(math.radians(-128), 4, "Z")
    f = 0.034

    def lath(x0, y0, x1, y1, t, tilt, paint):
        """A bar from corner to corner of the grille's plane, `tilt` its blade's turn."""
        c = [Vector((x0, y0, 0)), Vector((x1, y1, 0))]
        d = (c[1] - c[0]).normalized()
        s = Vector((-d.y, d.x, 0))
        u = Vector((0, 0, 1))
        e = s * math.cos(tilt) + u * math.sin(tilt)
        k = -s * math.sin(tilt) + u * math.cos(tilt)
        p.loft([[m @ (q + e * i * t / 2 + k * j * 0.0055) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for q in c], paint, (False, False) if tilt else (True, True))

    lath(0, f / 2, g, f / 2, f, 0, "enamel")
    lath(0, g - f / 2, g, g - f / 2, f, 0, "enamel")
    lath(f / 2, f, f / 2, g - f, f, 0, "enamel")
    lath(g - f / 2, f, g - f / 2, g - f, f, 0, "enamel")
    n = 6
    for i in range(n):
        y = f + (g - 2 * f) * (i + 0.5) / n
        if i == 3:   # one blade gone from one end
            lath(f, y, g * 0.55, y + 0.035, 0.034, 0.55, "enamel_low")
            continue
        lath(f, y, g - f, y, 0.034, 0.55, "enamel_low")
    p.tube([(-a - 0.012, -a - 0.012, -0.004), (-a - 0.006, -a + 0.004, -0.040)], 0.010, "tee", 5)
    return p


def wool_hang():
    """A panel come to pieces over the wool that lay on it: the wool has rolled out of the hole and hangs, torn at its end."""
    p = Piece(21)
    opening(p, False)
    line = [(-0.10, -0.016), (0.02, -0.030), (0.105, -0.075), (0.145, -0.160), (0.135, -0.260), (0.150, -0.360), (0.140, -0.455)]
    cols = 6
    thick = [0.028, 0.062, 0.075, 0.066, 0.072, 0.058, 0.026]
    front, back = [], []
    for j, (y, z) in enumerate(line):
        a, b = line[max(j - 1, 0)], line[min(j + 1, len(line) - 1)]
        t = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        nrm = Vector((-t.y, t.x))
        for i in range(cols):
            u = i / (cols - 1) * 2 - 1
            wide = 0.215 * (1.0 - 0.06 * math.sin(j * 1.3)) * (1 - 0.10 * j / 6)
            lump = p.r.uniform(-0.012, 0.012) + 0.014 * math.sin(i * 2.3 + j)
            tear = (0.0, -0.030, 0.035, -0.045, 0.010, 0.050)[i] * max(0.0, (j - 4) / 2)
            c = Vector((u * wide + 0.02 * math.sin(j), y, z + tear))
            k = thick[j] * (1.0 - 0.45 * u * u) + lump
            front.append(c + Vector((0, nrm.x, nrm.y)) * k * 0.6)
            back.append(c - Vector((0, nrm.x, nrm.y)) * k * 0.4)
    m = len(front)
    faces, paints = [], []
    for j in range(len(line) - 1):
        for i in range(cols - 1):
            c = j * cols + i
            faces += [[c, c + 1, c + cols + 1, c + cols], [m + c, m + c + cols, m + c + cols + 1, m + c + 1]]
            paints += ["wool", "wool"]
    rim = list(range(cols)) + [(j + 1) * cols + cols - 1 for j in range(len(line) - 1)] + [(len(line) - 1) * cols + i for i in range(cols - 2, -1, -1)] + [j * cols for j in range(len(line) - 2, 0, -1)]
    for i in range(len(rim)):
        a, b = rim[i], rim[(i + 1) % len(rim)]
        faces.append([a, b, m + b, m + a])
        paints.append("wool")
    p.add(front + back, faces, paints)
    # What the panel left on its rails.
    p.slab([(-T + 0.017, -T + 0.017), (0.10, -T + 0.017), (0.060, -0.175), (-0.020, -0.185), (-0.070, -0.130), (-0.160, -0.120), (-0.185, 0.03), (-T + 0.017, 0.10)], 0.022, place(0, 0, -0.030), "tile_back", "tile", "crumb")
    p.slab([(T - 0.017, -T + 0.03), (T - 0.017, -0.06), (0.185, -0.09), (0.175, -0.19)], 0.022, place(0, 0, -0.034, 0.10, 0.10), "tile_back", "tile", "crumb")
    return p


# --- on a wall ------------------------------------------------------------------------------------------------------------

def plaster_lath():
    """Plaster fallen off its laths: a crumbled rim standing off the wall, the laths behind it, one snapped."""
    p = Piece(16)
    n = 28
    rad = [(1.0 + 0.16 * math.sin(3 * TAU * i / n + 1.0) + 0.10 * math.sin(5 * TAU * i / n) + p.r.uniform(-0.09, 0.09)) for i in range(n)]
    at = lambda i, k, d: (math.cos(TAU * i / n) * 0.36 * rad[i] * k, d, math.sin(TAU * i / n) * 0.29 * rad[i] * k)
    # The plaster has come away from the laths all round: high where it still hangs, flush where it has gone.
    lip = [max(0.022, 0.034 + 0.012 * math.sin(2 * TAU * i / n + 0.6) + p.r.uniform(-0.006, 0.006)) for i in range(n)]
    wide = [1.10 + 6.0 * (lip[i] - 0.0135) + p.r.uniform(0.0, 0.10) for i in range(n)]
    k_in = [p.r.uniform(0.80, 0.88) for _ in range(n)]
    rings = [[at(i, wide[i], 0.0) for i in range(n)], [at(i, (wide[i] + 1.0) / 2, lip[i] * 0.55) for i in range(n)], [at(i, k_in[i] + 0.05, lip[i]) for i in range(n)], [at(i, k_in[i], 0.003) for i in range(n)]]
    p.loft(rings, ["plaster", "plaster", "crumb"], (False, False))
    p.add([at(i, 0.91, 0.0032) for i in range(n)], [list(range(n))], "void")
    p.f[-1] = p.f[-1][::-1]
    # Laths across the hole, each cut where the rim is.
    z = -0.262
    k = 0
    while z < 0.27:
        xs = []
        for s in range(-60, 61):
            x = s * 0.0085
            g = math.atan2(z / 0.29, x / 0.36)
            i = (g / TAU * n) % n
            r0 = rad[int(i) % n] * (1 - i % 1) + rad[(int(i) + 1) % n] * (i % 1)
            if math.hypot(x / 0.36, z / 0.29) < r0 * 0.89:
                xs.append(x)
        if xs and max(xs) - min(xs) > 0.08:
            a, b = min(xs), max(xs)
            paint = "lath" if k % 4 else "lath_low"
            d = 0.0085 + 0.002 * (k % 2)
            if k == 6:
                # The snapped one: a stump, and the long part sprung out.
                p.bar([(a, d, z), (a + (b - a) * 0.30, d, z - 0.003)], 0.029, 0.010, paint, (0, 0, 1))
                p.bar([(b, d, z), (b - (b - a) * 0.30, d + 0.004, z - 0.010), (b - (b - a) * 0.56, 0.034, z - 0.040)], 0.029, 0.010, "lath", (0, 0, 1))
            else:
                p.bar([(a, d, z), ((a + b) / 2, d, z + p.r.uniform(-0.003, 0.003)), (b, d, z)], 0.029, 0.010, paint, (0, 0, 1))
        z += 0.0445
        k += 1
    # Lumps still caught between them.
    for x, zz in ((-0.17, -0.10), (0.13, 0.12), (0.06, -0.17)):
        p.slab(shard(p, 0.042, 7), 0.013, Matrix.Translation((x, 0.0265, zz)) @ Matrix.Rotation(math.pi / 2, 4, "X"), "crumb", "plaster", "crumb")
    return p


def paper_sheet():
    """A sheet of wallpaper let go from the top: it has folded over on itself and hangs, its pale back showing; bare wall above."""
    p = Piece(17)
    w = 0.25
    # Where it was: old paste on the wall, up to the ceiling.
    q = [(-w, -0.30), (w, -0.30)] + [(w + p.r.uniform(-0.010, 0.0), -0.30 + 0.80 * t) for t in (0.3, 0.6, 1.0)] + [(-w + p.r.uniform(0.0, 0.010), -0.30 + 0.80 * t) for t in (1.0, 0.7, 0.35)]
    p.slab(q, 0.004, Matrix.Translation((0, 0.004, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X"), "plaster_low", "plaster_low", "plaster_low")
    # The sheet's middle line (out, up): up the wall, over, down, and rolled at its end. One side has come further.
    line = [(0.013, -0.42), (0.015, -0.30), (0.020, -0.18), (0.042, -0.08), (0.072, -0.020), (0.103, -0.012), (0.124, -0.050), (0.128, -0.12), (0.120, -0.22), (0.104, -0.31), (0.098, -0.375), (0.108, -0.415), (0.130, -0.420), (0.142, -0.395), (0.132, -0.372)]
    cols = 4
    front, back = [], []
    for j, (d, z) in enumerate(line):
        a, b = line[max(j - 1, 0)], line[min(j + 1, len(line) - 1)]
        t = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        nrm = Vector((t.y, -t.x))
        s = j / (len(line) - 1)
        for i in range(cols):
            u = i / (cols - 1) * 2 - 1
            wide = w * (1.0 - 0.06 * s * (1 + math.sin(i * 2.1 + j)))
            zz = z + 0.085 * u * min(1.0, max(0.0, (j - 2) / 3)) - (0.03 * (1 - u * u) + 0.018 * math.sin(i * 2.7 + 1.0)) * (s if j > 5 else 0.0)
            dd = d + 0.010 * math.sin(u * 2.4 + 0.6 * j) * min(1.0, j / 4)
            c = Vector((u * wide + 0.02 * s, dd, zz))
            c.y = max(c.y, 0.012)
            front.append(c)
            back.append(c + Vector((0, nrm.x, nrm.y)) * -0.009)
    m = len(front)
    faces, paints = [], []
    for j in range(len(line) - 1):
        for i in range(cols - 1):
            c = j * cols + i
            faces += [[c, c + 1, c + cols + 1, c + cols], [m + c, m + c + cols, m + c + cols + 1, m + c + 1]]
            # `back` was against the wall: past the fold it is the side one sees.
            paints += ["paper", "paper_back"]
    rim = list(range(cols)) + [(j + 1) * cols + cols - 1 for j in range(len(line) - 1)] + [(len(line) - 1) * cols + i for i in range(cols - 2, -1, -1)] + [j * cols for j in range(len(line) - 2, 0, -1)]
    for i in range(len(rim)):
        a, b = rim[i], rim[(i + 1) % len(rim)]
        faces.append([a, b, m + b, m + a])
        paints.append("paper_low")
    p.add(front + back, faces, paints)
    return p


def trunk_hang():
    """A run of white cable trunking off its screws: one half still along the top of the wall, the other swung down from
    where it snapped, its lid off and the cables out of it."""
    p = Piece(22)
    w, d = 0.070, 0.044

    def trough(a, b, lid):
        """From a to b (x, out, up), the open side out: a back, two lips, and its lid or none."""
        a, b = Vector(a), Vector(b)
        t = (b - a).normalized()
        o = Vector((0, 1, 0))
        u = o.cross(t).normalized()
        if u.z < 0:
            u = -u
        for s0, s1, o0, o1, paint in ((-1, 1, 0.0, 0.010, "pvc_low"), (0.78, 1.0, 0.010, d, "pvc"), (-1.0, -0.78, 0.010, d, "pvc")):
            p.loft([[q + u * s * w / 2 + o * k for s, k in ((s0, o0), (s1, o0), (s1, o1), (s0, o1))] for q in (a, b)], paint)
        if lid:
            p.loft([[q + u * s * w * 0.55 + o * k for s, k in ((-1, d), (1, d), (1, d + 0.010), (-1, d + 0.010))] for q in (a, a.lerp(b, lid))], "pvc")

    trough((-0.62, 0.002, 0.26), (0.02, 0.002, 0.26), 0.72)
    trough((0.045, 0.012, 0.235), (0.47, 0.030, -0.205), 0.0)
    # The lid of that half, hanging by its end.
    p.bar([(0.440, 0.088, -0.150), (0.475, 0.098, -0.245), (0.530, 0.092, -0.330)], 0.074, 0.011, "pvc", (0.8, 0.0, 0.5))
    # The cables: across the break, down the trough, and out at its end.
    p.tube([(-0.17, 0.030, 0.268), (0.0, 0.034, 0.262), (0.055, 0.060, 0.205), (0.115, 0.050, 0.140), (0.40, 0.050, -0.135), (0.455, 0.075, -0.250), (0.42, 0.090, -0.345)], 0.011, "file_low", 5)
    p.tube([(-0.17, 0.028, 0.246), (-0.02, 0.040, 0.235), (0.03, 0.085, 0.120), (0.10, 0.095, 0.040), (0.17, 0.070, 0.055), (0.22, 0.045, 0.035)], 0.011, "rust", 5)
    # Two of its holes' plugs, left in the wall, with the paint gone round them.
    for x, z in ((0.27, 0.262), (0.55, 0.258)):
        p.slab(shard(p, 0.040, 7), 0.006, Matrix.Translation((x, 0.008, z)) @ Matrix.Rotation(math.pi / 2, 4, "X"), "crumb", "crumb", "crumb")
        p.tube([(x, 0.006, z), (x, 0.034, z)], 0.010, "rust", 5)
    return p


# --- on the floor, against a wall -----------------------------------------------------------------------------------------

def shard(p, size, cut=6):
    n = cut
    a0 = p.r.random() * TAU
    return [(math.cos(a0 + TAU * i / n + p.r.uniform(-0.3, 0.3)) * size * p.r.uniform(0.7, 1.15), math.sin(a0 + TAU * i / n + p.r.uniform(-0.3, 0.3)) * size * p.r.uniform(0.6, 1.0)) for i in range(n)]


def crumbs(p, n, wide, deep, paint):
    for _ in range(n):
        s = p.r.uniform(0.010, 0.022)
        x, y = p.r.uniform(-wide, wide), p.r.uniform(0.05, deep - 0.025)
        g = p.r.random() * TAU
        q = [Vector((x + math.cos(g + TAU * i / 4) * s, y + math.sin(g + TAU * i / 4) * s, 0.0)) for i in range(4)]
        top = [v.lerp(Vector((x, y, 0)), 0.45) + Vector((0, 0, s * p.r.uniform(0.7, 1.1))) for v in q]
        p.loft([q, top], paint, (True, True))


def rest(p, start):
    """What was added since `start`, put down on the floor and off the wall."""
    vs = p.v[start:]
    low, back = min(v.z for v in vs), min(v.y for v in vs)
    for v in vs:
        v.z -= low
        v.y -= min(0.0, back - 0.004)


def tile_heap():
    """Floor tiles come up and pushed into a heap at the foot of a wall: broken, the screed still on their backs."""
    p = Piece(18)
    lay = [(-0.32, 0.115, 0.004, 0.12, 0.03, 0.0), (-0.05, 0.110, 0.004, 0.14, 0.05, -0.04), (0.26, 0.112, 0.004, 0.125, 0.02, 0.05), (-0.18, 0.095, 0.026, 0.13, 0.20, 0.10),
           (0.10, 0.100, 0.028, 0.135, 0.26, -0.09), (0.37, 0.080, 0.024, 0.090, 0.32, 0.12), (-0.02, 0.080, 0.056, 0.115, 0.46, 0.08), (-0.26, 0.070, 0.050, 0.100, 0.52, -0.12), (0.18, 0.066, 0.062, 0.100, 0.60, 0.14)]
    for k, (x, y, z, size, rx, ry) in enumerate(lay):
        n0 = len(p.v)
        p.slab(shard(p, size, 5 + k % 2), 0.016, place(x, y, z, -rx, ry, p.r.uniform(-0.5, 0.5)), "lino", "screed", "lino_low")
        vs = p.v[n0:]
        low = min(v.z for v in vs)
        dy = max(0.0, 0.004 - min(v.y for v in vs)) - max(0.0, max(v.y for v in vs) - 0.215)
        for v in vs:
            v.y = max(0.003, min(0.218, v.y + dy))
            v.z += max(0.0, 0.0 - low) if k > 2 else -low
            v.z = min(v.z, 0.149)
    # Two standing nearly upright at the wall, behind the rest.
    for x, g in ((-0.10, 0.3), (0.13, -0.2)):
        p.slab([(-0.10, 0.0), (0.095, 0.0), (0.115, 0.080), (0.045, 0.144), (-0.045, 0.126), (-0.11, 0.065)], 0.016, place(x, 0.050, 0.004, math.radians(105), 0, 0) @ Matrix.Rotation(g * 0.1, 4, "Z"), "screed", "lino", "lino_low")
    crumbs(p, 8, 0.44, 0.21, "lino_low")
    return p


def fallen_panel():
    """The ceiling panel that came down: two broken halves one on the other, a corner, and the rail it fell with."""
    p = Piece(19)
    p.slab([(-0.42, 0.012), (-0.03, 0.010), (0.015, 0.060), (-0.030, 0.100), (0.020, 0.150), (-0.010, 0.214), (-0.41, 0.208), (-0.435, 0.150)], 0.024, place(0, 0, 0.0005), "tile", "tile_back", "crumb")
    p.slab([(-0.16, 0.0), (0.15, 0.0), (0.22, 0.040), (0.195, 0.095), (0.225, 0.140), (0.165, 0.205), (-0.02, 0.212), (-0.08, 0.165), (-0.140, 0.178)], 0.024, place(0.14, 0.215, 0.014, math.radians(143), 0, 0) @ Matrix.Rotation(0.06, 4, "Z"), "tile_back", "tile", "crumb")
    p.slab([(-0.08, -0.06), (0.06, -0.07), (0.085, 0.025), (0.01, 0.065), (-0.065, 0.035)], 0.024, place(0.46, 0.115, 0.0005, 0, 0, 0.7), "tile", "tile_back", "crumb")
    p.bar([(-0.52, 0.165, 0.034), (-0.28, 0.150, 0.034), (-0.10, 0.135, 0.036), (0.02, 0.150, 0.054)], 0.034, 0.016, "tee", (0, 1, 0))
    crumbs(p, 8, 0.48, 0.21, "crumb")
    return p


def sheet_of(p, line, half, thick, top, under, edge, cols=3, bow=0.0):
    """A bent sheet: `line` its middle (out, up) from the wall outwards, `half` its half width along the wall at each point."""
    front, back = [], []
    for j, (y, z) in enumerate(line):
        a, b = line[max(j - 1, 0)], line[min(j + 1, len(line) - 1)]
        t = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        nrm = Vector((-t.y, t.x))
        for i in range(cols):
            u = i / (cols - 1) * 2 - 1
            h = half[j] if isinstance(half, list) else half
            c = Vector((u * h + bow * p.r.uniform(-1, 1), y, z))
            front.append(c + Vector((0, nrm.x, nrm.y)) * thick / 2)
            back.append(c - Vector((0, nrm.x, nrm.y)) * thick / 2)
    m = len(front)
    faces, paints = [], []
    for j in range(len(line) - 1):
        for i in range(cols - 1):
            c = j * cols + i
            faces += [[c, c + 1, c + cols + 1, c + cols], [m + c, m + c + cols, m + c + cols + 1, m + c + 1]]
            paints += [top, under]
    rim = list(range(cols)) + [(j + 1) * cols + cols - 1 for j in range(len(line) - 1)] + [(len(line) - 1) * cols + i for i in range(cols - 2, -1, -1)] + [j * cols for j in range(len(line) - 2, 0, -1)]
    for i in range(len(rim)):
        a, b = rim[i], rim[(i + 1) % len(rim)]
        faces.append([a, b, m + b, m + a])
        paints.append(edge)
    p.add(front + back, faces, paints)


def carpet_curl():
    """The carpet's edge let go of the floor along a wall and rolled over on itself: its pale backing up, the grey screed
    bare where it lay."""
    p = Piece(23)
    p.slab(p.ragged([(-0.56, 0.006), (0.55, 0.006), (0.60, 0.150), (0.30, 0.214), (-0.36, 0.214), (-0.60, 0.120)], 0.12, 0.008), 0.004, place(0, 0, 0.0), "screed", "screed", "screed")
    # From the room's side it runs to the wall, up, over and down again; higher at one end than the other.
    rows = 8
    cols = 6
    top, low = [], []
    for j in range(rows):
        s = j / (rows - 1)
        for i in range(cols):
            u = i / (cols - 1) * 2 - 1
            g = -0.25 + s * (4.0 - 1.2 * u)
            r = 0.050 - 0.016 * u + 0.003 * math.sin(i * 2.1)
            y = 0.112 + 0.012 * math.sin(i * 1.7) - math.sin(g) * r * 1.35
            z = 0.010 + r - math.cos(g) * r
            x = u * (0.50 - 0.05 * s) + 0.02 * math.sin(j * 1.1)
            c = Vector((x, max(0.012, min(0.212, y)), z))
            top.append(c)
            low.append(c + Vector((0, math.sin(g) * 0.011, math.cos(g) * 0.011)))
    m = len(top)
    faces, paints = [], []
    for j in range(rows - 1):
        for i in range(cols - 1):
            c = j * cols + i
            faces += [[c, c + 1, c + cols + 1, c + cols], [m + c, m + c + cols, m + c + cols + 1, m + c + 1]]
            paints += ["carpet_back", "carpet"]
    rim = list(range(cols)) + [(j + 1) * cols + cols - 1 for j in range(rows - 1)] + [(rows - 1) * cols + i for i in range(cols - 2, -1, -1)] + [j * cols for j in range(rows - 2, 0, -1)]
    for i in range(len(rim)):
        a, b = rim[i], rim[(i + 1) % len(rim)]
        faces.append([a, b, m + b, m + a])
        paints.append("carpet")
    p.add(top + low, faces, paints)
    crumbs(p, 4, 0.5, 0.21, "screed")
    return p


def paper_roll():
    """A roll of wallpaper come off its wall and lying at the foot of it, its end run out over the floor, pale side up; a
    torn piece beside it."""
    p = Piece(24)
    r, half = 0.056, 0.27
    at = Matrix.Translation((-0.12, 0.066, r + 0.002)) @ Matrix.Rotation(0.02, 4, "Z")
    n = 11
    p.loft([[at @ Vector((x, math.cos(TAU * i / n) * r, math.sin(TAU * i / n) * r)) for i in range(n)] for x in (-half, half)], "paper", (False, False))
    for s in (-1, 1):
        # Its ends: rings of paper, a dark hole in the middle.
        rad = [1.0, 0.74, 0.52, 0.30]
        for k in range(3):
            pts = [at @ Vector((s * (half - 0.006 * k), math.cos(TAU * i / n) * r * q, math.sin(TAU * i / n) * r * q)) for q in rad[k:k + 2] for i in range(n)]
            p.add(pts, [[i, (i + 1) % n, n + (i + 1) % n, n + i][::s] for i in range(n)], ["paper_back", "paper_low", "paper_back"][k])
        p.add([at @ Vector((s * (half - 0.02), math.cos(TAU * i / n) * r * 0.32, math.sin(TAU * i / n) * r * 0.32)) for i in range(n)], [list(range(n))[::s]], "void_beam")
    k0 = len(p.v)
    sheet_of(p, [(0.066, 0.119), (0.105, 0.112), (0.130, 0.080), (0.142, 0.036), (0.168, 0.012), (0.204, 0.012)], [half, half, half, half * 0.98, half * 0.95, half * 0.80], 0.009, "paper_back", "paper", "paper_low", 5, 0.004)
    for v in p.v[k0:]:
        v.x -= 0.12
    # The torn piece, bent like a tile.
    k0 = len(p.v)
    sheet_of(p, [(0.030, 0.012), (0.062, 0.060), (0.110, 0.074), (0.160, 0.050), (0.200, 0.010)], [0.10, 0.14, 0.13, 0.11, 0.05], 0.009, "paper_back", "paper", "paper_low", 4, 0.012)
    for v in p.v[k0:]:
        v.x += 0.36
    return p


def paper_spill():
    """What an office has most of, let fall at the foot of a wall: a slumped stack of blank sheets, a file burst open on
    it, and the loose ones slid out over each other."""
    p = Piece(25)
    # Loose sheets first, flat, each a hair higher than the last.
    for k, (x, y, g) in enumerate(((-0.43, 0.105, 0.10), (-0.30, 0.110, -0.06), (0.42, 0.105, 0.05), (0.28, 0.112, -0.09), (-0.16, 0.112, 0.03))):
        a, b = 0.148, 0.088
        p.slab([(-a, -b), (a, -b), (a, b), (-a, b)], 0.0035, place(x, y, 0.002 + 0.0045 * k, 0, 0, g), "sheet", "sheet", "sheet_low")
    # The stack: three thick slips of it, each slid further than the one below.
    for k, (x, y, g, h) in enumerate(((0.05, 0.102, 0.02, 0.034), (0.085, 0.106, -0.05, 0.026), (0.140, 0.100, 0.07, 0.020))):
        z = (0.020, 0.0545, 0.081)[k]
        p.slab([(-0.148, -0.090), (0.148, -0.090), (0.148, 0.090), (-0.148, 0.090)], h, place(x, y, z, 0, 0.03 * k, g), "sheet", "sheet", "sheet_low" if k % 2 else "sheet")
    # The file: its spine to the wall, one cover down on the stack, the other up, and a wad half out of it.
    p.slab([(-0.155, 0.0), (0.155, 0.0), (0.155, 0.175), (-0.155, 0.175)], 0.010, place(-0.235, 0.032, 0.022, math.radians(5), 0, -0.05), "file", "file", "file_low")
    p.slab([(-0.155, 0.0), (0.155, 0.0), (0.155, 0.115), (-0.155, 0.115)], 0.010, place(-0.230, 0.036, 0.022, math.radians(96), 0, -0.05), "file", "file_low", "file_low")
    p.slab([(-0.140, 0.0), (0.140, 0.0), (0.140, 0.155), (-0.140, 0.155)], 0.026, place(-0.215, 0.046, 0.050, math.radians(9), 0, -0.10), "sheet", "sheet", "sheet_low")
    # One sheet stood up against the wall, one crumpled.
    p.slab([(-0.10, 0.0), (0.09, 0.0), (0.10, 0.125), (-0.08, 0.132)], 0.004, place(0.40, 0.045, 0.012, math.radians(107), 0, 0.03), "sheet", "sheet", "sheet_low")
    c = Vector((0.505, 0.150, 0.036))
    rings = [[c + Vector((math.cos(TAU * i / 6 + k * 0.4) * q * p.r.uniform(0.75, 1.15), math.sin(TAU * i / 6 + k * 0.4) * q * p.r.uniform(0.75, 1.15), z)) for i in range(6)] for k, (q, z) in enumerate(((0.016, -0.034), (0.042, -0.014), (0.040, 0.014), (0.015, 0.034)))]
    p.loft(rings, "sheet")
    return p


PIECES = {
    "open_tile": (open_tile, "ceiling"), "panel_hang": (panel_hang, "ceiling"), "cable_loop": (cable_loop, "ceiling"), "light_hang": (light_hang, "ceiling"), "pipe_burst": (pipe_burst, "ceiling"),
    "plaster_lath": (plaster_lath, "wall"), "paper_sheet": (paper_sheet, "wall"), "tile_heap": (tile_heap, "floor"), "fallen_panel": (fallen_panel, "floor"),
    # An office's: only in the Annex.
    "grille_hang": (grille_hang, "ceiling"), "wool_hang": (wool_hang, "ceiling"), "trunk_hang": (trunk_hang, "wall"), "carpet_curl": (carpet_curl, "floor"),
    "paper_roll": (paper_roll, "floor"), "paper_spill": (paper_spill, "floor"),
}
# How far each kind may reach: down from the ceiling, out of a wall, and up and out on the floor.
CEILING_DOWN, WALL_OUT, FLOOR_UP, FLOOR_OUT = 0.55, 0.155, 0.15, 0.22


def plane(sc, name, pts, paint):
    me = bpy.data.meshes.new(name)
    me.from_pydata(pts, [], [[0, 1, 2, 3]])
    ob = bpy.data.objects.new(name, me)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*paint, 1)
    me.materials.append(m)
    sc.collection.objects.link(ob)


def shots(ob, kind, folder):
    """Two pictures: from one side as a player sees it, and from the other side closer."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 28
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 760, 560
    sc.view_settings.view_transform = "Standard"
    if kind == "ceiling":
        plane(sc, "ceiling", [(-3, -3, 0.001), (3, -3, 0.001), (3, 3, 0.001), (-3, 3, 0.001)], (0.50, 0.50, 0.44))
    else:
        plane(sc, "wall", [(-3, 0.001, -3), (3, 0.001, -3), (3, 0.001, 3), (-3, 0.001, 3)], (0.36, 0.42, 0.36))
    if kind == "floor":
        plane(sc, "floor", [(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], (0.42, 0.42, 0.34))
    for loc, energy in (((0.9, -1.5, -1.2 if kind == "ceiling" else 1.4), 34), ((-1.3, -0.9, -0.5 if kind == "ceiling" else 0.6), 9)):
        la = bpy.data.lights.new("l", "AREA")
        la.energy, la.size = energy, 0.6
        lo = bpy.data.objects.new("l", la)
        lo.location = loc
        lo.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(lo)
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.17, 0.18, 1)
    a, b = [Vector([f(v.co[i] for v in ob.data.vertices) for i in range(3)]) for f in (min, max)]
    mid, size = (a + b) / 2, max((b - a).x, (b - a).z * 1.25, (b - a).y)
    ways = {"ceiling": ((-0.55, -1.0, -0.62), (0.95, 0.62, -0.42)), "wall": ((-0.75, -1.0, -0.25), (1.0, -0.55, 0.35)), "floor": ((-0.55, -1.0, 0.75), (0.95, -0.75, 0.35))}[kind]
    for i, way in enumerate(ways):
        cam = bpy.data.cameras.new("c")
        cam.lens = 50
        co = bpy.data.objects.new("c", cam)
        co.location = mid + Vector(way).normalized() * size * (2.0 if i == 0 else 1.9)
        co.rotation_euler = (mid - co.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(co)
        sc.camera = co
        sc.render.filepath = os.path.join(folder, f"{ob.name}_{'ab'[i]}.png")
        bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else list(PIECES)
    folder = args[args.index("--shots") + 1] if "--shots" in args else ""
    os.makedirs(OUT, exist_ok=True)
    for name in only:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        make, kind = PIECES[name]
        piece = make()
        if kind == "ceiling":
            # Nothing goes up into the ceiling: the next storey's floor is a millimetre over it.
            for v in piece.v:
                v.z = min(v.z, -0.001)
        elif kind == "wall":
            for v in piece.v:
                v.y = max(v.y, 0.001)
        else:
            for v in piece.v:
                v.y, v.z = min(max(v.y, 0.002), FLOOR_OUT - 0.001), max(v.z, 0.0)
        ob = piece.build(name)
        lo = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
        print(f"{name}: {sum(len(q.vertices) - 2 for q in ob.data.polygons)} triangles, x {lo[0]:.3f}..{hi[0]:.3f}, out {-hi[1]:.3f}..{-lo[1]:.3f}, up {lo[2]:.3f}..{hi[2]:.3f}")
        if kind == "ceiling":
            assert hi[2] <= 0.001 and lo[2] >= -CEILING_DOWN, name
        elif kind == "wall":
            assert hi[1] <= 0.001 and -lo[1] <= WALL_OUT, name
        else:
            assert hi[1] <= 0.001 and -lo[1] <= FLOOR_OUT and lo[2] >= -0.001 and hi[2] <= FLOOR_UP, name
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True, export_texcoords=False, export_animations=False, export_vertex_color="ACTIVE")
        if folder:
            shots(ob, kind, folder)


main()
