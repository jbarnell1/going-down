"""Shapes, wear and baking for the hand-built hospital furniture (build_clinic.py).

Everything is made from numbers: no source models, no pictures, nothing random without a fixed seed.
Blender axes: Z up, a piece's front looks along -Y (glTF and Godot +Z). Metres.

A piece is one mesh. Every part is given a paint (PAINTS); bake() works each paint's colour out per texel (its own
unevenness, chipped edges, grime near the floor, the shade in corners and under things) and writes it into one small
picture, so the game draws the piece with one plain material.
"""
import math
import os
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

# name: (colour sRGB hex, unevenness, chipped edges 0..1, what shows where it is chipped, grime 0..1), and for things
# that stand outdoors a sixth, optional: {"moss": (hex, how much 0..1), "grain": how the noise is stretched (x, y, z),
# "runs": how the grime's runs are (stretched down a wall unless told otherwise; the same three ways, they are blotches)}.
PAINTS = {
    "enamel": ("#cfd3c6", 0.05, 0.55, "#5b4a3c", 0.55),
    "enamel_green": ("#9fb3a0", 0.06, 0.60, "#5a4a3d", 0.55),
    "enamel_dark": ("#64766c", 0.07, 0.55, "#2f2b27", 0.45),
    "chrome": ("#a9b0b2", 0.10, 0.25, "#6b4a33", 0.40),
    "steel": ("#868f91", 0.10, 0.35, "#6b4a33", 0.45),
    "steel_dark": ("#4c5355", 0.10, 0.30, "#8a8f90", 0.30),
    "leg": ("#6b7577", 0.08, 0.30, "#a9b0b2", 0.20),
    "rubber": ("#26292a", 0.12, 0.0, "#26292a", 0.35),
    "lino": ("#47574f", 0.12, 0.35, "#8b8a78", 0.30),
    "vinyl": ("#47695f", 0.09, 0.30, "#a89a78", 0.35),
    "vinyl_dark": ("#2f3f3c", 0.09, 0.25, "#8d8168", 0.30),
    "sheet": ("#dcdccf", 0.05, 0.0, "#dcdccf", 0.35),
    "pillow": ("#e6e5da", 0.05, 0.0, "#e6e5da", 0.25),
    "blanket": ("#83a69b", 0.10, 0.0, "#83a69b", 0.30),
    "ticking": ("#9a9a8a", 0.10, 0.0, "#9a9a8a", 0.55),
    "strap": ("#6b4a33", 0.12, 0.30, "#a58b62", 0.25),
    "inside": ("#6d776f", 0.06, 0.0, "#6d776f", 0.45),
    "paper": ("#d9d3bd", 0.05, 0.0, "#d9d3bd", 0.15),
    "ink": ("#3a3a38", 0.05, 0.0, "#3a3a38", 0.0),
    "amber": ("#5e3517", 0.12, 0.0, "#5e3517", 0.10),
    "glass_green": ("#4c6b52", 0.12, 0.0, "#4c6b52", 0.10),
    "porcelain": ("#e2e1d8", 0.03, 0.0, "#e2e1d8", 0.10),
    "red": ("#8c2f26", 0.08, 0.30, "#5b4a3c", 0.20),
}


# Paints that give off light: {name: vertex alpha}, the lower the brighter (client/annex_shade.gdshader); or a whole
# vertex colour, for a floor whose shader reads more from it (client/playroom_shade.gdshader).
GLOWS = {}


