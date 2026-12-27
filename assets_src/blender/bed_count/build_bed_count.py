"""The bed count (BC1): the patient, its bed, the curtain's rail and the register's desk.

Everything is made from numbers here and rebuilt from nothing. Frame: the bay's own (godot/sim/dangers/bed_bay.gd): x to
the right, y up, z out of the wall the bed's head stands at; G() turns that into Blender's. The patient lies in the bed as
it is built (its rest pose), its near arm on the +x side: the view (client/dangers/bed_count_view.gd) mirrors the whole bed
for the other side. The legs under the sheet are the bed's, since nobody ever leaves one.

The patient's clips (30 a second; the view sets the time from the host's clock):
  still    lies there                                         breathe  4 s, over and over: the chest goes
  turn     9 s, over and over: the head goes to the side      stir     1 s: the breath catches, the hand takes the rail
  rise     1.5 s: sits up, the arm lands at 0.38 s, sinks     sunk     5 s, over and over: lies, eyes open, breathing
The numbers 0.38 and 1.5 are the rules' (sim/dangers/bed_count.gd SWIPE, RISE; client test test_bed_count_view).

Out: godot/assets/props/bed_count/. Run from the checkout root (Blender 5.3):

  blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/bed_count/build_bed_count.py \
      -- [--only patient,bed,rail,desk] [--draft] [--shots DIR]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "clinic"))
import kit  # noqa: E402
from kit import Piece, bake, finish, lin, rounded, shot, tris  # noqa: E402
from shapes import ball, fused, grid, smooth  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "..", "godot", "assets", "props", "bed_count")
PI = math.pi

kit.PAINTS.update({
    "flesh": ("#a99f8b", 0.10, 0.0, "#a99f8b", 0.22),
    "flesh_dark": ("#6d5a54", 0.12, 0.0, "#6d5a54", 0.10),
    "lips": ("#7a625c", 0.08, 0.0, "#7a625c", 0.10),
    "mouth": ("#160c0b", 0.05, 0.0, "#160c0b", 0.0),
    "eye": ("#d9d4bf", 0.04, 0.0, "#d9d4bf", 0.0),
    "pupil": ("#12100f", 0.02, 0.0, "#12100f", 0.0),
    "nail": ("#8f8672", 0.06, 0.0, "#8f8672", 0.10),
    "gown": ("#8ea39b", 0.09, 0.0, "#8ea39b", 0.40),
    "gown_hem": ("#6f867f", 0.09, 0.0, "#6f867f", 0.40),
    "band": ("#e9e7dc", 0.02, 0.0, "#e9e7dc", 0.05),
    "hair": ("#3b352e", 0.20, 0.0, "#3b352e", 0.10),
    "gauze": ("#cfc9b6", 0.10, 0.0, "#cfc9b6", 0.35),
    "sheet_old": ("#c3c1b1", 0.07, 0.0, "#c3c1b1", 0.45),
    "wood": ("#5d4630", 0.14, 0.40, "#8a6c49", 0.35),
    "wood_top": ("#6d5339", 0.14, 0.45, "#93754f", 0.30),
    "page": ("#d8d1b8", 0.05, 0.0, "#d8d1b8", 0.20),
    "cover": ("#4a2320", 0.10, 0.40, "#8a6c49", 0.20),
    "stamp": ("#7d2a22", 0.08, 0.20, "#3a1512", 0.10),
})


X = Vector((1, 0, 0))


def G(x, y, z):
    return Vector((x, -z, y))


# --- where the body lies -------------------------------------------------------------------------------

HIP = (0.0, 0.80, 1.05)
BACK = math.radians(20.0)       # how far the bed's back is raised
BED_TOP = 0.70                  # the mattress where it is flat


def torso(x, up, out):
    """A point of the torso: x to the right, `up` the spine from the hip, `out` of the belly."""
    return G(HIP[0] + x, HIP[1] + up * math.sin(BACK) + out * math.cos(BACK), HIP[2] - up * math.cos(BACK) + out * math.sin(BACK))


SHOULDER_R = torso(0.165, 0.47, -0.005)
SHOULDER_L = torso(-0.165, 0.47, -0.005)
WRIST_R = G(0.36, 0.775, 1.12)
ELBOW_R = G(0.305, 0.775, 0.855)
HAND_R = G(0.385, 0.765, 1.205)
TIP_R = G(0.40, 0.745, 1.305)
WRIST_L = G(-0.085, 0.925, 0.99)
ELBOW_L = G(-0.315, 0.80, 0.80)
HAND_L = G(-0.01, 0.915, 1.03)
TIP_L = G(0.075, 0.885, 1.075)
NECK = torso(0, 0.50, 0.005)
SKULL = torso(0, 0.585, 0.02)
CROWN = torso(0, 0.79, 0.03)

BONES = [  # name, head, tail, parent
    ("hip", G(*HIP), torso(0, 0.16, 0), None),
    ("spine", torso(0, 0.16, 0), torso(0, 0.34, 0), "hip"),
    ("chest", torso(0, 0.34, 0), NECK, "spine"),
    ("neck", NECK, SKULL, "chest"),
    ("head", SKULL, CROWN, "neck"),
    ("lids", torso(0, 0.655, 0.0705), torso(0, 0.655, 0.120), "head"),
    ("mouth", torso(0, 0.5975, 0.080), torso(0, 0.5975, 0.120), "head"),
    ("arm.R", SHOULDER_R, ELBOW_R, "chest"),
    ("fore.R", ELBOW_R, WRIST_R, "arm.R"),
    ("hand.R", WRIST_R, HAND_R, "fore.R"),
    ("fing.R", HAND_R, HAND_R.lerp(TIP_R, 0.5), "hand.R"),
    ("tips.R", HAND_R.lerp(TIP_R, 0.5), TIP_R, "fing.R"),
    ("arm.L", SHOULDER_L, ELBOW_L, "chest"),
    ("fore.L", ELBOW_L, WRIST_L, "arm.L"),
    ("hand.L", WRIST_L, HAND_L, "fore.L"),
    ("fing.L", HAND_L, TIP_L, "hand.L"),
]


# --- the patient ---------------------------------------------------------------------------------------


def limb(q, pts, paint, seg=12):
    """A tapering round limb through (point, radius)s, its ends rounded."""
    rows = []
    for i, (c, r) in enumerate(pts):
        a = pts[max(0, i - 1)][0]
        b = pts[min(len(pts) - 1, i + 1)][0]
        d = (b - a).normalized()
        side = d.cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 0.05 else Vector((1, 0, 0))
        up = side.cross(d)
        rows.append([c + side * math.cos(2 * PI * k / seg) * r + up * math.sin(2 * PI * k / seg) * r for k in range(seg)])
    q.loft(rows, paint)
    ball(q, pts[0][0], pts[0][1] * 0.98, paint, seg=seg)
    ball(q, pts[-1][0], pts[-1][1] * 0.98, paint, seg=seg)


def hand(q, wrist, knuckle, tip, palm_down, paint, thumb):
    """A thin hand: its bones show. `thumb`: 1 or -1, the side the thumb is on."""
    d = (knuckle - wrist).normalized()
    side = d.cross(palm_down).normalized() * thumb
    limb(q, [(wrist, 0.021), (wrist.lerp(knuckle, 0.5), 0.022)], paint)
    for i in range(4):
        w = (i - 1.5) * 0.0195
        k = knuckle + side * w - palm_down * (0.004 - abs(i - 1.4) * 0.002) + d * (0.004 - 0.006 * abs(i - 1.2))
        limb(q, [(wrist + side * w * 0.55 + d * 0.012, 0.0125), (k, 0.0118)], paint, 8)
        n = tip + side * w * 1.25 - d * (0.010 * abs(i - 1.2) + (0.010 if i == (0 if thumb < 0 else 0) else 0.0))
        m = k.lerp(n, 0.5) - palm_down * 0.012
        ball(q, k, 0.0128, paint, seg=8, rows=6)
        limb(q, [(k, 0.0098), (m, 0.0094), (n, 0.0070)], paint, 8)
        ball(q, m, 0.0105, paint, seg=8, rows=6)
    a = wrist + side * 0.022 + d * 0.02
    b = wrist + side * 0.052 + d * 0.055 + palm_down * 0.012
    c = wrist + side * 0.060 + d * 0.098 + palm_down * 0.020
    limb(q, [(a, 0.013), (b, 0.0108), (c, 0.0078)], paint, 8)


def head_shape(q):
    def b(x, up, out, r):
        # The eggs' own axes follow the torso: x, along the spine, out of the face.
        c = torso(x, up, out)
        rot = Matrix((torso(1, 0, 0) - torso(0, 0, 0), torso(0, 0, 1) - torso(0, 0, 0), torso(0, 1, 0) - torso(0, 0, 0))).transposed().to_4x4()
        ball(q, (0, 0, 0), (r[0], r[2], r[1]), "flesh", Matrix.Translation(c) @ rot, 20, 14)
    b(0, 0.700, 0.005, (0.076, 0.088, 0.096))       # the skull
    b(0, 0.632, 0.034, (0.058, 0.076, 0.062))       # the face
    b(0, 0.569, 0.058, (0.026, 0.017, 0.022))       # the chin
    for s in (-1, 1):
        b(s * 0.050, 0.640, 0.064, (0.017, 0.013, 0.022))   # cheekbones
        b(s * 0.043, 0.600, 0.022, (0.013, 0.030, 0.020))   # the jaw's corners
        limb(q, [(torso(s * 0.045, 0.588, 0.022), 0.013), (torso(s * 0.016, 0.566, 0.056), 0.014)], "flesh", 10)
        b(s * 0.030, 0.684, 0.079, (0.027, 0.009, 0.014))   # the brow
        b(s * 0.077, 0.648, 0.004, (0.008, 0.029, 0.018))   # ears
    limb(q, [(torso(0, 0.682, 0.086), 0.0075), (torso(0, 0.640, 0.108), 0.0095)], "flesh", 10)   # the nose
    for s in (-1, 1):
        b(s * 0.010, 0.635, 0.096, (0.0085, 0.007, 0.010))
    b(0, 0.6035, 0.0815, (0.023, 0.0060, 0.0095))       # the lips
    b(0, 0.5855, 0.0780, (0.020, 0.0060, 0.0095))
    limb(q, [(torso(0, 0.440, 0.000), 0.052), (torso(0, 0.52, 0.000), 0.043), (torso(0, 0.60, 0.004), 0.046)], "flesh", 16)
    b(0, 0.450, 0.000, (0.115, 0.060, 0.050))
    for s in (-1, 1):                               # the cords of a thin neck, the collar bones
        limb(q, [(torso(s * 0.014, 0.478, 0.048), 0.009), (torso(s * 0.052, 0.612, 0.004), 0.010)], "flesh", 8)
        limb(q, [(torso(s * 0.016, 0.470, 0.043), 0.010), (torso(s * 0.115, 0.484, 0.026), 0.010)], "flesh", 8)


EYES = [torso(s * 0.0305, 0.655, 0.0705) for s in (-1, 1)]


def hollow(co, n):
    """The eyes lie deep, the cheeks and the temples are fallen in."""
    out = torso(0, 0, 1) - torso(0, 0, 0)
    for e in EYES:
        d = (co - e - out * 0.016).length
        co = co - out * 0.021 * math.exp(-(d / 0.0185) ** 4)
    for s in (-1, 1):
        co = co - n * 0.012 * math.exp(-((co - torso(s * 0.048, 0.605, 0.062)).length / 0.020) ** 2)
        co = co - n * 0.008 * math.exp(-((co - torso(s * 0.068, 0.690, 0.050)).length / 0.022) ** 2)
    return co


def gown_shape(q):
    def b(x, up, out, r, paint="gown"):
        c = torso(x, up, out)
        rot = Matrix((torso(1, 0, 0) - torso(0, 0, 0), torso(0, 0, 1) - torso(0, 0, 0), torso(0, 1, 0) - torso(0, 0, 0))).transposed().to_4x4()
        ball(q, (0, 0, 0), (r[0], r[2], r[1]), paint, Matrix.Translation(c) @ rot, 24, 14)
    b(0, 0.00, -0.005, (0.150, 0.130, 0.085))
    b(0, 0.13, -0.005, (0.128, 0.140, 0.074))
    b(0, 0.28, 0.000, (0.138, 0.150, 0.088))
    b(0, 0.38, 0.000, (0.145, 0.105, 0.084))
    for s, sh, el in ((1, SHOULDER_R, ELBOW_R), (-1, SHOULDER_L, ELBOW_L)):
        limb(q, [(torso(s * 0.08, 0.435, 0.0), 0.058), (sh, 0.054), (sh.lerp(el, 0.42), 0.056)], "gown", 16)


def folds(co, n):
    """Ribs under thin cloth, and the cloth's own creases."""
    q = co - G(*HIP)
    up = -q.y * -1.0 * math.cos(BACK) + q.z * math.sin(BACK)
    x = q.x
    rib = 0.0022 * math.sin(up * 125.0) * smooth(0.20, 0.27, up) * (1 - smooth(0.38, 0.43, up)) * smooth(0.02, 0.06, abs(x))
    crease = 0.0032 * math.sin(x * 48 + up * 21) * math.sin(up * 15 + x * 9 + 0.8) + 0.0018 * math.sin(x * 90 - up * 35)
    return co + n * (rib + crease)


