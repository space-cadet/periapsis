const {start,tick,use,fire,reload,line}=require('./sim')
const assert=require('node:assert/strict')
let s
function walk(x,z){
 for(let i=0;i<600;i++){
  const dx=x-s.x,dz=s.z-z,r=Math.hypot(dx,dz)
  if(r<.06)return
  tick(s,.02,dx/r,dz/r)
 }
 assert.fail('Blocked at '+[s.x,s.z]+' toward '+[x,z])
}
function board(){
 s=start()
 walk(0,7);use(s);walk(0,1)
 assert(!line(s,s,{x:0,z:-10}))
}
board()
s.light=false
walk(5.5,1);walk(5.5,-10);walk(0,-10);walk(0,-12.6);use(s)
assert(s.log)
walk(0,-10);walk(5.5,-10);walk(5.5,1);walk(0,1);walk(0,9);use(s)
assert(s.won&&s.hp===100&&s.drone.target===null)
board()
walk(4.2,1.5);use(s);assert(s.power)
walk(0,1)
for(let i=0;i<250;i++)tick(s,.02,0,0)
assert(s.drone.z> -5)
for(let i=0;i<4;i++){
 s.yaw=Math.atan2(s.x-s.drone.x,s.z-s.drone.z);s.pitch=0
 assert(fire(s));assert(!fire(s))
 for(let j=0;j<10;j++)tick(s,.02,0,0)
}
assert.equal(s.drone.hp,0)
s.yaw=0;reload(s);walk(0,-12.6);use(s)
assert(s.ammo===12&&s.spare===32)
walk(0,9);use(s);assert(s.won)
console.log('Quiet and combat extractions passed')

const {toggleBoots,dockVolume,shipVolume}=require('./sim')
function advance(n,x=0,z=0){for(let i=0;i<n;i++)tick(s,1/120,x,z)}
function near(a,b){assert(Math.abs(a-b)<1e-8,a+' != '+b)}
s=start()
fire(s);near(s.vz,0)
advance(120);assert(s.kick<.0001)
s=start();toggleBoots(s);fire(s)
near(s.vz,.08);advance(120);near(s.z,9.08)
s.yaw=Math.PI/2;advance(60);near(s.vx,0);near(s.vz,.08)
toggleBoots(s);advance(120);assert(s.vz<.001)
s=start();toggleBoots(s);s.vx=1;s.vz=-6
advance(90);near(s.vz,0);near(s.vx,1);assert(s.z>6.39)
s=start();s.z=7;toggleBoots(s)
const gas=()=>s.dock*dockVolume+s.ship*shipVolume
const initial=gas()
advance(60);near(s.dock,60);near(s.ship,100)
use(s);advance(30);assert(s.vz>0&&s.ship<100&&s.dock>60)
near(gas(),initial)
use(s);const sealed=s.dock;advance(60);near(s.dock,sealed)
s.z=7;use(s);advance(3600);near(gas(),initial)
assert(Math.abs(s.ship-s.dock)<.00001)
console.log('Motion, recoil, wall slide, hatch isolation and gas conservation passed')

const {selectSlot}=require('./sim')
s=start()
fire(s);advance(30);reload(s)
selectSlot(s,1);assert.equal(s.reload,0)
assert.equal(s.ammo,8);assert(fire(s))
selectSlot(s,2);assert(!fire(s));reload(s);assert.equal(s.reload,0)
selectSlot(s,3);assert.equal(s.ammo,11)
selectSlot(s,-1);assert.equal(s.slot,2)
selectSlot(s,1);assert.equal(s.ammo,7)
reload(s);advance(150);assert.equal(s.ammo,8);assert.equal(s.spare,23)
selectSlot(s,0);assert.equal(s.spare,36)
console.log('Independent magazines, reload cancellation and belt wrap passed')
