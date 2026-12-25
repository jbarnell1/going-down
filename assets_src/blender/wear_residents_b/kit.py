"""What the three builders of ruined residents share (Blender 5.3, headless): painting a figure's own texture by where a
texel lies on the body (numpy), growing tubes, strips, tags and splinters with bone weights and vertex colours, and
writing one small model that holds the same skeleton and one mesh a state. See README.md.
"""
from math import cos, pi, sin
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

REPO = Path(__file__).resolve().parents[3]


# ---------------------------------------------------------------- noise: the same everywhere, no library

def _h(i, j, k, s):
    n = (i * 374761393 + j * 668265263 + k * 1274126177 + s * 1103515245) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def noise(p, cell, seed=0):
    """Smooth noise 0 to 1 at the points p (n, 3), its lumps `cell` across (a number or three)."""
    q = np.asarray(p, dtype=np.float64) / np.asarray(cell, dtype=np.float64)
    f = np.floor(q)
    i = f.astype(np.int64)
    t = q - f
    t = t * t * (3 - 2 * t)
    out = np.zeros(len(q))
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1]) * (t[:, 2] if dz else 1 - t[:, 2])
                out += w * _h(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Rng:
    """A small counted random, so that a build gives the same model every time."""

    def __init__(self, seed):
        self.r = np.random.default_rng(seed)

    def __call__(self, a=0.0, b=1.0):
        return float(self.r.uniform(a, b))


# ---------------------------------------------------------------- the figure

def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    for o in list(bpy.data.objects):
        if o.type not in ("ARMATURE", "MESH") or o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o, do_unlink=True)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    return rig


def points(body):
    """The body's corners in the rig's rest space."""
    m = np.array(body.matrix_world)
    v = np.zeros(len(body.data.vertices) * 3, dtype=np.float32)
    body.data.vertices.foreach_get("co", v)
    v = v.reshape(-1, 3).astype(np.float64)
    return v @ m[:3, :3].T + m[:3, 3]


def image_of(material):
    return next(n.image for n in material.node_tree.nodes if n.type == "TEX_IMAGE" and n.image)


def pixels_of(image, size):
    if tuple(image.size) != (size, size):
        image = image.copy()
        image.scale(size, size)
    px = np.zeros(size * size * 4, dtype=np.float32)
    image.pixels.foreach_get(px)
    return px.reshape(size, size, 4).astype(np.float64)


