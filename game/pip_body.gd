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
var pivot := Node3D.new()
var beacon: MeshInstance3D
var heading := 0.0
var airborne := false
var hover_offset := 0.0
const COM_Y := 0.68

func _ready():
 residents = get_parent().get_parent()
 add_child(pivot)
 var model := preload("res://art_model.gd").load_scene("pip")
 pivot.add_child(model)
 position.y = -HEIGHT+.002
 pivot.rotation.y = PI
 neck = model.find_child("Neck",true,false)
 eyes = model.find_child("Binoculars",true,false)
 waist = model.find_child("Waist",true,false)
 for side in ["L","R"]:
  brows.append(model.find_child("Brow_"+side,true,false))
  arms.append(model.find_child("Shoulder_"+side,true,false))
  var x := -.14 if side=="L" else .14
  var jet: MeshInstance3D = residents.game.part(pivot,Vector3(x,.09,0),Vector3(.066,.025,.28),residents.game.ICE,true)
  jet.visible = false
  jets.append(jet)
 beacon = residents.game.part(waist,Vector3(0,.24,-.188),Vector3(.19,.032,.015),residents.game.ICE,true)

func _physics_process(dt: float):
 var bot: Node3D = get_parent()
 var p := bot.position
 var clock: float = residents.clock
 var gmode: int = residents.game.gravity_index
 var phys = residents.phys[0] if residents.phys.size()>0 else null
 var pmode: int = phys.mode if phys!=null else 0
 var blend := 1-exp(-dt*9)
 # Turn the base smoothly while the head can lead the turn.
 heading = rotate_toward(heading,bot.rotation.y,dt*4.6)
 if pmode!=0 and phys!=null:
  var tilt_basis := Basis(phys.tilt)
  var up_dot := clampf((tilt_basis*Vector3.UP).dot(Vector3.UP),-1.0,1.0)
  var upright := (up_dot+1.0)*0.5
  var clear := COM_Y
  if pmode==3:
   clear = lerpf(0.36,COM_Y,smoothstep(0.15,1.0,upright))
  position.y = -HEIGHT+clear
  basis = tilt_basis
  pivot.position = Vector3(0,-COM_Y,0)
  pivot.rotation.y = PI+heading-bot.rotation.y
  airborne = pmode in [1,2]
  hover_offset = maxf(0.0,p.y-HEIGHT)
  var flicker := pmode==3 or (pmode==1 and sin(clock*3.4)>0.55)
  var focus_a: Vector3 = residents.to_local(residents.game.head.global_position)-p
  var aim_a: Vector3 = Basis(Vector3.UP,-heading-PI)*focus_a
  neck.rotation.y = lerpf(neck.rotation.y,clampf(atan2(aim_a.x,aim_a.z),-.94,.94),blend)
  eyes.rotation.x = lerpf(eyes.rotation.x,-clampf(atan2(aim_a.y,Vector2(aim_a.x,aim_a.z).length()),-.45,.5),blend)
  eyes.rotation.z = lerpf(eyes.rotation.z,0.08*sin(clock*2.2),blend)
  waist.rotation.y = neck.rotation.y*.25
  waist.rotation.x = lerpf(waist.rotation.x,0.12 if pmode==2 else (0.18 if pmode==3 else -0.06),blend)
  beacon.scale.x = .78+.22*sin(clock*8)
  for i in 2:
   var side := 2*i-1
   brows[i].rotation.z = side*(0.16 if pmode==2 else 0.08)
   var arm_t: float = -0.45+0.12*sin(clock*1.9+i) if pmode==1 else (-0.85 if pmode==2 else 0.35*(1.0-float(phys.recover_progress())))
   arms[i].rotation.x = lerpf(arms[i].rotation.x,arm_t,blend)
   jets[i].visible = flicker
   var jlen := (0.20 if pmode==3 else 0.14)*(.8+0.2*sin(clock*23+i))
   jets[i].scale.y = 1+jlen/.025
   jets[i].position.y = .09-jlen*.5
  return
 basis = Basis.IDENTITY
 pivot.position = Vector3.ZERO
 var moving: bool = residents.guiding or residents.returning
 var hover_target := 0.04 if (gmode==2 and moving) else 0.0
 hover_offset = lerpf(hover_offset,hover_target,1-exp(-dt*6))
 position.y = -HEIGHT+.002+hover_offset
 var ramp := clampf((4-p.z)*.4,0,4) if p.x>8 else 0.0
 var lift := maxf(0,p.y-HEIGHT-ramp)
 airborne = lift>.01 or hover_offset>.02
 pivot.rotation.y = PI+heading-bot.rotation.y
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
 neck.rotation.y = lerpf(neck.rotation.y,yaw,blend)
 eyes.rotation.x = lerpf(eyes.rotation.x,pitch,blend)
 eyes.rotation.z = lerpf(eyes.rotation.z,.1 if listening else 0.0,blend)
 waist.rotation.y = neck.rotation.y*.25
 waist.rotation.x = lerpf(waist.rotation.x,.08 if (moving and gmode>=2) else 0.0,blend)
 beacon.scale.x = .78+.22*sin(clock*6) if residents.guiding else .45
 var eff_lift := maxf(lift,hover_offset)*(.85 if gmode==1 else 1.0)
 for i in 2:
  var side := 2*i-1
  brows[i].rotation.z = side*(.14 if listening else .025)*sin(clock*3+i)
  arms[i].rotation.x = lerpf(arms[i].rotation.x,-.24 if airborne else (-.55 if i==1 and residents.talking==0 else .0),blend)
  jets[i].visible = airborne
  var length_m := minf(eff_lift,.29)*(.86+.12*sin(clock*19+i))
  jets[i].scale.y = 1+length_m/.025
  jets[i].position.y = .09-length_m*.5
