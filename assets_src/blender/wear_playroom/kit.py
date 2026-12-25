"""What the broken things of the deep Playroom and Arboretum are built with (build_wear_playroom.py, build_wear_garden.py).

Points are (x, out, up): `out` is Godot +Z. Every corner carries its paint times how open to the air it is, in linear
light, as bytes; no normals are stored (client/wear_playroom.gd works out each face's own), no texture, one material.
Two paints are not colours but places for one: PAL_A and PAL_B are written as pure red and pure green, and the floor puts
the colour of the pad, ball or slide it stands beside there."""
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

TAU = math.tau
PAL_A, PAL_B = "pal_a", "pal_b"


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def place(x, out, up, rx=0.0, ry=0.0, rz=0.0):
    return Matrix.Translation((x, out, up)) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X")


class Piece:
    """Faces with a paint each."""

    def __init__(self, seed, paints):
        self.v, self.f, self.p = [], [], []
        self.r = random.Random(seed)
        self.paints = paints
        self.open = set()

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

    def sheet(self, rows, thick, front, back, edge, side=1):
        """A bent sheet from a grid of points (rows of equal length), `thick` through along its own normals."""
        nr, nc = len(rows), len(rows[0])
        g = [[Vector(p) for p in r] for r in rows]
        top, low = [], []
        for i in range(nr):
            for j in range(nc):
                a = g[min(i + 1, nr - 1)][j] - g[max(i - 1, 0)][j]
                b = g[i][min(j + 1, nc - 1)] - g[i][max(j - 1, 0)]
                n = a.cross(b)
                n = n.normalized() * side if n.length > 1e-9 else Vector((0, side, 0))
                top.append(g[i][j] + n * thick / 2)
                low.append(g[i][j] - n * thick / 2)
        m = len(top)
        faces, paints = [], []
        for i in range(nr - 1):
            for j in range(nc - 1):
                c = i * nc + j
                faces += [[c, c + 1, c + nc + 1, c + nc], [m + c, m + c + nc, m + c + nc + 1, m + c + 1]]
                paints += [front if isinstance(front, str) else front(i, j), back if isinstance(back, str) else back(i, j)]
        rim = list(range(nc)) + [i * nc + nc - 1 for i in range(1, nr)] + [(nr - 1) * nc + j for j in range(nc - 2, -1, -1)] + [i * nc for i in range(nr - 2, 0, -1)]
        for k in range(len(rim)):
            a, b = rim[k], rim[(k + 1) % len(rim)]
            faces.append([a, b, m + b, m + a])
            paints.append(edge)
        self.add(top + low, faces, paints)

    def ribbon(self, path, across, wide, paint, back=None):
        """A paper strip: two faces a hair apart, no edges. `across(i)`: which way its width lies at point i."""
        pts = [Vector(p) for p in path]
        for k, s in ((0, 1), (1, -1)):
            rows = []
            for i, p in enumerate(pts):
                t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
                a = Vector(across(i))
                a = (a - t * a.dot(t)).normalized()
                n = t.cross(a).normalized() * 0.0015 * s
                rows += [p + a * wide / 2 + n, p - a * wide / 2 + n]
            faces = [[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2][::s] for i in range(len(pts) - 1)]
            first = len(self.f)
            self.add(rows, faces, paint if k == 0 or not back else back)
            self.open |= set(range(first, len(self.f)))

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

    def lump(self, at, size, paint, n=6, squash=0.7, low=None):
        """A torn-off chunk: an uneven round of `n` sides, three rings."""
        x, y, z = at
        turn = self.r.random() * TAU
        rings = []
        for up, k in ((0.0, 0.78), (0.45, 1.0), (1.0, 0.62)):
            rings.append([Vector((x + math.cos(turn + TAU * i / n) * size * k * self.r.uniform(0.75, 1.15), y + math.sin(turn + TAU * i / n) * size * k * self.r.uniform(0.75, 1.15),
                                  z + size * squash * 2 * up * self.r.uniform(0.85, 1.1))) for i in range(n)])
        self.loft(rings, [low or paint, paint], (True, True), paint)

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

    def flat(self, pts, paint, faces_way=(0, 0, -1)):
        """An opening's dark: one face, looking `faces_way`."""
        vs = [Vector(p) for p in pts]
        n = sum(((vs[i] - vs[0]).cross(vs[i + 1] - vs[0]) for i in range(1, len(vs) - 1)), Vector())
        order = list(range(len(vs)))
        if n.dot(Vector(faces_way)) < 0:
            order.reverse()
        self.open.add(len(self.f))
        self.add(pts, [order], paint)

    def rest(self, start, limit):
        """What was added since `start`, put down on the floor, off the wall and inside `limit` out."""
        vs = self.v[start:]
        low, back = min(v.z for v in vs), min(v.y for v in vs)
        push = max(0.0, 0.004 - back) - max(0.0, max(v.y for v in vs) - limit)
        for v in vs:
            v.z -= low
            v.y += push

    def build(self, name, air=0.22, dark=0.75):
        bm = bmesh.new()
        vs = [bm.verts.new((x, -d, z)) for x, d, z in self.v]
        lay = bm.faces.layers.int.new("paint")
        keep = bm.faces.layers.int.new("keep")
        names = sorted(set(self.p))
        for i, (f, p) in enumerate(zip(self.f, self.p)):
            g = bm.faces.new([vs[k] for k in (f[::-1] if i in self.open else f)])
            g[lay] = names.index(p)
            g[keep] = int(i in self.open)
        bmesh.ops.recalc_face_normals(bm, faces=[g for g in bm.faces if not g[keep]])
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.normal_update()
        tree = BVHTree.FromBMesh(bm)
        rnd = random.Random(5)
        dirs = []
        while len(dirs) < 48:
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
                    got = tree.ray_cast(p, q, air)
                    if got[0] is not None:
                        hit += 1.0 - got[3] / air
                paint = names[g[lay]]
                k = 1.0 if paint.startswith("void") else 1.0 - dark * min(1.0, hit / len(dirs) * 1.5)
                k = round(k * 20) / 20
                if paint in (PAL_A, PAL_B):
                    cols.append((k, 0, 0, 1) if paint == PAL_A else (0, k, 0, 1))
                else:
                    h = self.paints[paint]
                    cols.append(tuple(max(0.004, min(1.0, lin(int(h[i:i + 2], 16) / 255) * k)) for i in (1, 3, 5)) + (1.0,))
        bm.to_mesh(me)
        bm.free()
        at = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
        for i, c in enumerate(cols):
            at.data[i].color = c   # linear in, linear out
        me.color_attributes.active_color = at
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def save(ob, folder):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(folder, ob.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_texcoords=False, export_normals=False,
                              export_materials="NONE", export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    return os.path.getsize(path)


def _paint(ob, a, b):
    """A material for the pictures only: the corner paints, with the two places filled in."""
    m = bpy.data.materials.new("shot")
    m.use_nodes = True
    me = ob.data
    src = me.color_attributes["Color"]
    dst = me.color_attributes.new("Shot", "FLOAT_COLOR", "CORNER")
    for i in range(len(src.data)):
        r, g, bl, _ = src.data[i].color
        c = (r, g, bl)
        if g < 0.002 and bl < 0.002 and r > 0.002:
            c = tuple(r * x for x in a)
        elif r < 0.002 and bl < 0.002 and g > 0.002:
            c = tuple(g * x for x in b)
        dst.data[i].color = (*c, 1)
    node = m.node_tree.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Shot"
    p = m.node_tree.nodes["Principled BSDF"]
    m.node_tree.links.new(node.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = 0.9
    me.materials.clear()
    me.materials.append(m)


def _plane(sc, name, pts, paint):
    me = bpy.data.meshes.new(name)
    me.from_pydata(pts, [], [[0, 1, 2, 3]])
    ob = bpy.data.objects.new(name, me)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*paint, 1)
    me.materials.append(m)
    sc.collection.objects.link(ob)


def shots(ob, kind, folder, a=(0.63, 0.107, 0.084), b=(0.107, 0.266, 0.604), room=(0.62, 0.62, 0.58), floor=(0.35, 0.36, 0.33), low=None):
    """Two pictures: from one side as a player sees it, and from the other."""
    _paint(ob, a, b)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 600, 450
    sc.view_settings.view_transform = "Standard"
    if kind == "trunk":
        bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.108, depth=2.2, location=(0, 0, 1.1))
        m = bpy.data.materials.new("bark")
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.075, 0.04, 1)
        bpy.context.object.data.materials.append(m)
    elif kind == "ceiling":
        _plane(sc, "ceiling", [(-3, -3, 0.001), (3, -3, 0.001), (3, 3, 0.001), (-3, 3, 0.001)], room)
    else:
        _plane(sc, "wall", [(-3, 0.001, -3), (3, 0.001, -3), (3, 0.001, 3), (-3, 0.001, 3)], room)
    if kind == "floor" or low is not None:
        _plane(sc, "floor", [(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], floor)
    for loc, energy in (((0.9, -1.5, -1.2 if kind == "ceiling" else 1.4), 34), ((-1.3, -0.9, -0.5 if kind == "ceiling" else 0.6), 14)):
        la = bpy.data.lights.new("l", "AREA")
        la.energy, la.size = energy, 0.8
        lo = bpy.data.objects.new("l", la)
        lo.location = loc
        lo.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(lo)
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.45, 0.45, 1)
    lo_, hi_ = [Vector([f(v.co[i] for v in ob.data.vertices) for i in range(3)]) for f in (min, max)]
    mid, size = (lo_ + hi_) / 2, max((hi_ - lo_).x, (hi_ - lo_).z * 1.3, (hi_ - lo_).y)
    ways = {"ceiling": ((-0.55, -1.0, -0.62), (0.95, 0.62, -0.42)), "wall": ((-0.75, -1.0, -0.10), (1.0, -0.6, 0.35)), "floor": ((-0.55, -1.0, 0.75), (0.95, -0.75, 0.35)), "trunk": ((-0.45, -1.0, 0.25), (1.0, -0.35, 0.2))}[kind]
    for i, way in enumerate(ways):
        cam = bpy.data.cameras.new("c")
        cam.lens = 50
        co = bpy.data.objects.new("c", cam)
        co.location = mid + Vector(way).normalized() * size * 1.9
        co.rotation_euler = (mid - co.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(co)
        sc.camera = co
        sc.render.filepath = os.path.join(folder, f"{ob.name}_{'ab'[i]}.png")
        bpy.ops.render.render(write_still=True)


def run(pieces, paints, out, limits, argv):
    """Builds, checks, saves and pictures the pieces: {name: (function, "ceiling" | "wall" | "floor" | "trunk")}; a trunk's stands round the trunk's middle."""
    args = argv[argv.index("--") + 1:] if "--" in argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else list(pieces)
    folder = args[args.index("--shots") + 1] if "--shots" in args else ""
    os.makedirs(out, exist_ok=True)
    total = 0
    for name in only:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        make, kind = pieces[name]
        seed = sum(ord(c) * (i + 3) for i, c in enumerate(name))
        piece = Piece(seed, paints)
        make(piece)
        for v in piece.v:
            if kind == "ceiling":
                v.z = min(v.z, -0.001)
            elif kind != "trunk":
                v.y = max(v.y, 0.001)
            if kind == "floor":
                v.y, v.z = min(v.y, limits["floor_out"] - 0.001), max(v.z, 0.0)
        ob = piece.build(name)
        lo = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
        hi = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
        size = save(ob, out)
        total += size
        print(f"PIECE {name}: {len(ob.data.polygons)} triangles, {size // 1024} KB, x {lo[0]:.3f}..{hi[0]:.3f}, out {-hi[1]:.3f}..{-lo[1]:.3f}, up {lo[2]:.3f}..{hi[2]:.3f}")
        if kind == "ceiling":
            assert hi[2] <= 0.001 and lo[2] >= -limits["ceiling_down"], name
        elif kind == "wall":
            assert hi[1] <= 0.001 and -lo[1] <= limits["wall_out"], name
        elif kind == "trunk":
            assert max(math.hypot(v.co.x, v.co.y) for v in ob.data.vertices) <= limits["trunk_out"], name
        else:
            assert hi[1] <= 0.001 and -lo[1] <= limits["floor_out"] and lo[2] >= -0.001 and hi[2] <= limits["floor_up"], name
        if folder:
            shots(ob, kind, folder)
    print(f"PIECES {len(only)}, {total // 1024} KB")
