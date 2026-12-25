"""The picture that hangs in the middle of every long bare hall of the Annex, 1 of 2: the scene it is painted from.

The hall one is standing in, with nobody in it, one lamp out and a door on the right that the real hall has not got,
standing open on black. Two of the same picture hang in it. No word on it. From nothing (Blender 5.3), then paint.py:

  blender --background --factory-startup --python-exit-code 1 --python scene.py -- <render.png>
"""
import bpy, math, sys
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def mat(n,c,e=0.0,r=.9):
    m=bpy.data.materials.new(n); m.use_nodes=True; b=m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value=(*c,1); b.inputs["Roughness"].default_value=r
    if e: b.inputs["Emission Color"].default_value=(*c,1); b.inputs["Emission Strength"].default_value=e
    return m
W=mat("wall",(.55,.43,.16)); D=mat("dado",(.33,.30,.20)); R=mat("rail",(.16,.11,.06)); F=mat("carpet",(.26,.13,.05)); C=mat("ceil",(.62,.60,.52)); L=mat("lamp",(1,.95,.78),7); K=mat("dark",(.004,.004,.005)); G=mat("grid",(.35,.34,.29)); P=mat("pic",(.42,.33,.13)); T=mat("trim",(.20,.14,.08)); O=mat("door",(.30,.20,.10))
def box(a,b,m):
    bpy.ops.mesh.primitive_cube_add(size=1,location=[(a[i]+b[i])/2 for i in range(3)]); o=bpy.context.object; o.scale=[abs(b[i]-a[i]) for i in range(3)]; o.data.materials.append(m); return o
N=30.0; H=2.8; X=.95
box((-X,0,-.05),(X,N,0),F); box((-X,0,H),(X,N,H+.05),C)
DOOR=(6.6,7.7)   # the open one, on the right, far down
for s in (-1,1):
    segs=[(0,N)] if s<0 else [(0,DOOR[0]),(DOOR[1],N)]
    for a,b in segs:
        box((s*X,a,0),(s*(X+.05),b,H),W); box((s*(X-.012),a,.0),(s*X,b,.95),D); box((s*(X-.03),a,.95),(s*X,b,1.02),R); box((s*(X-.02),a,0),(s*X,b,.13),R)
    if s>0: box((X,DOOR[0],2.1),(X+.05,DOOR[1],H),W)
box((X+.05,DOOR[0]-.5,0),(X+1.5,DOOR[1]+.5,H),K)
box((X-.05,DOOR[0]-.09,0),(X,DOOR[0],2.18),T); box((X-.05,DOOR[1],0),(X,DOOR[1]+.09,2.18),T); box((X-.05,DOOR[0],2.1),(X,DOOR[1],2.18),T)
o=box((X+.05,DOOR[1]-.03,0.01),(X+.7,DOOR[1]+.02,2.08),O)
box((-X,N,0),(X,N+.05,H),W); box((-X,N-.012,0),(X,N,.95),D); box((-X,N-.03,.95),(X,N,1.02),R)
y=1.0; i=0
while y<N:
    if i!=5: box((-.30,y,H-.012),(.30,y+1.15,H-.002),L)
    else: box((-.30,y,H-.012),(.30,y+1.15,H-.002),G)
    y+=2.4; i+=1
for k in range(int(N/.6)): box((-X,k*.6,H-.006),(X,k*.6+.022,H),G)
for x in (-.32,.32): box((x-.01,0,H-.006),(x+.01,N,H),G)
# the two pictures that face each other half-way
for s in (-1,1):
    box((s*(X-.03),12.2,1.28),(s*X,13.1,1.88),T); box((s*(X-.036),12.26,1.34),(s*(X-.03),13.04,1.82),P)
for yy in (3.2,8,14,20,26):
    bpy.ops.object.light_add(type="AREA",location=(0,yy,H-.05)); l=bpy.context.object.data; l.energy=16; l.size=.6; l.color=(1,.90,.66)
w=bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True; w.node_tree.nodes["Background"].inputs[0].default_value=(.5,.42,.25,1); w.node_tree.nodes["Background"].inputs[1].default_value=.12
c=bpy.data.cameras.new("c"); co=bpy.data.objects.new("c",c); sc.collection.objects.link(co); sc.camera=co; c.angle=math.radians(74); co.location=(-.12,.35,1.5); co.rotation_euler=(Vector((.05,N,1.25))-Vector(co.location)).to_track_quat("-Z","Y").to_euler()
sc.render.engine="CYCLES"; sc.cycles.samples=48; sc.cycles.use_denoising=True; sc.render.resolution_x=1200; sc.render.resolution_y=800; sc.view_settings.view_transform="Standard"
sc.render.filepath=sys.argv[-1]; bpy.ops.render.render(write_still=True)