def patient():
    p = Piece("patient")
    marks = []

    def part(name, make):
        a, f = len(p.bm.verts), len(p.bm.faces)
        make()
        print("  part %-7s %5d tris" % (name, sum(len(x.verts) - 2 for x in list(p.bm.faces)[f:])))
        marks.append((name, a, len(p.bm.verts), f, len(p.bm.faces)))

    out = (torso(0, 0, 1) - torso(0, 0, 0))
    up = (torso(0, 1, 0) - torso(0, 0, 0))
    part("head", lambda: fused(p, head_shape, "flesh", 0.0036, 0.062, hollow, 2))

    def eyes():
        for e in EYES:
            ball(p, e, 0.0132, "eye", seg=12, rows=8)
            ball(p, e + out * 0.0098, (0.0046, 0.0046, 0.0046), "pupil", seg=8, rows=6)
    part("eyes", eyes)

    def lids():
        for e in EYES:
            # Half a shell over the eye's front, a little larger than the eye.
            rows = []
            right = Vector((1, 0, 0))
            for i in range(7):
                a = PI * i / 6
                rows.append([e + (right * math.cos(a) + (out * math.sin(b) + up * math.cos(b)) * math.sin(a)) * 0.0146 for b in [PI * (0.0 + j / 8) for j in range(9)]])
            v = [c for r in rows for c in r]
            f = [(i * 9 + j, (i + 1) * 9 + j, (i + 1) * 9 + j + 1, i * 9 + j + 1) for i in range(6) for j in range(8)]
            p.add(v, f, "flesh_dark", True)
    part("lids", lids)
    turn = Matrix((X, out, up)).transposed().to_4x4()
    part("mouth", lambda: ball(p, (0, 0, 0), (0.0170, 0.0048, 0.0036), "mouth", Matrix.Translation(torso(0, 0.5945, 0.0855)) @ turn, 14, 8))
    part("gown", lambda: fused(p, gown_shape, "gown", 0.0085, 0.09, folds, 4))

    def collar():
        rows = []
        n = 22
        for r, h, o in ((0.066, 0.468, 0.004), (0.074, 0.462, 0.006), (0.078, 0.448, 0.008), (0.070, 0.444, 0.004)):
            rows.append([torso(math.cos(2 * PI * k / n) * r * 1.12, h - 0.020 * max(0.0, math.sin(2 * PI * k / n)), math.sin(2 * PI * k / n) * r * 0.90 + o) for k in range(n)])
        p.loft(rows, "gown_hem", True, False)
    part("gown", collar)
    for s, sh, el, wr, kn, tp in (("R", SHOULDER_R, ELBOW_R, WRIST_R, HAND_R, TIP_R), ("L", SHOULDER_L, ELBOW_L, WRIST_L, HAND_L, TIP_L)):
        def arm(q, sh=sh, el=el, wr=wr):
            limb(q, [(sh.lerp(el, 0.10), 0.034), (sh.lerp(el, 0.55), 0.031), (sh.lerp(el, 0.93), 0.027)], "flesh", 14)
            ball(q, el, 0.0315, "flesh", seg=12)
            limb(q, [(el, 0.027), (el.lerp(wr, 0.28), 0.032), (el.lerp(wr, 0.70), 0.023), (wr, 0.0195)], "flesh", 14)
            ball(q, wr + Vector((0.012 if s == "R" else -0.012, 0.0, 0.008)), 0.012, "flesh", seg=8)
        part("arm." + s, lambda: fused(p, arm, "flesh", 0.0055, 0.09, None, 3))
        down = Vector((0, 0, -1)) if s == "R" else (torso(0, 0, -1) - torso(0, 0, 0))
        part("hand." + s, lambda: fused(p, lambda q: hand(q, wr, kn, tp, down, "flesh", -1 if s == "R" else 1), "flesh", 0.0028, 0.07, None, 1))
        # The gown's sleeve hem.
        a, d = sh.lerp(el, 0.42), (el - sh).normalized()

        def hem(a=a, d=d):
            side = d.cross(Vector((0, 0, 1))).normalized()
            u = side.cross(d)
            n = 18
            p.loft([[a + d * z + (side * math.cos(2 * PI * k / n) + u * math.sin(2 * PI * k / n)) * (r + 0.003 * math.sin(k * 2.1)) for k in range(n)]
                    for r, z in ((0.050, 0.010), (0.0585, 0.040), (0.0615, 0.088), (0.0560, 0.090), (0.046, 0.045))], "gown_hem", True, False)
        part("arm." + s, hem)

    def band():
        # A flat paper band round the wrist, the plate for the writing on its upper side.
        d = (WRIST_R - ELBOW_R).normalized()
        c = WRIST_R - d * 0.022
        side = d.cross(Vector((0, 0, 1))).normalized()
        u = side.cross(d)
        n = 20
        p.loft([[c + d * z + side * math.cos(2 * PI * k / n) * r + u * math.sin(2 * PI * k / n) * r for k in range(n)]
                for r, z in ((0.0235, -0.013), (0.0262, -0.013), (0.0262, 0.013), (0.0235, 0.013))], "band", True, False)
        m = Matrix((side, d, u)).transposed().to_4x4()
        p.box((0, 0, 0), (0.044, 0.027, 0.003), "band", 0.001, 1, Matrix.Translation(c + u * 0.0275) @ m)
    part("band", band)

    def cap(name, paint, r, low, bump):
        rows = []
        n, m = 26, 9
        for i in range(m + 1):
            t = i / m
            ring = []
            for k in range(n):
                a = 2 * PI * k / n
                front = max(0.0, math.sin(a))
                lo = low + 0.055 * front ** 1.5
                b = (PI / 2) * (t * 0.985)
                h = (lo - 0.700) + ((0.088 + r) - (lo - 0.700)) * math.sin(b)
                w = math.sqrt(max(0.0, 1 - (h / (0.0885 + r)) ** 2))
                g = 1 + bump * math.sin(a * 9 + i * 1.7) * 0.02
                ring.append(torso(math.cos(a) * (0.0765 + r) * w * g, 0.700 + h, 0.005 + math.sin(a) * (0.0965 + r) * w * g))
            rows.append(ring)
        part(name, lambda: p.loft(rows, paint, True, True))
    cap("hair", "hair", 0.0045, 0.682, 1.0)
    cap("gauze", "gauze", 0.0065, 0.680, 0.5)
    ob = finish(p, centre=False)
    ob["marks"] = repr(marks)
    return ob