class Canvas:
    """A texture whose every texel knows where on the body it lies: at (n, 3), normal (n, 3), and which bone holds it."""

    def __init__(self, body, slot, size):
        self.size = size
        self.px = pixels_of(image_of(body.data.materials[slot]), size)
        mesh = body.data
        mesh.calc_loop_triangles()
        co = points(body)
        uv = np.zeros(len(mesh.loops) * 2, dtype=np.float32)
        mesh.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        self.at = np.full((size, size, 3), np.nan)
        self.n = np.zeros((size, size, 3))
        self.bone = np.full((size, size), -1, dtype=np.int32)
        near = np.full((size, size), 9e9)
        strong = np.array([max(v.groups, key=lambda g: g.weight).group if len(v.groups) else -1 for v in mesh.vertices])
        for tri in mesh.loop_triangles:
            if tri.material_index != slot:
                continue
            p = co[list(tri.vertices)]
            q = uv[list(tri.loops)].astype(np.float64) * size
            det = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
            if abs(det) < 1e-9:
                continue
            lo = np.maximum(np.floor(q.min(0)).astype(int) - 2, 0)
            hi = np.minimum(np.ceil(q.max(0)).astype(int) + 2, size)
            if (hi <= lo).any():
                continue
            gx, gy = np.meshgrid(np.arange(lo[0], hi[0]) + .5, np.arange(lo[1], hi[1]) + .5)
            a = ((q[1, 1] - q[2, 1]) * (gx - q[2, 0]) + (q[2, 0] - q[1, 0]) * (gy - q[2, 1])) / det
            b = ((q[2, 1] - q[0, 1]) * (gx - q[2, 0]) + (q[0, 0] - q[2, 0]) * (gy - q[2, 1])) / det
            c = 1 - a - b
            # How far outside the triangle, in texels: a margin of two against seams, the nearest triangle first.
            longest = max(np.linalg.norm(q[0] - q[1]), np.linalg.norm(q[1] - q[2]), np.linalg.norm(q[2] - q[0]))
            out = np.maximum(0, -np.minimum(np.minimum(a, b), c)) * abs(det) / max(longest, 1e-6)
            sl = (slice(lo[1], hi[1]), slice(lo[0], hi[0]))
            take = (out < 2.2) & (out < near[sl] - 1e-9)
            if not take.any():
                continue
            a, b, c = np.clip(a, 0, 1), np.clip(b, 0, 1), np.clip(c, 0, 1)
            s = a + b + c
            where = (a / s)[..., None] * p[0] + (b / s)[..., None] * p[1] + (c / s)[..., None] * p[2]
            nn = np.cross(p[1] - p[0], p[2] - p[0])
            nn /= max(np.linalg.norm(nn), 1e-12)
            near[sl] = np.where(take, out, near[sl])
            self.at[sl] = np.where(take[..., None], where, self.at[sl])
            self.n[sl] = np.where(take[..., None], nn, self.n[sl])
            self.bone[sl] = np.where(take, strong[tri.vertices[0]], self.bone[sl])
        self.on = ~np.isnan(self.at[..., 0])
        self.groups = {g.name: g.index for g in body.vertex_groups}

    def get(self):
        """(points, normals, colours, alpha, bones) of the texels that lie on the body, for `put`."""
        return self.at[self.on], self.n[self.on], self.px[self.on][:, :3].copy(), np.ones(int(self.on.sum())), self.bone[self.on]

    def put(self, colour, alpha):
        out = self.px.copy()
        out[..., 3] = 1
        t = out[self.on]
        t[:, :3] = np.clip(colour, 0, 1)
        t[:, 3] = alpha
        out[self.on] = t
        # What is gone is gone past the edge of its patch of the picture too, or a thin line of it would stay.
        gone = self.on & (out[..., 3] < .5)
        kept = self.on & ~gone
        for _ in range(6):
            g, k = gone.copy(), kept.copy()
            for ax, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
                g |= np.roll(gone, by, ax)
                k |= np.roll(kept, by, ax)
            free = ~(gone | kept)
            gone |= free & g
            kept |= free & k & ~g
        out[..., 3] = np.where(gone, 0, 1)
        return out


