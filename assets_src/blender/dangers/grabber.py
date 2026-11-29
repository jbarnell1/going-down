"""Build the ceiling grabber (danger DG7) for Godot from nothing: a deep enamel pendant lamp and the long, gaunt
hand (four fingers and a thumb, on a bandaged upper arm and a bare forearm) folded inside it.

Run from the repository root:
    blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/dangers/grabber.py

Writes godot/assets/dangers/grabber/grabber.glb. In the glTF +Y is up. The parts are separate nodes so the game can
move them (client/dangers/grabber_view.gd); every node's origin is its joint:
  Rose        the ceiling rose, origin on the ceiling (top face).
  Reel        the cord's reel under the rose, origin at the rose's underside.
  Cord        a braided cord exactly 1 m long hanging down from its origin; the game stretches it to length.
  Shade       the shade, origin at the top of its collar where the cord enters; rim 0.35 m below, 0.8 m across.
    Bulb      the bare bulb inside it.
    Arm       the bandaged upper arm, origin at the shoulder inside the collar; 0.42 m long, pointing down.
      Fore    the forearm, origin at the elbow; 0.42 m long. The game bends Arm and Fore (an elbow) to reach.
        Palm  the hand's heel, origin at the wrist; about 15 cm across the knuckles, 45 cm wrist to fingertip.
          F0 .. F3          a knuckle each along the palm's lower edge, index to little; origin at the knuckle.
            F0_0 ... F3_2   three segments per finger, each pointing down its parent's -Y, origin at its joint;
                            bending is a turn about the node's own X axis (positive X turn curls toward the palm),
                            a turn of F0..F3 about Z splays them.
          T, T_0, T_1       the thumb.
At rest the game draws the arm drawn up into the collar and the fingers curled round the bulb.
Low detail on purpose: the game is drawn 270 pixels tall.
"""
from pathlib import Path
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
OUTPUT = ROOT / "godot" / "assets" / "dangers" / "grabber" / "grabber.glb"

SEG = 20                  # round parts
SHADE_DEPTH = 0.35
SHADE_RADIUS = 0.40
FINGER = (0.135, 0.105, 0.085)   # the middle finger's segment lengths, knuckle to tip (the others in proportion)
FINGER_R = (0.026, 0.023, 0.019)


