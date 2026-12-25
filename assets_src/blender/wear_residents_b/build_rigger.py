"""The Rigger's second and third state (floors 13 and 20), from rigger_v2.glb as it is in the game.

    blender -b --factory-startup -t 4 --python-exit-code 1 --python build_rigger.py

Out: godot/assets/entities/worn/rigger_worn.glb (the skeleton and the meshes worn_2 and worn_3) and rigger_2.webp,
rigger_3.webp (his own painted skin, worn, with the parts that are gone cut out of it).
Second: the ropes have grown into him. Lashings lie sunk in the great body, lines run from his knees to the harness, the
mouth is laced shut. Third: the rope is most of him. The great body is a net with a coil in it, two shins are braids, the
jaw is gone and rope comes out where it was, and the helmet is broken open over a skull wound in line.
"""
import sys
from math import cos, pi, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kit
from kit import Grow, Rng, limb, noise, step

SRC = kit.REPO / "godot/assets/ward/rigger_v2.glb"
OUT = kit.REPO / "godot/assets/entities/worn"
SIZE = 512

ROPE = (.70, .61, .483)
ROPE_DARK = (.27, .22, .175)
OLD = (.42, .352, .30)
VEST = (.34, .315, .265)
TRAIL = (0, 1, -.16)            # ends lie back along him: he goes on walls as well as decks

KNEE = {"L1": (1.94, -2.79, .81), "L2": (1.97, -2.77, .42), "L3": (2.30, -1.89, .48),
        "R1": (-1.85, -2.79, .81), "R2": (-1.88, -2.73, .43), "R3": (-2.20, -1.86, .51)}
FOOT = {"L1": (2.94, -3.90, -2.18), "L2": (3.06, -3.10, -1.73), "L3": (3.75, -1.74, -1.87),
        "R1": (-2.92, -3.92, -2.11), "R2": (-3.02, -3.03, -1.75), "R3": (-3.67, -1.73, -1.87)}


SHADE = 1.0     # of all laid rope made from now on


