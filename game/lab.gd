extends Node3D

const G = [9.81, 3.71, 1.62, 0.0]
const WORLDS = ["EARTH", "MARS", "MOON", "ZERO G"]
const ITEMS = ["RIFLE", "PISTOL", "SCANNER"]
const STEEL = Color("435870")
const DARK = Color("162633")
const GOLD = Color("f49e38")
const ICE = Color("7dfaff")
var pilot := CharacterBody3D.new()
var head := Node3D.new()
var camera := Camera3D.new()
var suit := Node3D.new()
var equipment := Node3D.new()
var lamp := SpotLight3D.new()
var hud := Label.new()
var notice := Label.new()
var cross := Label.new()
var cargo: Array[RigidBody3D] = []
var held: RigidBody3D
var gravity_index := 0
var boots := true
var third := false
var slot := 0
var weapon := 0
var ammo := [12,8]
var cooldown := 0.0
var timer := 0.0
var docked := false
var test_mode := false

func part(parent: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false):
 var mesh := MeshInstance3D.new()
 var shape := BoxMesh.new()
 shape.size = size
 mesh.mesh = shape
 var mat := StandardMaterial3D.new()
 mat.albedo_color = tint
 mat.metallic = 0.32
 mat.roughness = 0.52
 if glow:
  mat.emission_enabled = true
  mat.emission = tint
  mat.emission_energy_multiplier = 1.6
 mesh.material_override = mat
 parent.add_child(mesh)
 mesh.position = at
 return mesh

func solid(at: Vector3, size: Vector3, tint: Color, kg := 0.0):
 var body: PhysicsBody3D
 if kg > 0:
  var crate := RigidBody3D.new()
  crate.mass = kg
  crate.continuous_cd = true
  crate.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
  crate.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
  cargo.append(crate)
  body = crate
 else:
  body = StaticBody3D.new()
 add_child(body)
 body.position = at
 var collider := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size = size
 collider.shape = shape
 body.add_child(collider)
 part(body,Vector3.ZERO,size,tint)
 return body

func bay():
 solid(Vector3(0,-0.2,0),Vector3(18,0.4,28),STEEL)
 solid(Vector3(0,7,0),Vector3(18,0.4,28),DARK)
 for side in [-1,1]:
  solid(Vector3(side*9,3.5,0),Vector3(0.35,7,28),DARK)
  solid(Vector3(0,3.5,side*14),Vector3(18,7,0.35),DARK)
  for z in range(-12,13,4):
   solid(Vector3(8.55*side,3.4,z),Vector3(0.5,6.8,0.45),STEEL)
   part(self,Vector3(8.28*side,3.6,z),Vector3(0.04,3,0.12),ICE,true)
   part(self,Vector3(side*3,6.74,z),Vector3(0.36,0.06,3),ICE,true)
   part(self,Vector3(side*2.35,0.008,z),Vector3(0.1,0.01,3.55),GOLD)
  for z in range(-13,14,2):
   part(self,Vector3(side*4.4,0.005,z),Vector3(8.8,0.008,0.023),DARK)
 for z in [-9,0,9]:
  var light := OmniLight3D.new()
  add_child(light)
  light.position = Vector3(0,5.7,z)
  light.omni_range = 13
  light.light_color = Color("c5eafb")
  light.light_energy = 4
  light.shadow_enabled = z == 9
 solid(Vector3(-5,1,-9),Vector3(6,2,7),STEEL)
 for i in 10:
  solid(Vector3(-5,0.1*(i+1),-0.75-i*0.5),Vector3(3,0.2*(i+1),0.5),DARK)
 for pos in [Vector3(0,0.55,6),Vector3(2,0.55,2),Vector3(-1,0.55,-4),Vector3(4,0.55,-5),Vector3(4,1.65,-5),Vector3(-5,2.55,-9)]:
  var kg := 8.0 if cargo.size()%2==0 else 32.0
  var crate: PhysicsBody3D = solid(pos,Vector3.ONE,STEEL if kg==8 else DARK,kg)
  for side in [-1,1]:
   part(crate,Vector3(0,side*0.34,0),Vector3(1.014,0.08,1.014),GOLD if kg==8 else ICE)
 var sign := Label3D.new()
 add_child(sign)
 sign.position = Vector3(0,4,-13.7)
 sign.text = "ASTERION   /   CARGO  04"
 sign.font_size = 156
 sign.modulate = ICE

