"""The Groundskeeper's second and third state (floors 12 and 19), from groundskeeper_v2.glb as it is in the game.

    blender -b --factory-startup -t 4 --python-exit-code 1 --python build_keeper.py

Out: godot/assets/entities/worn/keeper_worn.glb (the skeleton and the meshes worn_2 and worn_3) and
keeper_2.webp, keeper_3.webp (his own painted skin, worn, with the parts that are gone cut out of it).
Second: the coverall has come open down the left flank and there is nothing in it but a root for a spine and a few
branches for ribs; the split in the face gapes. Third: the whole trunk is a cage of branches with the badges hung in it,
one shin is roots, and the head has split in two halves that lean apart, with a pale rim
and pale ribs in the dark between.
"""
import sys
from math import cos, pi, sin
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kit
from kit import Grow, Rng, limb, noise, step

SRC = kit.REPO / "godot/assets/entities/groundskeeper_v2.glb"
OUT = kit.REPO / "godot/assets/entities/worn"
SIZE = 512
MID = .004           # where the split in the face runs
SPINE = [(1.51, "Hips"), (1.69, "Spine"), (1.86, "Spine1"), (2.04, "Chest")]

ROOT = (.20, .168, .132)
ROOT_PALE = (.42, .362, .28)
SAP = (.64, .565, .44)
HEART = (.125, .098, .078)
BARK = (.15, .125, .105)
CLOTH = (.255, .235, .185)
VINE = (.235, .20, .125)
TAGS = [(.50, .50, .47), (.42, .43, .42), (.58, .52, .36), (.55, .36, .13), (.33, .35, .36)]


def trunk(p):
    z = p[2]
    if z <= SPINE[0][0]:
        return {"Hips": 1.0}
    for (a, one), (b, two) in zip(SPINE, SPINE[1:]):
        if z < b:
            t = (z - a) / (b - a)
            return {one: 1 - t, two: t}
    return {"Chest": 1.0}


def wood(rng, base=ROOT, pale=ROOT_PALE, tip=.0):
    """Wood lit along one side of itself, paler to the tip, in short uneven bands."""
    k = rng(0, 9)

    def tone(t, a):
        side = .5 + .5 * cos(2 * pi * a)
        band = .5 + .5 * sin(t * 23 + k + 3 * a)
        m = min(1, .16 + .42 * side * band + tip * max(0, t - .55) * 2.2)
        return tuple(x * (1 - m) + y * m for x, y in zip(base, pale))
    return tone


# ---------------------------------------------------------------- the skin

def hole(p, how):
    """How far inside a part that is gone (over 0: gone), for points on the body."""
    x, y, z = p.T
    rag = (noise(p, (.05, .05, .11), 3) - .5) * .11 + (noise(p, .022, 4) - .5) * .035
    low = np.where((np.abs(x) > .09) & (y < -.05), 1.49, 1.55)      # the pouches at the belt go with it
    if how == 2:
        flank = np.minimum(np.minimum(x - .012, z - low), 1.965 - z - .25 * np.maximum(0, .1 - x))
        gone = flank + rag
        return np.where((np.abs(x) < .32) & (y > -.24) & (y < .17), gone, -1)
    # The third time: all of the trunk between the belt and the yoke of the shoulders.
    trunk_gone = np.minimum(z - low, 1.985 - z + .10 * np.abs(x)) + rag
    trunk_gone = np.where((np.abs(x) < .32) & (y > -.24) & (y < .17), trunk_gone, -1)
    shin = np.minimum(z - .27, .735 - z) + rag * .8
    shin = np.where((x > .05) & (x < .32), shin, -1)
    return np.maximum(trunk_gone, shin)


