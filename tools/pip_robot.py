"""Run in Blender background mode. Pip faces -Y. Measurements in centimetres."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from robot_parts import V, joint, grid, oval, rod, bearing, finish, pi, sin, cos

def box(p,c,size,mat,r=.65,angle=0):
    half=V(size)*.5
    r=min(r,min(half)*.9)
    inner=half-V((r,)*3)
    for axis in range(3):
        for sign in (-1,1):
            def surface(u,v):
                q=V()
                q[axis]=sign*half[axis]
                for i,w in [((axis+1)%3,u),((axis+2)%3,v)]:
                    q[i]=(-half[i],-inner[i],inner[i],half[i])[round(w*3)]
                q[(axis+1)%3]*=sign
                t=V(max(-h,min(h,x)) for x,h in zip(q,inner))
                q=t+(q-t).normalized()*r
                q.y,q.z=q.y*cos(angle)-q.z*sin(angle),q.z*cos(angle)+q.y*sin(angle)
                return V(c)+q
            grid(p,mat,3,3,surface,False)

dark='Graphite'
metal='Titanium'
white='Porcelain'
base=joint('Chassis',(0,0,14))
box(base,(0,0,17),(45,44,14),dark,2)
box(base,(0,0,24),(39,39,8),metal,2)
mast=joint('Lift',(0,0,25),base)
rod(mast,(0,0,24),(0,6,65),14,dark,9,8)
rod(mast,(0,1,28),(0,5,55),14.6,metal,11,8)
rod(mast,(0,5,52),(0,7,74),8,metal)
for z in range(55,67,3):
    rod(mast,(0,5,z),(0,5,z+2),10,'Rubber')
torso=joint('Waist',(0,6,70),mast)
box(torso,(0,5,83),(32,23,33),dark,3)
box(torso,(0,6,100),(51,16,9),metal,2)
box(torso,(0,-7,84),(23,3,23),metal)
box(torso,(0,-9,84),(20,2,20),'Rubber')
box(torso,(0,19,94),(25,10,36),white,2)
for i in range(6):
    box(torso,(3,-10,78+i*1.45),(10,1,.72),metal)
    box(torso,(-6,-10,78+i*2.4),(3,1,1.4),'Amber' if i in (1,4) else 'Bronze')
box(torso,(3,-10,89),(10,1,4),'Optic')
neck=joint('Neck',(0,5,103),torso)
rod(neck,(0,6,102),(0,-5,131),3.5,dark)
head=joint('Binoculars',(0,-5,130),neck)
box(head,(0,-5,138),(36,17,16),dark,2.5)
box(head,(0,-4,146),(31,14,2),metal)
box(head,(0,-14,135),(6,3,2),metal)
for s,side in [(-1,'L'),(1,'R')]:
    track=joint('Crawler.'+side,(s*29,0,12),base)
    x=s*29
    box(track,(x,0,12),(17,53,21),'Rubber',3)
    for y in (-25,-8,8,25):
        rod(track,(x-8.6,y,12),(x+8.6,y,12),11,'Rubber',n=20)
        bearing(track,(x+s*4,y,12),s,7.6)
    for i in range(10):
        for z in (1,23):
            box(track,(x,-22.5+i*5,z),(19,4.6,2),dark,.36)
    for d in (-1,1):
        for i in range(7):
            a=(i+.5)*pi/7
            box(track,(x,d*(25+11*sin(a)),12+11*cos(a)),(19,4.55,2),dark,.36,-d*a)
    rod(mast,(s*10,-9,29),(s*7,-4,63),1.5,'Bronze')
    box(torso,(s*15,4,84),(7,23,25),white,2)
    rod(neck,(s*6,4,102),(s*4,-4,129),1.3,metal)
    rod(neck,(s*4,-3,118),(s*10,-6,132),2.4,'Bronze')
    eye=joint('Lens.'+side,(s*9,-10,139),head)
    for y,l,r,m in [(-10,6,8.6,dark),(-15,3,7.9,metal),(-17,2,6.5,'Bronze'),(-18,2,5.7,metal),(-19,1.3,4.3,'Optic')]:
        rod(eye,(s*9,y,139),(s*9,y-l,139),r,m,n=24)
    oval(eye,(s*9,-20,139),(4.05,1.8,4.05),"Optic",24)
    brow=joint('Brow.'+side,(s*9,-12,146),head)
    box(brow,(s*9,-16,147),(16,11,1.5),metal,.6)
    arm=joint('Shoulder.'+side,(s*26,5,100),torso)
    a,b,c=V((s*26,5,100)),V((s*33,1,78)),V((s*25,-22,74))
    bearing(arm,a,s,6)
    rod(arm,a,b,3,dark)
    fore=joint('Elbow.'+side,b,arm)
    bearing(fore,b,s,4.7)
    rod(fore,b,c,3.6,metal,2.6)
    for p,start,end in [(arm,a,b),(fore,b,c)]:
        off=V((s*3,0,0))
        rod(p,start+off,end+off,1,metal)
        rod(p,start+off,start.lerp(end,.52)+off,1.55,'Bronze')
        rod(p,start.lerp(end,.22),start.lerp(end,.7),4.1,white,3.8,8)
    hand=joint('Wrist.'+side,c,fore)
    bearing(hand,c,s,3.5)
    box(hand,(s*25,-25,74),(9,7,6),dark)
    for d in (-1,1):
        f=joint(('Thumb.' if d<0 else 'Finger.')+side,(s*25+d*3,-27,74),hand)
        box(f,(s*25+d*4,-31,74),(2.4,9,4),metal)
        box(f,(s*25+d*3,-35,74),(3,3,4),'Rubber')
finish('pip')
