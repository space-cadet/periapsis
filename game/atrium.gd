extends "res://hold.gd"

# The cargo bay ends at +14 m. Face the plaza away from its rear door.
const DOCK := Transform3D(Basis(Vector3.LEFT,Vector3.UP,Vector3.FORWARD),Vector3(0,0,29))

const PEARL := Color("d9d8c9")
const BLUE := Color("256078")
const COPPER := Color("ea944b")

func sign_at(at: Vector3, words: String, yaw := 0.0):
 var label := Label3D.new()
 add_child(label)
 label.position = at
 label.rotation.y = yaw
 label.font_size = 148
 label.text = words
 label.modulate = Color("fff3db")

func bay():
 super()
 var start := get_child_count()
 build_plaza()
 for i in range(start,get_child_count()):
  var node := get_child(i) as Node3D
  if node:
   node.transform = DOCK*node.transform
 camera.environment = null
 toggle_residents()

func add_prop(at: Vector3, size: Vector3, tint: Color, kg: float, is_cylinder := false, glow_strip := false) -> RigidBody3D:
 var body := RigidBody3D.new()
 body.mass = kg
 body.collision_layer = 4
 body.collision_mask = 5
 body.continuous_cd = true
 body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 add_child(body)
 body.position = at
 var col := CollisionShape3D.new()
 var mesh := MeshInstance3D.new()
 if is_cylinder:
  var cyl := CylinderShape3D.new()
  cyl.radius = size.x*0.5
  cyl.height = size.y
  col.shape = cyl
  var cmesh := CylinderMesh.new()
  cmesh.top_radius = size.x*0.5
  cmesh.bottom_radius = size.x*0.5
  cmesh.height = size.y
  mesh.mesh = cmesh
 else:
  var box := BoxShape3D.new()
  box.size = size
  col.shape = box
  var bmesh := BoxMesh.new()
  bmesh.size = size
  mesh.mesh = bmesh
 var mat := StandardMaterial3D.new()
 mat.albedo_color = tint
 mat.metallic = 0.28
 mat.roughness = 0.48
 mesh.material_override = mat
 body.add_child(col)
 body.add_child(mesh)
 if glow_strip:
  part(body,Vector3(0,size.y*0.28 if is_cylinder else size.y*0.52,0.0 if is_cylinder else 0.0),Vector3(size.x*0.72,0.035,size.z*0.72),ICE,true)
 props.append(body)
 return body

