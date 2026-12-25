"""Shared by the residents' worn states (orderly/build_orderly_worn.py, temp/build_temp_worn.py, minder/build_minder_worn.py).

A worn state is two things on top of the figure that ships (godot/assets/entities/<name>_v2.glb, only read here):
  * the figure's own texture painted again at 512 px: worn by where each spot is on the body, with holes (alpha 0) where
    cloth, card or hide is gone;
  * one mesh of added parts, bound to the same bones by name: what shows through the holes and what has grown over them.
No clips and no new bones: the game hangs the parts on the skeleton it already moves.

The kit reads the figure, finds the place on the body of every texel, and builds tubes, strips and sheets that take their
bone weights from the body beside them. Nothing random without a fixed seed: two builds give the same files.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
ENT = os.path.join(ROOT, "godot", "assets", "entities")


def log(*a):
    print("[worn]", *a, flush=True)


# --- the figure ------------------------------------------------------------------------------------------------------
class Body:
    """The shipped figure at rest: corners, triangles, uv, weights (blender space: z up, facing -y, its left +x)."""

    def __init__(self, glb, mesh_name=None):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=glb)
        self.arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        self.arm.animation_data_clear()
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
        for pb in self.arm.pose.bones:
            pb.matrix_basis.identity()
        self.ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() is self.arm)
        bpy.context.view_layer.update()
        me = self.ob.data
        me.calc_loop_triangles()
        n = len(me.vertices)
        co = np.empty(n * 3)
        me.vertices.foreach_get("co", co)
        mw = np.array(self.ob.matrix_world)
        self.co = co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3]
        no = np.empty(n * 3)
        me.vertices.foreach_get("normal", no)
        self.no = no.reshape(-1, 3) @ mw[:3, :3].T
        self.no /= np.linalg.norm(self.no, axis=1)[:, None] + 1e-9
        t = len(me.loop_triangles)
        tv = np.empty(t * 3, dtype=np.int64)
        me.loop_triangles.foreach_get("vertices", tv)
        self.tri = tv.reshape(-1, 3)
        tl = np.empty(t * 3, dtype=np.int64)
        me.loop_triangles.foreach_get("loops", tl)
        uv = np.empty(len(me.loops) * 2)
        me.uv_layers.active.data.foreach_get("uv", uv)
        self.uv = uv.reshape(-1, 2)[tl].reshape(-1, 3, 2)
        tm = np.empty(t, dtype=np.int64)
        me.loop_triangles.foreach_get("material_index", tm)
        self.mat = tm
        names = [g.name for g in self.ob.vertex_groups]
        self.weights = [{names[g.group]: g.weight for g in v.groups if g.weight > 0.001} for v in me.vertices]
        self.bvh = BVHTree.FromPolygons([Vector(c) for c in self.co], [tuple(int(i) for i in x) for x in self.tri])
        self.kd = KDTree(n)
        for i, c in enumerate(self.co):
            self.kd.insert(c, i)
        self.kd.balance()
        log(os.path.basename(glb), n, "corners", t, "triangles", self.co.min(0).round(3), self.co.max(0).round(3))

    def bone(self, name):
        return np.array(self.arm.matrix_world @ self.arm.data.bones[name].head_local)

    def near_weights(self, p, k=6, only=None):
        """The body's weights at `p`: its k nearest corners, nearer ones more. `only`: a test on a bone's name."""
        out = {}
        for _, i, d in self.kd.find_n(Vector(p), k):
            for b, w in self.weights[i].items():
                if only is None or only(b):
                    out[b] = out.get(b, 0.0) + w / (d + 0.01)
        return out

    def without(self, flag):
        """The shape with some triangles gone, for finding what is under them."""
        keep = np.nonzero(~flag)[0]
        self.bare = BVHTree.FromPolygons([Vector(c) for c in self.co], [tuple(int(i) for i in self.tri[t]) for t in keep])

    def outside(self, p, direction, far=1.0):
        """Where a ray from inside `p` along `direction` last leaves the body, and the way it faces there (or None)."""
        d = Vector(direction).normalized()
        hit = (getattr(self, "bare", None) or self.bvh).ray_cast(Vector(p) + d * far, -d, far)
        return (np.array(hit[0]), np.array(hit[1])) if hit[0] is not None else None

    def bake(self, size, mat=0):
        """For every texel of a size x size picture: is it used, and where on the body it is (pos, normal, triangle)."""
        pos = np.zeros((size, size, 3))
        nrm = np.zeros((size, size, 3))
        used = np.zeros((size, size), bool)
        which = np.full((size, size), -1)
        fn = np.cross(self.co[self.tri[:, 1]] - self.co[self.tri[:, 0]], self.co[self.tri[:, 2]] - self.co[self.tri[:, 0]])
        fn /= np.linalg.norm(fn, axis=1)[:, None] + 1e-12
        for t in np.nonzero(self.mat == mat)[0]:
            p = self.uv[t] * size - 0.5
            lo = np.maximum(np.floor(p.min(0) - 0.7).astype(int), 0)
            hi = np.minimum(np.ceil(p.max(0) + 0.7).astype(int), size - 1)
            if (hi < lo).any():
                continue
            ys, xs = np.mgrid[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1]
            a, b, c = p
            den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(den) < 1e-9:
                continue
            u = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
            v = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
            w = 1 - u - v
            slack = 0.6 / max(1.0, math.sqrt(abs(den)))
            m = (u >= -slack) & (v >= -slack) & (w >= -slack)
            inside = (u >= 0) & (v >= 0) & (w >= 0)
            yy, xx = ys[m], xs[m]
            free = inside[m] | ~used[yy, xx]
            yy, xx = yy[free], xx[free]
            uu = np.stack([np.clip(q[m][free], 0, 1) for q in (u, v, w)], 1)
            uu /= uu.sum(1)[:, None]
            pos[yy, xx] = uu @ self.co[self.tri[t]]
            nrm[yy, xx] = fn[t]
            used[yy, xx] = True
            which[yy, xx] = t
        return pos, nrm, used, which


    def colours(self, px, tris=None):
        """The mean colour of each triangle in picture `px` (rows from the bottom)."""
        h, w = px.shape[:2]
        out = np.zeros((len(self.tri), 3))
        for a, b, c in ((.34, .33, .33), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)):
            q = self.uv[:, 0] * a + self.uv[:, 1] * b + self.uv[:, 2] * c
            out += px[np.clip((q[:, 1] * h).astype(int), 0, h - 1), np.clip((q[:, 0] * w).astype(int), 0, w - 1), :3] / 4
        return out

    def smooth_flags(self, flag, rounds=6):
        """A yes or no per triangle made whole: each takes the side most of its neighbours are on (corners at one place
        count as one, though the texture's islands split them)."""
        _, weld = np.unique((self.co * 2000).round().astype(np.int64), axis=0, return_inverse=True)
        tv = weld.reshape(-1)[self.tri]
        n = tv.max() + 1
        f = flag.astype(float)
        a, b = self.co[self.tri[:, 1]] - self.co[self.tri[:, 0]], self.co[self.tri[:, 2]] - self.co[self.tri[:, 0]]
        area = np.linalg.norm(np.cross(a, b), axis=1) + 1e-9
        for _ in range(rounds):
            s = np.zeros(n)
            t = np.zeros(n)
            for k in range(3):
                np.add.at(s, tv[:, k], f * area)
                np.add.at(t, tv[:, k], area)
            f = ((s / t)[tv].mean(1) > 0.5).astype(float)
        return f > 0.5

    def ray(self, p, d, far=3.0):
        """The first thing hit from `p` along `d`: (place, facing, triangle) or None."""
        hit = self.bvh.ray_cast(Vector(p), Vector(d).normalized(), far)
        return None if hit[0] is None else (np.array(hit[0]), np.array(hit[1]), hit[2])

    def sample(self, px, place, tri):
        """The colour of picture `px` at a place on triangle `tri`."""
        a, b, c = self.co[self.tri[tri]]
        m = np.stack([b - a, c - a], 1)
        st = np.linalg.lstsq(m, place - a, rcond=None)[0]
        s, t = np.clip(st, 0, 1)
        q = self.uv[tri][0] * (1 - s - t) + self.uv[tri][1] * s + self.uv[tri][2] * t
        h, w = px.shape[:2]
        return px[int(np.clip(q[1] * h, 0, h - 1)), int(np.clip(q[0] * w, 0, w - 1)), :3]


# --- pictures (rows from the bottom, as blender and uv have them) ----------------------------------------------------
def image_pixels(img):
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(h, w, 4).astype(np.float64)


def shrink(px, size):
    k = px.shape[0] // size
    return px.reshape(size, k, size, k, -1).mean((1, 3)) if k > 1 else px


def save_webp(px, path, quality=82):
    h, w = px.shape[:2]
    if px.shape[2] == 3:
        px = np.concatenate([px, np.ones((h, w, 1))], 2)
    img = bpy.data.images.new("out", w, h, alpha=True)
    img.alpha_mode = "STRAIGHT"
    img.pixels.foreach_set(np.clip(px, 0, 1).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "WEBP"
    img.save(quality=quality)
    bpy.data.images.remove(img)
    log("picture", os.path.basename(path), f"{w}x{h}", os.path.getsize(path), "bytes")


def spread(px, used, rounds=6):
    """Colours past the edge of what is used, so that a small mipmap never mixes in the gaps."""
    px, used = px.copy(), used.copy()
    for _ in range(rounds):
        s = np.zeros_like(px)
        n = np.zeros(used.shape)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            u = np.roll(used, (dy, dx), (0, 1))
            s += np.roll(px, (dy, dx), (0, 1)) * u[..., None]
            n += u
        new = ~used & (n > 0)
        px[new] = s[new] / n[new][:, None]
        used |= new
    return px


def _hash(i, seed):
    i = i.astype(np.uint64)
    h = (i[..., 0] * np.uint64(73856093)) ^ (i[..., 1] * np.uint64(19349663)) ^ (i[..., 2] * np.uint64(83492791)) ^ np.uint64(seed * 2654435761)
    h ^= h >> np.uint64(13)
    h = h * np.uint64(1274126177)
    h ^= h >> np.uint64(16)
    return (h & np.uint64(0xFFFF)).astype(np.float64) / 65535.0


def noise(p, scale, seed=1):
    """Smooth noise 0..1 at points p (..., 3); `scale` metres between its lumps."""
    q = np.asarray(p) / scale + 1000.0
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = np.abs(1 - dx - f[..., 0]) * np.abs(1 - dy - f[..., 1]) * np.abs(1 - dz - f[..., 2])
                out = out + w * _hash(i + np.array([dx, dy, dz]), seed)
    return out


def rough(p, scale, seed=1):
    return 0.55 * noise(p, scale, seed) + 0.3 * noise(p, scale / 2.3, seed + 7) + 0.15 * noise(p, scale / 5.1, seed + 13)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, k):
    k = np.asarray(k)[..., None] if np.ndim(k) else k
    return np.asarray(a) * (1 - k) + np.asarray(b) * k


# --- added parts -----------------------------------------------------------------------------------------------------
class Parts:
    """One mesh of added parts: corners with uv and bone weights. Patches of the parts' picture are [u0, v0, u1, v1]."""

    def __init__(self, name):
        self.name = name
        self.v, self.uv, self.w, self.f, self.sharp, self.m = [], [], [], [], [], []

    def corner(self, p, uv, w):
        self.v.append(tuple(float(x) for x in p))
        self.uv.append((float(uv[0]), float(uv[1])))
        top = sorted(((x, b) for b, x in w.items() if x > 0), reverse=True)[:4]
        s = sum(x for x, _ in top)
        self.w.append({b: x / s for x, b in top})
        return len(self.v) - 1

    def face(self, idx, mat=0):
        self.f.append(tuple(idx))
        self.m.append(mat)

    def tube(self, path, radius, patch, weigh, sides=5, closed=False, along=1.0, caps=True, mat=0, flat=1.0, up=None):
        """A tube along `path`; `radius` a number or one per point; `flat` squashes it across `up`."""
        path = [np.asarray(p, float) for p in path]
        n = len(path)
        rad = [radius] * n if np.isscalar(radius) else list(radius)
        rings = []
        ref = np.asarray(up, float) if up is not None else None
        prev = None
        count = n + 1 if closed else n
        for i in range(count):
            p = path[i % n]
            a, b = (path[(i - 1) % n], path[(i + 1) % n]) if closed else (path[max(i - 1, 0)], path[min(i + 1, n - 1)])
            t = b - a
            t /= np.linalg.norm(t) + 1e-12
            if ref is not None:
                s = np.cross(t, ref)
            elif prev is None:
                s = np.cross(t, (0.31, 0.2, 0.93) if abs(t[2]) < 0.9 else (1.0, 0.1, 0.0))
            else:
                s = prev - t * prev.dot(t)
            s /= np.linalg.norm(s) + 1e-12
            prev = s
            o = np.cross(s, t)
            w = weigh(p)
            ring = []
            for k in range(sides + 1):
                g = 2 * math.pi * k / sides
                q = p + rad[i % n] * (math.cos(g) * s + math.sin(g) * o * flat)
                ring.append(self.corner(q, (patch[0] + (patch[2] - patch[0]) * k / sides,
                                            patch[1] + (patch[3] - patch[1]) * ((i / max(1, count - 1) * along) % 1.0001)), w))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                self.face((a[k], b[k], b[k + 1], a[k + 1]), mat)      # its outside out: some of the game's shaders draw one side
        if caps and not closed:
            self.face(tuple(rings[0][:sides]), mat)
            self.face(tuple(reversed(rings[-1][:sides])), mat)
        return rings

    def sheet(self, rows, patch, weigh, mat=0, thick=0.0, uvs=None, both=False):
        """A sheet through a grid of points, both sides drawn by the material; `thick` gives it a second skin and edges,
        `both` only the second skin (for a material that draws one side)."""
        rows = [[np.asarray(p, float) for p in r] for r in rows]
        h, w = len(rows), len(rows[0])
        sides = [-0.0004, 0.0004] if both else [0.0] if thick == 0 else [-0.5 * thick, 0.5 * thick]
        grids = []
        for off in sides:
            g = []
            for i, r in enumerate(rows):
                line = []
                for j, p in enumerate(r):
                    du = rows[i][min(j + 1, w - 1)] - rows[i][max(j - 1, 0)]
                    dv = rows[min(i + 1, h - 1)][j] - rows[max(i - 1, 0)][j]
                    nn = np.cross(du, dv)
                    nn /= np.linalg.norm(nn) + 1e-12
                    uv = uvs[i][j] if uvs else (patch[0] + (patch[2] - patch[0]) * j / max(1, w - 1), patch[3] - (patch[3] - patch[1]) * i / max(1, h - 1))
                    line.append(self.corner(p + nn * off, uv, weigh(p)))
                g.append(line)
            grids.append(g)
        for s, g in enumerate(grids):
            for i in range(h - 1):
                for j in range(w - 1):
                    q = (g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1])
                    self.face(q if s == 0 else tuple(reversed(q)), mat)
        if len(grids) == 2 and not both:
            a, b = grids
            rim = [(0, j) for j in range(w)] + [(i, w - 1) for i in range(1, h)] + [(h - 1, j) for j in range(w - 2, -1, -1)] + [(i, 0) for i in range(h - 2, 0, -1)]
            for (i, j), (k, l) in zip(rim, rim[1:] + rim[:1]):
                self.face((a[i][j], a[k][l], b[k][l], b[i][j]), mat)
        return grids

    def build(self, body, mats):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.v, [], self.f)
        lay = me.uv_layers.new(name="UVMap")
        for l in me.loops:
            lay.data[l.index].uv = self.uv[l.vertex_index]
        for m in mats:
            me.materials.append(m)
        for p, m in zip(me.polygons, self.m):
            p.material_index = m
            p.use_smooth = True
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        groups = {}
        for i, w in enumerate(self.w):
            for b, x in w.items():
                if b not in groups:
                    if b not in body.arm.data.bones:
                        raise ValueError(f"no bone {b}")
                    groups[b] = ob.vertex_groups.new(name=b)
                groups[b].add([i], x, "REPLACE")
        ob.parent = body.arm
        ob.matrix_world.identity()
        ob.modifiers.new("Armature", "ARMATURE").object = body.arm
        me.set_sharp_from_angle(angle=math.radians(50))
        tris = sum(len(f) - 2 for f in self.f)
        log(self.name, len(self.v), "corners", tris, "triangles")
        return ob


