"""Rebuild Asterion's static hold and loose cargo with Blender in background mode."""
import bpy
from math import pi
from pathlib import Path
from mathutils import Vector

out = Path(__file__).resolve().parents[1] / 'game'
bpy.ops.wm.read_factory_settings(use_empty=True)
materials = {}
for key, rgb, metal, rough, glow in [
    ('iron','263441',.65,.43,0), ('alloy','637584',.56,.36,0),
    ('paint','b9c6c6',.22,.47,0), ('seal','111c26',.15,.74,0),
    ('rescue','e76a21',.24,.39,0), ('brass','eaae51',.44,.36,0),
    ('ice','9eeaff',0,.3,4), ('lamp','fff1ce',0,.3,5),
    ('live','5affe0',0,.3,3), ('red','ff4823',0,.3,3)]:
    mat = bpy.data.materials.new(key)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    color = [pow(c / 255, 2.2) for c in bytes.fromhex(rgb)] + [1]
    for name,value in [('Base Color',color),('Metallic',metal),('Roughness',rough),
                       ('Emission Color',color),('Emission Strength',glow)]:
        shader.inputs[name].default_value = value
    materials[key] = mat

# Author in Godot coordinates. Bake bevels and combine by material at export.
def point(p):
    x,y,z = p
    return Vector((x,-z,y))

def finish(m,b):
    obj = bpy.context.object
    obj.data.materials.append(materials[m])
    if b:
        mod = obj.modifiers.new('Edge highlights','BEVEL')
        mod.width = b
        mod.segments = 2
        mod.harden_normals = True
    return obj

def box(p,d,m,b=.025,tilt=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=point(p))
    obj = bpy.context.object
    obj.data.transform(__import__('mathutils').Matrix.Diagonal(Vector((d[0],d[2],d[1],1))))
    obj.rotation_euler.y = -tilt
    return finish(m,min(b,min(d)*.25))

def tube(a,b,r,m,n=16):
    a,b = point(a),point(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=r,depth=(b-a).length,location=(a+b)/2)
    obj = finish(m,min(.012,r*.15))
    obj.rotation_euler = (b-a).to_track_quat('Z','Y').to_euler()

def export(name):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.convert(target='MESH')
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    obj.name = name
    bpy.ops.export_scene.gltf(filepath=str(out/(name+'.glb')),export_format='GLB',use_selection=True)
    bpy.ops.object.delete()

for y,r,h,m in [(0,.305,1.14,'paint'),(0,.31,.25,'rescue'),(.62,.19,.16,'alloy'),
                (.71,.09,.08,'brass'),(-.67,.31,.16,'seal')]:
    tube((0,y-h/2,0),(0,y+h/2,0),r,m,32)
for y in [-.54,-.22,.22,.54]:
    tube((0,y-.035,0),(0,y+.035,0),.33,'iron',32)
for x in [-.24,.24]:
    box((x,.63,0),(.055,.24,.1),'rescue')
box((0,.725,0),(.53,.05,.1),'rescue')
export('oxygen')

for y in [-.125,.125]:
    box((0,y,0),(2.6,.05,.28),'brass')
box((0,0,0),(2.6,.25,.055),'iron')
for x in [-1.21,1.21]:
    box((x,0,0),(.18,.31,.3),'rescue')
export('spar')

for x in [-.45,.45]:
    for z in [-.45,.45]:
        box((x,0,z),(.1,1,.1),'alloy')
box((0,0,0),(.94,.94,.94),'iron',.08)
for y in [-.38,.38]:
    box((0,y,0),(1,.11,1),'rescue')
for side in [-1,1]:
    box((0,0,side*.475),(.68,.46,.04),'seal')
    for x in [-.24,-.12,0,.12,.24]:
        box((x,0,side*.49),(.06,.38,.02),'alloy')
    box((side*.477,0,0),(.045,.31,.55),'paint')
    box((side*.48,0,0),(.05,.12,.34),'seal')
export('locker')

box((0,-.17,0),(18,.3,28),'seal')
box((0,7,0),(18,.4,28),'iron')
for z in range(-13,14,2):
    for x in range(-8,9,2):
        box((x,-.04,z),(1.98,.08,1.98),'iron' if abs(x)!=2 else 'alloy',.018)
    for s in [-1,1]:
        box((s*2.7,.003,z),(.07,.006,1.86),'brass',0)
        box((s*2,.004,z),(.34,.008,1.95),'seal',0)
        for i in range(6):
            box((s*2,.011,z-.8+i*.32),(.3,.014,.06),'iron',0)
