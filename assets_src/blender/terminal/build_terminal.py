"""Build the lift's terminal (the self-assessment kiosk, K2) for Godot from primitive meshes.

Run from the repository root:
  "$BLENDER" --background --factory-startup --python-exit-code 1 --python assets_src/blender/terminal/build_terminal.py

Rebuilds godot/assets/props/terminal_kiosk.glb from nothing, and its two wear textures (kiosk_face.png and
kiosk_kick.png in this folder, packed into the glb). In the glTF, +Y is up, the front (screen, buttons, slot) faces +Z,
and the origin is the middle of the pedestal's foot on the floor; the back face is 0.13 m behind it (the conduit runs
0.04 m behind that, on the car's wall).

K2X (the style judge, 30 Nov): the company's own machine, in the Recreation Room's colours (client/prison_view.gd: the
cream paint above, the grey-green below), so it stands out from the car's blue-grey lining and ties to the prison's
machines: a cream cabinet with green trim, as tall as a crewmate (its top 1.75 m, its head about 0.6 m wide), a hooded screen
with a green fascia for the SELF-ASSESSMENT stencil, a brass plate under the screen, two big plain push buttons, a coin
slot, a round lamp on top. The wear is painted, not modelled: a rubbed halo round the buttons and the slot and grime
under them on the head's face, and shoe scuffs at kick height on the pedestal's. The screen's picture, the lamp's
light, the buttons' glow and the plate's and stencil's words are drawn in the game (client/terminal_kiosk.gd) on the
markers Screen, Lamp, ButtonLeft, ButtonRight, Plate, Stencil and Slot; this file makes only the body. Our own design:
not a casino cabinet, not any maker's machine.
"""
from pathlib import Path
import math

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
OUTPUT = ROOT / "godot" / "assets" / "props" / "terminal_kiosk.glb"

# Sizes (metres). Blender: X right, -Y front, Z up.
W = 0.57          # the head's width (0.584 over its trim: the car's corner leaves 0.60 beside the monitors)
D = 0.32          # the head's depth
PED_W = 0.40
PED_D = 0.26
PED_H = 0.85
HEAD_H = 0.90     # the head stands on the pedestal: its top at 1.75 m
SCREEN = (0.36, 0.25)
SCREEN_Z = PED_H + 0.56
PLATE = (0.52, 0.10)
PLATE_Z = SCREEN_Z - SCREEN[1] * 0.5 - 0.085
BUTTON_Z = PED_H + 0.17
BUTTON_R = 0.052
FASCIA = (SCREEN[0] + 0.12, 0.075)
FASCIA_Z = SCREEN_Z + SCREEN[1] * 0.5 + 0.075
FACE = (W - 0.02, HEAD_H - 0.05)     # the painted panel on the head's front, its foot this high:
FACE_FOOT = PED_H + 0.025


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def material(name, srgb, roughness, metal=0.0):
    """A plain material whose colour is given as the game sees it (sRGB, as client/prison_view.gd writes it)."""
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*[srgb_to_linear(c) for c in srgb], 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metal
    return result