def material(name, rgb, roughness, metal=0.0, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    s = m.node_tree.nodes.get("Principled BSDF")
    s.inputs["Base Color"].default_value = (*rgb, 1.0)
    s.inputs["Roughness"].default_value = roughness
    s.inputs["Metallic"].default_value = metal
    if emit is not None:
        s.inputs["Emission Color"].default_value = (*emit, 1.0)
        s.inputs["Emission Strength"].default_value = 2.0
    return m


def obj_from_bm(name, bm, mats, parent=None, loc=(0, 0, 0), rot=(0, 0, 0)):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    if parent is not None:
        o.parent = parent
    o.location = loc
    o.rotation_euler = rot
    for p in me.polygons:
        p.use_smooth = True
    return o


def lathe(bm, profile, mat_index=0, flip=False, seg=SEG):
    """Rings of (radius, z) turned round Z; quads between rings. flip turns the faces inward."""
    rings = []
    for r, z in profile:
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        for i in range(seg):
            a, b = rings[j][i], rings[j][(i + 1) % seg]
            c, d = rings[j + 1][(i + 1) % seg], rings[j + 1][i]
            f = bm.faces.new((a, d, c, b) if flip else (a, b, c, d))
            f.material_index = mat_index
    return rings


def cap(bm, ring, mat_index=0, down=True):
    f = bm.faces.new(list(reversed(ring)) if down else ring)
    f.material_index = mat_index


def tube_bm(length, r0, r1, seg=8, tip=False):
    """A tapered tube from z=0 down to z=-length, with a rounded or hooked end."""
    bm = bmesh.new()
    prof = [(r0 * 0.9, 0.0), (r0, -0.01), (r1, -length + 0.005)]
    rings = lathe(bm, prof, seg=seg)
    if tip:
        # A hooked nail: the ring pinched to a point bent forward (+Y, the finger's inside once curled).
        point = bm.verts.new((0.0, r1 * 2.2, -length - r1 * 1.6))
        last = rings[-1]
        for i in range(seg):
            bm.faces.new((last[i], last[(i + 1) % seg], point))
    else:
        cap(bm, rings[-1])
    cap(bm, rings[0], down=False)
    return bm


def sphere_bm(r, at=(0, 0, 0), seg=10, rings=6, squash=1.0):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
    for v in bm.verts:
        v.co.z *= squash
        v.co += Vector(at)
    return bm


bpy.ops.wm.read_factory_settings(use_empty=True)

cream = material("Cream enamel", (0.80, 0.74, 0.58), 0.45)
green = material("Shade green", (0.10, 0.21, 0.15), 0.6)
rust = material("Rust ring", (0.36, 0.17, 0.07), 0.9)
brass = material("Tarnished brass", (0.42, 0.33, 0.16), 0.5, 0.6)
cord_m = material("Braided cord", (0.50, 0.44, 0.33), 0.95)
iron = material("Reel iron", (0.16, 0.16, 0.15), 0.7, 0.4)
glass = material("Bulb", (1.0, 0.86, 0.55), 0.2, emit=(1.0, 0.78, 0.45))
nail = material("Yellow nail", (0.62, 0.55, 0.36), 0.5)

# The ceiling rose: a flat cream disc with a brass boss, origin on the ceiling.
bm = bmesh.new()
rr = lathe(bm, [(0.10, 0.0), (0.105, -0.012), (0.085, -0.03), (0.03, -0.04)], 0)
cap(bm, rr[0], 0, down=False)
cap(bm, rr[-1], 0)
rose = obj_from_bm("Rose", bm, [cream])

# The reel: an iron drum on a bracket under the rose, cord wound on it; it ratchets as the cord moves.
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
for v in bm.verts:
    v.co = Vector((v.co.x * 0.10, v.co.y * 0.03, v.co.z * 0.05 - 0.025))
drum = bmesh.new()
bmesh.ops.create_cone(drum, cap_ends=True, segments=12, radius1=0.045, radius2=0.045, depth=0.07)
for v in drum.verts:
    # Turned so the drum's axis runs along X, hung under the bracket.
    v.co = Vector((v.co.z, v.co.y, v.co.x)) + Vector((0, 0, -0.085))
tmp = bpy.data.meshes.new("_drum")
drum.to_mesh(tmp)
drum.free()
bm.from_mesh(tmp)
bpy.data.meshes.remove(tmp)
for f in bm.faces:
    f.material_index = 0
reel = obj_from_bm("Reel", bm, [iron], rose, (0, 0, -0.04))

# The cord: 1 m, braided (an eight-sided twisted tube).
bm = bmesh.new()
steps = 24
ring_list = []
for j in range(steps + 1):
    z = -j / steps
    ring = []
    for i in range(6):
        a = 2 * math.pi * i / 6 + j * 0.6
        r = 0.013 if i % 2 == 0 else 0.010
        ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
    ring_list.append(ring)
for j in range(steps):
    for i in range(6):
        bm.faces.new((ring_list[j][i], ring_list[j][(i + 1) % 6], ring_list[j + 1][(i + 1) % 6], ring_list[j + 1][i]))
cord = obj_from_bm("Cord", bm, [cord_m])

# The shade: a brass collar, a deep cone of cream enamel outside, dark green inside, a rusted rolled rim.
D, R = SHADE_DEPTH, SHADE_RADIUS
bm = bmesh.new()
outer = [(0.035, 0.0), (0.045, -0.01), (0.05, -0.07), (0.075, -0.08), (0.17, -0.15), (0.29, -0.25), (0.37, -0.32), (R, -D)]
inner = [(0.04, -0.06), (0.07, -0.085), (0.16, -0.155), (0.28, -0.255), (0.36, -0.325), (R - 0.012, -D + 0.004)]
lathe(bm, outer[:4], 2)                 # the collar, brass
o_rings = lathe(bm, outer[3:], 0)       # the outside, cream
i_rings = lathe(bm, inner, 1, flip=True)  # the inside, green
cap(bm, lathe(bm, [(0.035, 0.0)], 2)[0], 2, down=False)
# A rolled rim joining outside to inside.
lathe(bm, [(R, -D)] + [(R + 0.008, -D - 0.008), (R + 0.002, -D - 0.016), (R - 0.012, -D - 0.006), (R - 0.012, -D + 0.004)], 3)
shade = obj_from_bm("Shade", bm, [cream, green, brass, rust])

# The bulb: a pear of glass on a brass cap, low in the shade (a little above the rim).
bm = sphere_bm(0.055, (0, 0, -0.235), seg=12, rings=8, squash=1.25)
neck = bmesh.new()
lathe(neck, [(0.022, -0.12), (0.025, -0.17)], 0, seg=10)
bulb = obj_from_bm("Bulb", bm, [glass], shade, (0, 0, 0))
neck_o = obj_from_bm("BulbCap", neck, [brass], shade, (0, 0, 0))

# --- The hand and forearm -------------------------------------------------------------------------------------------
# A real hand, long and gaunt: a palm with a heel and a ridge of knuckles, four long fingers in a row and a thumb set
# against them, thick yellowed nails, a bony wrist; a forearm with a slight bend, two tendons and an old grey bandage at
# its top, where it comes out of the shade's collar. Mottled grey-yellow skin from a small map made here from a seed.
# The hand hangs palm forward (+Y here): a +X turn of a finger or thumb segment curls it toward the palm.

def mottled_skin(name, size=256, seed=707):
    """A tileable mottled skin map: grey-yellow, darker blotches and fine darker veins, from a fixed seed."""
    import numpy as np
    rng = np.random.default_rng(seed)

    def field(scale):
        f = np.fft.fft2(rng.standard_normal((size, size)))
        ky = np.fft.fftfreq(size)[:, None] * size
        kx = np.fft.fftfreq(size)[None, :] * size
        g = np.exp(-(kx * kx + ky * ky) / (2.0 * (size / (scale * 8.0)) ** 2))
        out = np.real(np.fft.ifft2(f * g))
        return (out - out.mean()) / (out.std() + 1e-9)

    blot = field(6.0)
    fine = field(1.5)
    vein = np.abs(field(3.0))
    base = np.array([0.76, 0.72, 0.60])
    dark = np.array([0.52, 0.48, 0.38])
    a = np.clip(0.35 + 0.25 * blot + 0.10 * fine, 0.0, 1.0)[..., None]
    rgb = base * (1.0 - a) + dark * a
    rgb = rgb * (1.0 - 0.22 * (vein < 0.12)[..., None])
    px = np.ones((size, size, 4))
    px[..., :3] = np.clip(rgb, 0.0, 1.0) ** 2.2
    img = bpy.data.images.new(name, size, size, alpha=False)
    img.pixels.foreach_set(px.astype("float32").ravel())
    img.file_format = "WEBP"
    img.pack()
    return img


def skin_material():
    m = bpy.data.materials.new("Pale skin")
    m.use_nodes = True
    nt = m.node_tree
    s = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = mottled_skin("grabber_skin")
    nt.links.new(tex.outputs["Color"], s.inputs["Base Color"])
    s.inputs["Roughness"].default_value = 0.7
    return m


def uv_wrap(bm, scale=6.0):
    """A cylinder wrap of the part's own coordinates: enough for a mottled map with no seams worth seeing."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)   # closed parts: every face outward
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = ((math.atan2(co.x, co.y) / (2 * math.pi) + 0.5) * 2.0, co.z * scale)
    return bm


def tube_seg(length, r0, r1, seg=8, bend=0.0, flat=1.0, at=(0.0, 0.0, 0.0)):
    """A finger or limb segment from z=0 down to z=-length, a little flattened front to back, its far end rounded."""
    bm = bmesh.new()
    steps = 4
    rings = []
    for j in range(steps + 1):
        k = j / steps
        r = r0 + (r1 - r0) * k
        off = bend * math.sin(math.pi * k)
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            ring.append(bm.verts.new((r * math.cos(a) + off + at[0], r * math.sin(a) * flat + at[1], -length * k + at[2])))
        rings.append(ring)
    for j in range(steps):
        for i in range(seg):
            bm.faces.new((rings[j][i], rings[j][(i + 1) % seg], rings[j + 1][(i + 1) % seg], rings[j + 1][i]))
    tip = bm.verts.new((at[0], at[1], -length - r1 * 0.9 + at[2]))
    last = rings[-1]
    for i in range(seg):
        bm.faces.new((last[i], last[(i + 1) % seg], tip))
    bm.faces.new(list(reversed(rings[0])))
    return bm


def blob(r, at=(0, 0, 0), sx=1.0, sy=1.0, sz=1.0, seg=10, rings=6):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz)) + Vector(at)
    return bm


def join(parts):
    out = bmesh.new()
    for b in parts:
        me = bpy.data.meshes.new("_tmp")
        b.to_mesh(me)
        b.free()
        out.from_mesh(me)
        bpy.data.meshes.remove(me)
    bmesh.ops.recalc_face_normals(out, faces=out.faces)
    return out


skin = skin_material()
cloth = material("Old bandage", (0.74, 0.71, 0.64), 0.95)   # pale, so the link from rim to collar shows at range

# The arm, in two true-length segments with an elbow (the game bends it at the elbow and never stretches it more than
# a little, evenly): the upper arm comes out of the shade's collar wound in an old grey bandage; the forearm bare, a
# slight bend, two tendons down its front and the knob of the wrist bone. Origins at their joints, pointing down.
UPPER = 0.42
FORE = 0.42
upper_bm = join([
    uv_wrap(tube_seg(UPPER, 0.040, 0.034, seg=12, bend=0.012, flat=0.9)),
    uv_wrap(blob(0.036, (0.0, 0.0, -UPPER), 1.0, 1.0, 1.0, seg=10, rings=6)),     # the elbow
])
arm = obj_from_bm("Arm", upper_bm, [skin], shade, (0, 0, -0.06))
band = bmesh.new()
for turn in range(6):
    z0 = -0.02 - turn * 0.055
    lathe(band, [(0.044 + 0.004 * (turn % 2), z0), (0.047, z0 - 0.025), (0.043, z0 - 0.055)], 0, seg=12)
band = join([band, blob(0.014, (0.04, 0.03, -0.26), 1.0, 0.4, 3.2, seg=6, rings=4)])
obj_from_bm("Bandage", band, [cloth], arm, (0, 0, 0))
fore_bm = join([
    uv_wrap(tube_seg(FORE, 0.034, 0.025, seg=12, bend=0.016, flat=0.85)),
    uv_wrap(tube_seg(FORE * 0.5, 0.008, 0.006, seg=6, at=(-0.011, 0.024, -FORE * 0.45))),
    uv_wrap(tube_seg(FORE * 0.46, 0.007, 0.006, seg=6, at=(0.012, 0.023, -FORE * 0.5))),
    uv_wrap(blob(0.018, (0.022, -0.004, -FORE + 0.02), 1.0, 0.8, 1.2)),
])
fore = obj_from_bm("Fore", fore_bm, [skin], arm, (0, 0, -UPPER))

# The palm: origin at the wrist; long and narrow, hanging down, its heel thick, a ridge of knuckles on its back.
PALM_LEN = 0.12
KNUCKLES = [-0.05, -0.017, 0.017, 0.05]   # about 15 cm across the knuckles
palm_parts = [
    uv_wrap(blob(0.05, (0.0, 0.0, -0.065), 1.45, 0.42, 1.25, seg=12, rings=8)),
    uv_wrap(blob(0.024, (0.0, 0.014, -0.03), 2.1, 0.9, 1.0)),
    uv_wrap(blob(0.016, (0.0, 0.0, -0.008), 1.6, 1.3, 1.2)),
]
for x in KNUCKLES:
    palm_parts.append(uv_wrap(blob(0.017, (x, -0.013, -PALM_LEN + 0.006), 1.0, 0.9, 0.9, seg=8, rings=5)))
palm = obj_from_bm("Palm", join(palm_parts), [skin], fore, (0, 0, -FORE))

# Four fingers along the palm's lower edge, index to little; three segments each, the last with a thick yellow nail.
for i, (x, k) in enumerate(zip(KNUCKLES, [0.93, 1.0, 0.95, 0.78])):
    knuckle = obj_from_bm("F%d" % i, blob(0.002), [skin], palm, (x, 0.0, -PALM_LEN))
    parent = knuckle
    for j in range(3):
        L = FINGER[j] * k
        r1 = FINGER_R[j] * 0.85
        seg_o = obj_from_bm("F%d_%d" % (i, j), uv_wrap(tube_seg(L, FINGER_R[j], r1, seg=8, flat=0.85)), [skin], parent,
                            (0, 0, 0 if j == 0 else -FINGER[j - 1] * k))
        if j < 2:
            obj_from_bm("F%d_%dj" % (i, j), uv_wrap(blob(r1 * 1.12, (0, -r1 * 0.15, -L), seg=8, rings=5)), [skin], seg_o)
        else:
            nb = blob(r1 * 1.05, (0, -r1 * 0.6, -L + 0.002), 0.9, 0.35, 1.9, seg=8, rings=5)
            bmesh.ops.recalc_face_normals(nb, faces=nb.faces)
            for v in nb.verts:
                v.co.y += max(0.0, -(v.co.z + L - 0.002)) * 1.2   # curving past the tip toward the palm, a hook
            obj_from_bm("F%d_nail" % i, nb, [nail], seg_o)
        parent = seg_o

# The thumb: low on the palm's side, turned to face across the fingers; two segments and a nail.
thumb = obj_from_bm("T", blob(0.002), [skin], palm, (0.066, 0.016, -0.05), (0.45, 0.35, 0.0))
parent = thumb
for j, (L, r) in enumerate([(0.1, 0.024), (0.08, 0.02)]):
    seg_o = obj_from_bm("T_%d" % j, uv_wrap(tube_seg(L, r, r * 0.85, seg=8, flat=0.85)), [skin], parent,
                        (0, 0, 0 if j == 0 else -0.1))
    if j == 0:
        obj_from_bm("T_0j", uv_wrap(blob(r * 1.1, (0, 0, -L), seg=8, rings=5)), [skin], seg_o)
    else:
        obj_from_bm("T_nail", blob(r * 0.95, (0, -r * 0.55, -L + 0.004), 0.9, 0.35, 1.8, seg=8, rings=5), [nail], seg_o)
    parent = seg_o

# The glTF exporter makes +Y up from Blender's +Z up, so every node's local -Z (down here) is -Y in the game.
OUTPUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", export_apply=True, export_yup=True,
                          export_image_format="WEBP")
print("wrote", OUTPUT)