def skin(body, how):
    can = kit.Canvas(body, 0, SIZE)
    p, n, c, alpha, bone = can.get()
    x, y, z = p.T
    g = can.groups
    lum = c.mean(1, keepdims=True)
    # Moss and cloth have lost their green; what was wet is dry.
    dry = np.array([1.10, .98, .80]) * lum
    c = c * (.35 if how == 2 else .15) + dry * (.65 if how == 2 else .85)
    # Bark over the cloth from the feet and the hands up: long cracks with pale lips.
    grain = noise(p, (.016, .016, .16), 7)
    crack = step(.56, .60, grain) * step(.70, .64, grain)
    dark = step(.44, .36, grain)
    legs = step(1.0 if how == 2 else 1.5, .55 if how == 2 else .9, z + (noise(p, .12, 9) - .5) * .5)
    arms = step(.24, .40, np.abs(x)) * (z > .4)
    over = np.clip(np.maximum(legs, arms) * (.8 if how == 2 else 1.0), 0, 1)
    c += (np.array(SAP) * .62 - c) * (crack * over * (.45 if how == 2 else .75))[:, None]
    c *= (1 - .45 * dark * over)[:, None]
    # The face: bark right round the skull, split wider.
    head = (bone == g["Head"]) & (z > 2.2) & (z < 2.66) & (y < .06)
    face = head & (y < -.10)
    grainy = .5 + .5 * np.sin(x * 360 + np.sin(z * 32) * 2.3) * np.sin(z * 20 + x * 80)
    bark = np.array(BARK) * (.75 + .85 * grainy)[:, None]
    c = np.where(face[:, None], bark, c)
    off = np.abs(x - MID - .008 * np.sin(z * 47))
    t = np.clip((z - 2.215) / .39, 0, 1)
    wide = .040 * np.sin(np.pi * t) ** .7
    lip = wide + .017 * np.sin(np.pi * t) ** .5
    c = np.where((face & (off < lip))[:, None], np.array(SAP) * (.72 + .4 * grainy)[:, None], c)
    c = np.where((face & (off < wide))[:, None], np.array([.012, .010, .010]), c)
    # Torn cloth is lighter at its edge, and thin before it goes.
    h = hole(p, how)
    edge = step(-.035, -.004, h) * (h < 0)
    c += (np.array([.30, .27, .20]) - c) * (.55 * edge)[:, None]
    alpha = np.where(h > 0, 0.0, 1.0)
    # The badges and the beard hang in front of the hole and stay.
    alpha = np.where((bone == g["Badges"]) | (bone == g["Hand.R"]) | (bone == g["Hand.L"]), 1.0, alpha)
    if how == 3:
        alpha = np.where(skull(p) & (bone == g["Head"]), 0.0, alpha)
    c = c * (1.075 if how == 2 else 1.09)      # dry is as light as damp was: he is seen as well as ever
    kit.save_webp(can.put(c, alpha), OUT / f"keeper_{how}.webp")


def skull(p):
    """The head itself, without the dead branch, the neck and the beard."""
    x, y, z = p.T
    ball = (np.abs(x + .005) < .152) & (y > -.36) & (z < 2.66) & (z > np.where(y < -.10, 2.185, 2.30))
    branch = (x > .085) & (z > 2.555 - .4 * (x - .085)) & (y > -.15)
    twig = (x > .03) & (x < .135) & (z > 2.55) & (z < 2.72) & (y > -.2)
    return (ball & ~branch) | twig


# ---------------------------------------------------------------- the parts

def spine_root(g, rng, n):
    """A root for a spine: strands wound round each other from the belt to the yoke."""
    for k in range(n):
        a0 = k / n * 2 * pi
        pts, rad = [], []
        for i in range(9):
            t = i / 8
            a = a0 + t * 4.4
            r = .024 + .016 * abs(sin(3 * pi * t))
            pts.append((cos(a) * r + .012 * sin(5 * t), .055 + sin(a) * r - .035 * sin(pi * t), 1.44 + .60 * t))
            rad.append(.024 - .006 * sin(pi * t) + rng(-.003, .003))
        g.tube(pts, rad, wood(rng), trunk, sides=5, tip=False)