for s in [-1,1]:
    box((9*s,3.4,0),(.35,6.8,28),'seal')
    if s == -1:
        box((0,3.4,-14),(18,6.8,.35),'iron')
        box((0,5.3,14),(6,3,.35),'iron')
    box((6*s,3.4,14),(6,6.8,.35),'iron')
    box((3.06*s,1.9,13.79),(.12,3.8,.1),'ice')
    for z in range(-12,13,4):
        box((8.52*s,3.4,z),(.55,6.8,.48),'alloy',.08)
        box((8.19*s,3.4,z),(.12,2.1,.55),'rescue')
        box((8.11*s,3.4,z),(.05,1.46,.11),'ice')
        box((7.36*s,5.85,z),(2.8,.56,.52),'paint',.06,-s*pi/4)
        box((s*3.25,6.51,z),(6.6,.52,.52),'alloy')
        box((s*3.25,6.22,z),(.68,.14,3.52),'seal')
        box((s*3.25,6.14,z),(.42,.035,3.19),'lamp')
    for z in range(-10,11,4):
        box((8.67*s,2.8,z),(.28,5.4,3.76),'alloy',.1)
        box((8.49*s,2.4,z),(.14,3.8,3.2),'iron',.05)
        for i in range(7):
            box((8.38*s,1.18+i*.18,z),(.12,.08,2.6),'seal')
    for y,m in [(4.6,'rescue'),(5,'alloy')]:
        tube((8.17*s,y,-13.7),(8.17*s,y,13.7),.16,m)
    tube((s*.7,6,-13.7),(s*.7,6,13.7),.21,'brass')
    for x in [3.4,6.6]:
        box((x*s,3.4,-13.6),(2.9,6.3,.34),'alloy',.09)
        box((x*s,3.6,-13.36),(2.52,4.7,.2),'iron',.05)
    box((s*1.04,2.36,-13.55),(2.03,4.72,.38),'paint',.08)
    box((s*.1,2.38,-13.33),(.12,4.7,.12),'seal')
    box((s*1.04,2.44,-13.33),(1.68,.37,.09),'rescue')
for r,w,m,z in [(2.68,.47,'seal',-13.19),(2.57,.23,'rescue',-12.93),(2.39,.06,'live',-12.92)]:
    from math import sin,cos
    for i in range(8):
        a = i*pi/4
        box((-sin(a)*r,2.48+cos(a)*r,z),(r*.82,w,w),m,.015,a)

# Crosswalk above the freight lane, with one open berth for transfers.
box((-5,1,-9),(6,2,7),'iron')
box((2.8,1.86,-8),(9.6,.28,2.4),'alloy')
for x in [2,6.8]:
    box((x,.87,-8),(.42,1.74,2.24),'iron')
for z in [-9.14,-6.86]:
    for x in [-1.9,0,1.9,3.8,5.7,7.5]:
        box((x,2.5,z),(.075,1,.075),'rescue')
    for y in [2.45,3]:
        tube((-1.95,y,z),(7.55,y,z),.045,'brass')
    box((2.8,1.83,z), (9.6,.12,.18),'rescue')
for i in range(10):
    h = (i+1)*.2
    box((-5,h/2,-.75-i*.5),(3,h,.5),'alloy')
    box((-5,h+.002,-.56-i*.5),(2.96,.008,.1),'brass',0)
for x in [-6.48,-3.52]:
    tube((x,1.15,-.5),(x,3.05,-5.5),.05,'brass')
    for i in range(6):
        box((x,.6+i*.39,-.5-i),(.07,1.1,.07),'rescue')
for z in [-11,-7]:
    box((-7,2.58,z),(1.4,1.16,1.2),'alloy',.1)
    box((-7,3.18,z),(1.22,.06,.93),'seal')
    box((-7,3.22,z),(1.05,.03,.69),'live')
# Overhead crane and suspended hoist.
box((0,5.5,2),(16,.55,.72),'rescue',.08)
box((0,5.48,2.35),(15.8,.27,.05),'seal')
box((4,5.16,2),(2,.72,1.25),'brass',.09)
for x in [3.47,4.53]:
    tube((x,4.91,2),(x,3.16,2),.034,'seal')
box((4,3,2),(1.65,.34,.54),'rescue')
for i in range(8):
    box((3.3+i*.2,3,2.275),(.09,.32,.022),'seal',0,-.38)
export('hold')
