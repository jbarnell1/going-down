"""Render the ceiling grabber's poses for review: imports godot/assets/dangers/grabber/grabber.glb, poses it the way
client/dangers/grabber_view.gd does (rest, reaching, hooked, dead), and renders a few views beside a 1.8 m figure.

    blender --background --factory-startup --python-exit-code 1 --python assets_src/blender/dangers/grabber_render.py -- OUTDIR
"""
from pathlib import Path
import math
import sys

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[3]
GLB = ROOT / "godot" / "assets" / "dangers" / "grabber" / "grabber.glb"
OUT = Path(sys.argv[sys.argv.index("--") + 1]) if "--" in sys.argv else ROOT / "assets_src" / "renders" / "dangers"
OUT.mkdir(parents=True, exist_ok=True)

# Poses: arm length scale, finger bends (knuckle, middle, tip) in radians, as the game's view uses them.
POSES = {
    "rest": (0.08, (-0.55, 1.25, 1.35)),
    "reach": (1.0, (-0.95, 0.15, 0.25)),
    "hook": (1.0, (0.35, 1.05, 1.25)),
}
ARM_TOP = -0.06
ARM_LEN = 0.55


def pose(objs, name):
    scale, bends = POSES[name]
    objs["Arm"].scale = (1, 1, scale)
    objs["Palm"].location = (0, 0, ARM_TOP - ARM_LEN * scale)
    for i in range(4):
        for j in range(3):
            o = objs["F%d_%d" % (i, j)]
            o.rotation_mode = "XYZ"
            o.rotation_euler = (bends[j], 0, 0)
    for j in range(2):
        o = objs["T_%d" % j]
        o.rotation_mode = "XYZ"
        o.rotation_euler = (bends[j + 1] * 0.8, 0, 0)


def scene(shade_drop):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(GLB))
    objs = {o.name: o for o in bpy.context.scene.objects}
    ceiling = 3.2
    objs["Rose"].location = (0, 0, ceiling)
    cord_len = ceiling - 0.05 - shade_drop
    objs["Cord"].location = (0, 0, ceiling - 0.05)
    objs["Cord"].scale = (1, 1, cord_len)
    objs["Shade"].location = (0, 0, shade_drop)
    # A floor, a ceiling and a 1.8 m stand-in figure.
    bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, 0))
    floor = bpy.context.object
    m = bpy.data.materials.new("floor")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.35, 0.36, 0.33, 1)
    floor.data.materials.append(m)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.8, location=(0.9, 0.3, 0.9))
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.02, 0.02, 0.025, 1)
    bpy.context.scene.world = w
    bpy.ops.object.light_add(type="POINT", location=(0, 0, shade_drop - 0.24))
    bpy.context.object.data.energy = 60
    bpy.context.object.data.shadow_soft_size = 0.05
    bpy.context.object.data.color = (1.0, 0.82, 0.55)
    # A fill from the viewer's side, as a room's own ceiling lights would give.
    bpy.ops.object.light_add(type="POINT", location=(1.6, -1.6, 2.2))
    bpy.context.object.data.energy = 120
    bpy.ops.object.light_add(type="SUN", location=(3, -3, 5))
    bpy.context.object.data.energy = 2.5
    bpy.context.object.rotation_euler = (0.9, 0.2, 0.6)
    return objs


def shoot(name, at, look):
    bpy.ops.object.camera_add(location=at)
    cam = bpy.context.object
    d = Vector(look) - Vector(at)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 24
    s = bpy.context.scene
    s.camera = cam
    s.render.engine = "BLENDER_EEVEE"
    s.render.resolution_x = 640
    s.render.resolution_y = 360
    s.render.filepath = str(OUT / (name + ".png"))
    bpy.ops.render.render(write_still=True)


for p, drop, views in [
    ("rest", 2.80, [("side", (2.6, -2.6, 1.6), (0, 0, 2.5)), ("under", (0.5, -0.4, 1.5), (0, 0, 2.7))]),
    ("reach", 2.25, [("side", (2.6, -2.6, 1.6), (0, 0, 2.0)), ("close", (0.9, -0.9, 1.6), (0, 0, 1.55))]),
    ("hook", 2.95, [("side", (2.6, -2.6, 1.6), (0, 0, 2.3)), ("close", (0.9, -0.9, 2.2), (0, 0, 2.1))]),
]:
    objs = scene(drop)
    pose(objs, p)
    for v, at, look in views:
        shoot("grabber_%s_%s" % (p, v), at, look)
print("rendered into", OUT)