def rib(g, rng, side, z, reach, close, rise=.0, thick=.022, twig=True):
    """A branch from the root round the flank to the front, bent at its knots."""
    pts, rad = [], []
    n = 6
    for i in range(n + 1):
        t = i / n
        a = -.5 * pi + t * (pi * close)          # from the back, round the side, to the front
        px = side * reach * max(0.0, cos(a)) ** .8 if cos(a) > 0 else -side * reach * .25 * (-cos(a))
        py = -.045 - .125 * sin(a)
        pts.append(Vector((px + .008, py, z + rise * sin(t * pi * .6) - .05 * t * t)) + Vector((rng(-1, 1), rng(-1, 1), rng(-1, 1))) * .008 * (0 < i < n))
        rad.append(thick * (1.25 - .75 * t) * (1.25 if i % 3 == 0 else 1.0))
    g.tube(pts, rad, wood(rng, tip=.5), trunk, sides=4, start=False)
    if twig:
        i = int(rng(3, 4.9))
        d = Vector((side * rng(.5, 1), rng(-.5, .3), rng(-.3, .9))).normalized()
        q = pts[i]
        g.tube([q, q + d * .05, q + d * .085 + Vector((0, 0, .028))], [.012, .009, .003], wood(rng, tip=.8), trunk, sides=4, start=False)
    return pts


def badge(g, rng, at, bone, big=1.0):
    a = rng(-.9, .9)
    lean = rng(-.35, .35)
    x = Vector((cos(a), sin(a), sin(lean) * .4))
    y = Vector((-sin(lean), rng(-.15, .15), 1))
    tone = TAGS[int(rng(0, 4.99))]
    g.plate(at, x, y, (.054 * big, .080 * big), .008, tone, bone, dark=tuple(v * .72 for v in tone))


def cord(g, rng, a, b, sag, bone, tags):
    pts = limb(a, b, 6, sag=sag, wander=.004, rng=rng)
    g.tube(pts, [.0045] * 7, VINE, bone, sides=3, tip=False)
    for k in range(tags):
        t = (k + .7) / (tags + .4)
        i = min(5, int(t * 6))
        p = pts[i].lerp(pts[i + 1], t * 6 - i)
        badge(g, rng, p - Vector((0, rng(-.006, .012), .038)), bone)


def drop(g, rng, top, length, tags, bone):
    """One line hanging straight down with badges tied up it."""
    top = Vector(top)
    end = top - Vector((rng(-.015, .015), rng(-.01, .01), length))
    g.tube([top, top.lerp(end, .5) + Vector((.005, 0, 0)), end], [.004] * 3, VINE, bone, sides=3, tip=False)
    for k in range(tags):
        p = top.lerp(end, 1 - k * .42 / max(1, length / .16))
        badge(g, rng, p, bone, rng(.9, 1.12))


def torn_strip(g, rng, at, length, width, side, bone, lean=(0, 0, 0)):
    at = Vector(at)
    pts = [at + Vector(lean) * t * t + Vector((rng(-.01, .01), rng(-.01, .01), -length * t)) for t in (0, .3, .65, 1)]
    k = rng(.8, 1.25)
    tone = [tuple(c * k * m for c in CLOTH) for m in (1, .95, 1.1, 1.6)]
    g.ribbon(pts, [width, width * .95, width * .7, width * .35], side, tone, bone, notch=(rng(0, .05), rng(0, .05)))


def wrap(g, rng, bones, turns, r0, r1, n=16, thick=.011, thorn=3, phase=0.0):
    """A root wound up an arm or a leg, along the bones' heads given in order, thorns on it."""
    line = [Vector(b) for b in bones]
    whole = sum((b - a).length for a, b in zip(line, line[1:]))

    def at(t):
        d = t * whole
        for a, b in zip(line, line[1:]):
            if d <= (b - a).length + 1e-9:
                return a.lerp(b, d / (b - a).length), (b - a).normalized()
            d -= (b - a).length
        return line[-1], (line[-1] - line[-2]).normalized()

    pts = []
    for i in range(n + 1):
        t = i / n
        p, d = at(t)
        x = d.cross(Vector((0, 1, 0))).normalized()
        y = d.cross(x)
        a = phase + t * turns * 2 * pi
        pts.append(p + (x * cos(a) + y * sin(a)) * (r0 + (r1 - r0) * t))
    g.tube(pts, [thick * (1.1 - .6 * i / n) for i in range(n + 1)], wood(rng, tip=.3), None, sides=4)
    for k in range(thorn):
        i = 2 + int((k + rng(.1, .8)) / thorn * (n - 4))
        p, d = at(i / n)
        out = (pts[i] - p).normalized()
        g.tube([pts[i], pts[i] + out * .035 + d * -.012, pts[i] + out * .05 + d * -.045], [.007, .005, .002], wood(rng, tip=1.), None, sides=3, start=False)


