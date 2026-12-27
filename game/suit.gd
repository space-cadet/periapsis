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
var cube := BoxMesh.new()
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

func joint() -> Node3D:
 var n := Node3D.new()
 add_child(n)
 return n

func segment(length_m: float, width: float, outer: Color, lower: bool) -> Node3D:
 var bone := joint()
 piece(bone,ring,Vector3.ZERO,Vector3(width*.85,length_m,width*.85),CLOTH)
 piece(bone,sphere,Vector3.ZERO,Vector3(width,length_m*1.1,width),outer)
 for s in [-1,1]:
  piece(bone,ring,Vector3(0,s*length_m*.36,0),Vector3(width*.89,.034,width*.89),RUBBER)
 piece(bone,ring,Vector3(0,length_m*.2,0),Vector3(width,.042,width),TRIM if lower else STEEL)
 return bone

func _ready():
 sphere.radial_segments = 20
 sphere.rings = 12
 ring.radial_segments = 16
 ring.height = 1
 add_child(chest)
 chest.add_child(helmet)
 piece(chest,sphere,Vector3(0,.22,0),Vector3(.41,.66,.31),CLOTH)
 piece(chest,sphere,Vector3(0,.405,0),Vector3(.51,.42,.355),SHELL)
 piece(chest,ring,Vector3(0,.54,0),Vector3(.34,.075,.32),RUBBER)
 piece(chest,ring,Vector3(0,.505,0),Vector3(.38,.035,.34),TRIM)
 piece(chest,ring,Vector3(0,.064,0),Vector3(.405,.092,.335),RUBBER)
 piece(chest,cube,Vector3(0,.35,-.173),Vector3(.25,.16,.052),STEEL)
 piece(chest,cube,Vector3(0,.37,-.203),Vector3(.14,.045,.012),GLASS)
 piece(chest,cube,Vector3(0,.32,-.205),Vector3(.09,.012,.014),LIGHT)
 # Recessed backpack panel and independent pressure bottles.
 piece(chest,cube,Vector3(0,.31,.173),Vector3(.315,.43,.16),RUBBER)
 piece(chest,cube,Vector3(0,.315,.253),Vector3(.245,.39,.052),SHELL)
 piece(chest,cube,Vector3(0,.41,.284),Vector3(.198,.097,.022),CLOTH)
 for i in 4:
  piece(chest,cube,Vector3(-.066+i*.043,.41,.298),Vector3(.027,.053,.01),LIGHT if i<3 else RUBBER)
 for i in 5:
  piece(chest,cube,Vector3(0,.18+i*.027,.281),Vector3(.17,.013,.012),CLOTH)
 helmet.position.y = .697
 piece(helmet,sphere,Vector3.ZERO,Vector3(.365,.39,.378),SHELL)
 piece(helmet,sphere,Vector3(0,.005,-.05),Vector3(.369,.27,.353),RUBBER)
 piece(helmet,sphere,Vector3(0,.006,-.074),Vector3(.354,.239,.33),GLASS)
 piece(helmet,cube,Vector3(0,.006,.186),Vector3(.145,.033,.015),TRIM)
 for s in [-1,1]:
  piece(helmet,ring,Vector3(s*.173,0,0),Vector3(.135,.041,.135),STEEL).rotation.z = PI/2
  piece(helmet,ring,Vector3(s*.196,0,0),Vector3(.082,.014,.082),TRIM).rotation.z = PI/2
  piece(chest,ring,Vector3(s*.154,.31,.213),Vector3(.075,.346,.075),TRIM)
  for y in [.18,.43]:
   piece(chest,ring,Vector3(s*.154,y,.213),Vector3(.084,.032,.084),STEEL)
  piece(chest,cube,Vector3(.199*s,.055,0),Vector3(.09,.123,.14),CLOTH)
  var boot := joint()
  piece(boot,sphere,Vector3(0,-.013,-.04),Vector3(.184,.172,.31),RUBBER)
  piece(boot,cube,Vector3(0,-.089,-.04),Vector3(.179,.042,.298),STEEL)
  piece(boot,cube,Vector3(0,-.044,.089),Vector3(.136,.028,.03),TRIM)
  var glove := joint()
  piece(glove,sphere,Vector3.ZERO,Vector3(.117,.14,.147),RUBBER)
  piece(glove,sphere,Vector3(.037*s,.008,0),Vector3(.065,.102,.127),SHELL)
  piece(glove,sphere,Vector3(-.054*s,.027,-.03),Vector3(.044,.075,.083),CLOTH)
  var knee := piece(self,sphere,Vector3.ZERO,Vector3(.172,.171,.187),RUBBER)
  var elbow := piece(self,sphere,Vector3.ZERO,Vector3(.129,.13,.132),RUBBER)
  limbs.append({
   "thigh":segment(.436,.193,CLOTH,false),"shin":segment(.436,.166,SHELL,true),
   "upper":segment(.325,.155,SHELL,false),"fore":segment(.325,.142,CLOTH,true),
   "shoulder":piece(self,sphere,Vector3.ZERO,Vector3(.189,.194,.203),TRIM),
   "knee":knee,"elbow":elbow,"boot":boot,"glove":glove
  })

func align_bone(bone: Node3D, a: Vector3, b: Vector3):
 var axis := (b-a).normalized()
 var ref := Vector3.RIGHT if absf(axis.x)<.97 else Vector3.FORWARD
 var z := ref.cross(axis).normalized()
 bone.transform = Transform3D(Basis(axis.cross(z),axis,z),(a+b)*.5)

# Equal-length segments meet on a circle around the root-to-target line.
func solve(a: Vector3, target: Vector3, pole: Vector3, length_m: float,
 upper: Node3D, lower: Node3D, hinge: Node3D, end: Node3D):
 var axis := (target-a).normalized()
 if axis.is_zero_approx():
  axis = Vector3.DOWN
 var span := clampf(a.distance_to(target),.04,2*length_m-.001)
 var bend := pole.slide(axis)
 if bend.length_squared()<.0001:
  bend = Vector3.RIGHT.slide(axis)
 var mid := a+axis*span*.5+bend.normalized()*sqrt(maxf(0,length_m*length_m-span*span*.25))
 end.position = a+axis*span
 hinge.position = mid
 align_bone(upper,a,mid)
 align_bone(lower,mid,end.position)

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
  var hip := chest.transform*Vector3(.108*side,0,0)
  solve(hip,foot,Vector3(.26*side,0,-1),.436,leg.thigh,leg.shin,leg.knee,leg.boot)
  var shoulder := chest.transform*Vector3(.235*side,.412,0)
  leg.shoulder.position = shoulder
  var hand := to_local(gear.to_global(Vector3(.015*side,-.068,.14 if i else -.12)))
  if carrying:
   hand = shoulder+Vector3(-side*.1,.015,-.56)
  if wall_weight>0:
   var grip := to_local(contact)+Vector3(side*.22,.09*cycle*minf(1,motion.length()/dt),-.005)
   hand = hand.lerp(grip,wall_weight)
  solve(shoulder,hand,Vector3(.58*side,-1,.38),.325,leg.upper,leg.fore,leg.elbow,leg.glove)

# The eye camera has its own near-field sleeves so a steep look down can't
# put the camera inside a shoulder. Their grip points follow equipment clearance.
var sleeves := Node3D.new()
var wrists: Array[Node3D] = []
var cuffs: Array[MeshInstance3D] = []
var recoil := 0.0
var recoil_rate := 0.0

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
