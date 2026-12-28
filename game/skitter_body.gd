extends Node3D

# Only the presentation moves here. The resident owns position, perception and feeding.
const PAD_HEIGHT := .02
const STRIDE := .34
const COM_Y := .18

var source: Node3D
var deck_height := 0.0
var pivot := Node3D.new()
var thorax: Node3D
var abdomen: Node3D
var neck: Node3D
var head: Node3D
var feelers: Array[Node3D] = []
var tips: Array[Node3D] = []
var legs: Array[Leg] = []
var time := 0.0
var cycle := 0.0
var activity := 0.0
var meal := 0.0
var rest := 0.0
var alarm := 0.0
var gaze := Vector2.ZERO
var heading := 0.0
var float_height := 0.0
var phys_mode := 0
var phys_tilt := Quaternion.IDENTITY
var phys_recover := 0.0

# Use the exported knee bend as the preferred plane. Rotate rigid links, never
# stretch them. All coordinates below are local to the floor-level visual root.
class Leg:
 var hip: Node3D
 var thigh: Node3D
 var shin: Node3D
 var pad: Node3D
 var foot: Vector3
 var bend: Vector3
 var upper: float
 var lower: float
 var phase: float

 func _init(root: Node3D, label: String, side: String, offset: float):
  phase = offset
  hip = root.find_child(label+"_Hip_"+side,true,false)
  thigh = hip.get_child(0)
  shin = thigh.get_child(0)
  pad = shin.get_child(0)
  var base: Vector3 = root.to_local(thigh.global_position)
  foot = root.to_local(pad.global_position)
  bend = root.to_local(shin.global_position)-base
  upper = shin.position.length()
  lower = pad.position.length()

 func pose(root: Node3D, stride: float, weight: float, lift_scale: float = 1.0):
  var t := fposmod(stride+phase,1.0)
  var target := foot
  # Stance travels backwards at walking speed. Recover on a raised arc.
  var swing := clampf((t-.5)*2,0,1)
  target.z += STRIDE*weight*(.25-t+swing)
  target.y = PAD_HEIGHT+.046*lift_scale*weight*sin(PI*swing)
  var origin := root.to_local(thigh.global_position)
  var delta := target-origin
  var d := clampf(delta.length(),absf(upper-lower)+.00001,upper+lower-.00001)
  var direction := delta.normalized()
  var along := (upper*upper-lower*lower+d*d)/(2*d)
  var knee := direction*along+bend.slide(direction).normalized()*sqrt(maxf(0,upper*upper-along*along))
  var parent_basis := root.global_basis.inverse()*hip.global_basis
  thigh.quaternion = Quaternion(shin.position.normalized(),parent_basis.inverse()*knee.normalized())
  var thigh_basis := parent_basis*thigh.basis
  shin.quaternion = Quaternion(pad.position.normalized(),thigh_basis.inverse()*(delta-knee).normalized())
  pad.basis = (thigh_basis*shin.basis).orthonormalized().inverse()

 func pose_air(time_s: float, side_sign: float, leg_idx: int, mode: int, recover_t: float):
  var s := sin(time_s*(2.2 if mode==1 else 9.0)+phase*TAU+leg_idx*0.9)
  var c := cos(time_s*(1.8 if mode==1 else 7.5)+phase*TAU)
  if mode==1:
   thigh.quaternion = Quaternion.from_euler(Vector3(0.28*s,0.12*c,side_sign*(0.24+0.12*s)))
   shin.quaternion = Quaternion.from_euler(Vector3(0.35+0.20*c,0.0,0.0))
  elif mode==2:
   thigh.quaternion = Quaternion.from_euler(Vector3(0.38*s,0.0,side_sign*(0.38+0.18*c)))
   shin.quaternion = Quaternion.from_euler(Vector3(0.45+0.25*s,0.0,0.0))
  else:
   var push := 1.0-smoothstep(0.0,0.85,recover_t)
   thigh.quaternion = Quaternion.from_euler(Vector3(0.42*push*s,0.0,side_sign*(0.45*push)))
   shin.quaternion = Quaternion.from_euler(Vector3(0.55*push,0.0,0.0))
  pad.basis = Basis.IDENTITY

func _ready():
 add_child(pivot)
 var model := source if source else preload("res://art_model.gd").load_scene("skitter")
 pivot.add_child(model)
 thorax = model.find_child("Thorax",true,false)
 abdomen = model.find_child("Abdomen",true,false)
 neck = model.find_child("Neck",true,false)
 head = model.find_child("Head",true,false)
 for i in 2:
  var side := "L" if i==0 else "R"
  feelers.append(model.find_child("Feeler_"+side,true,false))
  tips.append(model.find_child("FeelerTip_"+side,true,false))
  for j in 3:
   legs.append(Leg.new(pivot,["Front","Middle","Hind"][j],side,.5*((i+j)%2)))
 rotation.y = PI
 position.y = deck_height-get_parent().position.y

