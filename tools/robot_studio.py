"""Render the current Blender robot in a temporary studio, without saving pose changes."""
import bpy
from pathlib import Path
from mathutils import Vector
from math import radians
scene=bpy.context.scene
asset=Path(bpy.data.filepath)
pip=asset.stem=='pip'
if pip:
    bpy.data.objects['Binoculars'].rotation_euler=(0,radians(-6),radians(12))
else:
    bpy.data.objects['Head'].rotation_euler=(0,radians(5),radians(13))
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=900 if pip else 1100
scene.render.resolution_y=1050 if pip else 800
scene.render.resolution_percentage=100
scene.world=bpy.data.worlds.new('Studio')
scene.world.color=(.34,.38,.46)
bpy.ops.mesh.primitive_plane_add(size=200)
floor=bpy.context.object
mat=bpy.data.materials.new('Slate')
mat.diffuse_color=(.32,.36,.42,1)
floor.data.materials.append(mat)
target=Vector((0,0,.74 if pip else .19))
scale=1 if pip else .48
def aim(obj):
    obj.rotation_euler=(target-obj.location).to_track_quat('-Z','Y').to_euler()
for loc,power,size,color in [((-2,-3,4),440,3,(1,.89,.75)),((3,-1,2),240,2,(.76,.86,1)),((0,2,3),620,2,(1,.95,.84))]:
    bpy.ops.object.light_add(type='AREA',location=Vector(loc)*scale)
    lamp=bpy.context.object
    lamp.data.energy=power*scale**2
    lamp.data.size=size*scale
    lamp.data.color=color
    aim(lamp)
bpy.ops.object.camera_add(location=(1.55,-3.6,1.94) if pip else (1.12,-1.42,.81))
scene.camera=bpy.context.object
scene.camera.data.lens=65 if pip else 69
aim(scene.camera)
scene.render.filepath=str(asset.with_suffix('.png'))
bpy.ops.render.render(write_still=True)
