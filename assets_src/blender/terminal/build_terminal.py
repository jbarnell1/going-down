"""Build the lift's terminal (the self-assessment kiosk, K2) for Godot from primitive meshes.

Run from the repository root:
  "$BLENDER" --background --factory-startup --python-exit-code 1 --python assets_src/blender/terminal/build_terminal.py

Rebuilds godot/assets/props/terminal_kiosk.glb from nothing. In the glTF, +Y is up, the front (screen, buttons,
slot) faces +Z, and the origin is the middle of the pedestal's foot on the floor; the back face is 0.12 m behind it
(the conduit runs 0.04 m behind that, on the car's wall). A drab company machine in the lift car's own colours (client/lift.gd: the steel lining, the blue-grey paint,
the dark steel trim): a narrow pedestal, a cabinet head with a hooded screen, a coin slot scarred by years of coins,
two big plain push buttons, a round lamp on top and a plate under the buttons. The screen's picture, the lamp's
light, the buttons' glow and the plate's words are drawn in the game (client/terminal_kiosk.gd) on the markers
Screen, Lamp, ButtonLeft, ButtonRight and Plate; this file makes only the body. Our own design: not a casino cabinet,
not any maker's machine.
"""
from pathlib import Path
import math

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[3]
OUTPUT = ROOT / "godot" / "assets" / "props" / "terminal_kiosk.glb"

# Sizes (metres). Blender: X right, -Y front, Z up.
W = 0.50          # the head's width
D = 0.30          # the head's depth
PED_W = 0.34
PED_D = 0.24
PED_H = 0.86
HEAD_H = 0.70     # the head stands on the pedestal
SCREEN = (0.36, 0.25)
SCREEN_Z = PED_H + 0.44
BUTTON_Z = PED_H + 0.14
BUTTON_R = 0.052
PLATE = (0.40, 0.07)
PLATE_Z = PED_H - 0.07


def material(name, rgb, roughness, metal=0.0):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metal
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


# A fixed little generator so the coin scars land in the same places every build.
def scar_rng(seed):
    state = [seed & 0xFFFFFFFF]

    def nxt():
        state[0] = (state[0] * 1664525 + 1013904223) & 0xFFFFFFFF
        return state[0] / 4294967296.0
    return nxt


bpy.ops.wm.read_factory_settings(use_empty=True)
# The lift car's own colours (client/lift.gd lining_texture and its steel and trim), a little more worn.
paint = material("Car blue-grey paint", (0.30, 0.36, 0.38), 0.78, 0.05)
steel = material("Car brushed steel", (0.55, 0.57, 0.58), 0.45, 0.55)
trim = material("Car dark steel trim", (0.17, 0.18, 0.19), 0.6, 0.4)
rubber = material("Black rubber", (0.06, 0.06, 0.06), 0.9)
bezel = material("Screen bezel", (0.05, 0.055, 0.06), 0.55, 0.2)
scar = material("Bare scratched steel", (0.68, 0.69, 0.68), 0.35, 0.7)
brass = material("Dull brass plate", (0.52, 0.43, 0.24), 0.5, 0.6)

back = PED_D * 0.5      # the pedestal and the head share their back face (against the wall), at +Y
# The pedestal: a narrow painted column on a rubber kick plinth, bolted at the foot.
box("Plinth", (0, 0, 0.04), (PED_W + 0.04, PED_D + 0.03, 0.08), rubber)
box("Pedestal", (0, 0, 0.08 + (PED_H - 0.08) * 0.5), (PED_W, PED_D, PED_H - 0.08), paint, 0.008)
for x in (-PED_W * 0.5 + 0.03, PED_W * 0.5 - 0.03):
    tube("Foot bolt", (x, -PED_D * 0.5 - 0.016, 0.06), (x, -PED_D * 0.5 - 0.004, 0.06), 0.011, steel, 6)
# An access door on the pedestal's front, with a lock.
box("Access door", (0, -PED_D * 0.5 - 0.003, 0.48), (PED_W - 0.07, 0.006, 0.55), paint, 0.003)
box("Access door seam", (0, -PED_D * 0.5 - 0.0045, 0.48), (PED_W - 0.06, 0.003, 0.56), trim)
tube("Door lock", (0.10, -PED_D * 0.5 - 0.012, 0.66), (0.10, -PED_D * 0.5 - 0.002, 0.66), 0.012, steel, 8)

