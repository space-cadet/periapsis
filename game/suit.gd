extends Node3D

# Body coordinates are metres from the soles, with -Z forward.
const SHELL := Color("d3dbd9")
const CLOTH := Color("334658")
const RUBBER := Color("131f2a")
const TRIM := Color("ec692a")
const GLASS := Color("144559")
const LIGHT := Color("6cf6ef")
const STEEL := Color("8396a0")
var chest := Node3D.new()
var helmet := Node3D.new()
var materials := {}
var limbs := []
var phase := 0.0
var pace := 0.0
var lean := Vector3.ZERO
var compression := 0.0
var last_velocity := Vector3.ZERO
var was_grounded := false
var previous_position := Vector3.ZERO
var climb_cycle := 0.0
var wall_weight := 0.0
var sphere := SphereMesh.new()
var rig: Skeleton3D
const TURN := Basis(Vector3.UP,PI)
var ring := CylinderMesh.new()

func piece(parent: Node3D, mesh: Mesh, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
 if not materials.has(color):
  var mat := StandardMaterial3D.new()
  mat.albedo_color = color
  mat.metallic = .55 if color in [STEEL,GLASS] else .12
  mat.roughness = .13 if color==GLASS else (.8 if color in [CLOTH,RUBBER] else .38)
  if color==LIGHT:
   mat.emission_enabled = true
   mat.emission = color
  materials[color] = mat
 var obj := MeshInstance3D.new()
 obj.mesh = mesh
 obj.material_override = materials[color]
 parent.add_child(obj)
 obj.position = pos
 obj.scale = size
 return obj

func _ready():
 sphere.radial_segments = 20
 sphere.rings = 12
 ring.radial_segments = 16
 ring.height = 1
 add_child(chest)
 chest.add_child(helmet)
 var model := preload("res://art_model.gd").load_scene("orbital_operative")
 model.basis = TURN
 add_child(model)
 rig = model.find_children("*","Skeleton3D",true,false)[0]
 # Equipment is owned by the game. Never draw a second rifle.
 rig.get_node("Rifle_Attach").hide()
 for side in ["L","R"]:
  var ids := {}
  for part in ["Thigh","Shin","Foot","UpperArm","Forearm","Hand"]:
   ids[part] = rig.find_bone(part+"."+side)
  limbs.append(ids)

# Solve against the exported bone lengths in skeleton space (+Z forward).
func point_bone(id: int, child: int, at: Vector3, direction: Vector3):
 var rest := rig.get_bone_global_rest(id)
 var axis := (rig.get_bone_global_rest(child).origin-rest.origin).normalized()
 var rotation := Basis(Quaternion(axis,direction.normalized()))*rest.basis
 rig.set_bone_global_pose(id,Transform3D(rotation,at))

func solve(first: int, second: int, end: int, target: Vector3, pole: Vector3, boot: bool):
 var start := rig.get_bone_global_pose(first).origin
 var upper := rig.get_bone_rest(second).origin.length()
 var lower := rig.get_bone_rest(end).origin.length()
 var delta := TURN*target-start
 var axis := delta.normalized() if delta.length_squared()>.000001 else Vector3.DOWN
 var span := clampf(delta.length(),absf(upper-lower)+.001,upper+lower-.0001)
 var bend := (TURN*pole).slide(axis)
 if bend.length_squared()<.0001:
  bend = Vector3.UP.slide(axis)
 var along := (upper*upper-lower*lower+span*span)/(2*span)
 var mid := start+axis*along+bend.normalized()*sqrt(maxf(0,upper*upper-along*along))
 var tip := start+axis*span
 point_bone(first,second,start,mid-start)
 point_bone(second,end,mid,tip-mid)
 if boot:
  rig.set_bone_global_pose(end,Transform3D(rig.get_bone_global_rest(end).basis,tip))

func ground_height(body: CharacterBody3D, foot: Vector3) -> float:
 var at := body.to_global(Vector3(foot.x,0,foot.z))
 var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.31,at-Vector3.UP*.34,1,[body.get_rid()])
 var hit := get_world_3d().direct_space_state.intersect_ray(query)
 return hit.position.y-at.y if hit else 0.0