def back_limb(g, rng, side, z, out, up, thick=.027):
    """What grows out of his back, come round and over the shoulder: a bent root with a fork."""
    a = Vector((side * .05, .24, z))
    b = Vector((side * out * .55, .27, z + up * .55))
    c = Vector((side * out * .92, .17, z + up * .92))
    d = Vector((side * out, .05, z + up * .78))
    pts = [a, a.lerp(b, .55) + Vector((0, .03, .01)), b, b.lerp(c, .5) + Vector((0, .015, .02)), c, d]
    g.tube(pts, [thick, thick * .95, thick * .85, thick * .7, thick * .5, .002], wood(rng, tip=.7), "Chest", sides=5, start=False)
    q = b.lerp(c, .4)
    g.tube([q, q + Vector((side * .03, .03, .06)), q + Vector((side * .015, .02, .12))], [thick * .55, thick * .4, .002], wood(rng, tip=1.), "Chest", sides=4, start=False)
    g.tube([c, c + Vector((side * .05, -.01, .03)), c + Vector((side * .075, -.05, .0))], [thick * .42, thick * .3, .002], wood(rng, tip=1.), "Chest", sides=4, start=False)


def split_head(g, body, rng, lean):
    """The skull cut down the split and laid open: each half turned out about the jaw, pale wood inside, a dark heart."""
    names = {v.name: v.index for v in body.vertex_groups}
    pts = kit.points(body)
    use = np.zeros(len(pts), bool)
    head = names["Head"]
    for v in body.data.vertices:
        use[v.index] = sum(w.weight for w in v.groups if w.group == head) > .5
    use &= skull(pts)
    whole = bmesh.new()
    whole.from_mesh(body.data)
    whole.transform(body.matrix_world)
    whole.verts.ensure_lookup_table()
    bmesh.ops.delete(whole, geom=[v for v in whole.verts if not use[v.index]], context="VERTS")
    bmesh.ops.remove_doubles(whole, verts=whole.verts, dist=.0025)
    # Its outside only: Meshy's skull holds a second one.
    hull = bmesh.ops.convex_hull(whole, input=whole.verts)["geom"]
    keep = {e for e in hull if isinstance(e, bmesh.types.BMVert)}
    bmesh.ops.delete(whole, geom=[f for f in whole.faces if f not in set(hull)], context="FACES_ONLY")
    bmesh.ops.delete(whole, geom=[v for v in whole.verts if v not in keep or not v.link_faces], context="VERTS")
    ob = bpy.data.objects.new("skull", bpy.data.meshes.new("skull"))
    whole.to_mesh(ob.data)
    whole.free()
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    re = ob.modifiers.new("re", "REMESH")
    re.mode, re.voxel_size = "VOXEL", .024
    de = ob.modifiers.new("de", "DECIMATE")
    de.ratio = .19
    bpy.context.view_layer.update()
    solid = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(ob)
    for side in (-1, 1):
        bm = bmesh.new()
        bm.from_mesh(solid)
        cut = bmesh.ops.bisect_plane(bm, geom=[*bm.verts, *bm.edges, *bm.faces], plane_co=(MID, 0, 0), plane_no=(side, 0, 0), clear_inner=True)
        rim = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        # The half under the dead branch is broken off short, along a slope and in teeth.
        if side > 0:
            bmesh.ops.bisect_edges(bm, edges=[e for e in bm.edges if any(v.co.z > 2.5 for v in e.verts)], cuts=1)
            for v in bm.verts:
                top = 2.585 - .55 * max(0, .10 - v.co.x) + .035 * sin(v.co.x * 95 + v.co.y * 61) + .02 * sin(v.co.y * 140)
                v.co.z = min(v.co.z, top)
            rim = [e for e in bm.edges if e.is_boundary]
        # The wound: from the rim inwards two steps to a hollow heart, ragged.
        fill = bmesh.ops.triangle_fill(bm, edges=rim, use_beauty=True)
        faces = [f for f in fill["geom"] if isinstance(f, bmesh.types.BMFace)]
        for depth, thick in ((.0, .030), (.034, .022)):
            got = bmesh.ops.inset_region(bm, faces=faces, thickness=thick, depth=0)
            for v in {v for f in faces for v in f.verts}:
                v.co.x += side * depth
        deep = {v for f in faces for v in f.verts}
        ring = {v for v in bm.verts if abs(v.co.x - MID) < 1e-4}
        for v in ring:      # torn along the grain
            v.co.x += side * (.010 * sin(v.co.z * 130) * cos(v.co.y * 60) - .006)
        deep_at = {tuple(round(c, 5) for c in v.co) for v in deep}
        ring_at = {tuple(round(c, 5) for c in v.co) for v in ring}
        colours = {}
        for v in bm.verts:
            key = tuple(round(c, 5) for c in v.co)
            grain = .5 + .5 * sin(v.co.x * 330 + sin(v.co.z * 37) * 2.3) * sin(v.co.z * 29 + v.co.y * 70)
            if key in deep_at:
                col = HEART
            elif key in ring_at:
                m = .60 + .34 * float(noise(np.array([[*v.co]]), (.05, .035, .06), 21 + side)[0]) + .15 * grain
                col = tuple(s * m for s in SAP)
            else:
                col = tuple(b * (.75 + .85 * grain) for b in BARK)
            colours[key] = col
        pivot = Vector((MID + side * .03, -.12, 2.20))
        turn = Matrix.Rotation(side * lean[0 if side < 0 else 1], 4, "Y") @ Matrix.Rotation(side * (.62 if side < 0 else .42), 4, "Z")
        look = {}
        for v in bm.verts:
            key = tuple(round(c, 5) for c in v.co)
            v.co = pivot + turn @ (v.co - pivot)
            look[tuple(round(c, 5) for c in v.co)] = colours[key]
        # What it was closed round: pale ribs from the back of the hollow to the front, like a cage; some are snapped.
        heart = [turn.to_3x3().transposed() @ (v.co - pivot) for v in bm.verts if look[tuple(round(c, 5) for c in v.co)] == HEART]
        low, high = min(p.z for p in heart), max(p.z for p in heart)
        count = 6 if side < 0 else 4
        for k in range(count):
            z = low + (high - low) * (k + .75 + rng(-.12, .12)) / (count + .5)
            near = sorted(heart, key=lambda p: abs(p.z - z))[:7]
            back, fore = max(p.y for p in near) + .014, min(p.y for p in near) - .014
            x = sum(p.x for p in near) / len(near)
            whole_way = 1.0 if (k * 2 + side) % 5 else .56
            path = [Vector((x - side * .034 * sin(pi * min(1, t * whole_way)), back + (fore - back) * t * whole_way, z + .016 * sin(pi * t) + .010 * sin(t * 9 + k))) for t in (0, .33, .67, 1)]
            shade = rng(.66, .86)
            tone = tuple(c * shade for c in SAP)
            g.tube([pivot + turn @ p for p in path], [.016, .0145, .0155, .014 if whole_way == 1 else .004], tone, "Head", sides=4)
        # Teeth of torn wood from the rim across the gap.
        front_rim = sorted((v.co.copy() for v in bm.verts if tuple(round(c, 5) for c in v.co) in {k for k in look if look[k][0] > .25}), key=lambda p: p.z)
        for k in range(6):
            z = 2.25 + .052 * k + rng(-.024, .024)
            near = sorted(front_rim, key=lambda p: abs(p.z - z) * 3 + p.y)[:1]
            if near:
                a = near[0]
                length = rng(.03, .095)
                shade = rng(.6, 1.05)
                tone = tuple(c * shade for c in SAP)
                g.tube([a + Vector((side * .008, .012, 0)), a + Vector((-side * length * .5, -.012, .010)), a + Vector((-side * length, -.004, .034))], [.012, .009, .002], tone, "Head", sides=3, start=False)
        g.mesh_from(bm, lambda p, n: look[tuple(round(c, 5) for c in p)], lambda p: {"Head": 1.0})
        bm.free()