func animate(dt: float, distance: float, feeding: bool, resting: bool, startled: bool, attention: Vector3, gravity_mode: int = 0):
 if not thorax:
  return
 time += dt
 var g := clampi(gravity_mode,0,3)
 var actor: Node3D = get_parent()
 if phys_mode!=0:
  var tilt_basis := Basis(phys_tilt)
  var up_dot := clampf((tilt_basis*Vector3.UP).dot(Vector3.UP),-1.0,1.0)
  var upright := (up_dot+1.0)*0.5
  var clear := COM_Y if phys_mode in [1,2] else lerpf(0.12,COM_Y,smoothstep(0.15,1.0,upright))
  position.y = deck_height-0.35+clear
  float_height = maxf(0.0,actor.position.y-0.35)
  basis = tilt_basis*Basis(Vector3.UP,PI+heading-actor.rotation.y)
  pivot.position = Vector3(0,-COM_Y,0)
  thorax.position.y = .17
  abdomen.rotation.x = 0.08*sin(time*(2.5 if phys_mode==1 else 8.0))
  neck.rotation.x = -0.18 if phys_mode==2 else (0.12 if phys_mode==1 else 0.25*(1.0-phys_recover))
  head.rotation = Vector3(0.08*sin(time*2.0),0.15*cos(time*1.6),0.0)
  for i in 2:
   var sign_side := -1.0 if i==0 else 1.0
   var sweep := sin(time*(3.8 if phys_mode==1 else 9.0)+i*2.1)
   feelers[i].rotation = Vector3(-0.75 if phys_mode==2 else 0.25*sweep,0,sign_side*0.22*sweep)
   tips[i].rotation.x = 0.35*sin(time*6.0+i*1.5)
  for idx in legs.size():
   var sside := -1.0 if idx<3 else 1.0
   legs[idx].pose_air(time,sside,idx%3,phys_mode,phys_recover)
  return
 basis = Basis(Vector3.UP,PI+heading-actor.rotation.y)
 pivot.position = Vector3.ZERO
 var lift_scale: float = [1.0,1.35,1.75,1.0][g]
 var bob_amp: float = [0.004,0.014,0.032,0.002][g]
 float_height = 0.0
 # The old interaction point changes height during feeding. Keep the floor fixed.
 position.y = deck_height-actor.position.y
 heading = rotate_toward(heading,actor.rotation.y,dt*8)
 rotation.y = PI+heading-actor.rotation.y
 cycle = fposmod(cycle+distance/STRIDE,1.0)
 activity = move_toward(activity,1.0 if distance>.00001 else 0.0,dt*10)
 meal = move_toward(meal,float(feeding),dt*3)
 alarm = move_toward(alarm,float(startled),dt*(8 if startled else 2))
 rest = move_toward(rest,float(resting and not feeding),dt*1.25)
 var breath := sin(time*2.7)
 var nibble := meal*sin(time*15)
 thorax.position.y = .17-.058*meal-.032*rest+.003*breath+bob_amp*activity*sin(cycle*TAU*2)
 abdomen.rotation.x = .038*breath+.11*meal
 # Positive local Z points out of the exported model's nose.
 var aim := Vector2(.25*sin(time*1.25),.06*breath)
 if attention!=Vector3.ZERO:
  var local := basis.inverse()*actor.basis.inverse()*attention
  aim.x = clampf(atan2(local.x,local.z),-.72,.72)
  aim.y = -clampf(atan2(local.y,Vector2(local.x,local.z).length()),-.35,.55)
 gaze = gaze.lerp(aim,1-exp(-dt*6))
 neck.rotation.x = .65*meal+.2*rest-.13*alarm+.055*nibble
 head.rotation = Vector3(gaze.y*(1-meal)+.28*meal+.08*nibble,gaze.x*(1-meal),.08*sin(time*1.9)*(1-activity))
 for i in 2:
  var sign_side := -1.0 if i==0 else 1.0
  var sweep := sin(time*(3.1+i*.6)+i*2.2)
  feelers[i].rotation = Vector3(.32*sweep-.9*alarm+.35*meal,0,sign_side*(.18*sweep-.28*rest))
  tips[i].rotation.x = .36*sin(time*5+i*1.8)+.25*nibble
 for leg in legs:
  leg.pose(pivot,cycle,activity,lift_scale)