def near_line(q, a, b):
    d = b - a
    t = max(0.0, min(1.0, (q - a).dot(d) / d.length_squared))
    return (q - (a + d * t)).length


PART_BONES = {
    "head": ["chest", "neck", "head"], "eyes": ["head"], "lids": ["lids"], "mouth": ["mouth"], "hair": ["head"], "gauze": ["head"],
    "gown": ["hip", "spine", "chest", "arm.R", "arm.L"], "arm.R": ["arm.R", "fore.R"], "arm.L": ["arm.L", "fore.L"],
    "hand.R": ["fore.R", "hand.R", "fing.R", "tips.R"], "hand.L": ["fore.L", "hand.L", "fing.L"], "band": ["fore.R"],
}


def rig(ob):
    """The skeleton, and every point's hold on it: the bones of its part, by how near they are."""
    arm = bpy.data.armatures.new("PatientRig")
    ao = bpy.data.objects.new("PatientRig", arm)
    bpy.context.scene.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    for name, a, b, parent in BONES:
        e = arm.edit_bones.new(name)
        e.head, e.tail = a, b
        if parent:
            e.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    line = {n: (a, b) for n, a, b, _ in BONES}
    groups = {n: ob.vertex_groups.new(name=n) for n, _, _, _ in BONES}
    for part, a, b, _f, _g in eval(ob["marks"]):
        names = PART_BONES[part]
        for i in range(a, b):
            q = ob.data.vertices[i].co
            d = {n: near_line(q, *line[n]) for n in names}
            if part == "gown":      # the sleeves are nearer the arms than the ribs are only past the shoulder
                for s in ("arm.R", "arm.L"):
                    d[s] = d[s] * 0.9 if abs(q.x) > 0.15 else 9.0
            lo = min(d.values()) + 0.004
            w = {n: (lo / (v + 0.004)) ** (5 if part != "gown" else 4) for n, v in d.items()}
            w = dict(sorted(w.items(), key=lambda kv: -kv[1])[:4])
            t = sum(w.values())
            for n, v in w.items():
                if v / t > 0.02:
                    groups[n].add([i], v / t, "REPLACE")
    m = ob.modifiers.new("rig", "ARMATURE")
    m.object = ao
    ob.parent = ao
    return ao