def save_webp(px, path, quality=82):
    size = px.shape[0]
    im = bpy.data.images.new("out", size, size, alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(px.astype(np.float32).ravel())
    im.update()
    im.file_format = "WEBP"
    im.save(filepath=str(path), quality=quality)
    bpy.data.images.remove(im)


# ---------------------------------------------------------------- growing things

class Grow:
    """A mesh in the making: corners with a colour (as the eye sees it, sRGB) and bone weights."""

    def __init__(self, body=None):
        self.v, self.c, self.w, self.f = [], [], [], []
        self.body = body
        if body is not None:
            self.pts = points(body)
            names = {g.index: g.name for g in body.vertex_groups}
            self.held = [{names[g.group]: g.weight for g in v.groups if g.weight > .02} for v in body.data.vertices]

    def skin(self, p):
        """The weights of the body's nearest corners to p."""
        d = np.linalg.norm(self.pts - np.array(p), axis=1)
        out, total = {}, 0
        for i in np.argsort(d)[:4]:
            k = 1 / (d[i] + .01)
            for b, w in self.held[i].items():
                out[b] = out.get(b, 0) + w * k
                total += w * k
        return {b: w / total for b, w in out.items()}

    def weigh(self, bone, p):
        if bone is None:
            return self.skin(p)
        if callable(bone):
            return bone(p)
        return {bone: 1.0} if isinstance(bone, str) else bone

    def add(self, p, colour, weight):
        self.v.append(tuple(p))
        self.c.append(tuple(min(1, max(0, x)) for x in colour[:3]))
        self.w.append(weight)
        return len(self.v) - 1

    def tube(self, path, radii, colour, bone=None, sides=5, flat=1.0, tip=True, rough=0.0, rng=None, start=True, end=True):
        """A limb of wood, rope or bone along `path`. radii: one a point. colour: one, or one a point, or a function of
        (how far along 0 to 1, round 0 to 1), and which ring, for one marked `laid`. tip: ends in a point."""
        path = [Vector(p) for p in path]
        n = len(path)
        up = Vector((.13, .37, .92)).normalized()
        rings = []
        frame = None
        for i, p in enumerate(path):
            d = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
            if frame is None:
                x = d.cross(up)
                if x.length < .1:
                    x = d.cross(Vector((1, 0, 0)))
                x.normalize()
            else:
                x = (frame - d * frame.dot(d)).normalized()
            frame = x
            y = d.cross(x)
            t = i / max(1, n - 1)
            weight = self.weigh(bone, p)
            if i == n - 1 and tip:
                rings.append([self.add(p, self._tone(colour, i, t, 0), weight)])
                continue
            ring = []
            for s in range(sides):
                a = s / sides * 2 * pi
                r = radii[i] * (1 + (rng(-rough, rough) if rng else 0))
                ring.append(self.add(p + x * (cos(a) * r) + y * (sin(a) * r * flat), self._tone(colour, i, t, s / sides), weight))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for s in range(sides):
                e = (s + 1) % sides
                if len(b) == 1:
                    self.f.append((a[s], a[e], b[0]))
                else:
                    self.f.append((a[s], a[e], b[e], b[s]))
        if start:
            self.f.append(tuple(reversed(rings[0])))
        if end and not tip:
            self.f.append(tuple(rings[-1]))
        return rings

    @staticmethod
    def _tone(colour, i, t, a):
        if callable(colour):
            return colour(t, a, i) if getattr(colour, "laid", False) else colour(t, a)
        return colour[i] if isinstance(colour, list) else colour

    def ribbon(self, path, widths, side, colour, bone=None, thick=.006, notch=None):
        """A strip of cloth or bark with a real thickness; side: the way across it; notch: how much each corner of its
        lower end is drawn up (a torn end)."""
        path = [Vector(p) for p in path]
        n = len(path)
        rows = []
        for i, p in enumerate(path):
            d = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
            s = Vector(side if not callable(side) else side(i / (n - 1)))
            s = (s - d * s.dot(d)).normalized()
            out = s.cross(d).normalized() * thick * .5
            w = widths[i] * .5
            t = i / (n - 1)
            weight = self.weigh(bone, p)
            row = []
            for k, (a, o) in enumerate(((-1, 1), (1, 1), (1, -1), (-1, -1))):
                q = p + s * (w * a) + out * o
                if notch and i == n - 1:
                    q -= d * notch[0 if a < 0 else 1]
                row.append(self.add(q, self._tone(colour, i, t, k / 4), weight))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for k in range(4):
                e = (k + 1) % 4
                self.f.append((a[k], b[k], b[e], a[e]))
        self.f.append(tuple(rows[0]))
        self.f.append(tuple(reversed(rows[-1])))

    def plate(self, at, x, y, size, thick, colour, bone, corner=.25, dark=None):
        """A small flat tag with one corner cut: a badge."""
        x, y = Vector(x).normalized(), Vector(y).normalized()
        z = x.cross(y).normalized()
        w, h = size[0] / 2, size[1] / 2
        c = min(w, h) * corner * 2
        shape = [(-w, -h), (w, -h), (w, h - c), (w - c, h), (-w, h)]
        weight = self.weigh(bone, at)
        front = [self.add(Vector(at) + x * a + y * b + z * thick / 2, colour, weight) for a, b in shape]
        back = [self.add(Vector(at) + x * a + y * b - z * thick / 2, dark or colour, weight) for a, b in shape]
        self.f.append(tuple(front))
        self.f.append(tuple(reversed(back)))
        for i in range(5):
            j = (i + 1) % 5
            self.f.append((front[i], back[i], back[j], front[j]))

    def mesh_from(self, bm, colour, weight):
        """A bmesh's corners and faces, colour and weight given by functions of the point (and the normal)."""
        bm.normal_update()
        base = {}
        for v in bm.verts:
            base[v.index] = self.add(v.co, colour(v.co, v.normal), weight(v.co))
        for f in bm.faces:
            self.f.append(tuple(base[v.index] for v in f.verts))

    def tris(self):
        return sum(len(f) - 2 for f in self.f)

    def build(self, name, rig, smooth=True):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.f)
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        # As they are, not made linear as the format would have it: the game's renderer (Compatibility) takes a corner's
        # colour for what is shown on the screen. Made linear here, it is darkened twice: a sixth of the light.
        for i, c in enumerate(self.c):
            layer.data[i].color = [*c, 1]
        mesh.color_attributes.active_color = layer
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        for i, w in enumerate(self.w):
            top = sorted(w.items(), key=lambda b: -b[1])[:4]
            total = sum(x for _, x in top)
            for b, x in top:
                g = ob.vertex_groups.get(b) or ob.vertex_groups.new(name=b)
                g.add([i], x / total, "REPLACE")
        for p in mesh.polygons:
            p.use_smooth = smooth
        mat = bpy.data.materials.get("wear") or bpy.data.materials.new("wear")
        mat.use_nodes = True
        nt = mat.node_tree
        if not nt.nodes.get("vc"):
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.name, vc.layer_name = "vc", "Color"
            bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
            bsdf.inputs["Roughness"].default_value = .9
            gamma = nt.nodes.new("ShaderNodeGamma")       # for Blender's own pictures only
            gamma.inputs[1].default_value = 2.2
            nt.links.new(vc.outputs[0], gamma.inputs[0])
            nt.links.new(gamma.outputs[0], bsdf.inputs["Base Color"])
        mesh.materials.append(mat)
        ob.parent = rig
        mod = ob.modifiers.new("Armature", "ARMATURE")
        mod.object = rig
        return ob


