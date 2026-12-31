from pathlib import Path
from math import pi, sin, cos
import bpy
from mathutils import Vector as V

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
palette = {}
for name, rgb, metal, rough in [
    ('Porcelain','efeadb',.09,.29), ('Graphite','343639',.55,.37),
    ('Titanium','aca69c',.83,.31), ('Bronze','aa6846',.78,.26),
    ('Rubber','191b20',0,.63), ('Optic','101629',.34,.12),
    ('Amber','ffaf45',.12,.22)]:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes['Principled BSDF']
    color = [pow(c/255,2.2) for c in bytes.fromhex(rgb)] + [1]
    mat.diffuse_color = color
    for key, val in [('Base Color',color),('Metallic',metal),('Roughness',rough)]:
        shader.inputs[key].default_value = val
    if name == 'Amber':
        shader.inputs['Emission Color'].default_value = color
        shader.inputs['Emission Strength'].default_value = 2
    palette[name] = mat

# Each moving part owns one mesh. Vertices are authored in the rest pose.
parts = {}
def joint(name, origin, parent=None):
    parts[name] = (V(origin), parent, [], [], [])
    return name

def grid(part, material, n, m, point, closed=True):
    origin, _, verts, faces, colors = parts[part]
    start = len(verts)
    width = n if closed else n+1
    for row in range(m+1):
        for col in range(width):
            verts.append((V(point(col/n,row/m))-origin)*.01)
    for row in range(m):
        for col in range(n):
            a = start + row*width + col
            b = start + row*width + (col+1)%width
            faces.append((a,b,b+width,a+width))
            colors.append(material)

def oval(p,c,r,mat,n=16):
    def point(u,v):
        a,b = 2*pi*u, pi*(v-.5)
        return V(c)+V((r[0]*cos(a)*cos(b),r[1]*sin(a)*cos(b),r[2]*sin(b)))
    grid(p,mat,n,n//2,point)

def rod(p,a,b,r,mat,end=None,n=10,flat=1,simple=False):
    a,b = V(a),V(b)
    axis = (b-a).normalized()
    x = V((1,0,0)) if abs(axis.x)<.95 else V((0,1,0))
    y = axis.cross(x).normalized()
    x = y.cross(axis)
    end = r if end is None else end
    if simple:
        rings = [(0,0),(0,1),(1,1),(1,0)]
    else:
        # Rounded rim, with caps sharing the same axis.
        rings = [(0,0),(0,.86),(.065,1),(.935,1),(1,.86),(1,0)]
    n_seg = len(rings) - 1
    def point(u,v):
        t,k = rings[round(v*n_seg)]
        return a.lerp(b,t)+(flat*x*cos(2*pi*u)+y*sin(2*pi*u))*k*(r+(end-r)*t)
    grid(p,mat,n,n_seg,point)

def bearing(p,c,s,r,simple=False):
    c = V(c)
    d = V((s*r,0,0))
    if simple:
        for lo,hi,scale,mat in [(-.69,.64,1,'Graphite'),(.62,.90,.68,'Bronze')]:
            rod(p,c+d*lo,c+d*hi,r*scale,mat,n=10,simple=True)
        return
    for lo,hi,scale,mat in [(-.69,.64,1,'Graphite'),(.62,.81,.88,'Titanium'),
                             (.8,.87,.63,'Bronze'),(.86,.94,.5,'Titanium'),
                             (.93,.98,.19,'Graphite')]:
        rod(p,c+d*lo,c+d*hi,r*scale,mat,n=12 if scale>.3 else 6)

def shell(p,c,r,lo,hi,nu=16,nv=12,lip=.92):
    # Two ceramic half shells with a fine dorsal seam and rolled edges.
    for s in (-1,1):
        def point(u,v):
            a = .014+1.92*(u if s==1 else 1-u)
            b = lo+(hi-lo)*v
            k = lip if (u in (0,1) or (v in (0,1) and abs(b) < 1.56)) else 1
            return V(c)+V((s*r[0]*sin(a)*cos(b),r[1]*sin(b),r[2]*cos(a)*cos(b)))*k
        grid(p,'Porcelain',nu,nv,point,False)


def finish(asset):
    out = Path(__file__).resolve().parents[1] / "art" / asset
    out.mkdir(parents=True, exist_ok=True)
    for name,(origin,parent,verts,faces,colors) in parts.items():
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts,[],faces)
        mats = list(dict.fromkeys(colors))
        for key in mats:
            mesh.materials.append(palette[key])
        for poly,key in zip(mesh.polygons,colors):
            poly.material_index = mats.index(key)
            poly.use_smooth = True
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000001)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(name,mesh)
        bpy.context.collection.objects.link(obj)
        if parent:
            obj.parent = bpy.data.objects[parent]
            origin = origin-parts[parent][0]
        obj.location = origin*.01
        obj.rotation_mode = 'XYZ'

    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(out/(asset+'.blend')))
    bpy.ops.export_scene.gltf(filepath=str(out/(asset+'.glb')),export_format='GLB',export_animations=False)