# --- the clips -------------------------------------------------------------------------------------------


class Poser:
    """Stands the skeleton by numbers, in Blender's space."""

    def __init__(self, ao):
        self.ao = ao
        self.pb = ao.pose.bones
        for b in self.pb:
            b.rotation_mode = "QUATERNION"

    def clear(self):
        for b in self.pb:
            b.matrix_basis = Matrix.Identity(4)
        self.up()

    def up(self):
        bpy.context.view_layer.update()

    def turn(self, name, rot):
        """Turns a bone about its head by `rot` (a rotation in space), its children with it."""
        b = self.pb[name]
        m = b.matrix.copy()
        at = m.to_translation()
        b.matrix = Matrix.Translation(at) @ rot.to_matrix().to_4x4() @ Matrix.Translation(-at) @ m
        self.up()

    def point(self, name, d):
        b = self.pb[name]
        self.turn(name, (b.tail - b.head).rotation_difference(d))

    def arm(self, s, wrist, pole, hand_dir=None, palm=None):
        a, f = self.pb["arm." + s], self.pb["fore." + s]
        la, lf = a.length, f.length
        sh = a.head.copy()
        d = wrist - sh
        r = min(d.length, (la + lf) * 0.995)
        d.normalize()
        k = (la * la - lf * lf + r * r) / (2 * r)
        h = math.sqrt(max(0.0, la * la - k * k))
        side = (pole - sh) - d * (pole - sh).dot(d)
        el = sh + d * k + side.normalized() * h
        self.point("arm." + s, el - sh)
        self.point("fore." + s, sh + d * r - self.pb["fore." + s].head)
        if hand_dir is not None:
            self.point("hand." + s, hand_dir)
            if palm is not None:
                # Turned about its own length until the palm looks that way (rest: the palm looks down).
                b = self.pb["hand." + s]
                rest = b.bone.matrix_local.to_quaternion().inverted() @ Vector((0, 0, -1))
                now = b.matrix.to_quaternion() @ rest
                ax = (b.tail - b.head).normalized()
                u, v = now - ax * now.dot(ax), palm - ax * palm.dot(ax)
                ang = math.atan2(ax.dot(u.cross(v)), u.dot(v))
                self.turn("hand." + s, Quaternion(ax, ang))

    def curl(self, amount, s="R"):
        for n in ("fing.", "tips."):
            if n + s in self.pb:
                b = self.pb[n + s]
                m = self.pb["hand." + s].matrix.to_quaternion()
                rest = self.pb["hand." + s].bone.matrix_local.to_quaternion().inverted()
                d = (self.pb["hand." + s].tail - self.pb["hand." + s].head).normalized()
                palm = m @ (rest @ Vector((0, 0, -1)))
                ax = d.cross(palm).normalized()
                self.turn(n + s, Quaternion(ax, amount))

    def key(self, frame):
        for b in self.pb:
            b.keyframe_insert("rotation_quaternion", frame=frame)
            b.keyframe_insert("location", frame=frame)
            b.keyframe_insert("scale", frame=frame)