def front_of(body, start=-9.0):
    """Where the front of the body is (its y) at a point across and up, or `other`."""
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromPolygons([tuple(p) for p in points(body)], [tuple(p.vertices) for p in body.data.polygons])

    def at(x, z, other=0.0, since=start):
        hit = tree.ray_cast(Vector((x, since, z)), Vector((0, 1, 0)))
        return hit[0].y if hit[0] is not None else other
    return at


def limb(a, b, n, sag=0.0, wander=0.0, rng=None, out=(0, 0, 0)):
    """n + 1 points from a to b, bowed towards `out`, sagging, and wandering a little."""
    a, b, out = Vector(a), Vector(b), Vector(out)
    pts = []
    for i in range(n + 1):
        t = i / n
        k = 4 * t * (1 - t)
        p = a.lerp(b, t) + out * k - Vector((0, 0, sag)) * k
        if rng and 0 < i < n:
            p += Vector((rng(-1, 1), rng(-1, 1), rng(-1, 1))) * wander
        pts.append(p)
    return pts


def export(objects, rig, path):
    """The skeleton (no clips) and the meshes given, nothing else."""
    if rig.animation_data:
        rig.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    bpy.ops.object.select_all(action="DESELECT")
    for o in [rig, *objects]:
        o.hide_set(False)
        o.select_set(True)
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_texcoords=False,
                              export_materials="EXPORT", export_yup=True)
    print(f"{path.name}: {path.stat().st_size:,} bytes")
