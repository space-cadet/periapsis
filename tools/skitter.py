"""Blender -b --factory-startup -P tools/skitter.py. Dimensions below in cm, nose toward -Y."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from robot_parts import V, joint, oval, shell, rod, bearing, finish

body = joint('Thorax',(0,0,17))
rear = joint('Abdomen',(0,5,18),body)
for p,c,r in [(body,(0,-5,17),(9,14,8)),(rear,(0,15,18),(10,13,9))]:
    oval(p,c,tuple(.89*i for i in r),'Graphite',16)
    shell(p,c,r,-1.5708,-.09,nu=14,nv=10,lip=.95)
    shell(p,c,r,-.065,1.5708,nu=14,nv=10,lip=.95)
    oval(p,V(c)-V((0,0,2)),(.84*r[0],.88*r[1],.78*r[2]),'Porcelain',16)
neck = joint('Neck',(0,-14,19),body)
rod(neck,(0,-14,19),(0,-20,26),3.6,'Graphite',2.7,n=10,simple=True)
for j in range(3):
    a = V((0,-15-j*1.6,20+j*1.85))
    rod(neck,a,a+V((0,-.52,.61)),3.65-j*.19,'Titanium',n=10,simple=True)
head = joint('Head',(0,-20,26),neck)
oval(head,(0,-23,28),(8.1,7.5,7.1),'Porcelain',22)
oval(head,(0,-26,25),(5.6,4.8,4.1),'Porcelain',16)
for s,side in [(-1,'L'),(1,'R')]:
    bearing(head,(s*7,-22,28),s,2.8,simple=True)
    eye = V((s*3.85,-28.75,28.7))
    gaze = V((s*.31,-.95,.06))
    for t,h,r,mat in [(-1.6,.65,3.15,'Graphite'),(.58,.99,2.84,'Bronze'),(.94,1.2,2.62,'Rubber')]:
        rod(head,eye+gaze*t,eye+gaze*h,r,mat,n=16,simple=False)
    oval(head,eye+gaze*1.2,(2.4,1.55,2.44),'Optic',14)
    base = V((s*3.3,-23,34))
    tip = V((s*5.4,-21,40))
    antenna = joint('Feeler.'+side,base,head)
    distal = joint('FeelerTip.'+side,tip,antenna)
    oval(antenna,base,(1,1,1),'Graphite',8)
    rod(antenna,base,tip,.39,'Titanium',.26,n=8,simple=True)
    oval(distal,tip,(.42,)*3,'Graphite',8)
    rod(distal,tip,(s*7.5,-17,43),.29,'Porcelain',.14,n=8,simple=True)
    for y in [-12,-10]:
        oval(body,(s*8.94*(1-((y+5)/14)**2)**.5,y,18),(.32,)*3,'Amber',6)
    for label,coords in [
        ('Front',[(8,-13,17),(13,-17,13),(18,-25,18),(23,-31,2)]),
        ('Middle',[(9,0,16),(15,2,12),(23,-2,16),(29,-5,2)]),
        ('Hind',[(9,15,18),(15,12,11),(21,22,14),(25,28,2)])]:
        hip,elbow,knee,ankle = [V((s*x,y,z)) for x,y,z in coords]
        parent = rear if label=='Hind' else body
        for name,a,b,r in [('Hip',hip,elbow,4 if label=='Hind' else 3.1),
                           ('Femur',elbow,knee,2.1),('Shin',knee,ankle,1.65)]:
            parent = joint(label+'.'+name+'.'+side,a,parent)
            bearing(parent,a,s,r,simple=True)
            rod(parent,a,b,r*.68,'Graphite',r*.47,n=8,simple=True)
            if name!='Shin':
                rod(parent,a.lerp(b,.12),a.lerp(b,.86),r*.96,'Porcelain',r*.65,n=10,flat=.76,simple=False)
            else:
                offset = V((s*.78,0,0))
                rod(parent,a+offset,b+offset,.68,'Titanium',.5,n=8,flat=.55,simple=True)
                offset = V((0,1.35,0))
                rod(parent,a,a+offset,.45,'Graphite',n=8,simple=True)
                rod(parent,a+offset,a.lerp(b,.55)+offset,.61,'Graphite',n=8,simple=True)
                rod(parent,a.lerp(b,.5)+offset,b,.31,'Titanium',n=8,simple=True)
        foot = joint(label+'.Pad.'+side,ankle,parent)
        bearing(foot,ankle,s,1.23,simple=True)
        oval(foot,(ankle.x,ankle.y-.7,.78),(1.95,3,.78),'Rubber',10)
        oval(foot,(ankle.x,ankle.y-.5,1.24),(1.56,2.32,.62),'Graphite',10)

finish('skitter')
import blender_audit
blender_audit.render_orbit_views(
    Path(__file__).resolve().parents[1] / 'art' / 'skitter' / 'renders',
    target=V((0.0, 0.0, 0.22)),
    radius=0.38,
    views=[
        ('front', 0, 14, 2.8),
        ('three_quarter', 36, 18, 2.8),
        ('side', 90, 12, 2.8),
        ('back', 180, 16, 2.8),
    ],
    res_x=560,
    res_y=480,
    add_floor=True,
)
