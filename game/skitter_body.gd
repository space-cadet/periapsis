extends Node3D

# Only the presentation moves here. The resident owns position, perception and feeding.
const PAD_HEIGHT := .02
const STRIDE := .34

var source: Node3D
var deck_height := 0.0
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

 func pose(root: Node3D, stride: float, weight: float):
  var t := fposmod(stride+phase,1.0)
  var target := foot
  # Stance travels backwards at walking speed. Recover on a raised arc.
  var swing := clampf((t-.5)*2,0,1)
  target.z += STRIDE*weight*(.25-t+swing)
  target.y = PAD_HEIGHT+.046*weight*sin(PI*swing)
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

func _ready():
 var model := source if source else preload("res://art_model.gd").load_scene("skitter")
 add_child(model)
 thorax = model.find_child("Thorax",true,false)
 abdomen = model.find_child("Abdomen",true,false)
 neck = model.find_child("Neck",true,false)
 head = model.find_child("Head",true,false)
 for i in 2:
  var side := "L" if i==0 else "R"
  feelers.append(model.find_child("Feeler_"+side,true,false))
  tips.append(model.find_child("FeelerTip_"+side,true,false))
  for j in 3:
   legs.append(Leg.new(self,["Front","Middle","Hind"][j],side,.5*((i+j)%2)))
 rotation.y = PI
 position.y = deck_height-get_parent().position.y

func animate(dt: float, distance: float, feeding: bool, resting: bool, startled: bool, attention: Vector3):
 if not thorax:
  return
 time += dt
 var actor: Node3D = get_parent()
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
 thorax.position.y = .17-.058*meal-.032*rest+.003*breath+.004*activity*sin(cycle*TAU*2)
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
  leg.pose(self,cycle,activity)
