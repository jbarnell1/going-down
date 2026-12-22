"""Bigger shapes on top of kit.py, for the hand-built models of the garden (build_garden.py) and the Ward's houses
(build_ward.py): eggs, square turnings, thin sheets, closed skins in several paints, and carving (many simple parts grown
into one skin). Also the short names those scripts use for moving, turning and scaling.
"""
import math

import bmesh
import bpy
from mathutils import Matrix

from kit import Piece, rounded

PI = math.pi
TAU = math.tau


def T(x, y, z):
    return Matrix.Translation((x, y, z))


def R(deg, axis):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def S(x, y, z):
    return Matrix.Diagonal((x, y, z, 1.0))


def smooth(a, b, v):
    t = min(1.0, max(0.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def ball(p, c, r, paint, xf=None, seg=14, rows=8):
    """An egg: r is a number or (rx, ry, rz)."""
    r = (r, r, r) if isinstance(r, (int, float)) else r
    prof = [(math.sin(PI * i / rows), -math.cos(PI * i / rows)) for i in range(rows + 1)]
    prof[0], prof[-1] = (0.0, -1.0), (0.0, 1.0)
    q = T(*c) @ S(*r)
    p.lathe(prof, paint, seg, (xf @ q) if xf else q)


def square(p, prof, paint, xf=None, r=0.012, n=2):
    """A square turned shape: (half width, height) from the bottom up, its corners a little rounded."""
    sections = []
    for half, z in prof:
        sections.append([(x, y, z) for x, y in rounded(half * 2, half * 2, r, n)])
    p.loft(sections, paint, False, True, xf)


def grid(p, nx, ny, at, paint, smooth_=True, xf=None):
    """A closed thin sheet: at(u, v, side) for u, v in 0..1, side 0 (its face) or 1 (its back)."""
    verts, faces = [], []
    ix = {}
    for side in (0, 1):
        for i in range(nx + 1):
            for j in range(ny + 1):
                ix[side, i, j] = len(verts)
                verts.append(at(i / nx, j / ny, side))
    for i in range(nx):
        for j in range(ny):
            faces.append((ix[0, i, j], ix[0, i + 1, j], ix[0, i + 1, j + 1], ix[0, i, j + 1]))
            faces.append((ix[1, i, j], ix[1, i, j + 1], ix[1, i + 1, j + 1], ix[1, i + 1, j]))
    for i in range(nx):
        faces.append((ix[0, i, 0], ix[1, i, 0], ix[1, i + 1, 0], ix[0, i + 1, 0]))
        faces.append((ix[0, i, ny], ix[0, i + 1, ny], ix[1, i + 1, ny], ix[1, i, ny]))
    for j in range(ny):
        faces.append((ix[0, 0, j], ix[0, 0, j + 1], ix[1, 0, j + 1], ix[1, 0, j]))
        faces.append((ix[0, nx, j], ix[1, nx, j], ix[1, nx, j + 1], ix[0, nx, j + 1]))
    p.add(verts, faces, paint, smooth_, xf)


def skin(p, rows, paints, smooth_=True, xf=None):
    """Closed rings joined in order into one skin, both ends shut; `paints` gives each step's paint (and the two lids').
    The points are shared between paints, so all its faces turn out together."""
    n = len(rows[0])
    first = p.add([v for row in rows for v in row], [], paints[0], smooth_, xf)

    def face(ids, paint, sm):
        f = p.bm.faces.new([first[i] for i in ids])
        f.material_index = p._mat(paint)
        f.smooth = sm
    face(list(reversed(range(n))), paints[0], False)
    for i in range(len(rows) - 1):
        for k in range(n):
            l = (k + 1) % n
            face((i * n + k, i * n + l, (i + 1) * n + l, (i + 1) * n + k), paints[i + 1], smooth_)
    face([(len(rows) - 1) * n + k for k in range(n)], paints[-1], False)


def fused(p, make, paint, voxel, keep=0.4, shape=None, soften=3, xf=None):
    """What make(q) puts together, grown into one skin the way a carver sees it: remeshed, softened, `shape` applied to
    every point (point, normal -> point), and thinned out to `keep` of its faces."""
    q = Piece("tmp")
    make(q)
    bmesh.ops.recalc_face_normals(q.bm, faces=q.bm.faces)
    me = bpy.data.meshes.new("tmp")
    q.bm.to_mesh(me)
    q.bm.free()
    ob = bpy.data.objects.new("tmp", me)
    bpy.context.scene.collection.objects.link(ob)

    def settle(kind, **kw):
        m = ob.modifiers.new("m", kind)
        for k, v in kw.items():
            setattr(m, k, v)
        dg = bpy.context.evaluated_depsgraph_get()
        new = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = new

    settle("REMESH", mode="VOXEL", voxel_size=voxel)
    settle("SMOOTH", factor=0.5, iterations=soften)
    if shape:
        moved = [shape(v.co.copy(), v.normal.copy()) for v in ob.data.vertices]
        for v, co in zip(ob.data.vertices, moved):
            v.co = co
        ob.data.update()
    settle("DECIMATE", ratio=keep)
    p.add([v.co.copy() for v in ob.data.vertices], [list(f.vertices) for f in ob.data.polygons], paint, True, xf)
    bpy.data.objects.remove(ob, do_unlink=True)
