"""Build a freestanding Asterion window bay in metres. Run with Blender -b -P."""
import bpy as b, random, math
from math import sin,cos,pi
from mathutils import Vector as V
from pathlib import Path
b.ops.wm.read_factory_settings(use_empty=True)
b.context.preferences.filepaths.save_version=0
root=Path(__file__).resolve().parents[1]/'art'
out=root/'window_garden'
out.mkdir(exist_ok=True)
scene=b.context.scene
random.seed(42)
rand=random.uniform
mats={}
def material(name,hexcode,metal=0,rough=.43,power=0):
    m=b.data.materials.new(name)
    m.use_nodes=True
    color=[(i/255)**2.2 for i in bytes.fromhex(hexcode)]+[1]
    sh=m.node_tree.nodes.get('Principled BSDF')
    for key,value in [('Base Color',color),('Metallic',metal),('Roughness',rough),('Emission Color',color),('Emission Strength',power)]:
        sh.inputs[key].default_value=value
    mats[name]=m
    return m
for row in [('shell','e0dcd0',.22),('tile','aaaead',.16,.31),('iron','273548',.65),('seal','111928'),('edge','748895',.75),('stripe','da652a'),('oak','ab6039'),('honey','c88450'),('light','ffdd98',0,.3,5),('ice','8dedff',0,.3,4),('soil','221f1d'),('pine','13604a'),('jade','258960'),('lime','84b549'),('vein','b1ce64'),('flower','ff702b')]:
    material(*row)
def group(name):
    global parent
    parent=b.data.objects.new(name,None)
    scene.collection.objects.link(parent)
def add(o,mat):
    o.parent=parent
    o.data.materials.append(mats[mat])
    return o
def mesh(verts,faces,mat):
    data=b.data.meshes.new(mat)
    data.from_pydata(verts,[],faces)
    o=b.data.objects.new(mat,data)
    scene.collection.objects.link(o)
    return add(o,mat)
def box(c,d,m,r=.015):
    x,y,z=[i/2 for i in d]
    o=mesh([(a*x,h*y,k*z) for k in (-1,1) for a,h in [(-1,-1),(1,-1),(1,1),(-1,1)]],
           [(3,2,1,0),(4,5,6,7)]+[(i,(i+1)%4,(i+1)%4+4,i+4) for i in range(4)],m)
    o.location=c
    if r:
        mod=o.modifiers.new('Edge','BEVEL')
        mod.width=min(r,min(d)*.45)
        mod.segments=3
        mod.harden_normals=True
    return o
def beam(a,c,w,d,m):
    delta=V(c)-V(a)
    o=box((V(c)+V(a))/2,(w,d,delta.length),m)
    o.rotation_euler=delta.to_track_quat('Z','Y').to_euler()
def label(text,c,size,m):
    font=b.data.curves.new(text,'FONT')
    font.body=text
    font.size=size
    font.align_x='CENTER'
    font.align_y='CENTER'
    font.extrude=.001
    o=b.data.objects.new(text,font)
    scene.collection.objects.link(o)
    o.location=c
    o.rotation_euler.x=pi/2
    add(o,m)
group('Deck')
box((0,-2,-.12),(24,12,.16),'iron')
for i in range(-7,7):
    for j in range(-5,2):
        box((i*1.6+.8,j*1.6+.8,-.023),(1.594,1.594,.046),'tile',.005)
for y,m,w in [(-3.24,'iron',.07),(-3.32,'stripe',.025),(1.53,'edge',.12)]:
    box((0,y,.001),(21,w,.003),m,0)
group('Panorama')
for z,d,h,m in [(.24,.46,.48,'shell'),(.51,.55,.09,'iron'),(.58,.44,.05,'edge'),(.43,.51,.025,'light'),(5.5,.8,.64,'shell')]:
    box((0,2.6,z),(23,d,h),m)
