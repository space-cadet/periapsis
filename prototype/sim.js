// Coordinates are metres. North is negative Z.
const rooms=[
 [-2,2,6,11,'Dock 01'],[-2,2,-7,6,'Spine'],
 [-6,6,-14,-7,'Engineering'],[2,7,-1,3,'Pump bay'],
 [5,7,-10,-1,'Service duct']
]
function inside(x,z){return rooms.some(([l,r,t,b])=>x>=l&&x<r&&z>=t&&z<b)}
const belt=['Rifle','Pistol','Scanner']
function selectSlot(s,index){
 const slot=(index+belt.length)%belt.length
 if(slot===s.slot)return
 s.slot=slot;s.reload=0;s.flash=0
 if(slot<2)s.lastWeapon=slot
}
function start(){
 return {vx:0,vz:0,boots:true,dock:60,ship:100,kick:0,x:0,z:9,yaw:0,pitch:0,hp:100,slot:0,lastWeapon:0,third:false,
  mags:[{ammo:12,spare:36,size:12},{ammo:8,spare:24,size:8},{ammo:0,spare:0,size:0}],
  get mag(){return this.mags[this.slot]},
  get ammo(){return this.mag.ammo},set ammo(n){this.mag.ammo=n},
  get spare(){return this.mag.spare},set spare(n){this.mag.spare=n},
  reload:0,cool:0,
  door:false,power:false,log:false,won:false,light:true,scan:0,flash:0,hurt:0,
  drone:{x:-4,z:-11,hp:4,target:null,cool:0},msg:'',ttl:0}
}
function clear(s,x,z){
 return inside(x,z)&& !(Math.abs(x-4.2)<.73&&Math.abs(z-.35)<.2)&& !(Math.abs(x)<.73&&z< -13.6)&& (s.door||Math.abs(z-6)>.12) &&
  (s.power||z< -5.2||z> -4.8||x>=2)
}
function fits(s,x,z){
 if(Math.abs(x-4.2)<1.02&&Math.abs(z-.35)<.49)return false
 return [-.28,.28].every(i=>[-.28,.28].every(j=>clear(s,x+i,z+j))) &&
 !(x<2&&Math.abs(z-6)<.4&&!s.door) &&
 !(x<2&&Math.abs(z+5)<.48&&!s.power)
}
function line(s,a,b){
 let n=Math.ceil(Math.hypot(a.x-b.x,a.z-b.z)*12)
 for(let i=1;i<n;i++)if(!clear(s,a.x+(b.x-a.x)*i/n,a.z+(b.z-a.z)*i/n))return false
 return true
}
function say(s,msg){s.msg=msg;s.ttl=3}
function action(s){
 if(s.log&&s.z>8)return 'Extract'
 if(Math.abs(s.z-6)<1.7)return s.door?'Seal hatch':'Open hatch'
 if(Math.hypot(s.x-4.2,s.z-1)<2)return s.power?'Stop pump':'Start pump • noisy shortcut'
 if(!s.log&&Math.hypot(s.x,s.z+13)<2.2)return 'Read crew log'
 return ''
}
function use(s){
 let a=action(s)
 if(a==='Extract')s.won=true
 else if(a.includes('hatch')&&Math.abs(s.z-6)>.45)s.door=!s.door
 else if(a.includes('pump')){
  s.power=!s.power
  if(s.power)s.drone.target={x:0,z:1}
  say(s,s.power?'Bulkhead open • vibration detected':'Bulkhead sealed')
 }else if(a==='Read crew log'){s.log=true;say(s,'86 crew aboard. Your suit is logged as #87. Eleven years ago.')}
}
function toggleBoots(s){
 s.boots=!s.boots
 say(s,s.boots?'Mag boots engaged':'Free drift • counterthrust to brake')
}
// Two well-mixed, isothermal volumes. Pressure difference relaxes exponentially.
const dockVolume=20*3.2, shipVolume=(52+84+20+18-3)*3.2
function motion(s,dt,strafe,forward){
 const delta=s.ship-s.dock
 if(s.door){
  const transfer=delta*(-Math.expm1(-dt/1.8))/(1/dockVolume+1/shipVolume)
  s.ship-=transfer/shipVolume
  s.dock+=transfer/dockVolume
 }
 const wind=s.door?delta*.12*Math.max(0,1-Math.abs(s.z-6)/3):0
 const scale=1/Math.max(1,Math.hypot(strafe,forward))
 const c=Math.cos(s.yaw),h=Math.sin(s.yaw)
 const ax=(strafe*c-forward*h)*scale,az=(-forward*c-strafe*h)*scale
 if(s.boots){
  const response=-Math.expm1(-dt*14)
  s.vx+=(3.7*ax-s.vx)*response
  s.vz+=(3.7*az-s.vz)*response
 }else{
  s.vx+=ax*3*dt
  s.vz+=az*3*dt
 }
 s.vz+=wind*dt
 const limit=Math.max(1,Math.hypot(s.vx,s.vz)/7)
 s.vx/=limit;s.vz/=limit
 const x=s.x+s.vx*dt,z=s.z+s.vz*dt
 if(fits(s,x,s.z))s.x=x
 else s.vx=0
 if(fits(s,s.x,z))s.z=z
 else s.vz=0
 s.kick*=Math.exp(-9*dt)
}
function reload(s){if(!s.reload&&s.ammo<s.mag.size&&s.spare)s.reload=1.15}
function fire(s){
 if(s.cool||s.reload||!s.ammo||s.won||s.hp<=0)return false
 s.ammo--;s.cool=s.slot===1?.32:.17;s.flash=.075
 let d=s.drone, x=d.x-s.x,z=d.z-s.z,r=Math.hypot(x,z)
 if(d.hp&&line(s,s,d)){
  d.target={x:s.x,z:s.z}
  if(-x*Math.sin(s.yaw)-z*Math.cos(s.yaw)>0&&Math.hypot(x*Math.cos(s.yaw)-z*Math.sin(s.yaw),r*Math.tan(s.pitch+s.kick))<.72){
   d.hp--;say(s,d.hp?'Impact':'Sentinel offline')
  }
 }
 // Horizontal recoil for an 8 N·s impulse and 100 kg suited mass.
 if(!s.boots){
  const impulse=(s.slot===1?.04:.08)*Math.cos(s.pitch+s.kick)
  s.vx+=impulse*Math.sin(s.yaw);s.vz+=impulse*Math.cos(s.yaw)
 }
 s.kick=Math.min(.16,s.kick+(s.slot===1?.05:.035))
 return true
}
function tick(s,dt,strafe,forward){
 if(s.won||s.hp<=0)return
 for(let k of ['cool','flash','ttl','hurt','scan'])s[k]=Math.max(0,s[k]-dt)
 if(s.reload&&(s.reload=Math.max(0,s.reload-dt))===0){
  let n=Math.min(s.mag.size-s.ammo,s.spare);s.ammo+=n;s.spare-=n
 }
 motion(s,dt,strafe,forward)
 let d=s.drone
 if(!d.hp)return
 d.cool=Math.max(0,d.cool-dt)
 let r=Math.hypot(s.x-d.x,s.z-d.z),seen=r<(s.light?9:4)&&line(s,d,s)
 if(seen)d.target={x:s.x,z:s.z}
 if(seen&&r<1.5&&!d.cool){s.hp=Math.max(0,s.hp-15);d.cool=1;s.hurt=.3}
 let b=d.target
 if(!b)return
 if(s.power&&d.z< -7&&b.z> -5&&Math.abs(d.x)>1)b={x:0,z:-9}
 let l=Math.hypot(b.x-d.x,b.z-d.z)
 if(l>.45){
  let u=d.x+(b.x-d.x)*dt*1.65/l,w=d.z+(b.z-d.z)*dt*1.65/l
  if(fits(s,u,w)){d.x=u;d.z=w}
 }else if(!seen)d.target=null
}
if(typeof module!=='undefined')module.exports={selectSlot,toggleBoots,dockVolume,shipVolume,start,action,use,tick,fire,clear,line,reload}