def scatter(body, tris, count, seed, apart=0.0):
    """`count` places on the triangles `tris`, evenly by area: [(place, facing)], none nearer another than `apart`."""
    rng = np.random.default_rng(seed)
    a, b, c = (body.co[body.tri[tris][:, k]] for k in range(3))
    n = np.cross(b - a, c - a)
    area = np.linalg.norm(n, axis=1)
    out = []
    for t in rng.choice(len(tris), size=count * 12, p=area / area.sum()):
        u, v = rng.random(2)
        if u + v > 1:
            u, v = 1 - u, 1 - v
        q = a[t] + (b[t] - a[t]) * u + (c[t] - a[t]) * v
        if all(np.linalg.norm(q - o[0]) >= apart for o in out):
            out.append((q, n[t] / area[t]))
            if len(out) == count:
                break
    return out


def curve(pts, per=3):
    """A smooth line through `pts`, `per` steps between each two."""
    p = [np.asarray(q, float) for q in pts]
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        for k in range(per):
            t = k / per
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - 3 * c + d - a) * t ** 3))
    return out + [p[-1]]


def material(name, double=True):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not double
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.85
    b.inputs["Metallic"].default_value = 0.0
    return m


def export(body, objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs + [body.arm]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body.arm
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False, export_skins=True,
                              export_all_influences=False, export_yup=True, export_materials="EXPORT", export_image_format="NONE",
                              export_tangents=False)
    log("model", os.path.basename(path), os.path.getsize(path), "bytes")