def lerp(a, b, t):
    return a + (b - a) * t


def track(keys, t):
    """The value at t of [(time, value)...], eased between them."""
    if t <= keys[0][0]:
        return keys[0][1]
    for (a, u), (b, v) in zip(keys, keys[1:]):
        if t <= b:
            return lerp(u, v, smooth(0, 1, (t - a) / (b - a)))
    return keys[-1][1]


REST_WRIST = WRIST_R
GRIP = G(0.435, 0.965, 1.12)


def pose(P, breath=0.0, look=0.0, nod=0.0, eyes=0.0, mouth=0.0, sit=0.0, lean=0.0, twist=0.0, wrist=None, curl=0.0, hold=0.0, far=0.0):
    """breath 0..1; look: the head to the near side (degrees); eyes and mouth 0 shut..1 open; sit: how far up (degrees);
    lean over the near side; wrist: where the near hand is (None: at rest); hold 0..1: the hand as on the rail."""
    P.clear()
    for n, k in (("hip", 0.45), ("spine", 0.35), ("chest", 0.20)):
        P.turn(n, Quaternion(X, math.radians(sit) * k))
        P.turn(n, Quaternion(Vector((0, 1, 0)), math.radians(lean) * k))
        P.turn(n, Quaternion(Vector((0, 0, 1)), math.radians(twist) * k))
    c = P.pb["chest"]
    c.scale = (1 + 0.020 * breath, 1.0, 1 + 0.050 * breath)
    P.pb["neck"].scale = (1 / (1 + 0.020 * breath), 1.0, 1 / (1 + 0.050 * breath))
    P.up()
    axis = (P.pb["head"].tail - P.pb["neck"].head).normalized()
    P.turn("neck", Quaternion(axis, math.radians(look) * 0.4))
    P.turn("head", Quaternion(axis, math.radians(look) * 0.6))
    P.turn("head", Quaternion(P.pb["head"].matrix.to_quaternion() @ (P.pb["head"].bone.matrix_local.to_quaternion().inverted() @ X), math.radians(nod)))
    side = P.pb["head"].matrix.to_quaternion() @ (P.pb["head"].bone.matrix_local.to_quaternion().inverted() @ X)
    P.turn("lids", Quaternion(side, math.radians(-100.0 * eyes)))
    P.pb["mouth"].scale = (1 + 0.15 * mouth, 1 + 0.5 * mouth, 1 + 3.2 * mouth)
    P.up()
    w = wrist if wrist is not None else REST_WRIST
    if wrist is not None or sit or breath or lean or twist:
        d = (HAND_R - WRIST_R).normalized().lerp(G(0.55, 0.05, 0.55).normalized(), hold)
        P.arm("R", w, P.pb["arm.R"].head + G(0.5, -0.45, 0.15), d, Vector((0, 0, -1)))
    if curl:
        P.curl(curl)
    if far or sit or breath:
        P.arm("L", WRIST_L.lerp(G(-0.33, 0.745, 0.93), far), P.pb["arm.L"].head + G(-0.6, -0.2, 0.0), (HAND_L - WRIST_L).normalized().lerp(G(-0.3, -0.05, 0.9).normalized(), far))