def lin(hexs):
    out = []
    for i in (1, 3, 5):
        c = int(hexs[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


class Piece:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.paints = []
        self.rng = random.Random("clinic:" + name)

    def _mat(self, paint):
        if paint not in PAINTS:
            raise KeyError(paint)
        if paint not in self.paints:
            self.paints.append(paint)
        return self.paints.index(paint)

    def add(self, verts, faces, paint, smooth=False, xf=None):
        """Raw geometry. Faces wind counter-clockwise seen from outside."""
        m = self._mat(paint)
        vs = [self.bm.verts.new(xf @ Vector(v) if xf else Vector(v)) for v in verts]
        for f in faces:
            face = self.bm.faces.new([vs[i] for i in f])
            face.material_index = m
            face.smooth = smooth
        return vs

    # -- hard parts -----------------------------------------------------------------------------

    def box(self, c, s, paint, bevel=0.0, seg=1, xf=None, smooth=False):
        """A box centred on c with edges s, its edges rounded by bevel."""
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1.0)
        bmesh.ops.scale(t, vec=Vector(s), verts=t.verts)
        if bevel > 0.0:
            b = min(bevel, min(s) * 0.49)
            bmesh.ops.bevel(t, geom=list(t.edges), offset=b, segments=seg, profile=0.5, affect="EDGES")
        bmesh.ops.translate(t, vec=Vector(c), verts=t.verts)
        self._take(t, paint, smooth, xf)

    def slab(self, a, b, paint, bevel=0.0, seg=1, xf=None):
        """A box from corner a to corner b."""
        a, b = Vector(a), Vector(b)
        self.box((a + b) / 2, [abs(b[i] - a[i]) for i in range(3)], paint, bevel, seg, xf)

    def _take(self, t, paint, smooth, xf):
        t.verts.index_update()
        self.add([v.co.copy() for v in t.verts], [[v.index for v in f.verts] for f in t.faces], paint, smooth, xf)
        t.free()

    def tube(self, pts, r, paint, seg=8, bend=0.0, bends=4, closed=False, caps=True, xf=None):
        """A round tube along pts, its corners bent to radius `bend`."""
        path = round_path([Vector(p) for p in pts], bend, bends, closed) if bend > 0.0 else [Vector(p) for p in pts]
        n = len(path)
        if isinstance(r, (list, tuple)) and len(r) != n:
            # A thickness per given point, on a bent tube: run evenly along its length.
            def runs(q):
                out = [0.0]
                for i in range(1, len(q)):
                    out.append(out[-1] + (Vector(q[i]) - Vector(q[i - 1])).length)
                return [v / out[-1] for v in out]
            r = [float(v) for v in np.interp(runs(path), runs(pts), r)]
        tang = []
        for i in range(n):
            if closed:
                d = path[(i + 1) % n] - path[i - 1]
            else:
                d = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]
            tang.append(d.normalized())
        ref = Vector((0, 0, 1)) if abs(tang[0].z) < 0.9 else Vector((1, 0, 0))
        u = tang[0].cross(ref).normalized()
        verts, faces = [], []
        for i in range(n):
            if i:
                u = (tang[i - 1].rotation_difference(tang[i]) @ u)
                u = (u - tang[i] * u.dot(tang[i])).normalized()
            w = tang[i].cross(u)
            rr = r[i] if isinstance(r, (list, tuple)) else r
            for k in range(seg):
                a = 2 * math.pi * k / seg
                verts.append(path[i] + (u * math.cos(a) + w * math.sin(a)) * rr)
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            for k in range(seg):
                l = (k + 1) % seg
                faces.append((i * seg + k, i * seg + l, j * seg + l, j * seg + k))
        if caps and not closed:
            faces.append(tuple(reversed(range(seg))))
            faces.append(tuple((n - 1) * seg + k for k in range(seg)))
        self.add(verts, faces, paint, True, xf)

    def lathe(self, prof, paint, seg=12, xf=None, smooth=True, caps=True):
        """prof: (radius, height) from the bottom up, turned about Z. An end that is not on the axis is closed flat, unless
        caps is False (a rim, a label: closed, its lid would lie in the way of what is inside it)."""
        verts, faces, rows = [], [], []
        for r, z in prof:
            if r <= 1e-6:
                rows.append([len(verts)])
                verts.append((0, 0, z))
            else:
                rows.append(list(range(len(verts), len(verts) + seg)))
                verts += [(r * math.cos(2 * math.pi * k / seg), r * math.sin(2 * math.pi * k / seg), z) for k in range(seg)]
        for a, b in zip(rows, rows[1:]):
            for k in range(seg):
                l = (k + 1) % seg
                if len(a) == 1 and len(b) > 1:
                    faces.append((a[0], b[l], b[k]))
                elif len(b) == 1 and len(a) > 1:
                    faces.append((a[k], a[l], b[0]))
                elif len(a) > 1:
                    faces.append((a[k], a[l], b[l], b[k]))
        if caps and len(rows[0]) > 1:
            faces.append(tuple(reversed(rows[0])))
        if caps and len(rows[-1]) > 1:
            faces.append(tuple(rows[-1]))
        self.add(verts, faces, paint, smooth, xf)

    def ring(self, c, axis, R, r, paint, seg=24, sides=6, flat=1.0):
        """A ring about axis; flat squashes its section along the axis."""
        q = Vector((0, 0, 1)).rotation_difference(Vector(axis).normalized()).to_matrix().to_4x4()
        xf = Matrix.Translation(Vector(c)) @ q
        verts, faces = [], []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            for k in range(sides):
                b = 2 * math.pi * k / sides
                rr = R + r * math.cos(b)
                verts.append((rr * math.cos(a), rr * math.sin(a), r * flat * math.sin(b)))
        for i in range(seg):
            j = (i + 1) % seg
            for k in range(sides):
                l = (k + 1) % sides
                faces.append((i * sides + k, j * sides + k, j * sides + l, i * sides + l))
        self.add(verts, faces, paint, True, xf)

    def castor(self, x, y, r, top, paint="steel", turn=0.0, width=0.026):
        """A swivel castor standing on the floor, its stem up to `top`."""
        R = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z")
        off = r * 0.42
        wheel = R @ Matrix.Translation((0, off, r)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
        h = width / 2
        self.lathe([(r * 0.86, -h), (r, -h * 0.55), (r, h * 0.55), (r * 0.86, h)], "rubber", 14, wheel)
        self.lathe([(r * 0.42, -h * 1.12), (r * 0.42, h * 1.12)], "steel", 10, wheel, False)
        for s in (-1, 1):
            self.slab((s * (h + 0.005) - 0.003, off - 0.012, r * 0.75), (s * (h + 0.005) + 0.003, off + 0.012, r * 2.2), paint, xf=R)
            self.slab((s * (h + 0.005) - 0.003, -0.014, r * 2.0), (s * (h + 0.005) + 0.003, off + 0.012, r * 2.28), paint, xf=R)
        self.box((0, off * 0.45, r * 2.28), (width + 0.02, off + 0.036, 0.008), paint, xf=R)
        self.lathe([(0.013, r * 2.28), (0.013, top)], "chrome", 8, R)

    def pull(self, c, w, paint="chrome", out=0.03, r=0.006):
        """A bow handle on a face looking along -Y, w wide."""
        x, y, z = c
        self.tube([(x - w / 2, y, z), (x - w / 2, y - out, z), (x + w / 2, y - out, z), (x + w / 2, y, z)], r, paint, 6, 0.014, 3)

    def card(self, c, w=0.075, h=0.034):
        """A label holder with its card, on a face looking along -Y."""
        x, y, z = c
        self.box((x, y - 0.002, z), (w, 0.005, h), "chrome")
        self.box((x, y - 0.005, z), (w - 0.012, 0.002, h - 0.010), "paper")
        self.box((x - w * 0.06, y - 0.0065, z + 0.003), (w * 0.58, 0.001, 0.004), "ink")

    def tray_front(self, x0, x1, z0, z1, y, paint, lip=0.014, bead=True):
        """A pressed steel front on a face at y looking along -Y: a raised border round a sunk middle."""
        t = 0.018
        self.slab((x0, y - t, z0), (x1, y, z1), paint, 0.005)
        ix0, ix1, iz0, iz1 = x0 + 0.03, x1 - 0.03, z0 + 0.026, z1 - 0.026
        if bead and ix1 - ix0 > 0.05 and iz1 - iz0 > 0.03:
            f = y - t
            o = [(ix0, f - 0.0004, iz0), (ix1, f - 0.0004, iz0), (ix1, f - 0.0004, iz1), (ix0, f - 0.0004, iz1)]
            i = [(ix0 + lip, f + 0.007, iz0 + lip), (ix1 - lip, f + 0.007, iz0 + lip), (ix1 - lip, f + 0.007, iz1 - lip), (ix0 + lip, f + 0.007, iz1 - lip)]
            # The sunk middle is drawn as a raised bead round it, so nothing has to be cut out of the front.
            b = [(p[0], f - 0.006, p[2]) for p in o]
            self.tube(b, 0.0045, paint, 5, 0.02, 3, closed=True)
            del i

    # -- soft parts -----------------------------------------------------------------------------

    def loft(self, sections, paint, smooth=True, caps=True, xf=None):
        """Closed rings of equal length, joined in order; each ring counter-clockwise seen from its start side."""
        k = len(sections[0])
        verts = [v for s in sections for v in s]
        faces = []
        for i in range(len(sections) - 1):
            for a in range(k):
                b = (a + 1) % k
                faces.append((i * k + a, i * k + b, (i + 1) * k + b, (i + 1) * k + a))
        if caps:
            faces.append(tuple(reversed(range(k))))
            faces.append(tuple((len(sections) - 1) * k + a for a in range(k)))
        self.add(verts, faces, paint, smooth, xf)

    def pillow(self, size, paint, n=(12, 14), puff=0.42, xf=None, dents=0.0, seed=0):
        """A stuffed cushion centred on the origin: fat in the middle, thin at its seam, its corners drawn in."""
        sx, sy, sz = size
        rnd = random.Random("%s:%d" % (self.name, seed))
        lumps = [(rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), rnd.uniform(0.25, 0.5), rnd.uniform(-1, 1)) for _ in range(6)]
        nx, ny = n
        verts, faces = [], []

        def at(i, j, side):
            u, v = 2 * i / nx - 1, 2 * j / ny - 1
            pinch = 1.0 - 0.07 * (1 - u * u) * abs(v) ** 6 - 0.07 * (1 - v * v) * abs(u) ** 6
            h = ((1 - abs(u) ** 3.2) * (1 - abs(v) ** 3.2)) ** puff
            d = sum(a * math.exp(-((u - x) ** 2 + (v - y) ** 2) / (r * r)) for x, y, r, a in lumps) * dents
            return (u * sx / 2 * pinch, v * sy / 2 * pinch, side * sz / 2 * h * (1.0 + (d if side > 0 else 0.0)))
        top = {}
        bot = {}
        for i in range(nx + 1):
            for j in range(ny + 1):
                edge = i in (0, nx) or j in (0, ny)
                top[i, j] = len(verts)
                verts.append(at(i, j, 1))
                if edge:
                    bot[i, j] = top[i, j]
                else:
                    bot[i, j] = len(verts)
                    verts.append(at(i, j, -1))
        for i in range(nx):
            for j in range(ny):
                faces.append((top[i, j], top[i + 1, j], top[i + 1, j + 1], top[i, j + 1]))
                faces.append((bot[i, j], bot[i, j + 1], bot[i + 1, j + 1], bot[i + 1, j]))
        self.add(verts, faces, paint, True, xf)