func _ready():
 test_mode = "--test" in OS.get_cmdline_user_args()
 bay()
 add_child(pilot)
 pilot.position = Vector3(0,0.05,9)
 var collider := CollisionShape3D.new()
 var capsule := CapsuleShape3D.new()
 capsule.radius = 0.37
 capsule.height = 1.84
 collider.shape = capsule
 collider.position.y = 0.92
 pilot.add_child(collider)
 pilot.add_child(suit)
 part(suit,Vector3(0,1.14,0),Vector3(0.49,0.63,0.38),Color.WHITE)
 part(suit,Vector3(0,1.18,0.22),Vector3(0.4,0.46,0.19),DARK)
 part(suit,Vector3(0,1.64,0),Vector3(0.39,0.39,0.39),GOLD)
 for k in [-1,1]:
  part(suit,Vector3(0.14*k,0.43,0),Vector3(0.23,0.84,0.3),DARK)
  part(suit,Vector3(0.31*k,1.17,-0.12),Vector3(0.15,0.52,0.23),STEEL)
 pilot.add_child(head)
 head.position.y = 1.58
 add_child(camera)
 camera.current = true
 camera.fov = 77
 head.add_child(lamp)
 lamp.spot_range = 17
 lamp.spot_angle = 24
 lamp.light_energy = 4
 head.add_child(equipment)
 equip(0)
 for label in [hud,notice,cross]:
  add_child(label)
  label.add_theme_font_size_override("font_size",18)
  label.add_theme_color_override("font_color",ICE)
  label.add_theme_constant_override("outline_size",5)
 hud.position = Vector2(26,22)
 notice.position = Vector2(26,646)
 cross.text = "+"
 Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
 info("G   Change gravity     E   Grab / drop     Fire   Throw     Esc   Release mouse")
 if test_mode:
  verify()

func equip(index: int):
 slot = posmod(index,3)
 if slot < 2:
  weapon = slot
 for child in equipment.get_children():
  child.queue_free()
 var length: float = [0.56,0.26,0.16][slot]
 part(equipment,Vector3.ZERO,Vector3(0.13,0.14,length),DARK)
 part(equipment,Vector3(0,0.075,0),Vector3(0.08,0.02,length),ICE if slot==2 else GOLD,true)
 if slot==0:
  part(equipment,Vector3(0,0,-0.34),Vector3(0.07,0.07,0.16),STEEL)

func info(msg: String):
 notice.text = msg
 timer = 4

func set_gravity(index: int):
 gravity_index = posmod(index,4)
 for body in cargo:
  body.gravity_scale = G[gravity_index]/float(ProjectSettings.get_setting("physics/3d/default_gravity"))
  body.sleeping = false
 info(WORLDS[gravity_index]+"    %.2f m/s²"%G[gravity_index])

func ray(offset: Vector3) -> Dictionary:
 var q := PhysicsRayQueryParameters3D.create(head.global_position,head.global_position+head.global_basis*offset,1,[pilot.get_rid()])
 return get_world_3d().direct_space_state.intersect_ray(q)

func grab():
 if held:
  held = null
  return
 var hit := ray(Vector3.FORWARD*4.5)
 if hit.get("collider") is RigidBody3D:
  held = hit.collider
  info("Cargo   %.0f kg   /   Fire to throw"%held.mass)
 else:
  info("Aim at cargo within 4.5 m")

func impulse(force: Vector3):
 if not boots or not pilot.is_on_floor():
  pilot.velocity -= force/100.0

func fire():
 if cooldown>0:
  return
 var direction := -head.global_basis.z
 if held:
  var push := direction*55
  held.apply_central_impulse(push)
  impulse(push)
  held = null
  cooldown = 0.4
  return
 var hit := ray(Vector3.FORWARD*50)
 if slot==2:
  if hit:
   var target: Node = hit.collider
   var mass := "   %.0f kg"%target.mass if target is RigidBody3D else "   fixed"
   info("%.2f m"%head.global_position.distance_to(hit.position)+mass)
  cooldown = 0.3
  return
 if ammo[slot]==0:
  info("R   Reload")
  return
 ammo[slot]-=1
 cooldown = 0.17 if slot==0 else 0.32
 var shot := direction*(8.0 if slot==0 else 4.0)
 impulse(shot)
 if hit.get("collider") is RigidBody3D:
  hit.collider.apply_impulse(shot,hit.position-hit.collider.global_position)
 head.rotation.x = minf(1.45,head.rotation.x+0.021)