for x in [-10,-6,-2,2,6,10]:
    for y,w,d,m in [(2.65,.43,.45,'iron'),(2.36,.27,.32,'edge'),(2.22,.18,.22,'shell')]:
        box((x,y,2.8),(w,d,5.6),m,.045)
    for z in [.65,4.85]:
        box((x,2.36,z),(.52,.73,.36),'iron',.045)
        box((x,1.986,z),(.34,.035,.14),'stripe')
    beam((x,2.28,3.8),(x,.95,5.32),.36,.36,'shell')
    beam((x,2.08,3.85),(x,.78,5.38),.09,.09,'light')
    box((x,-2,5.35),(.45,6.4,.35),'shell')
    box((x,-2,5.16),(.09,6,.04),'light')
    box((x,2.07,1.65),(.21,.09,.54),'iron')
    label('%02d'%(x//4+4),(x,2.018,1.71),.124,'shell')
    box((x,2.014,1.54),(.105,.012,.018),'ice')
box((0,-1,5.65),(22,9,.28),'iron')
group('Seat')
for x in [.22,2.3]:
    box((x,.82,.2),(.16,.65,.4),'iron',.045)
    beam((x,1,.22),(x,1.29,.91),.1,.09,'edge')
for i in range(6):
    box((1.26,.53+i*.115,.45),(2.58,.106,.09),['oak','honey'][i%2])
for i in range(3):
    box((1.26,1.115+i*.043,.61+i*.125),(2.58,.08,.116),'oak' if i!=1 else 'honey').rotation_euler.x=-.31
box((1.26,.57,.38),(2.45,.06,.025),'light')
group('Water recovery')
for z,w,d,h,m in [(.12,3.6,1.37,.24,'iron'),(.21,3.68,1.44,.055,'light'),(.5,3.84,1.61,.54,'shell'),(.77,3.9,1.65,.1,'edge'),(.825,3.72,1.47,.035,'soil')]:
    box((-2,.53,z),(w,d,h),m,.09)
box((-2,-.286,.55),(3.54,.028,.31),'iron')
label('ASTERION     /     BOTANY     03',(-2.47,-.304,.611),.075,'shell')
for i in range(15):
    box((-.54-i*.047,-.307,.51),(.027,.02,.11),'ice' if i<4 else 'edge',.004)
# Recessed shelter, open along the front and right ends
for x in [-3.6,-1.75]:
    box((x,-.49,.24),(.12,.52,.48),'iron')
for i in range(5):
    box((-2.6,-.36-i*.112,.51),(2.48,.104,.078),'honey')
group('Canopy')
def leaf(base,a,h,reach,width,drop,m):
    along=V((cos(a),sin(a),0))
    side=V((-sin(a),cos(a),0))
    verts=[]
    faces=[]
    for i in range(10):
        t=i/9
        center=base+along*reach*t+V((0,0,h*t-drop*t*t))
        w=width*(.01+sin(pi*t)**.8)
        for k in (-1,0,1):
            verts.append(center+side*k*w+V((0,0,w*(abs(k)*.31+k*.18*sin(5*t+a)))))
        if i:
            for j in (0,1):
                n=3*i+j
                faces.append((n-3,n,n+1,n-2))
    o=mesh(verts,faces,m)
    for f in o.data.polygons:f.use_smooth=True
    o.modifiers.new('Leaf skin','SOLIDIFY').thickness=.001
for i in range(32):
    pos=V((rand(-3.62,-.38),rand(-.06,1.1),.845))
    scale=rand(.45,1.1) if i>7 else rand(1.3,1.9)
    if i<8:pos.y=.87
    for j in range(9):
        a=j*2.4+i
        leaf(pos,a,scale*rand(1,1.75),scale*rand(.21,.74),scale*rand(.046,.118),scale*rand(.28,1.12),random.choice(['jade','lime','pine','jade']))
    if i%3==0:
        top=pos+V((.08,-.18,.6*scale))
        beam(pos,top,.011,.011,'pine')
        for j in range(5):leaf(top,j*1.25,.19,.09,.026,.09,'flower')
# Export scenery alone, joining fixed pieces by module to limit draw calls.
for obj in [o for o in scene.objects if o.type=='EMPTY']:
    b.ops.object.select_all(action='DESELECT')
    for child in obj.children:child.select_set(True)
    b.context.view_layer.objects.active=obj.children[0]
    b.ops.object.convert(target='MESH')
    b.ops.object.join()
    b.context.object.name=obj.name+' geometry'
b.ops.export_scene.gltf(filepath=str(out/'window_garden.glb'),export_format='GLB')
for name,base,loc,yaw in [('pip','Chassis',(2.94,-.59,0),-.48),('skitter','Thorax',(-.71,-1.08,0),.87)]:
    with b.data.libraries.load(str(root/name/(name+'.blend'))) as (src,dst):
        dst.objects=src.objects
    for obj in dst.objects:
        scene.collection.objects.link(obj)
    bot=b.data.objects[base]
    bot.location+=V(loc)
    bot.rotation_euler.z=yaw
b.data.objects['Binoculars'].rotation_euler.y=.14
b.data.objects['Head'].rotation_euler.y=-.13
# Render-only orbital backdrop
group('Orbit preview')
b.ops.mesh.primitive_uv_sphere_add(segments=128,ring_count=96,radius=30,location=(-7,35,-24))
globe=b.context.object
ocean=material('Ocean','2266ad')
globe.data.materials.append(ocean)
nodes=ocean.node_tree.nodes
link=ocean.node_tree.links.new
noise=nodes.new('ShaderNodeTexNoise')
noise.inputs['Scale'].default_value=14
noise.inputs['Detail'].default_value=9
ramp=nodes.new('ShaderNodeValToRGB')
ramp.color_ramp.elements.remove(ramp.color_ramp.elements[1])
for i,(v,c) in enumerate([(.26,(.003,.04,.17,1)),(.48,(.02,.18,.46,1)),(.56,(.21,.47,.74,1)),(.62,(.85,.91,1,1))]):
    e=ramp.color_ramp.elements.new(v) if i else ramp.color_ramp.elements[0]
    e.position=v
    e.color=c
link(noise.outputs[0],ramp.inputs[0])
mix=nodes.new('ShaderNodeMixRGB')
mix.inputs[2].default_value=(.35,.82,1.6,1)
link(nodes.new('ShaderNodeFresnel').outputs[0],mix.inputs[0])
link(ramp.outputs[0],mix.inputs[1])
emit=nodes.new('ShaderNodeEmission')
link(mix.outputs[0],emit.inputs[0])
link(emit.outputs[0],nodes.get('Material Output').inputs[0])
globe.visible_shadow=False
scene.world=b.data.worlds.new('Space')
scene.world.color=(.004,.009,.028)
def aim(o,at):
    o.rotation_euler=(V(at)-o.location).to_track_quat('-Z','Y').to_euler()
for loc,target,watts,size,color in [((-3,3.6,4),(0,-1,0),1150,3,(1,.81,.59)),((1,-3,4),(0,0,.7),420,5,(.79,.91,1)),((4,2,3),(2,0,1),400,3,(.54,.79,1))]:
    b.ops.object.light_add(type='AREA',location=loc)
    lamp=b.context.object
    lamp.data.energy=watts
    lamp.data.size=size
    lamp.data.color=color
    aim(lamp,target)
b.ops.object.camera_add(location=(3.85,-6.6,1.62))
scene.camera=b.context.object
scene.camera.data.lens=31
aim(scene.camera,(.2,.2,1.4))
scene.render.engine='CYCLES'
scene.cycles.samples=6
scene.cycles.use_denoising=True
scene.render.resolution_x=1280
scene.render.resolution_y=800
scene.render.resolution_percentage=100
scene.render.filepath='//window_garden.png'
b.ops.wm.save_as_mainfile(filepath=str(out/'window_garden.blend'),relative_remap=False)
b.ops.render.render(write_still=True)
