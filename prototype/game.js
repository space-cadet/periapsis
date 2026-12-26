const $=id=>document.getElementById(id)
const scene=new T.Scene(),cam=new T.PerspectiveCamera(72,1,.035,150)
const renderer=new T.WebGLRenderer({antialias:true})
document.body.prepend(renderer.domElement)
function resize(){
 cam.aspect=innerWidth/innerHeight;cam.updateProjectionMatrix()
 renderer.setPixelRatio(Math.min(devicePixelRatio,1600/innerWidth))
 renderer.setSize(innerWidth,innerHeight)
}
resize();window.onresize=resize
scene.background=new T.Color(0x030814)
scene.fog=new T.FogExp2(0x102435,.044)
scene.add(cam,new T.HemisphereLight(0xd8efff,0x526176,.85))
const cube=new T.BoxGeometry(), batches=new Map()
function panel(x,y,z,w,h,l,color,lit=false){
 const key=color+'-'+lit
 if(!batches.has(key))batches.set(key,{color,lit,parts:[]})
 batches.get(key).parts.push(new T.Matrix4().makeScale(w,h,l).setPosition(x,y,z))
}
function box(parent,x,y,z,w,h,l,color,lit=false){
 let m=new T.Mesh(cube,lit?new T.MeshBasicMaterial({color}):new T.MeshStandardMaterial({color}))
 m.scale.set(w,h,l);m.position.set(x,y,z);parent.add(m);return m
}
const ice=0x94faff,orange=0xff913c,steel=0x526778,dark=0x14212e
for(let x=-6;x<7;x++)for(let z=-14;z<11;z++){
 if(!inside(x+.5,z+.5))continue
 panel(x+.5,-.07,z+.5,1,.12,1,dark)
 panel(x+.5,0,z+.5,.97,.03,.97,0x37495a)
 panel(x+.5,3.3,z+.5,1,.16,1,dark)
 if(x===-1||x===0){
  panel(x===0?.91:-.91,.023,z+.5,.04,.01,.84,z%3?steel:orange,true)
  panel(x+.5,3.18,z+.5,.23,.1,.96,z%4===0?ice:steel,z%4===0)
 }
 for(const [i,j] of [[1,0],[-1,0],[0,1],[0,-1]]){
  if(inside(x+.5+i,z+.5+j))continue
  let a=x+.5+i*.5,b=z+.5+j*.5
  function trim(y,w,h,depth,color,lit=false){
   panel(a-i*depth*.25,y,b-j*depth*.25,i?depth:w,h,j?depth:w,color,lit)
  }
  if(b===-14&&Math.abs(a)<4){trim(.55,1,1.1,.2,steel);trim(3,1,.6,.2,dark);trim(1.1,1,.035,.27,ice,true)}
  else{
   trim(1.6,1,3.24,.09,dark);trim(1.56,.945,2.46,.14,steel)
   trim(1.56,.8,1.75,.16,0x304355);trim(.62,.95,.09,.18,orange)
   trim(2.59,.71,.055,.23,(x+z)%3?dark:ice,true)
   for(let y of [.15,2.94,3.1])trim(y,1,.12,.23,0x283747)
  }
  if((x+z)%2===0)trim(1.6,.1,3.2,.34,dark)
 }
}
for(let z of [6,3,0,-3,-5,-7]){
 for(let i of [-1,1]){
  panel(i*1.92,1.55,z,.16,3.1,.24,dark)
  panel(i*1.83,2,z,.04,.88,.12,z===-5?orange:ice,true)
 }
 panel(0,3,z,4,.25,.25,steel)
}
for(const {color,lit,parts} of batches.values()){
 const m=new T.InstancedMesh(cube,lit?new T.MeshBasicMaterial({color}):new T.MeshStandardMaterial({color,roughness:.6,metalness:.25}),parts.length)
 parts.forEach((p,k)=>m.setMatrixAt(k,p));scene.add(m)
}
function label(text,x,y,z,width){
 const c=document.createElement('canvas');c.width=768;c.height=112
 const g=c.getContext('2d');g.fillStyle='#0a151c';g.fillRect(0,0,768,112);g.fillStyle='#affffc';g.font='bold 56px monospace';g.textAlign='center';g.fillText(text,384,76)
 const p=new T.Mesh(new T.PlaneGeometry(width,width*112/768),new T.MeshBasicMaterial({map:new T.CanvasTexture(c)}))
 p.position.set(x,y,z);scene.add(p);return p
}
label('01 / CYCLE HATCH',0,2.97,6.14,2.45)
label('PUMP + DUCT  >',0,3,3.14,2.25)
label('02 / ENGINEERING',0,3,-4.86,2.2)
label('CREW LOG',0,1.34,-13.53,1.45)
label('PUMP',4.2,1.42,.59,1.2)
function gate(z){
 let g=new T.Group();scene.add(g);g.position.z=z
 box(g,0,1.45,0,4,2.9,.2,steel)
 for(let i of [-1,1]){
  box(g,i*.95,1.4,0,1.75,2.45,.25,0x243340)
  box(g,i*.15,1.5,0,.06,2,.3,orange,true)
  box(g,i*.99,.56,0,1.45,.06,.31,steel)
 }
 return g
}
const hatch=gate(6),bulk=gate(-5)
for(let [x,z] of [[0,-13.8],[4.2,.35]]){
 box(scene,x,.66,z,1.45,1.32,.38,dark);box(scene,x,1.24,z,1.35,.56,.43,ice,true)
}
function point(x,y,z,color,intensity,range){
 let l=new T.PointLight(color,intensity,range);l.position.set(x,y,z);scene.add(l);return l
}
const power=point(0,2.6,-3,orange,15,9)
point(0,2.8,6,ice,14,8);point(0,2.9,-11,0x70baff,28,11)
const lamp=new T.SpotLight(0xe9faff,48,16,.48,.62)
cam.add(lamp,lamp.target);lamp.target.position.z=-1
const planet=new T.Mesh(new T.SphereGeometry(15,64,48),new T.ShaderMaterial({
 vertexShader:'varying vec3 n; void main(){n=normal;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
 fragmentShader:'varying vec3 n; void main(){vec3 v=normalize(n);float band=sin(v.y*75.+sin(v.x*13.)*.7);float l=max(0.,dot(v,normalize(vec3(-1.,.6,.3))));gl_FragColor=vec4(vec3(.16,.53,.94)*(.12+l*(.86+.07*band))+vec3(.37,.8,1.)*pow(1.-abs(v.z),4.),1.);}'
}))
planet.position.set(6,-9,-35);scene.add(planet)
const drone=new T.Group();scene.add(drone)
box(drone,0,0,0,.85,.62,.7,dark)
for(let i of [-1,1]){
 box(drone,i*.53,0,0,.21,.84,.6,steel)
 box(drone,i*.53,-.44,0,.17,.07,.5,orange,true)
}
box(drone,0,0,.37,.6,.085,.04,0xff3224,true)
const gun=new T.Group();cam.add(gun)
box(gun,0,0,0,.126,.14,.5,dark)
box(gun,0,.065,0,.11,.034,.46,steel)
box(gun,0,0,-.3,.063,.062,.25,0x0c151c)
for(let i of [-1,1]){
 box(gun,i*.038,.105,-.1,.009,.055,.02,dark)
 box(gun,i*.038,.127,-.09,.007,.008,.004,ice,true)
}
for(let k=0;k<9;k++)box(gun,0,.09,.02*k,.115,.013,.012,dark)
const flare=box(gun,0,0,-.47,.09,.09,.18,0xffd493,true)
const eye=new T.Group();scene.add(eye);eye.add(gun,lamp,lamp.target)
const pistol=new T.Group(),scanner=new T.Group();eye.add(pistol,scanner)
box(pistol,0,0,0,.085,.1,.28,steel)
box(pistol,0,-.077,.06,.073,.15,.09,dark)
box(pistol,0,.055,-.1,.015,.016,.018,orange,true)
const spark=box(pistol,0,0,-.19,.06,.06,.1,0xffd493,true)
box(scanner,0,0,0,.19,.24,.082,dark)
box(scanner,0,0,.044,.16,.19,.01,0x114447,true)
const sweep=box(scanner,0,0,.055,.15,.007,.006,ice,true)
const gear=[gun,pistol,scanner]
const suit=new T.Group();scene.add(suit)
const white=0x9caeb7
box(suit,0,1.12,0,.42,.54,.31,white)
box(suit,0,.89,0,.45,.14,.33,dark)
box(suit,0,1.18,.19,.31,.43,.14,dark)
box(suit,0,1.26,.265,.22,.035,.01,ice,true)
box(suit,0,1.59,0,.35,.36,.35,white)
box(suit,0,1.61,-.12,.36,.17,.15,0x102032)
box(suit,0,1.54,.18,.23,.04,.015,orange)
const legs=[]
for(const side of [-1,1]){
 const leg=new T.Group();suit.add(leg);legs.push(leg)
 leg.position.set(side*.117,.86,0)
 box(leg,0,-.37,0,.18,.73,.225,dark)
 box(leg,0,-.21,0,.19,.29,.24,steel)
 box(leg,0,-.58,0,.19,.25,.24,white)
 box(leg,0,-.78,-.04,.2,.14,.32,dark)
 box(suit,side*.26,1.28,0,.12,.19,.22,orange)
 box(suit,side*.26,1.15,-.06,.12,.26,.14,steel).rotation.x=.45
 box(suit,side*.23,1.16,-.23,.12,.13,.31,dark).rotation.x=.42
}
let stride=0
// Test the equipped item's full bounds, including the flash, against nearby geometry.
const obstacles=[]
for(const batch of batches.values())for(const matrix of batch.parts)
 obstacles.push(new T.Box3().setFromCenterAndSize(new T.Vector3(),new T.Vector3(1,1,1)).applyMatrix4(matrix))