func animate(dt: float, body: CharacterBody3D, head: Node3D, gear: Node3D,
 free: bool, carrying: bool, slide: bool, reach: bool, contact: Vector3):
 var motion := body.global_position-previous_position
 previous_position = body.global_position
 var grounded := body.is_on_floor() and not free and not reach
 var local := body.basis.inverse()*body.velocity
 var horizontal := Vector3(local.x,0,local.z)
 var speed := horizontal.length()
 var crouch := clampf((1.58-head.position.y)/.6,0,1)
 if grounded and not was_grounded:
  compression = clampf(-last_velocity.y*.019,0,.135)
 compression = move_toward(compression,0,dt*.57)
 was_grounded = grounded
 var acceleration := (local-last_velocity)/dt
 last_velocity = local
 var desired := Vector3(local.z*.031+acceleration.z*.003,0,-local.x*.03-acceleration.x*.003)
 lean = lean.lerp(desired.limit_length(.25),1-exp(-dt*9))
 var stride := lerpf(1.43,2.25,clampf(speed/6.8,0,1))*(1-.33*crouch)
 pace = move_toward(pace,minf(speed/2,1) if grounded and not slide else 0.0,dt*7)
 if grounded:
  phase = fposmod(phase+speed*dt/stride,1.0)
 if reach:
  climb_cycle += minf(motion.length(),.1)*7
 wall_weight = move_toward(wall_weight,1 if reach else 0,dt*8)
 var bounce := .036*absf(sin(phase*TAU))*pace
 chest.position = Vector3(.026*sin(phase*TAU)*pace,.931-.51*crouch-compression-bounce,.135*crouch)
 chest.rotation = Vector3(lean.x-.23*crouch+.48*float(slide),.095*sin(phase*TAU)*pace,lean.z)
 helmet.rotation.x = 0.0 if free else clampf(head.rotation.x*.67-chest.rotation.x,-.82,.85)
 if free:
  basis = head.basis
  position = Vector3.UP*.92-basis.y*.92
 else:
  transform = Transform3D.IDENTITY
 if not visible:
  return
 var pelvis := rig.find_bone("Pelvis")
 var neck := rig.find_bone("Head")
 var posture := TURN*chest.basis*TURN.inverse()
 rig.set_bone_global_pose(pelvis,Transform3D(posture*rig.get_bone_global_rest(pelvis).basis,TURN*chest.position))
 rig.set_bone_pose_rotation(neck,rig.get_bone_rest(neck).basis.get_rotation_quaternion()*Quaternion(Vector3.RIGHT,-helmet.rotation.x))
 for i in 2:
  var leg: Dictionary = limbs[i]
  var side := i*2-1
  var t := fposmod(phase+.5*i,1.0)
  var swing := maxf(0,(t-.42)/.58)
  var along := .21-t if t<.42 else -.21+.42*smoothstep(0,1,swing)
  var foot := Vector3(side*.131,.11,0)+horizontal.normalized()*along*stride*pace
  if grounded and visible:
   foot.y += ground_height(body,foot)
  foot.y += sin(swing*PI)*pace*(.12+speed*.016)
  if not grounded:
   foot += Vector3(.055*side,.16+.08*side,.23-.14*side)
  if slide:
   foot = Vector3(.15*side,.11,-.58+.14*side)
  var cycle := sin(climb_cycle+i*PI)
  foot = foot.lerp(Vector3(.17*side,.42-.14*cycle,-.235),wall_weight)
  solve(leg.Thigh,leg.Shin,leg.Foot,foot,Vector3(.26*side,0,-1),true)
  var shoulder := TURN*rig.get_bone_global_pose(leg.UpperArm).origin
  var hand := to_local(gear.to_global(Vector3(.015*side,-.068,.14 if i else -.12)))
  if in_exo:
   hand = shoulder+Vector3(side*.14,-.18,-.26)
  elif carrying:
   hand = shoulder+Vector3(-side*.1,.015,-.56)
  if wall_weight>0:
   var grip := to_local(contact)+Vector3(side*.22,.09*cycle*minf(1,motion.length()/dt),-.005)
   hand = hand.lerp(grip,wall_weight)
  solve(leg.UpperArm,leg.Forearm,leg.Hand,hand,Vector3(.58*side,-1,.38),false)