def twist(base=ROPE, dark=ROPE_DARK, k=0.0, dirt=.35):
    """Laid rope: a pale strand and a dark groove that go round it, dirtier in patches."""
    shade = SHADE

    def tone(t, a, i):
        lay = (0, .85, .15, 1, .5)[(round(a * 20) // 4 + i) % 5]
        soil = dirt * (.5 + .5 * sin(t * 17 + k * 5))
        m = min(1, .78 * lay + soil)
        return tuple((x * (1 - m) + y * m) * shade for x, y in zip(base, dark))
    tone.laid = True
    return tone


# ---------------------------------------------------------------- the skin

def bulb(p, bone, g):
    return (bone == g["abdomen"]) & (p[:, 1] > -.75)


def hole(p, bone, g, how):
    """How far inside a part that is gone (over 0: gone), for points on the body."""
    x, y, z = p.T
    rag = (noise(p, (.30, .34, .30), 3) - .5) * .62 + (noise(p, .12, 4) - .5) * .10
    if how == 2:
        # The old hole in the great body has torn on, over the top and down the left.
        d = np.linalg.norm((p - np.array([1.05, .75, .75])) / np.array([1.0, 1.05, .85]), axis=1)
        return np.where(bulb(p, bone, g), 1.0 - d + rag, -1)
    # The third time: patches of skin on a net, no more.
    gone = (noise(p, (.62, .70, .62), 11) - .43) * 2.2 + rag * .55
    gone = np.where(bulb(p, bone, g), gone, -1)
    # The lower halves of two legs, between the wrapped knee and the foot.
    for leg in ("L1", "R3"):
        a, b = np.array(KNEE[leg]), np.array(FOOT[leg])
        ax = (b - a) / np.linalg.norm(b - a)
        t = (p - a) @ ax / np.linalg.norm(b - a)
        near = bone == g[f"leg_{leg}_tibia"]
        gone = np.where(near, np.minimum(t - .16, .90 - t) * 3 + rag * .5, gone)
    # The belly between the vest's sides.
    front = (y < -2.25) & (np.abs(x - .02) < .36) & (z > -.25) & (z < 1.35)
    gone = np.where(front, np.minimum(np.minimum(z + .15, 1.2 - z) * 1.6, .34 - np.abs(x - .02)) + rag * .35, gone)
    return gone


def jaw(p, bone, g):
    x, y, z = p.T
    return ((bone == g["head"]) | (bone == g["neck"])) & (y < -2.34) & (z < 3.60 + .02 * np.sin(x * 40)) & (z > 3.16)


def shell(p, bone, g):
    """The part of the helmet that is broken away, behind the lamp on his left."""
    x, y, z = p.T
    line = .02 + .06 * np.sin(z * 19) + .05 * np.sin(y * 23)
    return (bone == g["head"]) & (x > line) & (z > 3.93 + .05 * np.sin(y * 31)) & (y > -2.62)


def skin(body, how, rounds):
    can = kit.Canvas(body, 0, SIZE)
    p, n, c, alpha, bone = can.get()
    g = can.groups
    x, y, z = p.T
    lum = c.mean(1, keepdims=True)
    # The blood has gone out of it: from plum to the grey of old rope, further the third time.
    grey = lum * np.array([1.04, .98, .92])
    plum = step(.0, .07, (c[:, 0] + c[:, 2]) / 2 - c[:, 1])[:, None]      # the skin, not the vest and the straps
    m = (.55 if how == 2 else .85) * plum
    c = c * (1 - m) + grey * m
    c *= 1 - .22 * (1 - plum) * ((bone == g["spine"]) | (bone == g["chest"]))[:, None]
    # Where a lashing lies the skin is drawn in: a dark groove with a swollen pale lip on both sides.
    for ring in rounds:
        q = np.array([[*v] for v in ring])
        near = np.full(len(p), 9.0)
        for a, b in zip(q, np.roll(q, -1, 0)):
            ab = b - a
            t = np.clip((p - a) @ ab / max(ab @ ab, 1e-9), 0, 1)
            near = np.minimum(near, np.linalg.norm(p - a - t[:, None] * ab, axis=1))
        c *= (1 - .72 * step(.13, .06, near))[:, None]
        lip = step(.10, .15, near) * step(.24, .17, near)
        c += (np.array([.62, .55, .52]) - c) * (.42 * lip)[:, None]
    # Fibres under the skin of the arms, legs and trunk, all along them.
    limbs = np.zeros(len(p))
    for name, index in g.items():
        if name.startswith("leg_"):
            limbs[bone == index] = 1.0
        if name in ("spine", "chest", "neck"):
            limbs[bone == index] = .25
    fibre = noise(p, (.10, .10, .60), 7)
    c *= (1 - (.22 if how == 2 else .32) * limbs * step(.48, .30, fibre))[:, None]
    c += (np.array(ROPE) - c) * ((.22 if how == 2 else .45) * limbs * step(.56, .72, fibre))[:, None]
    head = bone == g["head"]
    face = head & (y < -2.40) & (z < 3.95)
    if how == 2:
        eye = np.linalg.norm((p - np.array([.205, -2.66, 3.735])) / np.array([.085, .3, .065]), axis=1)
        c = np.where((face & (eye < 1))[:, None], np.array([.03, .025, .025]), c)
    else:
        for ex in (-.116, .205):
            eye = np.linalg.norm((p - np.array([ex, -2.66, 3.735])) / np.array([.095, .3, .08]), axis=1)
            c = np.where((face & (eye < 1))[:, None], np.array([.02, .018, .018]), c)
    # The helmet: rust.
    hat = head & (z > 3.92)
    rust = noise(p, .11, 13)
    c += (np.array([.33, .21, .14]) - c) * (hat * step(.50 if how == 2 else .38, .72, rust) * .7)[:, None]
    h = hole(p, bone, g, how)
    edge = step(-.16, -.01, h) * (h < 0)
    c *= (1 - .50 * edge)[:, None]
    gone = h > 0
    if how == 3:
        gone |= jaw(p, bone, g) | shell(p, bone, g)
    c = c * (1.05 if how == 2 else 1.08)     # what the ropes darken the skin gives back: he is seen as well as ever
    # The wrist and the forearm hold what the paid-out arm goes on from (client/ward/view.gd wear_skin): as they are.
    for name in g:
        if name.startswith(("arm_", "hand", "finger")):
            keep = bone == g[name]
            c[keep] = can.px[can.on][:, :3][keep]
            gone &= ~keep
    kit.save_webp(can.put(c, np.where(gone, 0.0, 1.0)), OUT / f"rigger_{how}.webp")


# ---------------------------------------------------------------- the parts

class Round:
    """Ways round the great body, on its skin."""

    def __init__(self, body):
        names = {g.name: g.index for g in body.vertex_groups}
        pts = kit.points(body)
        mine = np.zeros(len(pts), bool)
        for v in body.data.vertices:
            mine[v.index] = sum(w.weight for w in v.groups if w.group == names["abdomen"]) > .5
        mine &= pts[:, 1] > -1.1
        self.tree = BVHTree.FromPolygons([tuple(p) for p in pts], [tuple(f.vertices) for f in body.data.polygons if all(mine[i] for i in f.vertices)])

    def ring(self, at, axis, n=21, sink=.0, wave=.05, k=0.0):
        """Points round the body in the plane through `at` across `axis`, never falling into the hole."""
        at, axis = Vector(at), Vector(axis).normalized()
        u = axis.cross(Vector((0, 0, 1))).normalized()
        v = axis.cross(u)
        far = []
        for i in range(n):
            a = i / n * 2 * pi
            d = u * cos(a) + v * sin(a)
            hit = self.tree.ray_cast(at + d * 5, -d)
            far.append((hit[0] - at).dot(d) if hit[0] is not None else 0)
        whole = sorted(far)[n // 2]
        out = []
        for i in range(n):
            around = max(far[(i + j) % n] for j in range(-2, 3))
            r = max(far[i], around * .90, whole * .55) - sink
            a = i / n * 2 * pi
            out.append(at + (u * cos(a) + v * sin(a)) * r + axis * (wave * sin(3 * a + k)))
        return out


def lash(g, rng, ring, thick, turns=2, gap=.10, axis=(0, 1, 0), tone=None):
    axis = Vector(axis).normalized()
    for t in range(turns):
        off = axis * (gap * (t - (turns - 1) / 2))
        pts = [p + off + Vector((rng(-1, 1), rng(-1, 1), rng(-1, 1))) * .012 for p in ring]
        g.tube([*pts, pts[0]], [thick * rng(.9, 1.1) for _ in range(len(pts) + 1)], tone or twist(k=rng()), "abdomen", sides=5, tip=False, start=False)


def knot(g, rng, at, size, bone, tails=2, tail=.5, way=(0, 0, -1)):
    """A fist of rope: three small loops across each other, its ends hanging (`way`: which way they lie)."""
    at = Vector(at)
    for k in range(3):
        u = Vector((rng(-1, 1), rng(-1, 1), rng(-1, 1))).normalized()
        v = u.cross(Vector((.3, .2, .9))).normalized()
        pts = [at + (u * cos(i / 6 * 2 * pi) + v * sin(i / 6 * 2 * pi)) * size * .62 for i in range(7)]
        g.tube(pts, [size * .42] * 7, twist(k=rng()), bone, sides=4, tip=False, start=False)
    for k in range(tails):
        l = tail * rng(.6, 1.25)
        d = Vector(way) + Vector((rng(-.25, .25), rng(-.12, .12), rng(-.12, .12)))
        end_line(g, rng, at, at + d * l, size * .34, bone)


def end_line(g, rng, a, b, thick, bone, n=6):
    """A line that hangs and is frayed out at its end."""
    a, b = Vector(a), Vector(b)
    pts = limb(a, b, n, wander=.03, rng=rng)
    g.tube(pts, [thick] * (n + 1), twist(k=rng()), bone, sides=4, tip=False, start=False)
    d = (b - a).normalized()
    for k in range(2):
        o = Vector((rng(-1, 1), rng(-1, 1), rng(-.3, .3))) * thick * 1.8
        g.tube([b, b + d * thick * 3 + o, b + d * thick * 6 + o * 1.9], [thick * .5, thick * .35, .002], OLD, bone, sides=3, start=False)


def between(one, a, two, b):
    """Weights of a line that runs from one bone to another: each end goes with its own."""
    a, b = Vector(a), Vector(b)
    d = b - a

    def weigh(p):
        t = min(1, max(0, (Vector(p) - a).dot(d) / d.length_squared))
        return {one: 1 - t, two: t} if one != two else {one: 1.0}
    return weigh


def stay(g, rng, leg, to, thick=.05, sag=.25, n=11):
    """A line from inside a leg, a hand above the knee (at the knee itself the skin folds away from it)
    and made fast there with two turns, to the harness, slack. Its far end is a hand's breadth in from the skin nearest to
    `to`, and both ends move as the skin there does, so it ends in him, whichever way he bends."""
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    hip = rig.matrix_world @ rig.data.bones[f"leg_{leg}_femur"].head_local
    a = Vector(KNEE[leg])
    a += (hip - a).normalized() * .26
    pts = kit.points(g.body)
    i = int(np.argmin(np.linalg.norm(pts - np.array(to), axis=1)))
    b = Vector(pts[i])
    here, there = g.skin(a), g.skin(b)
    held = np.array([w.get("chest", 0) > .5 for w in g.held])
    b += (Vector(pts[held].mean(0)) - b).normalized() * .16
    d = b - a

    def weigh(p):
        t = min(1, max(0, (Vector(p) - a).dot(d) / d.length_squared))
        return {name: here.get(name, 0) * (1 - t) + there.get(name, 0) * t for name in {**here, **there}}
    way = limb(a, b, n, sag=sag, wander=.012, rng=rng)
    g.tube(way, [thick] * (n + 1), twist(k=rng()), weigh, sides=5, tip=False)
    along = (hip - a).normalized() * .07
    wind(g, rng, a - along, a + along, f"leg_{leg}_femur", .115, 2, .036, n=13)


def wind(g, rng, a, b, bone, r, turns, thick, n=None, taper=1.0):
    """Line wound round a limb from a to b."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    x = d.cross(Vector((.2, .9, .3))).normalized()
    y = d.cross(x)
    n = n or int(turns * 8)
    k = rng(0, 6)
    pts = []
    for i in range(n + 1):
        t = i / n
        ang = k + t * turns * 2 * pi
        pts.append(a.lerp(b, t) + (x * cos(ang) + y * sin(ang)) * r * (1 + (taper - 1) * t) * rng(.95, 1.08))
    g.tube(pts, [thick] * (n + 1), twist(k=rng()), bone, sides=4, tip=False)


def braid(g, rng, leg):
    """A shin of rope: four strands round each other from the knee to the ankle."""
    a, b = Vector(KNEE[leg]), Vector(FOOT[leg])
    d = (b - a).normalized()
    x = d.cross(Vector((.2, .9, .3))).normalized()
    y = d.cross(x)
    for k in range(4):
        pts, rad = [], []
        for i in range(12):
            t = .04 + .95 * i / 11
            ang = k / 4 * 2 * pi + t * 9
            r = .10 - .045 * sin(pi * t) + .012 * sin(11 * t + k)
            pts.append(a.lerp(b, t) + (x * cos(ang) + y * sin(ang)) * r)
            rad.append(.062 - .014 * sin(pi * t))
        g.tube(pts, rad, twist(k=k / 4), f"leg_{leg}_tibia", sides=5, tip=False)
    for t in (.2, .55, .88):
        wind(g, rng, a.lerp(b, t - .025), a.lerp(b, t + .025), f"leg_{leg}_tibia", .155, 2, .024)
    for k in range(3):
        at = a.lerp(b, rng(.25, .8))
        end_line(g, rng, at, at + Vector((rng(-.25, .25), rng(-.2, .2), -rng(.3, .7))), .022, f"leg_{leg}_tibia", 4)


def laced(g, rng, face):
    """The mouth sewn up with line, up and down across it, and a knot in one eye."""
    for k in range(6):
        x = -.105 + .056 * k
        s = .016 if k % 2 else -.016
        pts = [(x + s * e, face(x + s * e, z) + o, z) for e, z, o in ((-1.6, 3.555, .012), (-.8, 3.525, -.014), (0, 3.485, -.022), (.8, 3.445, -.014), (1.6, 3.415, .012))]
        g.tube(pts, [.015, .017, .018, .017, .015], twist(k=rng()), "head", sides=4, tip=False)
    pts = [(-.15 + .037 * i, face(-.15 + .037 * i, 3.485) - .006, 3.485 + .008 * sin(i * 2)) for i in range(11)]
    g.tube(pts, [.013] * 11, twist(k=rng()), "head", sides=4, tip=False)
    knot(g, rng, (.205, face(.205, 3.735) - .005, 3.735), .075, "head", tails=2, tail=.36)


def down(g, rng, body, x, top, end, thick):
    """A line lying down his front."""
    at = kit.front_of(body)
    pts = []
    n = int((top - end) / .17)
    for i in range(n + 1):
        z = top + (end - top) * i / n
        xx = x + .03 * sin(i * .9)
        pts.append((xx, at(xx, z, -2.6) - thick * .7, z))
    g.tube(pts, [thick] * (n + 1), twist(k=rng()), "chest", sides=5, tip=False)


def second(body, rnd, rings):
    rng = Rng(13)
    g = Grow(body)
    for ring, axis, thick, turns in rings:
        lash(g, rng, ring, thick, turns, .125, axis)
    # Knots on the lashings, their ends hanging under the belly.
    for i, (ring, axis, thick, turns) in enumerate(rings):
        low = min(ring, key=lambda p: p.z + .35 * abs(p.x - (.4 if i % 2 else -.5)))
        knot(g, rng, low, .13, "abdomen", 2, (.9, 1.0, .8, .7)[i % 4], TRAIL)
    # From the knees to the harness on his back and shoulders.
    stay(g, rng, "L1", (.42, -1.72, 2.55), .046, .28)
    stay(g, rng, "R1", (-.62, -1.72, 2.55), .046, .40)
    stay(g, rng, "L3", (.30, -1.55, 2.05), .046, .22)
    stay(g, rng, "R3", (-.45, -1.55, 2.05), .046, .30)
    for leg in KNEE:
        a, b = Vector(KNEE[leg]), Vector(FOOT[leg])
        wind(g, rng, a.lerp(b, .02), a.lerp(b, .14), f"leg_{leg}_tibia", .135, 3, .030, n=16)
    knot(g, rng, KNEE["R1"], .10, "leg_R1_femur", 1, .45)
    knot(g, rng, KNEE["L3"], .10, "leg_L3_femur", 1, .55)
    laced(g, rng, kit.front_of(body))
    # A noose's worth of turns about the neck, the end down his front.
    wind(g, rng, (.01, -2.20, 3.06), (.03, -2.22, 3.24), "neck", .265, 3, .034, n=24)
    down(g, rng, body, .05, 3.0, 1.35, .034)
    return g


def coil(g, rng, at, axis, r, turns, thick, bone, n=14):
    """Rope put away in rounds, one on the next."""
    at, axis = Vector(at), Vector(axis).normalized()
    u = axis.cross(Vector((.1, .3, .95))).normalized()
    v = axis.cross(u)
    pts = []
    for i in range(turns * n + 1):
        a = i / n * 2 * pi
        t = i / (turns * n)
        rr = r * (.72 + .28 * sin(pi * t)) * (1 + .05 * sin(a * 2.3 + t * 9))
        pts.append(at + (u * cos(a) + v * sin(a)) * rr + axis * (t - .5) * turns * thick * 1.7)
    g.tube(pts, [thick] * len(pts), twist(k=rng()), bone, sides=5, tip=False)


def third(body, rnd, rings):
    global SHADE
    SHADE = .95     # so much of him is rope now that it is a shade darker: he is seen as well as ever, no better
    rng = Rng(20)
    g = Grow(body)
    for ring, axis, thick, turns in rings:
        lash(g, rng, ring, thick * 1.05, 1, .125, axis)
    # The net's other way: lines from the waist over the great body to its end.
    end = Vector((0, 1.80, .30))
    for k in range(7):
        a = k / 7 * 2 * pi + .3
        pts = []
        for i in range(9):
            t = i / 8
            y = -.75 + 2.5 * t
            r = sin(pi * min(1, .20 + .72 * t)) ** .75
            pts.append(Vector((cos(a + .3 * t) * 1.70 * r, y, .25 + sin(a + .3 * t) * 1.42 * r)))
        pts.append(end + Vector((cos(a), 0, sin(a))) * .12)
        g.tube(pts, [.045] * len(pts), twist(k=rng()), "abdomen", sides=4, tip=False)
    knot(g, rng, end, .20, "abdomen", 3, .55, (0, .6, -.8))
    coil(g, rng, (.05, .35, .05), (.25, 1, .2), .78, 5, .092, "abdomen", n=11)
    for i, (ring, axis, thick, turns) in enumerate(rings):
        low = min(ring, key=lambda p: p.z + .35 * abs(p.x - (.4 if i % 2 else -.5)))
        knot(g, rng, low, .12, "abdomen", 2, (1.1, 1.3, .9, .7)[i % 4], TRAIL)
    # A rope for a backbone, seen where the belly was.
    for k in range(3):
        pts = [Vector((.0 + cos(k * 2.09 + 5 * t) * .085, -2.05 + sin(k * 2.09 + 5 * t) * .085 - .25 * t, -.35 + 1.75 * t)) for t in [i / 9 for i in range(10)]]
        g.tube(pts, [.075] * 10, twist(k=k / 3), between("root", (0, -2, -.1), "chest", (0, -2.3, 1.8)), sides=5, tip=False)
    for leg in ("L1", "R3"):
        braid(g, rng, leg)
    for leg in ("L2", "L3", "R1", "R2"):
        a, b = Vector(KNEE[leg]), Vector(FOOT[leg])
        wind(g, rng, a.lerp(b, .02), a.lerp(b, .16), f"leg_{leg}_tibia", .135, 3, .032, n=15)
    stay(g, rng, "R1", (-.62, -1.72, 2.55), .046, .40)
    stay(g, rng, "L3", (.42, -1.60, 2.45), .046, .30)
    # Out of the mouth, over his chest, into the dark under him; the throat behind it is black.
    face = kit.front_of(body)
    g.tube([(.04, -2.42, 3.70), (.04, -2.44, 3.55), (.03, -2.40, 3.36), (.0, -2.36, 3.20)], [.11, .15, .14, .10], (.02, .016, .015), "head", sides=7, tip=False)
    for k, (x, l) in enumerate(((-.11, 1.75), (-.06, 2.6), (.0, 1.35), (.045, 3.0), (.10, 2.1), (.16, 1.2))):
        out = -2.70 - .035 * (k % 2)
        pts = [Vector((.04 + (x - .04) * .6, -2.48, 3.50)), Vector((x, out + .06, 3.50)), Vector((x, out, 3.44)), Vector((x * 1.15, out - .02, 3.34)), Vector((x * 1.3, out, 3.18))]
        way = x * 1.3
        n = int(l / .27)
        for i in range(1, n + 1):
            z = 3.18 - l * i / n
            way += rng(-.025, .025) + x * .05
            hang = pts[-1].y + .05
            pts.append(Vector((way, max(-3.3, min(hang, face(way, z, hang) - .06)) , z)))
        weigh = between("head", (x, 0, 3.25), "chest", (x, 0, 2.7))
        g.tube(pts, [.050] * len(pts), twist(k=rng()), weigh, sides=5, tip=False)
        for j in range(3):
            o = Vector((rng(-.08, .08), rng(-.06, .06), -.14))
            g.tube([pts[-1], pts[-1] + o, pts[-1] + o * 1.8], [.028, .02, .002], OLD, weigh, sides=3, start=False)
    # The upper teeth stand over it.
    for k in range(7):
        x = -.10 + .046 * k
        y = face(x, 3.64) + .012
        g.tube([(x, y, 3.645), (x + rng(-.006, .006), y - .010, 3.60 - rng(.03, .065))], [.021, .011], (.56, .51, .42), "head", sides=4, tip=False)
    # Under the broken helmet the skull is wound in line.
    for k in range(6):
        z = 3.93 + .062 * k
        r = (.285, .30, .29, .255, .20, .12)[k]
        pts = [Vector((.0 + cos(i / 12 * 2 * pi) * r, -2.22 + sin(i / 12 * 2 * pi) * r * 1.18, z + .02 * sin(i * 1.7 + k))) for i in range(13)]
        g.tube(pts, [.043] * 13, twist(k=rng()), "head", sides=4, tip=False, start=False)
    for k in range(3):      # turns that have sprung out of it
        a = Vector((.16, -2.36 + .16 * k, 4.12))
        l = (.34, .46, .28)[k]
        pts = [a + Vector((sin(t * 2.6) * l, .10 * t * (k - 1), .20 * sin(t * 2.4) - .55 * l * t * t)) for t in [i / 8 for i in range(9)]]
        g.tube(pts, [.033] * 9, twist(k=rng()), "head", sides=4, tip=False)
    knot(g, rng, (-.86, -2.28, 2.38), .15, "chest", 2, 1.5)     # where his other arm was
    return g


def main():
    rig = kit.load(SRC)
    body = next(o for o in bpy.data.objects if o.type == "MESH")
    OUT.mkdir(parents=True, exist_ok=True)
    rnd = Round(body)
    rings = []
    for at, axis, thick, turns, k in (((0, -.45, .15), (.10, 1, -.25), .062, 2, 0), ((0, .15, .25), (-.18, 1, .10), .070, 2, 2),
                                      ((0, .75, .28), (.12, 1, .22), .066, 2, 4), ((0, 1.30, .30), (-.10, 1, .05), .058, 1, 1)):
        rings.append((rnd.ring(at, axis, sink=.02, k=k), axis, thick, turns))
    made = []
    for how, make in ((2, second), (3, third)):
        skin(body, how, [r[0] for r in rings])
        g = make(body, rnd, rings)
        made.append(g.build(f"worn_{how}", rig))
        print(f"worn_{how}: {g.tris()} triangles, {len(g.v)} corners")
    kit.export(made, rig, OUT / "rigger_worn.glb")


main()