def front(body):
    """Where the front of the face is (its y) at a point across and up."""
    from mathutils.bvhtree import BVHTree
    pts = kit.points(body)
    tree = BVHTree.FromPolygons([tuple(p) for p in pts], [tuple(p.vertices) for p in body.data.polygons])

    def at(x, z):
        hit = tree.ray_cast(Vector((x, -.6, z)), Vector((0, 1, 0)))
        return hit[0].y if hit[0] is not None and hit[0].y < -.1 else -.2
    return at


def splinters(g, rng, body):
    """Pale lips of torn wood down the split of the face, and splinters across it."""
    y_at = front(body)
    for side in (-1, 1):
        pts, rad = [], []
        for i in range(10):
            t = .03 + .94 * i / 9
            z = 2.222 + .385 * t
            x = MID + .008 * sin(z * 47) + side * (.046 * sin(pi * t) ** .7)
            pts.append((x, y_at(x, z) - .004, z))
            rad.append((.0145 if i % 3 else .009) * sin(pi * t) ** .5 + rng(-.004, .004))
        g.tube(pts, rad, lambda t, a: tuple(c * (.72 + .30 * sin(t * 41 + side) * cos(6.28 * a)) for c in SAP), "Head", sides=5)
    for z, s in ((2.29, 1), (2.37, -1), (2.46, 1), (2.52, -1)):
        x = MID + s * .044
        a = Vector((x, y_at(x, z) - .006, z))
        g.tube([a, a + Vector((-s * .030, -.012, .018)), a + Vector((-s * .056, -.006, .055))], [.010, .008, .002], SAP, "Head", sides=3, start=False)