# The eye camera has its own near-field sleeves so a steep look down can't
# put the camera inside a shoulder. Their grip points follow equipment clearance.
var sleeves := Node3D.new()
var wrists: Array[Node3D] = []
var cuffs: Array[MeshInstance3D] = []
var recoil := 0.0
var recoil_rate := 0.0
var in_exo := false

func make_sleeves(eye: Node3D):
 eye.add_child(sleeves)
 for side in [-1,1]:
  var wrist := Node3D.new()
  sleeves.add_child(wrist)
  wrists.append(wrist)
  var sleeve := piece(wrist,ring,Vector3(0,0,.18),Vector3(.126,.32,.126),CLOTH)
  sleeve.rotation.x = PI/2
  cuffs.append(sleeve)
  piece(wrist,ring,Vector3(0,0,.119),Vector3(.133,.095,.133),SHELL).rotation.x = PI/2
  piece(wrist,ring,Vector3(0,0,.086),Vector3(.136,.024,.136),TRIM).rotation.x = PI/2
  piece(wrist,ring,Vector3(0,0,.05),Vector3(.12,.038,.12),RUBBER).rotation.x = PI/2
  piece(wrist,sphere,Vector3.ZERO,Vector3(.115,.12,.143),RUBBER)
  piece(wrist,sphere,Vector3(.038*side,0,.002),Vector3(.065,.092,.11),STEEL)
  for finger in 4:
   piece(wrist,sphere,Vector3(-.028*side,.025,-.054+finger*.025),Vector3(.082,.068,.024),CLOTH)
  piece(wrist,sphere,Vector3(-.042*side,.063,.017),Vector3(.043,.058,.081),RUBBER)

func first_person(head: Node3D, gear: Node3D, slot: int, reach: bool, carrying: bool, contact: Vector3):
 sleeves.visible = not visible
 if not sleeves.visible:
  return
 for i in 2:
  var arm: Node3D = wrists[i]
  var side := i*2-1
  var hand := gear.position+Vector3(.009,-.092,.13 if slot==0 else .045)*gear.scale.x
  if i==0:
   hand = gear.position+Vector3(-.065,-.076,-.136 if slot==0 else .018)*gear.scale.x
  if reach:
   hand = head.to_local(contact)+Vector3(side*.21,0,.04)
  elif carrying:
   hand = Vector3(side*.244,-.208,-.488)
  arm.visible = hand.z<-.16 and (reach or carrying or gear.scale.x>.54)
  if not arm.visible:
   continue
  var elbow := Vector3(.255*side,-.41,-.04)
  var axis := (elbow-hand).normalized()
  var x := Vector3.UP.cross(axis).normalized()
  arm.transform = Transform3D(Basis(x,axis.cross(x),axis),hand)
  var length_m := maxf(.18,hand.distance_to(elbow)-.04)
  cuffs[i].scale.y = length_m
  cuffs[i].position.z = .04+length_m*.5

func sway(dt: float) -> Vector3:
 recoil_rate -= (recoil*470+recoil_rate*35)*dt
 recoil += recoil_rate*dt
 return Vector3(sin(phase*TAU)*pace*.012-lean.z*.036,
  -.013*pace*absf(sin(phase*TAU))-.34*compression,recoil)