func build_plaza():
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees = Vector3(-38,-32,0)
 sun.light_color = Color("fff2d6")
 sun.light_energy = 1.65
 sun.shadow_enabled = true
 sun.directional_shadow_max_distance = 55
 add_child(sun)
 var sky := WorldEnvironment.new()
 sky.environment = Environment.new()
 sky.environment.background_mode = Environment.BG_COLOR
 sky.environment.background_color = Color("071830")
 sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 sky.environment.ambient_light_color = Color("ccdeff")
 sky.environment.ambient_light_energy = .84
 add_child(sky)
 solid(Vector3(0,-.2,0),Vector3(40,.4,30),PEARL)
 solid(Vector3(0,9.4,15),Vector3(40,11.2,.4),BLUE)
 sign_at(Vector3(0,3.25,14.3),"CARGO   /   DRONE DRILL",PI)
 solid(Vector3(0,3.25,14.15),Vector3(6,.78,.15),BLUE)
 for side in [-1,1]:
  solid(Vector3(side*11.5,1.9,15),Vector3(17,3.8,.4),BLUE)
  if side==1:
   solid(Vector3(20,7.5,0),Vector3(.4,15,30),PEARL)
  else:
   solid(Vector3(-20,10.25,0),Vector3(.4,9.5,30),PEARL)
   for end in [-1,1]:
    solid(Vector3(-20,2.75,end*13.25),Vector3(.4,5.5,3.5),PEARL)
   var garden := preload("res://window_garden.gd").new()
   garden.name = "WindowGarden"
   garden.position = Vector3(-16.9,0,0)
   garden.rotation.y = PI/2
   add_child(garden)
  solid(Vector3(side*4,2,12),Vector3(.5,4,6),BLUE)
  part(self,Vector3(side*3.71,2,9),Vector3(.08,3.8,.12),ICE,true)
  for z in range(-12,15,6):
   if side==1 or abs(z)==12:
    solid(Vector3(side*19.4,7.5,z),Vector3(.8,15,.6),BLUE)
 solid(Vector3(0,4,12),Vector3(8,.4,6),BLUE)
 sign_at(Vector3(0,4.7,8.7),"DOCK  01",PI)
 for x in range(-18,20,6):
  part(self,Vector3(x,15,0),Vector3(.6,.6,30),BLUE)
  part(self,Vector3(x,.002,0),Vector3(.025,.003,30),BLUE)
 for z in range(-12,15,6):
  part(self,Vector3(0,.002,z),Vector3(40,.003,.025),BLUE)
 # Skylight and panorama retain collision during low-gravity flight.
 solid(Vector3(0,15.4,0),Vector3(40,.4,30),ICE).get_child(1).hide()
 solid(Vector3(0,7.5,-15),Vector3(40,15,.4),ICE).get_child(1).hide()
 for x in range(-20,21,8):
  solid(Vector3(x,7.5,-14.6),Vector3(.35,15,.4),BLUE)
 solid(Vector3(0,.36,-14.6),Vector3(40,.72,.5),BLUE)
 var globe := MeshInstance3D.new()
 globe.mesh = SphereMesh.new()
 globe.scale = Vector3.ONE*54
 globe.position = Vector3(-15,-12,-75)
 var ocean := StandardMaterial3D.new()
 ocean.albedo_color = Color("3886cb")
 ocean.emission_enabled = true
 ocean.emission = Color("164779")
 globe.material_override = ocean
 add_child(globe)
 var moon := MeshInstance3D.new()
 moon.mesh = SphereMesh.new()
 moon.scale = Vector3.ONE*60
 moon.position = Vector3(-90,-19,-14)
 var stone := StandardMaterial3D.new()
 stone.albedo_color = Color("bd997a")
 stone.roughness = 1
 moon.material_override = stone
 add_child(moon)
 # Twenty half-metre treads meet a four-metre gallery at z = -6.
 for i in 20:
  var h := (i+1)*RISER
  solid(Vector3(11,h/2,3.75-i*.5),Vector3(6,h,.5),PEARL)
  part(self,Vector3(11,h-.034,4-i*.5),Vector3(6,.065,.016),COPPER)
 for x in [8,14]:
  solid(Vector3(x,2.44,-1),Vector3(.15,1.1,10.77),BLUE).rotation.x = atan(.4)
 solid(Vector3(12.5,1.95,-10),Vector3(15,3.9,8),BLUE)
 solid(Vector3(12.5,3.95,-10),Vector3(15,.1,8),PEARL)
 for x in [6.5,17]:
  solid(Vector3(x,4.55,-6),Vector3(3 if x<8 else 6,1.1,.18),BLUE)
 solid(Vector3(5,4.55,-10),Vector3(.18,1.1,8),BLUE)
 solid(Vector3(12.5,4.55,-14),Vector3(15,1.1,.18),BLUE)
 sign_at(Vector3(11,6,-13.6),"OBSERVATION   /   02")
 solid(Vector3(11,5.7,-13.95),Vector3(7,1.4,.15),BLUE)
 solid(Vector3(-7,.58,7),Vector3(5,1.16,1.4),COPPER)
 sign_at(Vector3(-7,1.8,7),"ARRIVALS",PI)
 solid(Vector3(-9,.45,-3),Vector3(5,.9,3),BLUE)
 solid(Vector3(-9,.24,-1.15),Vector3(5,.48,.7),COPPER)
 for i in 9:
  var leaf = part(self,Vector3(-11+i*.5,1.48,-3),Vector3(.45,1.6+i%3*.42,.65),Color("459978"))
  leaf.rotation.z = sin(i*2.7)*.55
 # Loose interactive station props (layer 4 so they collide with world/props without blocking LOS rays).
 add_prop(Vector3(-5.8,1.36,7.0),Vector3(0.24,0.40,0.24),PEARL,2.0,true,true)
 add_prop(Vector3(-8.0,1.21,6.8),Vector3(0.42,0.05,0.28),DARK,1.2,false,true)
 add_prop(Vector3(-9.7,0.24,6.4),Vector3(0.56,0.48,0.46),COPPER,5.5,false,false)
 add_prop(Vector3(-7.6,0.68,-1.15),Vector3(0.26,0.40,0.26),BLUE,2.5,true,true)
 add_prop(Vector3(-12.2,0.25,5.2),Vector3(0.62,0.50,0.52),BLUE,6.0,false,true)