def textured(name, image, roughness):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    nodes = result.node_tree.nodes
    shader = nodes.get("Principled BSDF")
    node = nodes.new("ShaderNodeTexImage")
    node.image = image
    node.interpolation = "Closest"
    result.node_tree.links.new(node.outputs["Color"], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = 0.0
    return result


def box(name, at, size, surface, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(surface)
    if bevel:
        modifier = obj.modifiers.new("Stamped edges", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
    return obj


def face(name, at, size, surface):
    """A flat panel facing the front (-Y), its UVs 0 to 1 across it: (0, 0) its bottom left as seen from the front."""
    bpy.ops.mesh.primitive_plane_add(size=1, location=at, rotation=(math.pi / 2, 0, 0))
    obj = bpy.context.object
    obj.name = name
    obj.scale = (size[0], size[1], 1)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(surface)
    return obj


def tube(name, start, end, radius, surface, vertices=12):
    delta = Vector(end) - Vector(start)
    middle = Vector(start) + delta / 2
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=delta.length, location=middle)
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = delta.to_track_quat("Z", "Y").to_euler()
    obj.data.materials.append(surface)
    return obj


def marker(name, at):
    obj = bpy.data.objects.new(name, None)
    obj.location = at
    bpy.context.collection.objects.link(obj)


# A fixed little generator so the wear lands in the same places every build.
def rng_of(seed):
    state = [seed & 0xFFFFFFFF]

    def nxt():
        state[0] = (state[0] * 1664525 + 1013904223) & 0xFFFFFFFF
        return state[0] / 4294967296.0
    return nxt


# The company's colours (client/prison_view.gd HIGH_PAINT and LOW_PAINT) and the bare metal and primer under them.
CREAM = (0.83, 0.79, 0.64)
GREEN = (0.33, 0.42, 0.37)
RUBBED = (0.90, 0.88, 0.80)     # paint polished pale by hands
PRIMER = (0.58, 0.60, 0.55)     # the grey under the cream where it is worn through
GRIME = (0.46, 0.42, 0.33)
SCUFF = (0.16, 0.15, 0.14)      # black rubber from boots


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def paint(name, w, h, size, shade):
    """An image `w` x `h` pixels over a panel `size` metres, each pixel's sRGB colour from shade(x, z) in metres from the
    panel's bottom left. Saved beside this file and packed into the glb."""
    img = bpy.data.images.new(name, w, h, alpha=False)
    px = [0.0] * (w * h * 4)
    for j in range(h):
        for i in range(w):
            c = shade((i + 0.5) / w * size[0], (j + 0.5) / h * size[1])
            k = (j * w + i) * 4
            px[k:k + 4] = [c[0], c[1], c[2], 1.0]
    img.pixels = px
    img.filepath_raw = str(HERE / (name + ".png"))
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


bpy.ops.wm.read_factory_settings(use_empty=True)
paint_mat = material("Company cream paint", CREAM, 0.8, 0.02)
trim = material("Company green trim", GREEN, 0.7, 0.05)
steel = material("Brushed steel", (0.62, 0.64, 0.64), 0.45, 0.55)
rubber = material("Black rubber", (0.12, 0.12, 0.12), 0.9)
bezel = material("Screen bezel", (0.10, 0.11, 0.11), 0.55, 0.2)
brass = material("Dull brass plate", (0.74, 0.62, 0.36), 0.5, 0.6)

back = PED_D * 0.5      # the pedestal and the head share their back face (against the wall), at +Y
hy = back - D * 0.5
front = hy - D * 0.5
slot_x = SCREEN[0] * 0.5 + 0.07
slot_z = SCREEN_Z - 0.02

# The head's face, painted: cream, pale where hands rub round the buttons and the slot, worn to primer at their rims,
# grime gathered under the buttons where fingers drag down.
rng = rng_of(41)
specks = [(rng() * FACE[0], rng() * FACE[1], 0.004 + rng() * 0.01) for _ in range(140)]


def head_shade(x, z):
    gx = x - FACE[0] * 0.5     # metres from the middle
    gz = z + FACE_FOOT         # metres from the floor
    c = mix(CREAM, GRIME, 0.25 * max(0.0, (PED_H + 0.30 - gz) / 0.30))
    for bx, bz, r0, r1 in ((-0.10, BUTTON_Z, BUTTON_R + 0.016, BUTTON_R + 0.075), (0.10, BUTTON_Z, BUTTON_R + 0.016, BUTTON_R + 0.075),
                           (slot_x, slot_z + 0.01, 0.03, 0.09)):
        d = math.hypot(gx - bx, (gz - bz) * (0.7 if bx == slot_x else 1.0))
        if d < r1:
            t = 1.0 - (d - r0) / (r1 - r0) if d > r0 else 1.0
            c = mix(c, RUBBED, 0.85 * t)
            if r0 < d < r0 + 0.012:
                c = mix(c, PRIMER, 0.7)
        # Grime dragged down under each button.
        if bz == BUTTON_Z and abs(gx - bx) < 0.05 and BUTTON_Z - 0.20 < gz < BUTTON_Z - BUTTON_R - 0.01:
            c = mix(c, GRIME, 0.35 * (1.0 - abs(gx - bx) / 0.05))
    for sx, sz, sr in specks:
        if abs(x - sx) < sr and abs(z - sz) < sr * 0.5:
            c = mix(c, PRIMER, 0.6)
    return c


face_img = paint("kiosk_face", 116, 170, FACE, head_shade)

# The pedestal's face: green paint, black boot scuffs and chips through to steel at kick height.
rng = rng_of(77)
scuffs = [(rng() * PED_W, 0.09 + rng() * 0.24, 0.02 + rng() * 0.07, 0.004 + rng() * 0.012, rng()) for _ in range(34)]


def kick_shade(x, z):
    c = GREEN
    for sx, sz, sl, sw, kind in scuffs:
        if abs(x - sx) < sl and abs(z - sz) < sw:
            c = mix(c, SCUFF, 0.75) if kind < 0.7 else mix(c, (0.70, 0.71, 0.70), 0.8)
    if z < 0.35:
        c = mix(c, GRIME, 0.18 * (0.35 - z) / 0.35)
    return c


kick_img = paint("kiosk_kick", 64, 136, (PED_W, PED_H), kick_shade)
face_mat = textured("Worn cream face", face_img, 0.8)
kick_mat = textured("Scuffed green kick", kick_img, 0.75)

# The pedestal: a green column on a rubber plinth, its face painted with the scuffs, a cream access door with a lock.
box("Plinth", (0, 0, 0.04), (PED_W + 0.04, PED_D + 0.03, 0.08), rubber)
box("Pedestal", (0, 0, 0.08 + (PED_H - 0.08) * 0.5), (PED_W, PED_D, PED_H - 0.08), trim, 0.008)
face("Pedestal face", (0, -PED_D * 0.5 - 0.001, PED_H * 0.5), (PED_W - 0.004, PED_H), kick_mat)
for x in (-PED_W * 0.5 + 0.03, PED_W * 0.5 - 0.03):
    tube("Foot bolt", (x, -PED_D * 0.5 - 0.016, 0.06), (x, -PED_D * 0.5 - 0.004, 0.06), 0.011, steel, 6)
box("Access door", (0, -PED_D * 0.5 - 0.004, 0.52), (PED_W - 0.08, 0.006, 0.46), paint_mat, 0.003)
box("Access door seam", (0, -PED_D * 0.5 - 0.0025, 0.52), (PED_W - 0.07, 0.003, 0.47), trim)
tube("Door lock", (0.11, -PED_D * 0.5 - 0.014, 0.70), (0.11, -PED_D * 0.5 - 0.002, 0.70), 0.012, steel, 8)

# The head: cream, wider and deeper than the pedestal, its back flush with the pedestal's, green bands at foot and top.
head_mid = PED_H + HEAD_H * 0.5
box("Head", (0, hy, head_mid), (W, D, HEAD_H), paint_mat, 0.012)
face("Head face", (0, front - 0.001, FACE_FOOT + FACE[1] * 0.5), FACE, face_mat)
box("Head base trim", (0, hy, PED_H + 0.016), (W + 0.014, D + 0.014, 0.032), trim)
box("Head top trim", (0, hy, PED_H + HEAD_H - 0.016), (W + 0.014, D + 0.014, 0.032), trim)
for x in (-1, 1):
    box("Head corner trim", (x * (W * 0.5 - 0.004), front + 0.01, head_mid), (0.016, 0.03, HEAD_H - 0.04), trim)
# The screen: a dark bezel under a green hood whose fascia carries the stencil.
box("Screen bezel", (0, front - 0.007, SCREEN_Z), (SCREEN[0] + 0.05, 0.012, SCREEN[1] + 0.05), bezel, 0.004)
box("Screen hood top", (0, front - 0.055, SCREEN_Z + SCREEN[1] * 0.5 + 0.04), (SCREEN[0] + 0.10, 0.11, 0.016), trim, 0.003)
for x in (-1, 1):
    box("Screen hood side", (x * (SCREEN[0] * 0.5 + 0.042), front - 0.055, SCREEN_Z + 0.02), (0.016, 0.11, SCREEN[1] + 0.09), trim, 0.003)
box("Hood fascia", (0, front - 0.006, FASCIA_Z), (FASCIA[0], 0.012, FASCIA[1]), trim, 0.003)
marker("Screen", (0, front - 0.0135, SCREEN_Z))
marker("Stencil", (0, front - 0.0125, FASCIA_Z))

# The plate under the screen (its words printed in the game), on two rivets.
box("Plate board", (0, front - 0.004, PLATE_Z), (PLATE[0], 0.006, PLATE[1]), brass, 0.002)
marker("Plate", (0, front - 0.0075, PLATE_Z))
for x in (-PLATE[0] * 0.5 + 0.018, PLATE[0] * 0.5 - 0.018):
    tube("Plate rivet", (x, front - 0.009, PLATE_Z), (x, front - 0.005, PLATE_Z), 0.006, steel, 6)

# Two big plain push buttons in steel collars, side by side under the plate.
for name, x in (("ButtonLeft", -0.10), ("ButtonRight", 0.10)):
    tube(name + " collar", (x, front - 0.002, BUTTON_Z), (x, front - 0.022, BUTTON_Z), BUTTON_R + 0.014, steel, 16)
    tube(name + " cap", (x, front - 0.022, BUTTON_Z), (x, front - 0.042, BUTTON_Z), BUTTON_R, rubber, 16)
    marker(name, (x, front - 0.043, BUTTON_Z))

# The coin slot on the right of the screen: a steel plate with a dark slot (the rubbed paint round it is painted).
box("Slot plate", (slot_x, front - 0.004, slot_z), (0.05, 0.008, 0.14), steel, 0.003)
box("Slot opening", (slot_x, front - 0.0085, slot_z + 0.01), (0.008, 0.004, 0.07), rubber)
marker("Slot", (slot_x, front - 0.009, slot_z + 0.01))

# The lamp on top, near the front: a green cup with a domed lens (the lens is lit in the game).
lamp_y = front + 0.07
lamp_z = PED_H + HEAD_H
tube("Lamp cup", (0, lamp_y, lamp_z), (0, lamp_y, lamp_z + 0.035), 0.06, trim, 14)
marker("Lamp", (0, lamp_y, lamp_z + 0.06))

# The conduit: the machine's cable runs up the car wall from the back of the head to the ceiling, clipped twice.
cx = -W * 0.5 + 0.05
tube("Conduit", (cx, back + 0.022, PED_H + HEAD_H - 0.05), (cx, back + 0.022, 2.48), 0.018, trim, 8)
for z in (PED_H + HEAD_H + 0.15, 2.25):
    box("Conduit clip", (cx, back + 0.02, z), (0.05, 0.03, 0.02), steel)

# One static mesh for the body; the markers stay as empties for the game.
bpy.ops.object.select_all(action="DESELECT")
parts = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
for obj in parts:
    bpy.context.view_layer.objects.active = obj
    for modifier in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
bpy.context.object.name = "Terminal body"

OUTPUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", export_apply=True, export_image_format="AUTO")
print("terminal: wrote", OUTPUT)