def clips(ao):
    P = Poser(ao)
    ao.animation_data_create()
    fps = 30

    def clip(name, secs, at):
        act = bpy.data.actions.new(name)
        ao.animation_data.action = act
        n = round(secs * fps)
        for i in range(n + 1):
            at(i / fps, i / n if n else 0.0)
            P.key(i)
        tr = ao.animation_data.nla_tracks.new()
        tr.name = name
        tr.strips.new(name, 0, act).name = name
        ao.animation_data.action = None

    wave = lambda u: 0.5 - 0.5 * math.cos(2 * PI * u)
    clip("still", 0.1, lambda t, u: pose(P, breath=0.0001))
    # In for less than half of it, out for longer, then a rest.
    clip("breathe", 4.0, lambda t, u: pose(P, breath=track([(0, 0), (1.5, 1), (3.1, 0), (4, 0)], t) + 0.0001, nod=-1.2 * wave(u), mouth=0.10 * wave(u)))
    clip("turn", 9.0, lambda t, u: pose(P, breath=0.4 * wave(u * 2) + 0.0001, look=track([(0, 0), (1.2, 0), (4.2, 58), (6.6, 58), (9, 0)], t),
                                        nod=track([(0, 0), (4.2, 5), (6.6, 5), (9, 0)], t), eyes=track([(0, 0), (3.9, 0), (4.5, 0.45), (6.2, 0.45), (6.8, 0), (9, 0)], t)))

    def stir(t, u):
        # The hand opens, feels for the rail and shuts on it by half a second; the breath catches four times.
        g = track([(0, 0), (0.12, 0), (0.42, 1)], t)
        lift = 0.05 * math.sin(PI * g)
        w = REST_WRIST.lerp(GRIP, g) + Vector((0, 0, lift))
        pose(P, breath=abs(math.sin(t * PI * 4)) * 0.9 + 0.0001, look=track([(0, 0), (0.35, 6), (0.9, 48)], t), nod=track([(0, 0), (0.5, -4)], t),
             eyes=track([(0, 0), (0.62, 0), (0.78, 1)], t), mouth=track([(0, 0.0), (0.2, 0.35), (1, 0.5)], t), sit=track([(0, 0), (0.6, 0), (1, 4)], t),
             wrist=w, curl=track([(0, 0), (0.18, -0.35), (0.40, -0.25), (0.54, 1.05), (1, 1.15)], t), hold=g)
    clip("stir", 1.0, stir)

    def rise(t, u):
        w = track([(0, GRIP), (0.10, GRIP), (0.22, G(0.58, 1.42, 0.80)), (0.38, G(0.80, 1.16, 1.42)), (0.55, G(0.12, 0.98, 1.66)), (0.80, G(0.20, 0.95, 1.45)), (1.40, REST_WRIST), (1.5, REST_WRIST)], t)
        hold = track([(0, 1), (0.12, 1), (0.25, 0.4), (0.8, 0.2), (1.3, 0)], t)
        pose(P, breath=0.0001 + track([(0, 0.2), (0.2, 1), (0.7, 0.2), (1.5, 0.2)], t), look=track([(0, 48), (0.2, 25), (0.55, 10), (1.5, 40)], t),
             nod=track([(0, -4), (0.2, 4), (0.38, -10), (0.7, -4), (1.5, 4)], t), eyes=1.0, mouth=track([(0, 0.5), (0.16, 1), (0.7, 1), (1.5, 0.35)], t),
             sit=track([(0, 4), (0.24, 72), (0.42, 84), (0.62, 78), (1.45, 0)], t), lean=track([(0, 0), (0.22, 8), (0.38, 18), (0.62, 6), (1.4, 0)], t),
             twist=track([(0, 0), (0.2, 14), (0.38, -4), (0.6, -16), (1.4, 0)], t), wrist=w,
             curl=track([(0, 1.15), (0.10, 1.15), (0.20, -0.25), (0.36, 0.20), (0.5, 0.65), (1.4, 0.0)], t), hold=hold, far=track([(0, 0), (0.25, 1), (0.8, 1), (1.4, 0)], t))
    clip("rise", 1.5, rise)
    clip("sunk", 5.0, lambda t, u: pose(P, breath=0.7 * wave(u * 2) + 0.0001, look=40 + 5 * math.sin(2 * PI * u), nod=4, eyes=1.0, mouth=0.35 + 0.08 * wave(u * 2)))
    P.clear()


def plain(ob):
    """The eyes and the mouth are one flat colour each, not the shade of their sockets: a corner of the picture."""
    im = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE") if ob.data.materials[0].name == ob.name else None
    if im is None:
        return
    import numpy as np
    w = im.size[0]
    px = np.array(im.pixels[:], dtype=np.float32).reshape(w, w, 4)
    paints = ("eye", "pupil", "mouth")
    for i, name in enumerate(paints):
        c = kit.PAINTS[name][0]
        px[0:16, i * 16:(i + 1) * 16, :3] = [int(c[k:k + 2], 16) / 255.0 for k in (1, 3, 5)]
    im.pixels[:] = px.ravel().tolist()
    im.pack()
    kinds = eval(ob["paints"])
    uv = ob.data.uv_layers.active.data
    for poly, k in zip(ob.data.polygons, kinds):
        if k in paints:
            for l in poly.loop_indices:
                uv[l].uv = ((paints.index(k) * 16 + 8) / w, 8 / w)


def split(ob, ao):
    """The hair and the gauze as meshes of their own, for the view to pick from."""
    marks = eval(ob["marks"])
    out = [ob]
    for name in ("hair", "gauze"):
        faces = set()
        for part, _a, _b, f, g in marks:
            if part == name:
                faces |= set(range(f, g))
        new = ob.copy()
        new.data = ob.data.copy()
        new.name = new.data.name = name
        bpy.context.scene.collection.objects.link(new)
        keep_faces(new, lambda i: i in faces)
        out.append(new)
    drop = set()
    for part, _a, _b, f, g in marks:
        if part in ("hair", "gauze"):
            drop |= set(range(f, g))
    keep_faces(ob, lambda i: i not in drop)
    return out


def keep_faces(ob, want):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not want(f.index)], context="FACES")
    bm.to_mesh(ob.data)
    bm.free()


# --- the bed ---------------------------------------------------------------------------------------------


def line(z):
    """How much higher than its flat part the mattress is, z out of the wall."""
    d = HIP[2] - 0.05 - z
    return math.tan(BACK) * 0.5 * (d + math.sqrt(d * d + 0.01)) if d > -0.6 else 0.0