func _ready():
 if scene_file_path=="res://atrium.tscn":
  boots = false
 super()
 if scene_file_path=="res://atrium.tscn":
  arrive(true)
 else:
  info("Turn around and walk through the dock to reach the atrium.")

func in_atrium() -> bool:
 return pilot.position.z>=14

func arrive(plaza: bool):
 pilot.position = DOCK*Vector3(0,.05,13) if plaza else Vector3(0,.05,9)
 pilot.rotation = Vector3(0,PI if plaza else 0.0,0)
 pilot.velocity = Vector3.ZERO
 head.rotation = Vector3.ZERO
 orbit = false
 equip(2 if plaza else 0)
 info("Pip is ahead. Look left for Anya and the skitter by the planter." if plaza and residents else "Walk through the dock to change rooms.")

func switch_location():
 if held or hands_busy():
  info("Release your grip before using the shortcut.")
  return
 arrive(not in_atrium())

func restart_scene():
 if not in_atrium():
  get_tree().change_scene_to_file("res://hold.tscn")
 else:
  get_tree().reload_current_scene()

func verify():
 await get_tree().physics_frame
 assert(cargo.size()==7 and residents!=null)
 get_tree().quit()

var residents

func toggle_residents():
 if residents:
  residents.cancel()
  residents.queue_free()
  residents = null
  info("Empty atrium")
 else:
  residents = preload("res://residents.gd").new()
  residents.transform = DOCK
  add_child(residents)
  info("Meet Pip by the dock, Anya at arrivals and the skitter near the planter.")

func _unhandled_input(event):
 if residents and residents.chat and residents.chat.visible:
  return
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_T:
   call_deferred("restart_scene")
   return
  if event.keycode==KEY_N:
   toggle_residents()
   return
  if residents and residents.handle_key(event.keycode):
   return
 super(event)

func _physics_process(dt):
 super(dt)
 var plaza := in_atrium()
 if not plaza and not drill.counter.visible and slot==2:
  info("Cargo bay drill     Choose a weapon in MORE to start." if touch_mode else "Cargo bay drill     1   Rifle     2   Pistol     Fire to start")
 drill.counter.visible = not plaza
 drill.result.visible = not plaza
 if not plaza:
  if not touch_mode and timer<=0 and not held and not hands_busy():
   notice.text = "Atrium through rear door     M   Atrium shortcut     T   Restart drill     F2   Settings"
  return
 hud.text = hud.text.replace("04   /   CARGO LAB","01   /   ATRIUM")
 if not touch_mode and timer<=0:
  notice.text = "F2   Settings     N   Toggle residents     M   Cargo bay drill     V   View     Esc   Release mouse"
  if residents and residents.field:
   var state := "Pause" if residents.field.enabled else "Enable"
   notice.text = "F7   "+state+" fieldwork     F6   Encounter     F2   Settings     M   Cargo bay     Esc   Release mouse"