for(const [x,z] of [[0,-13.8],[4.2,.35]])
 obstacles.push(new T.Box3(new T.Vector3(x-.74,0,z-.22),new T.Vector3(x+.74,1.53,z+.22)))
const gates=[hatch,bulk].map(g=>new T.Box3().setFromObject(g))
const bounds=new T.Box3(),back=new T.Vector3(),target=new T.Vector3()
function pose(dt){
 eye.position.set(s.x,1.55,s.z)
 eye.rotation.set(s.pitch+s.kick,s.yaw,0,'YXZ')
 cam.position.copy(eye.position);cam.quaternion.copy(eye.quaternion)
 if(s.third){
  back.set(.78,.4,2.65).applyQuaternion(eye.quaternion)
  for(let i=1;i<=64;i++){
   target.copy(eye.position).addScaledVector(back,i/64)
   if(target.y<.3||target.y>2.65||!fits(s,target.x,target.z))break
   cam.position.copy(target)
  }
  const range=Math.max(1.5,Math.hypot(s.drone.x-s.x,s.drone.z-s.z))
  // Frame the suit independently of the weapon, then project its aim point.
  const distance=cam.position.distanceTo(eye.position)
  if(distance>.65){
   cam.lookAt(target.set(.48,-.62,-.25).applyQuaternion(eye.quaternion).add(eye.position))
   cam.updateMatrixWorld()
   target.set(0,0,-range).applyQuaternion(eye.quaternion).add(eye.position).project(cam)
   $('aim').style.left=(50+50*target.x)+'%'
   $('aim').style.top=(50-50*target.y)+'%'
  }
 }
 suit.visible=s.third&&cam.position.distanceTo(eye.position)>.65
 if(!suit.visible){$('aim').style.left='50%';$('aim').style.top='50%'}
 suit.position.set(s.x,0,s.z);suit.rotation.y=s.yaw
 const speed=Math.hypot(s.vx,s.vz)
 if(playing)stride+=speed*dt*3.4
 legs[0].rotation.x=s.boots?Math.sin(stride)*Math.min(.46,speed*.13):.18
 legs[1].rotation.x=-legs[0].rotation.x
 flare.visible=s.flash>0&&s.slot===0;spark.visible=s.flash>0&&s.slot===1
 sweep.position.y=.08*Math.sin(performance.now()*.005)
 gear.forEach((g,i)=>g.visible=i===s.slot)
 const item=gear[s.slot]
 eye.updateMatrixWorld(true)
 const nearby=obstacles.filter(b=>b.distanceToPoint(eye.position)<1.4)
 if(!s.door)nearby.push(gates[0])
 if(!s.power)nearby.push(gates[1])
 for(let i=0;i<=12;i++){
  const scale=1-i*.07
  item.scale.setScalar(scale)
  item.position.set(suit.visible?.17:.21,-.208-i*.012-(s.reload?.18:0),-.48+s.flash).multiplyScalar(scale)
  bounds.setFromObject(item).expandByScalar(.012)
  if(!nearby.some(b=>bounds.intersectsBox(b)))break
  if(i===12)item.visible=false
 }
 lamp.visible=s.light||s.flash>0
 lamp.color.set(s.flash>0?0xffad55:0xe9faff)
 $('view').textContent=s.third?'V · THIRD':'V · FIRST'
 belt.forEach((name,i)=>$('item'+i).classList.toggle('active',i===s.slot))
 $('fire').textContent=s.slot===2?'PING':'FIRE'
}
let s=start(),playing=false,keys={},stick=[0,0],look=null,holding=false,audio
function tone(freq,duration){
 if(!audio)return
 let o=audio.createOscillator(),g=audio.createGain()
 o.type='triangle';o.frequency.value=freq;o.frequency.exponentialRampToValueAtTime(freq*.2,audio.currentTime+duration)
 g.gain.setValueAtTime(.18,audio.currentTime);g.gain.exponentialRampToValueAtTime(.001,audio.currentTime+duration)
 o.connect(g).connect(audio.destination);o.start();o.stop(audio.currentTime+duration)
}
function pause(){
 playing=false;holding=false;keys={};stick=[0,0];look=null
 document.exitPointerLock?.();$('intro').style.display='grid'
 $('begin').textContent=s.won||!s.hp?'BOARD AGAIN':'RESUME'
 if(s.won||!s.hp)$('brief').textContent=s.won?'EXTRACTED / The log contains your own arrival.':'SUIT BREACHED / Try the duct with the light off.'
}
function captureMouse(){
 if(document.visibilityState!=='visible'||!document.hasFocus())return
 renderer.domElement.requestPointerLock?.()?.catch(()=>{if(playing)say(s,'Click the deck to capture the mouse')})
}
$('begin').onclick=e=>{
 if(s.won||!s.hp)s=start()
 playing=true;$('intro').style.display='none'
 if(window.AudioContext){audio??=new AudioContext();audio.resume()}
 if(e.pointerType==='mouse')captureMouse()
}
function shoot(){
 if(!playing)return
 if(s.slot===2){if(s.scan<=2.5)command('q');return}
 if(fire(s))tone(s.slot===1?260:155,.15)
}
function equip(index){
 if(!playing)return
 holding=false;keys[' ']=0;selectSlot(s,index)
}
onwheel=e=>{if(e.deltaY)equip(s.slot+Math.sign(e.deltaY))}
$('prev').onclick=()=>equip(s.slot-1)
$('next').onclick=()=>equip(s.slot+1)
belt.forEach((name,i)=>$('item'+i).onclick=()=>equip(i))
function command(k){
 if(!playing)return
 if(k==='v')s.third=!s.third
 if(k==='x')equip(1-s.lastWeapon)
 if(['1','2','3'].includes(k))equip(Number(k)-1)
 if(k===' ')shoot()
 if(k==='e'){use(s);tone(170,.25)}
 if(k==='b')toggleBoots(s)
 if(k==='f')s.light=!s.light
 if(k==='r')reload(s)
 if(k==='q'){s.scan=3;tone(900,.28)}
 if(k==='escape')pause()
}
for(let [id,key] of Object.entries({view:'v',boots:'b',lamp:'f',use:'e',load:'r',scan:'q',pause:'escape'}))$(id).onclick=()=>command(key)
onkeydown=e=>{let k=e.key.toLowerCase();keys[k]=1;if(!e.repeat)command(k)}
onkeyup=e=>keys[e.key.toLowerCase()]=0
onblur=()=>{if(playing)pause()}
function turn(x,y,f){
 s.yaw-=x*f;s.pitch=Math.max(-1.2,Math.min(1.2,s.pitch-y*f))
}
onmousemove=e=>{if(playing&&document.pointerLockElement)turn(e.movementX,e.movementY,.0024)}
function track(el,down,move,up){
 el.onpointerdown=e=>{if(!playing)return;el.setPointerCapture(e.pointerId);down(e)}
 el.onpointermove=e=>{if(el.hasPointerCapture(e.pointerId))move(e)}
 el.onlostpointercapture=up
}
function drive(e){
 let r=$('pad').getBoundingClientRect()
 stick=[(e.clientX-r.left)*2/r.width-1,1-(e.clientY-r.top)*2/r.height]
}
track($('pad'),drive,drive,()=>stick=[0,0])
track($('fire'),()=>{holding=true;shoot()},()=>{},()=>holding=false)
track(renderer.domElement,e=>{
 if(e.pointerType==='mouse'){holding=true;shoot();if(!document.pointerLockElement){look=e;captureMouse()}}
 else look=e
},e=>{
 if(!document.pointerLockElement&&look&&look.pointerId===e.pointerId){turn(e.clientX-look.clientX,e.clientY-look.clientY,2/innerHeight);look=e}
},e=>{if(e.pointerType==='mouse')holding=false;look=null})
let last=performance.now(),debt=0
const step=1/120
function frame(now){
 const dt=Math.min(.15,(now-last)/1000);last=now
 let d=s.drone
 if(playing){
  const hp=s.hp
  debt+=dt
  while(debt>=step){
   if(holding||keys[' '])shoot()
   tick(s,step,stick[0]+(keys.d||0)-(keys.a||0),stick[1]+(keys.w||0)-(keys.s||0))
   debt-=step
  }
  if(s.hp<hp)tone(70,.45)
  if(!s.hp||s.won)pause()
 }
 pose(dt)
 hatch.visible=!s.door;bulk.visible=!s.power;power.color.set(s.power?ice:orange)
 drone.visible=d.hp>0;drone.position.set(d.x,1.55+.07*Math.sin(now*.003),d.z);drone.lookAt(cam.position)
 $('status').textContent='SUIT '+s.hp+'  /  '+(s.slot===2?'SCANNER':s.reload?'RELOADING':s.ammo+' | '+s.spare)+'  ·  '+rooms.find(([a,b,c,e])=>s.x>=a&&s.x<b&&s.z>=c&&s.z<e)?.[4]
 $('boots').textContent=s.boots?'B · BOOTS':'B · DRIFT'
 $('physics').textContent=Math.hypot(s.vx,s.vz).toFixed(2)+' m/s   •   DOCK '+s.dock.toFixed(1)+' / SHIP '+s.ship.toFixed(1)+' kPa'
 $('goal').textContent=s.log?'RETURN  /  DOCK 01':'RECOVER  /  CREW LOG'
 $('message').textContent=s.ttl?s.msg:action(s)?'[E] '+action(s):s.scan?(d.hp?'SENTINEL  '+Math.round(Math.hypot(s.x-d.x,s.z-d.z))+' m':'NO CONTACT'):!s.ammo&&s.slot!==2?'RELOAD':''
 $('hud').style.background=s.hurt?'#ff331144':'transparent'
 renderer.render(scene,cam);requestAnimationFrame(frame)
}
frame(last)