def round_path(p, r, n, closed):
    out = []
    m = len(p)
    for i in range(m):
        if not closed and i in (0, m - 1):
            out.append(p[i])
            continue
        a, b, c = p[i - 1], p[i], p[(i + 1) % m]
        d1, d2 = (a - b), (c - b)
        l1, l2 = d1.length, d2.length
        d1.normalize()
        d2.normalize()
        ang = d1.angle(d2)
        if ang > math.pi - 0.05:
            out.append(b)
            continue
        t = min(r / math.tan(ang / 2), l1 * 0.49, l2 * 0.49)
        rr = t * math.tan(ang / 2)
        mid = (d1 + d2).normalized()
        cen = b + mid * (rr / math.sin(ang / 2))
        s, e = b + d1 * t - cen, b + d2 * t - cen
        for k in range(n + 1):
            out.append(cen + s.normalized().slerp(e.normalized(), k / n).normalized() * rr)
    return out


def rounded(w, h, r, n=3):
    """A rounded rectangle, counter-clockwise, as (a, b) pairs centred on 0."""
    r = min(r, w / 2 * 0.98, h / 2 * 0.98)
    out = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            out.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return out


# --- finishing ---------------------------------------------------------------------------------------


def finish(piece, size=None, centre=True):
    """The piece as one object, its lowest point on the floor, centred, stretched the last little to `size` (x, y, z)."""
    bm = piece.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(piece.name)
    bm.to_mesh(me)
    bm.free()
    lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
    hi = Vector([max(v.co[i] for v in me.vertices) for i in range(3)])
    raw = hi - lo
    c = (lo + hi) / 2
    if size:
        for i in range(3):
            k = size[i] / raw[i]
            if not 0.93 <= k <= 1.07:
                raise SystemExit("%s: axis %d is %.3f m, wants %.3f" % (piece.name, i, raw[i], size[i]))
    for v in me.vertices:
        p = v.co.copy()
        if centre:
            p -= Vector((c.x, c.y, lo.z))
        if size:
            p = Vector([p[i] * size[i] / raw[i] for i in range(3)])
        v.co = p
    ob = bpy.data.objects.new(piece.name, me)
    bpy.context.scene.collection.objects.link(ob)
    for paint in piece.paints:
        me.materials.append(paint_material(paint))
    # What gives off light itself: written in the vertex colours' alpha (1 for none), as the Annex's shader reads it.
    if any(paint in GLOWS for paint in piece.paints):
        col = me.color_attributes.new("Glow", "FLOAT_COLOR", "CORNER")
        for p in me.polygons:
            a = GLOWS.get(piece.paints[p.material_index], 1.0)
            for i in p.loop_indices:
                col.data[i].color = a if isinstance(a, tuple) else (1.0, 1.0, 1.0, a)
        me.color_attributes.active_color = col
    return ob