def shoots(g, rng):
    """Thin dead shoots that stand out of the split head. None is higher than the old branch."""
    for x, y, h, dx in ((-.02, -.08, .30, -.05), (.0, -.05, .36, .015), (.012, -.10, .22, .05), (-.012, -.02, .25, -.02)):
        a = Vector((MID + x, y, 2.27))
        g.tube([a, a + Vector((dx * .3, 0, h * .4)), a + Vector((dx * .7 + .012, .01, h * .72)), a + Vector((dx, 0, h))], [.017, .015, .011, .002], wood(rng, tip=.9), "Head", sides=4, start=False)
        q = a + Vector((dx * .7 + .012, .01, h * .72))
        g.tube([q, q + Vector((.03 if dx > 0 else -.03, -.01, .05))], [.006, .002], wood(rng, tip=1.), "Head", sides=3, start=False)


def second(body):
    rng = Rng(12)
    g = Grow(body)
    spine_root(g, rng, 3)
    for z, reach, close, rise in ((1.735, .20, .82, .02), (1.835, .23, .9, .03), (1.93, .21, .74, .01)):
        rib(g, rng, 1, z, reach, close, rise)
    cord(g, rng, (.03, -.13, 1.93), (.20, -.02, 1.84), .05, trunk, 4)
    drop(g, rng, (.10, -.05, 1.95), .22, 2, trunk)
    drop(g, rng, (.055, -.01, 1.93), .13, 1, trunk)
    for x, y, l, w in ((.05, -.165, .20, .05), (.17, .06, .23, .06), (.22, -.03, .16, .05), (.10, .10, .28, .055)):
        torn_strip(g, rng, (x, y, 1.985), l, w, (1, .2, 0), trunk, (.02, 0, 0))
    splinters(g, rng, body)
    back_limb(g, rng, -1, 1.90, .43, .50, .034)
    back_limb(g, rng, 1, 1.78, .44, .22, .026)
    wrap(g, rng, [(-.25, -.02, 2.06), (-.42, .04, 1.62), (-.60, -.085, 1.24)], 3.0, .075, .042, n=14, thorn=4)
    for x, y, z, l in ((-.36, .07, 1.72, .24), (-.44, .08, 1.58, .30), (.44, .10, 1.56, .30), (.52, .09, 1.42, .22)):
        torn_strip(g, rng, (x, y, z), l, .045, (.4, 1, 0), "Forearm.L" if x > .4 else ("Forearm.R" if x < -.4 else "UpperArm.R"), (.03 * (1 if x > 0 else -1), .05, 0))
    return g