func _unhandled_input(event):
 if event is InputEventKey and event.pressed and not event.echo:
  match event.keycode:
   KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
   KEY_G: set_gravity(gravity_index+1)
   KEY_B: boots = not boots
   KEY_V: third = not third
   KEY_E: grab()
   KEY_F: lamp.visible = not lamp.visible
   KEY_X: equip(1-weapon)
   KEY_R: ammo[weapon] = [12,8][weapon]
   KEY_1,KEY_2,KEY_3: equip(event.keycode-KEY_1)
   KEY_T: get_tree().reload_current_scene()
 if event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
  pilot.rotate_y(-event.relative.x*0.0025)
  head.rotation.x = clampf(head.rotation.x-event.relative.y*0.0025,-1.45,1.45)
 if event is InputEventMouseButton and event.pressed:
  if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
   Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
  elif event.button_index==MOUSE_BUTTON_WHEEL_UP:
   equip(slot-1)
  elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
   equip(slot+1)
  elif event.button_index==MOUSE_BUTTON_LEFT:
   fire()

func _physics_process(dt):
 timer -= dt
 cooldown -= dt
 if timer<=0:
  notice.text = "WASD   Move     Space / Ctrl   Up / down     B   Boots     V   View     G   Gravity     E   Grab     T   Reset"
 var move := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
 var gravity: float = G[gravity_index]
 if gravity==0 and not boots:
  move.y = int(Input.is_key_pressed(KEY_SPACE))-int(Input.is_key_pressed(KEY_CTRL))
  pilot.velocity += head.global_basis*move.normalized()*dt*3.5
 else:
  var desired := pilot.basis*move.normalized()*4.6
  if pilot.is_on_floor() or boots and gravity==0:
   pilot.velocity.x = move_toward(pilot.velocity.x,desired.x,dt*22)
   pilot.velocity.z = move_toward(pilot.velocity.z,desired.z,dt*22)
   if Input.is_key_pressed(KEY_SPACE) and pilot.is_on_floor() and gravity>0:
    pilot.velocity.y = 4.4
  pilot.velocity.y -= (gravity if gravity>0 else 6.0)*dt
 pilot.velocity = pilot.velocity.limit_length(12)
 pilot.move_and_slide()
 if held:
  var offset := head.global_position-head.global_basis.z*2-held.global_position
  if offset.length()>4:
   held = null
  else:
   held.apply_central_force(held.mass*(offset*30+9*(pilot.velocity-held.linear_velocity)+Vector3.UP*gravity))
 var back := Vector3(0.6,0.38,2.9)
 var obstruction := ray(back)
 var eye := head.global_position
 camera.global_transform = head.global_transform
 if third:
  var length := maxf(0,eye.distance_to(obstruction.position)-0.25) if obstruction else back.length()
  camera.global_position += head.global_basis*back.normalized()*length
 suit.visible = third and camera.global_position.distance_to(eye)>0.8
 if suit.visible:
  camera.look_at(eye+head.global_basis*Vector3(0.35,-0.57,-0.2))
 var aim := ray(Vector3.FORWARD*50)
 cross.position = camera.unproject_position(aim.get("position",eye-head.global_basis.z*50))-Vector2(6,13)
 equipment.position = Vector3(0.21,-0.21,-0.49)
 var clearance := ray(Vector3(0.22,-0.22,-1.1))
 equipment.scale = Vector3.ONE*clampf(eye.distance_to(clearance.position)/1.2,0.12,1) if clearance else Vector3.ONE
 equipment.position *= equipment.scale.x
 hud.text = "04   /   CARGO LAB      %s     %.2f m/s²      %s     %.2f m/s\n1   RIFLE  %d     2   PISTOL  %d     3   SCANNER       [ %s ]"%[WORLDS[gravity_index],gravity,"BOOTS" if boots else "FREE",pilot.velocity.length(),ammo[0],ammo[1],ITEMS[slot]]

func verify():
 for i in 45:
  await get_tree().physics_frame
 assert(pilot.is_on_floor())
 assert(cargo[0].position.y<0.52)
 set_gravity(3)
 boots = false
 head.rotation.x = -0.34
 grab()
 assert(held==cargo[0])
 fire()
 assert(held==null and pilot.velocity.z>0)
 for i in 15:
  await get_tree().physics_frame
 assert(cargo[0].position.z<5.5)
 equip(1)
 cooldown = 0
 fire()
 assert(ammo==[12,7])
 third = true
 await get_tree().physics_frame
 await get_tree().physics_frame
 assert(suit.visible)
 print("LAB TEST PASS")
 get_tree().quit()
