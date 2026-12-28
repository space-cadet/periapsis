extends Node3D

# The actor origin remains at speaking height. GLB origin is at the tracks.
const HEIGHT := 1.35
var residents
var neck: Node3D
var eyes: Node3D
var waist: Node3D
var brows: Array[Node3D] = []
var arms: Array[Node3D] = []
var jets: Array[MeshInstance3D] = []
var beacon: MeshInstance3D
var heading := 0.0
var airborne := false

func _ready():
 residents = get_parent().get_parent()
 var model := preload("res://art_model.gd").load_scene("pip")
 add_child(model)
 position.y = -HEIGHT+.002
 rotation.y = PI
 neck = model.find_child("Neck",true,false)
 eyes = model.find_child("Binoculars",true,false)
 waist = model.find_child("Waist",true,false)
 for side in ["L","R"]:
  brows.append(model.find_child("Brow_"+side,true,false))
  arms.append(model.find_child("Shoulder_"+side,true,false))
  var x := -.14 if side=="L" else .14
  var jet: MeshInstance3D = residents.game.part(self,Vector3(x,.09,0),Vector3(.066,.025,.28),residents.game.ICE,true)
  jet.visible = false
  jets.append(jet)
 beacon = residents.game.part(waist,Vector3(0,.24,-.188),Vector3(.19,.032,.015),residents.game.ICE,true)

func _physics_process(dt: float):
 var bot: Node3D = get_parent()
 var p := bot.position
 var clock: float = residents.clock
 var ramp := clampf((4-p.z)*.4,0,4) if p.x>8 else 0.0
 var lift := maxf(0,p.y-HEIGHT-ramp)
 airborne = lift>.01
 # Turn the base smoothly while the head can lead the turn.
 heading = rotate_toward(heading,bot.rotation.y,dt*4.6)
 rotation.y = PI+heading-bot.rotation.y
 var listening: bool = residents.talking==0 or residents.waiting or residents.nearby==0
 var focus := Vector3.ZERO
 if listening:
  focus = residents.to_local(residents.game.head.global_position)-p
 elif (residents.field and residents.field.phase!="") or (residents.encounter and residents.encounter.phase!=""):
  focus = residents.actors[1].position+Vector3.UP*1.55-p
 var yaw := .15*sin(clock*1.6)
 var pitch := .04*sin(clock*2.8)
 if focus!=Vector3.ZERO:
  var aim := Basis(Vector3.UP,-heading-PI)*focus
  yaw = clampf(atan2(aim.x,aim.z),-.94,.94)
  pitch = -clampf(atan2(aim.y,Vector2(aim.x,aim.z).length()),-.45,.5)
 var blend := 1-exp(-dt*9)
 neck.rotation.y = lerpf(neck.rotation.y,yaw,blend)
 eyes.rotation.x = lerpf(eyes.rotation.x,pitch,blend)
 eyes.rotation.z = lerpf(eyes.rotation.z,.1 if listening else 0.0,blend)
 waist.rotation.y = neck.rotation.y*.25
 beacon.scale.x = .78+.22*sin(clock*6) if residents.guiding else .45
 for i in 2:
  var side := 2*i-1
  brows[i].rotation.z = side*(.14 if listening else .025)*sin(clock*3+i)
  arms[i].rotation.x = lerpf(arms[i].rotation.x,-.24 if airborne else (-.55 if i==1 and residents.talking==0 else .0),blend)
  jets[i].visible = airborne
  var length_m := minf(lift,.29)*(.86+.12*sin(clock*19+i))
  jets[i].scale.y = 1+length_m/.025
  jets[i].position.y = .09-length_m*.5