def third(body):
    rng = Rng(19)
    g = Grow(body)
    spine_root(g, rng, 3)
    for side, rows in ((1, ((1.75, .205, .84), (1.845, .245, .9), (1.94, .225, .8))),
                       (-1, ((1.785, .215, .9), (1.89, .24, .8)))):
        for z, reach, close in rows:
            rib(g, rng, side, z, reach, close, .03, thick=.024)
    # The badges of those before, hung where the heart and the lungs were.
    for x, y, top, l, n in ((-.09, -.07, 1.97, .17, 2), (-.045, -.03, 1.97, .28, 3), (.0, -.09, 1.97, .14, 1), (.045, -.05, 1.97, .20, 2),
                            (.09, -.02, 1.97, .24, 2), (.13, -.08, 1.96, .16, 1), (-.13, -.02, 1.96, .21, 2)):
        drop(g, rng, (x, y, top), l, n, trunk)
    for x, y, l, w in ((-.17, -.10, .20, .055), (-.21, .05, .27, .06), (.20, -.06, .17, .05), (.18, .08, .24, .06), (-.06, .12, .20, .06)):
        torn_strip(g, rng, (x, y, 2.0), l, w, (1, .3, 0), trunk, (.02 if x > 0 else -.02, 0, 0))
    n0 = g.tris()
    split_head(g, body, rng, (.13, .40))
    print('head', g.tris() - n0, 'of', g.tris())
    # The dead branch still holds to the broken half.
    g.tube([(.195, -.115, 2.67), (.178, -.125, 2.59), (.165, -.13, 2.50), (.12, -.13, 2.36)], [.022, .034, .032, .012], wood(rng), "Head", sides=5, tip=False)
    shoots(g, rng)
    back_limb(g, rng, -1, 1.92, .50, .56, .038)
    back_limb(g, rng, -1, 1.80, .52, .18, .028)
    back_limb(g, rng, 1, 1.80, .54, .30, .034)
    # One shin is roots, from the knee to the foot.
    for k in range(4):
        a0 = k / 4 * 2 * pi
        pts = []
        for i in range(7):
            t = i / 6
            a = a0 + t * 3.6
            r = .038 - .022 * sin(pi * t) + .008 * sin(9 * t + k)
            c = Vector((.17, -.105, .79)).lerp(Vector((.172, .03, .20)), t)
            pts.append(c + Vector((cos(a) * r, sin(a) * r, 0)))
        g.tube(pts, [.018, .017, .015, .014, .015, .017, .013], wood(rng, tip=.2), None, sides=4, tip=False)
    for a, l in ((.3, .17), (1.7, .24), (3.1, .19), (4.6, .26)):
        torn_strip(g, rng, (.17 + cos(a) * .065, -.095 + sin(a) * .065, .80), l, .045, (-sin(a), cos(a), 0), "Shin.L", (cos(a) * .02, sin(a) * .02, 0))
    wrap(g, rng, [(-.25, -.02, 2.06), (-.42, .04, 1.62), (-.60, -.085, 1.24)], 3.5, .078, .044, n=14, thorn=4)
    wrap(g, rng, [(.27, -.01, 2.05), (.40, .06, 1.62), (.60, .05, 1.24)], 2.5, .08, .045, n=12, thorn=3, phase=2.)
    for x, y, z, l in ((-.36, .07, 1.72, .30), (-.46, .08, 1.54, .36), (.44, .10, 1.56, .36), (.52, .09, 1.42, .28), (.34, .08, 1.78, .24)):
        torn_strip(g, rng, (x, y, z), l, .045, (.4, 1, 0), "Forearm.L" if x > .4 else ("Forearm.R" if x < -.4 else ("UpperArm.R" if x < 0 else "UpperArm.L")), (.03 * (1 if x > 0 else -1), .05, 0))
    return g


def main():
    rig = kit.load(SRC)
    body = next(o for o in bpy.data.objects if o.type == "MESH")
    OUT.mkdir(parents=True, exist_ok=True)
    made = []
    for how, make in ((2, second), (3, third)):
        skin(body, how)
        g = make(body)
        made.append(g.build(f"worn_{how}", rig))
        print(f"worn_{how}: {g.tris()} triangles, {len(g.v)} corners")
    kit.export(made, rig, OUT / "keeper_worn.glb")


main()