def bed():
    p = Piece("bed")
    for z, top in ((0.05, 1.18), (2.06, 0.92)):
        p.tube([G(-0.43, 0.30, z), G(-0.43, top, z), G(0.43, top, z), G(0.43, 0.30, z)], 0.017, "enamel", 9, 0.09, 5)
        p.box(G(0, (0.60 + top - 0.07) / 2, z), (0.79, 0.014, top - 0.67), "enamel_green", 0.003)
        for x in (-0.43, 0.43):
            p.tube([G(x, 0.10, z), G(x, 0.45, z)], 0.021, "leg", 9)
            ball(p, G(x, 0.052, z), (0.014, 0.05, 0.05), "rubber", seg=12)
            p.box(G(x, 0.075, z), (0.044, 0.03, 0.06), "steel", 0.004)
    for x in (-0.42, 0.42):
        p.box(G(x, 0.53, 1.055), (0.012, 1.98, 0.055), "enamel", 0.002)
    for z in (0.35, 0.8, 1.3, 1.75):
        p.box(G(0, 0.52, z), (0.83, 0.03, 0.02), "steel_dark")

    def ring(z, w, t, r, y0):
        s = (line(z + 0.01) - line(z - 0.01)) / 0.02
        n = Vector((0, s, 1)).normalized()
        c = G(0, y0 + line(z), z)
        return [c + X * a + n * (b + t / 2) for a, b in rounded(w, t, r)]
    zs = [0.10 + 1.90 * i / 24 for i in range(25)]
    p.loft([ring(zs[0] - 0.004, 0.76, 0.08, 0.03, 0.58)] + [ring(z, 0.83, 0.13, 0.05, BED_TOP - 0.13) for z in zs] + [ring(zs[-1] + 0.004, 0.76, 0.08, 0.03, 0.595)], "ticking")

    # A sheet under the body, wrinkled, over both sides.
    def under(u, v, side):
        z = 0.12 + 1.86 * u
        x = 2 * v - 1
        a = abs(x)
        sl = (line(z + 0.01) - line(z - 0.01)) / 0.02
        y = BED_TOP - 0.065 + 0.065 * math.sqrt(1 + sl * sl) + line(z) + 0.011 - 0.003 * side + 0.004 * math.sin(z * 19 + x * 5) * math.sin(x * 7 + z * 4) * (1 - a ** 4)
        if a < 0.80:
            return G(x / 0.80 * 0.412, y, z)
        t = (a - 0.80) / 0.20
        s = 1 if x > 0 else -1
        return G(s * (0.412 + 0.012 * math.sin(min(1.0, t * 3) * PI / 2) - 0.004 * side), y - t * (0.15 + 0.02 * math.sin(z * 7 + s)), z)
    grid(p, 24, 16, under, "sheet_old")
    # The pillow, dented by the head.
    from shapes import R, T
    p.pillow((0.56, 0.36, 0.13), "pillow", puff=0.45, dents=0.25, seed=4, xf=T(*G(0, BED_TOP + line(0.34) + 0.018, 0.345)) @ R(-math.degrees(BACK), "X"))

    # The legs are only a shape under the top sheet; the feet stick out of its end.
    def leg_height(x, z):
        h = 0.0
        for s in (-1, 1):
            c = s * (0.078 + 0.030 * smooth(1.2, 1.9, z))
            knee = math.exp(-((z - 1.47) / 0.075) ** 2)
            r = 0.082 - 0.030 * smooth(1.05, 1.42, z) + 0.012 * knee - 0.014 * smooth(1.60, 1.85, z)
            h = max(h, (0.150 - 0.062 * smooth(1.08, 1.75, z) + 0.020 * knee) * math.exp(-(abs(x - c) / (r * 1.18)) ** 3))
        belly = 0.176 * math.exp(-(abs(x) / 0.165) ** 4) * (1 - smooth(1.00, 1.16, z))
        return max(h, belly)

    def over(u, v, side):
        z = 0.98 + (0.86 + 0.02 * math.sin(v * 9)) * u
        x = 2 * v - 1
        a = abs(x)
        s = 1 if x > 0 else -1
        if a < 0.76:
            px = x / 0.76 * 0.418
            y = BED_TOP + line(z) + 0.024 + leg_height(px, z) + 0.004 * math.sin(px * 40 + z * 23) * math.sin(z * 17 - px * 11)
            if u < 0.06:
                y += 0.012 * math.sin(u / 0.06 * PI)
        else:
            t = (a - 0.76) / 0.24
            px = s * (0.418 + 0.026 * math.sin(min(1.0, t * 3) * PI / 2) + 0.006 * math.sin(z * 24 + s) * t - 0.005 * side)
            y = BED_TOP + line(z) + 0.024 - t * (0.24 + 0.03 * math.sin(z * 6 + s * 2))
        return G(px, y - 0.004 * side, z)
    grid(p, 26, 34, over, "sheet")

    def feet(q):
        for s in (-1, 1):
            c = s * 0.108
            heel = G(c, BED_TOP + 0.042, 1.880)
            limb(q, [(G(c * 0.95, BED_TOP + 0.050, 1.76), 0.032), (heel + G(0, 0.004, -0.02), 0.030)], "flesh", 12)
            ball(q, heel, 0.034, "flesh", seg=12)
            t = G(c + s * 0.045, BED_TOP + 0.205, 1.945)
            limb(q, [(heel, 0.032), (heel.lerp(t, 0.5) + G(0, 0, -0.012), 0.031), (heel.lerp(t, 0.80), 0.033)], "flesh", 12)
            for i in range(5):
                off = (i - 2) * 0.0155 * -s
                r = 0.0125 if i == 4 else 0.0085
                a = heel.lerp(t, 0.80) + X * off
                b = t + X * (off * 1.15) + G(0, (0.010 if i == 4 else -0.004 * (3 - i)), 0.006)
                limb(q, [(a, r * 1.1), (b, r)], "flesh", 8)
    fused(p, feet, "flesh", 0.0048, 0.10, None, 2)

    # The rail the near hand takes hold of, and its fellow.
    for x in (-0.462, 0.462):
        p.tube([G(x, 0.56, 0.78), G(x, 0.945, 0.78), G(x, 0.945, 1.46), G(x, 0.56, 1.46)], 0.0105, "chrome", 8, 0.05, 4)
        p.tube([G(x, 0.81, 0.78), G(x, 0.81, 1.46)], 0.007, "chrome", 6)
        p.box(G(x * 0.955, 0.575, 0.78), (0.045, 0.03, 0.03), "steel", 0.003)
        p.box(G(x * 0.955, 0.575, 1.46), (0.045, 0.03, 0.03), "steel", 0.003)
    # The chart's board at the foot: what a void is stamped on (sim FOOT_PLATE).
    p.box(G(0, 0.74, 2.085), (0.30, 0.010, 0.225), "wood", 0.003)
    p.box(G(0, 0.735, 2.0915), (0.27, 0.003, 0.195), "page")
    p.box(G(0, 0.845, 2.094), (0.085, 0.012, 0.022), "chrome", 0.003)
    return finish(p, centre=False)