def paint_material(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    base, uneven, chip, under, grime = PAINTS[name][:5]
    more = PAINTS[name][5] if len(PAINTS[name]) > 5 else {}
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new

    def math_(op, a, b=None, clamp=False):
        n = N("ShaderNodeMath")
        n.operation = op
        n.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L(v, n.inputs[i])
        return n.outputs[0]

    def noise(scale, detail=3.0, stretch=None):
        n = N("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        if stretch:
            mp = N("ShaderNodeMapping")
            mp.inputs["Scale"].default_value = stretch
            L(geo.outputs["Position"], mp.inputs["Vector"])
            L(mp.outputs[0], n.inputs["Vector"])
        else:
            L(geo.outputs["Position"], n.inputs["Vector"])
        return n.outputs[0]

    def ramp(v, a, b):
        n = N("ShaderNodeMapRange")
        n.clamp = True
        n.inputs["From Min"].default_value = a
        n.inputs["From Max"].default_value = b
        L(v, n.inputs["Value"])
        return n.outputs[0]

    def mix(f, a, b, mode="MIX"):
        n = N("ShaderNodeMix")
        n.data_type = "RGBA"
        n.blend_type = mode
        n.inputs[0].default_value = 1.0
        if isinstance(f, (int, float)):
            n.inputs[0].default_value = f
        else:
            L(f, n.inputs[0])
        for i, v in ((6, a), (7, b)):
            if isinstance(v, tuple):
                n.inputs[i].default_value = v
            else:
                L(v, n.inputs[i])
        return n.outputs[2]

    def grey(v):
        n = N("ShaderNodeCombineColor")
        for i in range(3):
            L(v, n.inputs[i])
        return n.outputs[0]

    geo = N("ShaderNodeNewGeometry")
    sep = N("ShaderNodeSeparateXYZ")
    L(geo.outputs["Position"], sep.inputs[0])
    nrm = N("ShaderNodeSeparateXYZ")
    L(geo.outputs["Normal"], nrm.inputs[0])

    col = lin(base)
    if "brick" in more:
        # Coursed brick on upright walls that stand along x or y: (the other bricks' colour, the mortar's).
        lie = N("ShaderNodeCombineXYZ")
        L(math_("ADD", sep.outputs["X"], sep.outputs["Y"]), lie.inputs[0])
        L(sep.outputs["Z"], lie.inputs[1])
        bk = N("ShaderNodeTexBrick")
        L(lie.outputs[0], bk.inputs["Vector"])
        for k, v in (("Color1", col), ("Color2", lin(more["brick"][0])), ("Mortar", lin(more["brick"][1])), ("Scale", 1.0), ("Mortar Size", 0.007),
                     ("Mortar Smooth", 0.2), ("Bias", -0.1), ("Brick Width", 0.225), ("Row Height", 0.075)):
            bk.inputs[k].default_value = v
        col = bk.outputs["Color"]
    # Its own unevenness, broad and fine.
    v = math_("ADD", math_("MULTIPLY", math_("SUBTRACT", noise(5.0), 0.5), uneven * 5.0), math_("MULTIPLY", math_("SUBTRACT", noise(60.0, 2.0), 0.5), uneven * 3.0))
    if "grain" in more:
        v = math_("ADD", v, math_("MULTIPLY", math_("SUBTRACT", noise(38.0, 4.0, more["grain"]), 0.5), uneven * 7.0))
    c = mix(1.0, col, grey(math_("ADD", v, 1.0)), "MULTIPLY")
    # Paint gone from the edges, in patches.
    if chip > 0.0:
        bev = N("ShaderNodeBevel")
        bev.samples = 8
        bev.inputs["Radius"].default_value = 0.012
        dot = N("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        L(bev.outputs[0], dot.inputs[0])
        L(geo.outputs["Normal"], dot.inputs[1])
        edge = ramp(dot.outputs["Value"], 0.985, 0.86)
        patch = ramp(noise(22.0, 4.0), 0.62 - 0.14 * chip, 0.70 - 0.10 * chip)
        c = mix(math_("MULTIPLY", math_("MULTIPLY", edge, patch), min(1.0, chip * 1.4), True), c, lin(under))
    # Grime: rising from the floor, and in runs.
    if grime > 0.0:
        low = ramp(sep.outputs["Z"], 0.34, 0.0)
        runs = ramp(noise(9.0, 3.0, more.get("runs", (3.0, 3.0, 0.35))), 0.52, 0.78)
        g = math_("ADD", math_("MULTIPLY", low, 0.55), math_("MULTIPLY", runs, 0.35), True)
        c = mix(math_("MULTIPLY", g, grime, True), c, lin("#4a4030"))
    # Moss: on what looks up and along the foot, in patches.
    if "moss" in more:
        hue, much = more["moss"]
        lies = math_("ADD", ramp(nrm.outputs["Z"], 0.25, 0.85), math_("MULTIPLY", ramp(sep.outputs["Z"], 0.22, 0.0), 0.8), True)
        spots = ramp(noise(11.0, 5.0), 0.66 - 0.30 * much, 0.74 - 0.26 * much)
        green = mix(1.0, lin(hue), grey(math_("ADD", math_("MULTIPLY", math_("SUBTRACT", noise(90.0, 2.0), 0.5), 1.1), 1.0)), "MULTIPLY")
        c = mix(math_("MULTIPLY", lies, spots, True), c, green)
    # Shade: corners and gaps, and faces turned from the ceiling's lamps.
    ao = N("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.22
    near = N("ShaderNodeAmbientOcclusion")
    near.samples = 16
    near.inputs["Distance"].default_value = 0.035
    shade = math_("MULTIPLY", math_("ADD", math_("MULTIPLY", math_("POWER", ao.outputs["AO"], 1.25), 0.72), 0.28),
                  math_("ADD", math_("MULTIPLY", near.outputs["AO"], 0.20), 0.80))
    up = math_("ADD", math_("MULTIPLY", nrm.outputs["Z"], 0.16), 0.88)
    c = mix(1.0, c, grey(math_("MULTIPLY", shade, up)), "MULTIPLY")
    em = N("ShaderNodeEmission")
    L(c, em.inputs["Color"])
    out = N("ShaderNodeOutputMaterial")
    L(em.outputs[0], out.inputs["Surface"])
    return m


def fill_gaps(img):
    """Fills the unused parts of the picture from what is near them. Left black, they bled into the piece's edges as
    dark specks wherever the game drew it small."""
    n = img.size[0]
    px = np.empty(n * n * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(n, n, 4)
    full = (px[:, :, :3].max(axis=2) > 0.0).astype(np.float32)
    levels = [(px[:, :, :3] * full[:, :, None], full)]
    while levels[-1][1].shape[0] > 1:
        c, w = levels[-1]
        s = c.shape[0] // 2
        levels.append((c.reshape(s, 2, s, 2, 3).sum(axis=(1, 3)), w.reshape(s, 2, s, 2).sum(axis=(1, 3))))
    out = levels[-1][0] / max(1.0, float(levels[-1][1][0, 0]))
    for c, w in reversed(levels[:-1]):
        up = out.repeat(2, axis=0).repeat(2, axis=1)
        have = w[:, :, None] > 0
        out = np.where(have, c / np.maximum(w[:, :, None], 1e-6), up)
    px[:, :, :3] = out
    px[:, :, 3] = 1.0
    img.pixels.foreach_set(px.ravel())
    img.update()


def bake(ob, px, samples=48):
    """Works the piece's colours into one px by px picture and gives it one plain material showing it."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 6
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=4.0 / px, area_weight=0.0, correct_aspect=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    # The floor it stands on shades its underside.
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, -0.001))
    floor = bpy.context.object
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    img = bpy.data.images.new(ob.name + "_colour", px, px)
    for m in ob.data.materials:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.name = "BAKE"
        n.image = img
        m.node_tree.nodes.active = n
    bpy.ops.object.bake(type="EMIT", margin=6, margin_type="EXTEND")
    for m in ob.data.materials:
        m.node_tree.nodes.remove(m.node_tree.nodes["BAKE"])
    fill_gaps(img)
    bpy.data.objects.remove(floor, do_unlink=True)
    m = bpy.data.materials.new(ob.name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.9
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(m)
    for p in ob.data.polygons:
        p.material_index = 0
    img.pack()
    return img


# --- running a floor's script ------------------------------------------------------------------------


def tris(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def shot(ob, path, turn=35.0, high=0.35, only_colour=True, wide=1.25):
    """One picture: the piece as its colours alone, the way the game's even wall light shows it."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT" if only_colour else "STUDIO"
    sc.display.shading.color_type = "TEXTURE" if only_colour else "MATERIAL"
    sc.display.shading.show_cavity = not only_colour
    sc.display.shading.show_backface_culling = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x = 900
    sc.render.resolution_y = 700
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.color = (0.05, 0.055, 0.055)
    lo = Vector([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
    hi = Vector([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
    c = (lo + hi) / 2
    size = (hi - lo).length
    cam = bpy.data.cameras.new("c")
    cam.lens = 50
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    a = math.radians(turn)
    d = Vector((math.sin(a), -math.cos(a), high)).normalized()
    co.location = c + d * size * wide * 1.35
    co.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.camera = co
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(co, do_unlink=True)


def run(pieces, out, frame_turned=()):
    """Builds the named pieces (all by default): `pieces` is {name: (maker, picture size)}, `out` the folder of the glbs,
    `frame_turned` those whose front is at +Y (for the pictures only)."""
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else list(pieces)
    shots = argv[argv.index("--shots") + 1] if "--shots" in argv else ""
    draft = "--draft" in argv
    for name in only:
        make, px = pieces[name]
        for ob in list(bpy.data.objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        ob = make()
        lo = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
        print("PIECE %-15s %5d tris  x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f" % (name, tris(ob), lo[0], hi[0], lo[1], hi[1], lo[2], hi[2]))
        for m in ob.data.materials:
            m.diffuse_color = lin(PAINTS[m.name][0])
        if not draft:
            img = bake(ob, px)
            path = os.path.join(out, name + ".glb")
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="WEBP",
                                      export_image_quality=88, export_yup=True, export_apply=True, export_animations=False, export_tangents=False,
                                      export_vertex_color="ACTIVE")
            print("WROTE %s %d KB (%d px)" % (path, os.path.getsize(path) // 1024, img.size[0]))
        if shots:
            face = 180.0 if name in frame_turned else 0.0
            for i, (t, h) in enumerate(((35, 0.42), (-145, 0.30))):
                shot(ob, os.path.join(shots, "%s-%d.png" % (name, i)), face + t, h, not draft)