# The head: wider and deeper than the pedestal, its back flush with the pedestal's.
hy = back - D * 0.5
head_mid = PED_H + HEAD_H * 0.5
box("Head", (0, hy, head_mid), (W, D, HEAD_H), paint, 0.012)
box("Head base trim", (0, hy, PED_H + 0.012), (W + 0.012, D + 0.012, 0.024), trim)
box("Head top trim", (0, hy, PED_H + HEAD_H - 0.012), (W + 0.012, D + 0.012, 0.024), trim)
front = hy - D * 0.5
# The screen: a dark bezel set into the front under a short hood.
box("Screen bezel", (0, front - 0.006, SCREEN_Z), (SCREEN[0] + 0.05, 0.012, SCREEN[1] + 0.05), bezel, 0.004)
box("Screen hood top", (0, front - 0.05, SCREEN_Z + SCREEN[1] * 0.5 + 0.035), (SCREEN[0] + 0.08, 0.10, 0.016), trim, 0.003)
for x in (-1, 1):
    box("Screen hood side", (x * (SCREEN[0] * 0.5 + 0.032), front - 0.05, SCREEN_Z + 0.02), (0.016, 0.10, SCREEN[1] + 0.09), trim, 0.003)
marker("Screen", (0, front - 0.0125, SCREEN_Z))

# Two big plain push buttons in steel collars, side by side under the screen.
for name, x in (("ButtonLeft", -0.10), ("ButtonRight", 0.10)):
    tube(name + " collar", (x, front - 0.002, BUTTON_Z), (x, front - 0.022, BUTTON_Z), BUTTON_R + 0.014, steel, 16)
    tube(name + " cap", (x, front - 0.022, BUTTON_Z), (x, front - 0.042, BUTTON_Z), BUTTON_R, rubber, 16)
    marker(name, (x, front - 0.043, BUTTON_Z))

# The coin slot on the right of the screen: a steel plate with a dark slot, scarred round about by coins.
slot_x = SCREEN[0] * 0.5 + 0.045
slot_z = SCREEN_Z - 0.02
box("Slot plate", (slot_x, front - 0.004, slot_z), (0.05, 0.008, 0.14), steel, 0.003)
box("Slot", (slot_x, front - 0.0085, slot_z + 0.01), (0.008, 0.004, 0.07), rubber)
marker("Slot", (slot_x, front - 0.009, slot_z + 0.01))
rng = scar_rng(41)
for i in range(22):
    # Short bright scratches, mostly fanned round the slot where coins missed it.
    a = rng() * math.tau
    r = 0.03 + rng() * 0.06
    x = slot_x + math.cos(a) * r * 0.6
    z = slot_z + math.sin(a) * r
    length = 0.008 + rng() * 0.02
    s = box("Coin scar", (x, front - 0.0015, z), (length, 0.002, 0.0025), scar)
    s.rotation_euler = (0.0, rng() * math.pi, 0.0)
for i in range(10):
    # A few round dents from coins pressed flat on the paint by the buttons.
    x = -0.2 + rng() * 0.4
    z = BUTTON_Z - 0.06 + rng() * 0.12
    if abs(abs(x) - 0.10) < BUTTON_R + 0.02:
        continue
    tube("Coin dent", (x, front - 0.0002, z), (x, front - 0.0022, z), 0.008 + rng() * 0.004, scar, 10)

# The lamp on top, near the front: a steel cup with a domed lens (the lens is lit in the game).
lamp_y = front + 0.07
lamp_z = PED_H + HEAD_H
tube("Lamp cup", (0, lamp_y, lamp_z), (0, lamp_y, lamp_z + 0.035), 0.055, trim, 14)
marker("Lamp", (0, lamp_y, lamp_z + 0.06))

# The plate on the pedestal under the head (its words are printed in the game).
box("Plate", (0, -PED_D * 0.5 - 0.004, PLATE_Z), (PLATE[0] - 0.06, 0.006, PLATE[1]), brass, 0.002)
marker("Plate", (0, -PED_D * 0.5 - 0.0075, PLATE_Z))
for x in (-PLATE[0] * 0.5 + 0.045, PLATE[0] * 0.5 - 0.045):
    tube("Plate rivet", (x, -PED_D * 0.5 - 0.009, PLATE_Z), (x, -PED_D * 0.5 - 0.005, PLATE_Z), 0.006, steel, 6)

# The conduit: the machine's cable runs up the car wall from the back of the head to the ceiling, clipped twice.
cx = -W * 0.5 + 0.05
tube("Conduit", (cx, back + 0.022, PED_H + HEAD_H - 0.05), (cx, back + 0.022, 2.48), 0.018, trim, 8)
for z in (PED_H + HEAD_H + 0.2, 2.2):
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
bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", export_apply=True)
print("terminal: wrote", OUTPUT)