# --- the curtain's rail and the register's desk ------------------------------------------------------------

HALF, DEEP, RAIL = 0.62, 2.16, 2.24


def rail():
    p = Piece("rail")
    h, d, y = HALF - 0.02, DEEP - 0.02, RAIL + 0.03
    p.tube([G(-h, y, 0.0), G(-h, y, d), G(h, y, d), G(h, y, 0.0)], 0.013, "chrome", 8, 0.16, 6)
    for x in (-h, h):
        p.lathe([(0.034, 0.0), (0.034, 0.008), (0.018, 0.014)], "steel", 12, Matrix.Translation(G(x, y, 0.0)) @ Matrix.Rotation(PI / 2, 4, "X"))
        p.tube([G(x, y, 1.20), G(x, y + 0.42, 1.20)], 0.006, "steel", 6)
    # The plate with the bed's number hangs from the front.
    for x in (-0.11, 0.11):
        p.tube([G(x, y, d), G(x, y - 0.10, d + 0.018)], 0.003, "steel", 5)
    p.box(G(0, y - 0.185, d + 0.022), (0.30, 0.008, 0.17), "enamel", 0.004)
    return finish(p, centre=False)


def desk():
    p = Piece("desk")
    # A writing stand: a cupboard with a sloped top, against the wall.
    for x in (-0.395, 0.395):
        p.box(G(x, 0.49, 0.225), (0.026, 0.42, 0.98), "wood", 0.004)
    p.box(G(0, 0.49, 0.02), (0.78, 0.014, 0.96), "wood")
    p.box(G(0, 0.085, 0.225), (0.77, 0.40, 0.03), "wood", 0.003)
    for x in (-0.193, 0.193):
        p.box(G(x, 0.42, 0.425), (0.372, 0.020, 0.60), "wood_top", 0.005)
        p.box(G(x, 0.42, 0.436), (0.27, 0.006, 0.48), "wood", 0.003)
        ball(p, G(x - math.copysign(0.15, x), 0.50, 0.447), 0.013, "chrome", seg=10)
    p.box(G(0, 0.80, 0.425), (0.765, 0.020, 0.13), "wood_top", 0.005)
    from shapes import R, T
    slope = T(*G(0, 1.005, 0.235)) @ R(12.0, "X")
    p.box((0, 0, 0), (0.86, 0.49, 0.030), "wood_top", 0.006, xf=slope)
    p.box((0, -0.232, 0.024), (0.82, 0.014, 0.022), "wood", 0.003, xf=slope)
    # The register, open.
    book = slope @ T(0, -0.02, 0.017)
    p.box((0, 0, 0.004), (0.50, 0.34, 0.008), "cover", 0.002, xf=book)
    for s in (-1, 1):
        def page(u, v, side, s=s):
            x = s * (0.004 + 0.232 * u)
            z = 0.010 + 0.020 * math.sin(min(1.0, u * 2.2) * PI / 2) * (1 - 0.55 * u) if side == 0 else 0.008
            return (x, -0.158 + 0.316 * v, z)
        grid(p, 10, 2, page, "page", True, book)
    # The stamp on its pad.
    pad = slope @ T(0.345, 0.03, 0.017)
    p.box((0, 0, 0.007), (0.105, 0.075, 0.014), "steel_dark", 0.003, xf=pad)
    p.box((0, 0, 0.027), (0.062, 0.045, 0.026), "stamp", 0.003, xf=pad)
    p.lathe([(0.009, 0.040), (0.008, 0.075), (0.017, 0.088), (0.016, 0.106), (0.0, 0.112)], "wood", 12, pad)
    return finish(p, centre=False)


# --- running it --------------------------------------------------------------------------------------------


def export(path, obs, anim):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    kw = dict(export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_frame_range=False, export_skins=True, export_optimize_animation_size=True) if anim else {}
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_image_format="WEBP", export_image_quality=90, export_yup=True,
                              export_apply=not anim, export_animations=anim, export_tangents=False, **kw)
    print("WROTE %s %d KB" % (path, os.path.getsize(path) // 1024))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    every = {"patient": (patient, 1024), "bed": (bed, 1024), "rail": (rail, 256), "desk": (desk, 512)}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else list(every)
    shots = argv[argv.index("--shots") + 1] if "--shots" in argv else ""
    os.makedirs(OUT, exist_ok=True)
    bpy.context.scene.render.fps = 30
    for name in only:
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        make, px = every[name]
        ob = make()
        print("PIECE %-8s %5d tris" % (name, tris(ob)))
        ob["paints"] = repr([ob.data.materials[f.material_index].name for f in ob.data.polygons])
        for m in ob.data.materials:
            m.diffuse_color = lin(kit.PAINTS[m.name][0])
        if "--draft" not in argv:
            bake(ob, px)
        if name == "patient":
            plain(ob)
        ao = rig(ob) if name == "patient" else None
        if ao:
            clips(ao)
            obs = [ao] + split(ob, ao)
        else:
            obs = [ob]
        if "--draft" not in argv:
            export(os.path.join(OUT, name + ".glb"), obs, ao is not None)
        if shots:
            for i, (t, h) in enumerate(((35, 0.75), (-50, 0.5), (90, 0.25))):
                shot(ob, os.path.join(shots, "%s-%d.png" % (name, i)), t, h, False)


main()
