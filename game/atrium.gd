extends "res://hold.gd"

# The cargo bay ends at +14 m. Face the plaza away from its rear door.
const DOCK := Transform3D(Basis(Vector3.LEFT,Vector3.UP,Vector3.FORWARD),Vector3(0,0,29))

const PEARL := Color("d9d8c9")
const BLUE := Color("256078")
const COPPER := Color("ea944b")
const Rooms := preload("res://station_rooms.gd")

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
 physics_chamber = preload("res://physics_chamber.gd").new()
 physics_chamber.name = "PhysicsChamber"
 physics_chamber.game = self
 physics_chamber.transform = DOCK
 add_child(physics_chamber)
 station_nav.setup(self, DOCK)
 camera.environment = null
 toggle_residents()

func add_prop(at: Vector3, size: Vector3, tint: Color, kg: float, is_cylinder := false, glow_strip := false) -> RigidBody3D:
 var body := RigidBody3D.new()
 MaterialBody.configure_rigid(body, MaterialBody.KIND_PROP, "Station Prop", kg, {"layer": 4, "mask": 7})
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

var plaza_sun: DirectionalLight3D
var plaza_env: WorldEnvironment
var _surface_tex_cache := {}

func _load_surface_tex(filename: String) -> ImageTexture:
 if _surface_tex_cache.has(filename):
  return _surface_tex_cache[filename]
 var stem := filename.get_basename()
 var raw := "res://surface_%s.bytes" % stem
 var buf := PackedByteArray()
 if FileAccess.file_exists(raw):
  buf = FileAccess.get_file_as_bytes(raw)
 else:
  var disk := ProjectSettings.globalize_path("res://").path_join("../art/_textures/%s" % filename).simplify_path()
  if FileAccess.file_exists(disk):
   buf = FileAccess.get_file_as_bytes(disk)
 if buf.is_empty():
  return null
 var img := Image.new()
 var err := img.load_png_from_buffer(buf) if filename.ends_with(".png") else img.load_jpg_from_buffer(buf)
 if err!=OK:
  return null
 img.generate_mipmaps()
 var tex := ImageTexture.create_from_image(img)
 _surface_tex_cache[filename] = tex
 return tex

func _make_surface_mat(prefix: String, tint: Color, metallic: float, roughness: float, triplanar_scale: float, normal_scale := 0.85) -> StandardMaterial3D:
 var mat := StandardMaterial3D.new()
 mat.albedo_color = tint
 mat.metallic = metallic
 mat.roughness = roughness
 var alb := _load_surface_tex(prefix + "_albedo.jpg")
 var nrm := _load_surface_tex(prefix + "_norm.png")
 var rgh := _load_surface_tex(prefix + "_rough.jpg")
 if alb:
  mat.albedo_texture = alb
 if nrm:
  mat.normal_enabled = true
  mat.normal_texture = nrm
  mat.normal_scale = normal_scale
 if rgh:
  mat.roughness_texture = rgh
 mat.uv1_triplanar = true
 mat.uv1_world_triplanar = true
 mat.uv1_scale = Vector3.ONE * triplanar_scale
 return mat

func _apply_atrium_surfaces(nodes: Array):
 var floor_mat := _make_surface_mat("atrium_floor", Color(1,1,1), 0.10, 0.75, 0.24, 0.82)
 var wall_mat := _make_surface_mat("atrium_wall", Color(1,1,1), 0.12, 0.82, 0.20, 0.90)
 var rib_mat := _make_surface_mat("bulkhead_rib", Color(0.88,0.94,0.98), 0.56, 0.78, 0.22, 0.95)
 var dark_mat := _make_surface_mat("deck_grate", Color(0.92,0.94,0.98), 0.50, 0.82, 0.30, 0.92)
 for n in nodes:
  if not n is Node3D:
   continue
  var meshes: Array = []
  if n is MeshInstance3D:
   meshes.append(n)
  else:
   for c in n.find_children("*","MeshInstance3D",true,false):
    meshes.append(c)
  for mi in meshes:
   if not (mi is MeshInstance3D) or not mi.visible:
    continue
   var mat := mi.material_override as StandardMaterial3D
   if not mat or mat.emission_enabled or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
    continue
   var col := mat.albedo_color
   if col.is_equal_approx(PEARL):
    var is_horiz := false
    if mi.mesh is BoxMesh:
     var sz: Vector3 = (mi.mesh as BoxMesh).size * mi.scale
     is_horiz = sz.y < 0.75 and maxf(sz.x, sz.z) > 2.5
    mi.material_override = floor_mat if is_horiz else wall_mat
   elif col.is_equal_approx(BLUE):
    mi.material_override = rib_mat
   elif col.is_equal_approx(DARK):
    mi.material_override = dark_mat

func build_plaza():
 var plaza_start := get_child_count()
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees = Vector3(-38,-32,0)
 sun.light_color = Color("fff2d6")
 sun.light_energy = 1.65
 sun.shadow_enabled = true
 sun.directional_shadow_max_distance = 55
 add_child(sun)
 plaza_sun = sun
 var sky := WorldEnvironment.new()
 sky.environment = Environment.new()
 sky.environment.background_mode = Environment.BG_COLOR
 sky.environment.background_color = Color("071830")
 sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 sky.environment.ambient_light_color = Color("ccdeff")
 sky.environment.ambient_light_energy = .84
 add_child(sky)
 plaza_env = sky
 solid(Vector3(0,-.2,0),Vector3(40,.4,30),PEARL)
 solid(Vector3(0,9.4,15),Vector3(40,11.2,.4),BLUE)
 sign_at(Vector3(0,3.25,14.3),"CARGO   /   DRONE DRILL",PI)
 solid(Vector3(0,3.25,14.15),Vector3(6,.78,.15),BLUE)
 for side in [-1,1]:
  solid(Vector3(side*11.5,1.9,15),Vector3(17,3.8,.4),BLUE)
  if side==1:
   solid(Vector3(20,7.5,12.9),Vector3(.4,15,4.2),PEARL)
   solid(Vector3(20,7.5,0),Vector3(.4,15,14.4),PEARL)
   solid(Vector3(20,7.5,-12.9),Vector3(.4,15,4.2),PEARL)
   solid(Vector3(20,9.1,9),Vector3(.4,11.8,3.6),PEARL)
   solid(Vector3(20,2.0,-9),Vector3(.4,4.0,3.6),PEARL)
   solid(Vector3(20,11.1,-9),Vector3(.4,7.8,3.6),PEARL)
   sign_at(Vector3(19.65,3.55,9),"EAST CORRIDOR  /  LAB",-PI/2)
   sign_at(Vector3(19.65,7.55,-9),"UPPER PASSAGE  /  LAB",-PI/2)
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
 build_east_wing()
 # Apply 1024px seamless PBR surface textures to plain Atrium walls, floors, slabs & bulkheads.
 var plaza_nodes: Array = []
 for idx in range(plaza_start, get_child_count()):
  plaza_nodes.append(get_child(idx))
 _apply_atrium_surfaces(plaza_nodes)
 # Dress Atrium perimeter with sculptural columns and suspended ceiling luminaires.
 var art_kit = preload("res://art_model.gd")
 for col_pos in [Vector3(-19.2,0.0,12.0),Vector3(-19.2,0.0,-12.0),Vector3(19.2,0.0,12.0),Vector3(19.2,0.0,6.0),Vector3(19.2,0.0,0.0),Vector3(19.2,0.0,-6.0),Vector3(19.2,0.0,-12.0)]:
  var pillar: Node3D = art_kit.load_scene("atrium_pillar")
  if pillar:
   pillar.position = col_pos
   pillar.rotation.y = PI*0.5
   add_child(pillar)
 for fx in [-12.0,0.0,12.0]:
  for fz in [-6.0,6.0]:
   var lamp: Node3D = art_kit.load_scene("atrium_light_fixture")
   if lamp:
    lamp.position = Vector3(fx,14.3,fz)
    add_child(lamp)
 _dress_atrium_props(art_kit)

func _place_art(art_kit, id: String, pos: Vector3, yaw := 0.0, col_size := Vector3.ZERO, col_offset := Vector3.ZERO) -> Node3D:
 var node: Node3D = art_kit.load_scene(id)
 if node == null:
  return null
 node.position = pos
 node.rotation.y = yaw
 add_child(node)
 if col_size != Vector3.ZERO:
  _add_col_box(pos + col_offset, col_size)
 return node

func _play_idle_anim(node: Node3D):
 if node == null:
  return
 var players := node.find_children("*","AnimationPlayer",true,false)
 if players.is_empty():
  return
 var ap := players[0] as AnimationPlayer
 for candidate in ["Idle","idle","Talk"]:
  if ap.has_animation(candidate):
   var anim := ap.get_animation(candidate)
   if anim:
    anim.loop_mode = Animation.LOOP_LINEAR
   ap.play(candidate)
   return

func _dress_atrium_props(art_kit):
 # Atrium hero furnishings & landmarks
 _place_art(art_kit,"holo_starmap_table",Vector3(3.6,0.0,-2.5),0.0,Vector3(2.55,1.0,2.55),Vector3(0.0,0.5,0.0))
 _place_art(art_kit,"atrium_reception_desk",Vector3(-9.6,0.0,2.2),PI*0.85,Vector3(3.6,1.1,1.2),Vector3(0.0,0.55,0.0))
 _place_art(art_kit,"atrium_bench",Vector3(-4.2,0.0,-7.4),0.0,Vector3(2.4,0.65,0.6),Vector3(0.0,0.32,0.0))
 _place_art(art_kit,"atrium_bench",Vector3(3.4,0.0,-7.4),0.0,Vector3(2.4,0.65,0.6),Vector3(0.0,0.32,0.0))
 _place_art(art_kit,"info_kiosk",Vector3(5.6,0.0,8.2),-PI*0.75,Vector3(0.9,1.9,0.9),Vector3(0.0,0.95,0.0))
 _place_art(art_kit,"info_kiosk",Vector3(16.6,0.0,6.2),-PI*0.5,Vector3(0.9,1.9,0.9),Vector3(0.0,0.95,0.0))
 _place_art(art_kit,"atrium_planter",Vector3(-13.8,0.0,-8.6),0.4,Vector3(2.2,1.1,2.2),Vector3(0.0,0.55,0.0))
 _place_art(art_kit,"atrium_planter",Vector3(-13.8,0.0,9.2),-0.5,Vector3(2.2,1.1,2.2),Vector3(0.0,0.55,0.0))
 # Sleek wayfinding wall signage frames
 _place_art(art_kit,"wall_signage_frame",Vector3(19.72,2.85,9.0),-PI*0.5)
 _place_art(art_kit,"wall_signage_frame",Vector3(0.0,4.65,14.55),PI)
 # Research Lab medical/cryo pods
 _place_art(art_kit,"med_bay_pod",Vector3(38.0,0.0,8.2),PI*0.5,Vector3(2.3,1.0,1.2),Vector3(0.0,0.5,0.0))
 _place_art(art_kit,"med_bay_pod",Vector3(41.6,0.0,8.2),PI*0.5,Vector3(2.3,1.0,1.2),Vector3(0.0,0.5,0.0))
 # Note: crew_engineer, crew_security, and crew_scientist are now spawned & driven by game/residents.gd

func _add_col_box(at: Vector3, size: Vector3):
 var body := StaticBody3D.new()
 body.collision_layer = 1
 body.collision_mask = 0
 var col := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size = size
 col.shape = shape
 body.add_child(col)
 add_child(body)
 body.position = at

func _add_corridor_segment(at: Vector3):
 var scene := preload("res://art_model.gd").load_scene("corridor_bay")
 if scene:
  scene.position = at
  scene.rotation.y = PI*0.5
  add_child(scene)
 else:
  part(self,at+Vector3(0,-0.1,0),Vector3(4.0,0.2,3.8),DARK)
  part(self,at+Vector3(0,3.28,0),Vector3(4.0,0.18,3.8),BLUE)
  part(self,at+Vector3(0,1.6,1.8),Vector3(4.0,3.2,0.18),PEARL)
  part(self,at+Vector3(0,1.6,-1.8),Vector3(4.0,3.2,0.18),PEARL)
 _add_col_box(at+Vector3(0,-0.1,0),Vector3(4.0,0.2,3.8))
 _add_col_box(at+Vector3(0,3.28,0),Vector3(4.0,0.18,3.8))
 _add_col_box(at+Vector3(0,1.6,1.8),Vector3(4.0,3.2,0.18))
 _add_col_box(at+Vector3(0,1.6,-1.8),Vector3(4.0,3.2,0.18))

func _add_lab_light(at: Vector3, energy := 3.2, rng := 14.0):
 var light := OmniLight3D.new()
 add_child(light)
 light.position = at
 light.omni_range = rng
 light.light_color = Color("d8f0ff")
 light.light_energy = energy
 return light

func build_east_wing():
 for bx in [22.0,26.0,30.0]:
  _add_corridor_segment(Vector3(bx,0.0,9.0))
 _add_lab_light(Vector3(23.5,2.7,9.0),2.6,11.0)
 _add_lab_light(Vector3(28.5,2.7,9.0),2.6,11.0)
 for bx in [22.0,26.0,30.0]:
  _add_corridor_segment(Vector3(bx,4.0,-9.0))
 _add_lab_light(Vector3(23.5,6.7,-9.0),2.6,11.0)
 _add_lab_light(Vector3(28.5,6.7,-9.0),2.6,11.0)
 solid(Vector3(40.0,-0.2,0.0),Vector3(16.0,0.4,24.0),PEARL)
 solid(Vector3(40.0,7.6,0.0),Vector3(16.0,0.4,24.0),DARK)
 solid(Vector3(48.0,3.7,-9.65),Vector3(0.4,7.4,4.7),PEARL)
 solid(Vector3(48.0,3.7,4.15),Vector3(0.4,7.4,15.7),PEARL)
 solid(Vector3(48.0,5.3,-5.5),Vector3(0.4,4.2,3.6),PEARL)
 sign_at(Vector3(47.6,3.55,-5.5),"DYNAMICS CHAMBER  /  05",-PI/2)
 solid(Vector3(40.0,3.7,12.0),Vector3(16.0,7.4,0.4),BLUE)
 solid(Vector3(40.0,3.7,-12.0),Vector3(16.0,7.4,0.4),BLUE)
 solid(Vector3(32.0,3.7,11.4),Vector3(0.4,7.4,1.2),PEARL)
 solid(Vector3(32.0,3.7,0.0),Vector3(0.4,7.4,14.4),PEARL)
 solid(Vector3(32.0,3.7,-11.4),Vector3(0.4,7.4,1.2),PEARL)
 solid(Vector3(32.0,5.3,9.0),Vector3(0.4,4.2,3.6),PEARL)
 solid(Vector3(32.0,2.0,-9.0),Vector3(0.4,4.0,3.6),PEARL)
 solid(Vector3(32.0,7.3,-9.0),Vector3(0.4,0.2,3.6),PEARL)
 sign_at(Vector3(32.35,3.55,9.0),"CORRIDOR  /  ATRIUM",PI/2)
 sign_at(Vector3(32.35,7.05,-9.0),"UPPER PASSAGE  /  GALLERY",PI/2)
 sign_at(Vector3(47.6,5.2,0.0),"RESEARCH LAB  /  03",-PI/2)
 solid(Vector3(38.0,3.95,-9.0),Vector3(12.0,0.1,6.0),PEARL)
 solid(Vector3(36.0,4.55,-6.0),Vector3(8.0,1.1,0.18),BLUE)
 solid(Vector3(44.0,4.55,-9.0),Vector3(0.18,1.1,6.0),BLUE)
 for i in 20:
  var h := (i+1)*RISER
  solid(Vector3(42.0,h/2,3.75-i*0.5),Vector3(3.2,h,0.5),PEARL)
  part(self,Vector3(42.0,h-0.034,4.0-i*0.5),Vector3(3.2,0.065,0.016),COPPER)
 var art_loader = preload("res://art_model.gd")
 for bp in [Vector3(37.5,0.0,2.5),Vector3(37.5,0.0,-2.5)]:
  var bench: Node3D = art_loader.load_scene("lab_bench")
  if bench:
   bench.position = bp
   add_child(bench)
  else:
   part(self,bp+Vector3(0,0.48,0),Vector3(2.4,0.96,0.9),DARK)
  _add_col_box(bp+Vector3(0,0.63,0),Vector3(2.4,1.26,0.91))
 for pp in [Vector3(45.2,0.0,6.5),Vector3(45.2,0.0,0.5)]:
  var pod: Node3D = art_loader.load_scene("containment_pod")
  if pod:
   pod.position = pp
   add_child(pod)
  else:
   part(self,pp+Vector3(0,1.2,0),Vector3(1.5,2.4,1.5),BLUE)
  var pbody := StaticBody3D.new()
  pbody.collision_layer = 1
  pbody.collision_mask = 0
  var pcol := CollisionShape3D.new()
  var pcyl := CylinderShape3D.new()
  pcyl.radius = 0.78
  pcyl.height = 2.4
  pcol.shape = pcyl
  pcol.position.y = 1.2
  pbody.add_child(pcol)
  add_child(pbody)
  pbody.position = pp
 _add_lab_light(Vector3(37.5,6.2,6.0),3.8,16.0)
 _add_lab_light(Vector3(43.0,6.2,-2.0),3.8,16.0)
 _add_lab_light(Vector3(36.0,6.5,-9.0),2.8,12.0)

var soundscape := preload("res://station_sound.gd").new()
var station := preload("res://station_state.gd").new()
var terminal := preload("res://station_terminal.gd").new()
var touch_ui
var map_enabled := true
static var restarting := false
static var carried_profile

const MEDKIT_MAX := 4
var vitality = preload("res://vitality.gd").new()
var medkits := 2
var supplies := preload("res://supplies.gd").new()
var doors := preload("res://station_doors.gd").new()
var station_nav := preload("res://station_nav.gd").new()
var world_prompt := preload("res://world_prompt.gd").new()
var physics_chamber

func on_hurt(actor: Node3D, amount: float, cause: String):
 if recorder:
  recorder.record({"event":"injury","actor":vitality.actor_key(actor),"amount":amount,"cause":cause,"hp":vitality.health(actor)})
 if actor==pilot:
  station.note("Lost %.1f HP    %s"%[amount,cause])
  if vitality.down(pilot):
   show_recovery.call_deferred()

func show_recovery():
 if not is_inside_tree() or not vitality.down(pilot):
  return
 end_breach("Pilot incapacitated")
 held = null
 gripping = false
 orbit = false
 if residents:
  residents.cancel()
 terminal.open("Recovery")

func _display_prefs_path() -> String:
 return "user://test-station-display.cfg" if ("--test-controls" in OS.get_cmdline_user_args() or OS.get_cmdline_args().has("--script")) else "user://station-display.cfg"

func _default_graphics_prefs() -> Dictionary:
 return {
  "preset": "balanced",
  "msaa": 1,
  "render_scale": 0.90,
  "shadows": "orbital",
 }

var graphics_prefs := {
 "preset": "balanced",
 "msaa": 1,
 "render_scale": 0.90,
 "shadows": "orbital",
}
var perf_hud_enabled := false
var perf_bench = null
var last_bench_summary := ""

func _infer_graphics_preset(gfx: Dictionary) -> String:
 var msaa := int(gfx.get("msaa", 1))
 var rscale := float(gfx.get("render_scale", 0.90))
 var sh: String = str(gfx.get("shadows", "orbital"))
 if msaa == 0 and absf(rscale - 0.80) < 0.02 and sh == "standard":
  return "performance"
 if msaa == 1 and absf(rscale - 0.90) < 0.02 and sh == "orbital":
  return "balanced"
 if msaa == 2 and absf(rscale - 1.00) < 0.02 and sh == "orbital":
  return "high"
 return "custom"

func load_display_prefs():
 graphics_prefs = _default_graphics_prefs()
 var prefs := ConfigFile.new()
 if prefs.load(_display_prefs_path()) == OK:
  map_enabled = bool(prefs.get_value("hud", "map", true))
  perf_hud_enabled = bool(prefs.get_value("hud", "perf_hud", false))
  graphics_prefs["msaa"] = clampi(int(prefs.get_value("graphics", "msaa", 1)), 0, 2)
  graphics_prefs["render_scale"] = clampf(float(prefs.get_value("graphics", "render_scale", 0.90)), 0.75, 1.0)
  var sh: String = str(prefs.get_value("graphics", "shadows", "orbital"))
  graphics_prefs["shadows"] = sh if sh in ["off", "standard", "orbital"] else "orbital"
  var pr: String = str(prefs.get_value("graphics", "preset", _infer_graphics_preset(graphics_prefs)))
  graphics_prefs["preset"] = pr if pr in ["performance", "balanced", "high", "custom"] else _infer_graphics_preset(graphics_prefs)
 apply_graphics_settings()

func save_display_prefs() -> bool:
 var cfg := ConfigFile.new()
 cfg.set_value("hud", "map", map_enabled)
 cfg.set_value("hud", "perf_hud", perf_hud_enabled)
 for k in graphics_prefs:
  cfg.set_value("graphics", String(k), graphics_prefs[k])
 return cfg.save(_display_prefs_path()) == OK

func set_graphics_preset(preset: String, persist := true) -> void:
 match preset:
  "performance":
   graphics_prefs = {"preset": "performance", "msaa": 0, "render_scale": 0.80, "shadows": "standard"}
  "high":
   graphics_prefs = {"preset": "high", "msaa": 2, "render_scale": 1.00, "shadows": "orbital"}
  _:
   graphics_prefs = {"preset": "balanced", "msaa": 1, "render_scale": 0.90, "shadows": "orbital"}
 apply_graphics_settings()
 if persist:
  save_display_prefs()

func set_graphics_option(key: String, value: Variant, persist := true) -> void:
 match key:
  "msaa":
   graphics_prefs["msaa"] = clampi(int(value), 0, 2)
  "render_scale":
   graphics_prefs["render_scale"] = clampf(snappedf(float(value), 0.05), 0.75, 1.0)
  "shadows":
   var sh: String = str(value)
   graphics_prefs["shadows"] = sh if sh in ["off", "standard", "orbital"] else "orbital"
  _:
   return
 graphics_prefs["preset"] = _infer_graphics_preset(graphics_prefs)
 apply_graphics_settings()
 if persist:
  save_display_prefs()

func apply_graphics_settings() -> void:
 var vp := get_viewport()
 if vp != null:
  var msaa_idx := clampi(int(graphics_prefs.get("msaa", 1)), 0, 2)
  vp.msaa_3d = Viewport.MSAA_DISABLED if msaa_idx == 0 else (Viewport.MSAA_2X if msaa_idx == 1 else Viewport.MSAA_4X)
  vp.scaling_3d_scale = clampf(float(graphics_prefs.get("render_scale", 0.90)), 0.65, 1.0)
 var sh: String = str(graphics_prefs.get("shadows", "orbital"))
 if is_instance_valid(plaza_sun):
  plaza_sun.shadow_enabled = (sh != "off")
  plaza_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if sh == "orbital" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
  plaza_sun.directional_shadow_max_distance = 75.0 if sh == "orbital" else 55.0
 if in_shuttle_dock() and shuttle_dock.has_method("apply_graphics_settings"):
  shuttle_dock.apply_graphics_settings(graphics_prefs)

func toggle_perf_hud() -> void:
 perf_hud_enabled = not perf_hud_enabled
 if perf_bench != null:
  perf_bench.set_hud_visible(perf_hud_enabled)
 save_display_prefs()

func run_graphics_benchmark(fast_mode := false) -> bool:
 if perf_bench == null:
  return false
 return perf_bench.start(fast_mode)

func _check_startup_benchmark() -> void:
 for _i in 15:
  await get_tree().process_frame
 var uargs := OS.get_cmdline_user_args()
 var flag_path := "user://run-bench.flag"
 var has_flag := FileAccess.file_exists(flag_path)
 if has_flag:
  DirAccess.remove_absolute(ProjectSettings.globalize_path(flag_path))
 if "--bench" in uargs or has_flag:
  run_graphics_benchmark("--bench-fast" in uargs)

func _on_shuttle_settings_requested(force_state: int) -> void:
 if not is_instance_valid(terminal):
  return
 if force_state == 0:
  if terminal.page != "":
   terminal.close()
 elif force_state == 1 or terminal.page == "":
  terminal.section = "Shuttle flight"
  terminal.open("Settings")
 else:
  terminal.close()

func _ready():
 station.game = self
 if carried_profile:
  station.stats = carried_profile.stats
  station.threads = carried_profile.threads
  station.journal = carried_profile.journal
  station.tracked = carried_profile.tracked
  carried_profile = null
 if scene_file_path=="res://atrium.tscn":
  boots = false
 super()
 if scene_file_path=="res://atrium.tscn":
  arrive(true)
 else:
  info("Turn around and walk through the dock to reach the atrium.")

 if touch_mode:
  touch_ui = get_child(-1)
  hud.add_theme_font_size_override("font_size",16)
 hud.position.x = 230
 load_display_prefs()
 vitality.name = "Vitality"
 vitality.hurt.connect(on_hurt)
 add_child(vitality)
 move_child(vitality,0)
 supplies.name = "Supplies"
 add_child(supplies)
 move_child(supplies,0)
 doors.name = "Doors"
 add_child(doors)
 move_child(doors,0)
 station_systems = preload("res://station_systems.gd").new()
 station_systems.name = "StationSystems"
 add_child(station_systems)
 move_child(station_systems,0)
 world_prompt.name = "WorldPrompt"
 add_child(world_prompt)
 move_child(world_prompt,0)
 add_child(soundscape)
 move_child(soundscape,0)
 add_child(terminal)
 move_child(terminal,0)
 perf_bench = preload("res://perf_bench.gd").new()
 perf_bench.name = "PerfBench"
 perf_bench.game = self
 perf_bench.set_hud_visible(perf_hud_enabled)
 add_child(perf_bench)
 move_child(perf_bench,0)
 call_deferred("_check_startup_benchmark")
 if not test_mode and not OS.get_cmdline_args().has("--script") and not restarting:
  terminal.startup = true
  terminal.open("Start")
 else:
  station.live = restarting and not OS.get_cmdline_args().has("--script")
 if restarting:
  supplies.spawn_initial_drops()
 restarting = false
 if carried_recorder:
  recorder = carried_recorder
  carried_recorder = null
  recorder.game = self
  recorder.transferring = false
  add_child(recorder)
  recorder.record({"event":"scene_restart"})
 elif Recorder.armed() and DirAccess.remove_absolute(ProjectSettings.globalize_path(Recorder.TOKEN))==OK:
  toggle_recording()

const Recorder = preload("res://breach_recorder.gd")
var recorder
static var carried_recorder

func toggle_recording():
 if recorder:
  recorder.finish("manual stop")
  recorder.queue_free()
  recorder = null
  info("Recording saved")
 elif OS.is_debug_build():
  var capture := Recorder.new()
  if not capture.begin(self):
   capture.free()
   info("Cannot open recording")
   return
  recorder = capture
  add_child(recorder)
  info("Recording gameplay")
  if breach:
   recorder.encounter("attack_in_progress")

func set_gravity(index: int):
 var old := gravity_index
 super(index)
 if supplies and gravity_index!=old:
  supplies.on_gravity_changed(old,gravity_index)
 if gravity_index!=old:
  station.note("Gravity changed to "+WORLDS[gravity_index])
 if recorder and gravity_index!=old:
  recorder.gravity_changed(old)

func in_atrium() -> bool:
 return pilot.position.z>=14

func arrive(plaza: bool):
 pilot.position = DOCK*Vector3(0,.05,13) if plaza else Vector3(0,.05,9)
 pilot.rotation = Vector3(0,PI if plaza else 0.0,0)
 pilot.velocity = Vector3.ZERO
 reset_posture_and_traversal()
 head.rotation = Vector3.ZERO
 orbit = false
 equip(2 if plaza else 0)
 info("Pip is ahead. Look left for Anya and the skitter by the planter." if plaza and residents else "Walk through the dock to change rooms.")

func use_medkit() -> bool:
 if vitality.down(pilot):
  info("Cannot use first aid while incapacitated")
  return false
 if medkits<=0:
  info("No medkits left")
  return false
 if vitality.health(pilot)>=vitality.MAX_HEALTH:
  info("Health full")
  return false
 medkits -= 1
 vitality.heal(pilot,50.0)
 station.note("Used first aid")
 soundscape.cue("Objects","lift",pilot.global_position,-5.0,1.15)
 info("First aid   %d / 100 HP"%ceili(vitality.health(pilot)))
 return true

const SHUTTLE_DOCK_ORIGIN := Vector3(0.0, 0.0, 500.0)
var shuttle_dock
var selected_ship_id := "shuttle"
var selected_turret_id := "ship_autocannon"
var dock_return_state := {}
var cockpit_ui_state := {}
var restoring_shuttle := false

func in_shuttle_dock() -> bool:
 return shuttle_dock != null and is_instance_valid(shuttle_dock)

func _flight_prefs_path() -> String:
 return "user://test-flight-controls.cfg" if ("--test-controls" in OS.get_cmdline_user_args() or OS.get_cmdline_args().has("--script")) else "user://flight-controls-v1.cfg"

func _flash_teleport():
 var layer := CanvasLayer.new()
 layer.layer = 30
 var rect := ColorRect.new()
 rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
 rect.color = Color(0.32, 0.90, 1.0, 0.55)
 layer.add_child(rect)
 get_tree().root.add_child(layer)
 var tw := rect.create_tween()
 tw.tween_property(rect, "color:a", 0.0, 0.42)
 tw.tween_callback(layer.queue_free)

func _on_shuttle_flight_mode_changed(_mode: int):
 if not restoring_shuttle and is_inside_tree():
  station.save()

func enter_shuttle_dock(from_save := false) -> bool:
 if in_shuttle_dock():
  return false
 if not from_save:
  if not in_atrium() or held or hands_busy() or breach != null or vitality.down(pilot):
   info("Enter the Atrium with hands free before travelling to Shuttle Dock.")
   return false
  if residents and residents.chat and residents.chat.visible:
   return false
  if terminal and terminal.page != "":
   return false
 dock_return_state = {
  "pilot_transform": pilot.global_transform,
  "pilot_velocity": pilot.velocity,
  "pilot_motion_mode": pilot.motion_mode,
  "head_rotation": head.rotation,
  "camera_far": camera.far,
  "plaza_environment": plaza_env.environment if is_instance_valid(plaza_env) else null,
  "plaza_sun_visible": plaza_sun.visible if is_instance_valid(plaza_sun) else true,
  "hidden_world_nodes": [],
 }
 var hidden_nodes: Array = dock_return_state["hidden_world_nodes"]
 for child in get_children():
  if child is Node3D and child != pilot and child != camera and child != plaza_sun and (child as Node3D).visible:
   hidden_nodes.append(child)
   (child as Node3D).visible = false
 var dock = preload("res://shuttle_dock.gd").new()
 dock.embedded = true
 dock.position = SHUTTLE_DOCK_ORIGIN
 dock.touch_mode = touch_mode
 if api_settings and api_settings.get("audio"):
  dock.voice_coach = api_settings.audio
 dock.bind_operator(pilot, camera)
 dock.return_requested.connect(return_from_shuttle_dock)
 dock.board_changed.connect(_on_shuttle_board_changed)
 dock.save_requested.connect(save_shuttle_flight)
 shuttle_dock = dock
 get_tree().root.add_child(dock)
 dock.select_ship(selected_ship_id, true)
 dock.select_turret(selected_turret_id)
 if is_instance_valid(dock.encounters) and dock.encounters.has_signal("dropship_intercepted"):
  dock.encounters.dropship_intercepted.connect(_on_orbital_dropship_intercepted)
 if dock.shuttle and dock.shuttle.has_signal("flight_mode_changed"):
  dock.shuttle.flight_mode_changed.connect(_on_shuttle_flight_mode_changed)
 if dock.shuttle:
  dock.shuttle.external_settings_handler = true
  if dock.shuttle.has_signal("settings_requested"):
   dock.shuttle.settings_requested.connect(_on_shuttle_settings_requested)
 dock.apply_graphics_settings(graphics_prefs)
 if is_instance_valid(plaza_env):
  plaza_env.environment = dock.build_space_environment()
 if is_instance_valid(plaza_sun):
  plaza_sun.visible = false
 camera.far = 3000.0
 pilot.global_position = dock.to_global(Vector3(0.0, 0.05, 16.0))
 pilot.rotation = Vector3.ZERO
 pilot.velocity = Vector3.ZERO
 head.rotation = Vector3.ZERO
 reset_posture_and_traversal()
 if touch_ui:
  touch_ui.release_all()
 station.previous = Vector3.INF
 if not from_save:
  if soundscape:
   soundscape.cue("Objects", "lift", pilot.global_position, -6.0, 1.35)
  _flash_teleport()
  station.save()
 info("Shuttle Dock  /  Walk to the shuttle or return arch")
 return true

func save_shuttle_flight() -> bool:
 var ok: bool = checkpoint.save_game(self, false)
 if ok:
  checkpoint.save_game(self, true)
 if in_shuttle_dock():
  shuttle_dock.input_hint = "Flight saved." if ok else "Could not save flight."
  shuttle_dock._refresh_ui()
 return ok

func shuttle_save_snapshot() -> Dictionary:
 if not in_shuttle_dock() or shuttle_dock.shuttle == null:
  return {}
 var snap := {
  "in_dock": true,
  "boarded": bool(shuttle_dock.boarded),
  "dock_pilot_local_pos": shuttle_dock.to_local(pilot.global_position),
  "dock_pilot_yaw": float(pilot.rotation.y),
  "dock_head_rot": head.rotation,
  "flight": shuttle_dock.shuttle.snapshot(),
  "flight_assist": bool(shuttle_dock.shuttle.flight_assist),
  "bay_door_open": float(shuttle_dock.bay_door_open),
  "ship_id": str(shuttle_dock.active_ship_id),
  "turret_id": str(shuttle_dock.active_turret_id),
 }
 if is_instance_valid(shuttle_dock.course):
  snap["course"] = shuttle_dock.course.snapshot()
 return snap

func _is_finite_vec3(v: Variant) -> bool:
 return v is Vector3 and is_finite(v.x) and is_finite(v.y) and is_finite(v.z)

func valid_shuttle_save(data: Variant) -> bool:
 if not data is Dictionary or not data.has_all(["in_dock", "boarded", "flight"]):
  return false
 if not (data.in_dock is bool) or not (data.boarded is bool):
  return false
 if not bool(data.in_dock):
  return true
 if data.has("dock_pilot_local_pos") and not _is_finite_vec3(data.dock_pilot_local_pos):
  return false
 if data.has("dock_pilot_yaw") and not ((data.dock_pilot_yaw is float or data.dock_pilot_yaw is int) and is_finite(float(data.dock_pilot_yaw))):
  return false
 if data.has("dock_head_rot") and not _is_finite_vec3(data.dock_head_rot):
  return false
 if data.has("flight_assist") and not (data.flight_assist is bool):
  return false
 if data.has("bay_door_open") and not ((data.bay_door_open is float or data.bay_door_open is int) and is_finite(float(data.bay_door_open))):
  return false
 if data.has("course") and not (data.course is Dictionary):
  return false
 var sc = preload("res://ship_catalog.gd")
 if data.has("ship_id") and (not (data.ship_id is String) or not sc.has_ship(data.ship_id)):
  return false
 if data.has("turret_id") and (not (data.turret_id is String) or not sc.has_turret(data.turret_id)):
  return false
 if in_shuttle_dock() and shuttle_dock.shuttle != null:
  return bool(shuttle_dock.shuttle.valid(data.flight))
 var checker = preload("res://shuttle_flight.gd").new()
 var ok: bool = bool(checker.valid(data.flight))
 checker.free()
 return ok

func restore_shuttle_save(data: Dictionary) -> bool:
 restoring_shuttle = true
 if not bool(data.get("in_dock", false)):
  if in_shuttle_dock():
   return_from_shuttle_dock()
  restoring_shuttle = false
  return true
 if not in_shuttle_dock():
  if not enter_shuttle_dock(true):
   restoring_shuttle = false
   return false
 var sc = preload("res://ship_catalog.gd")
 if data.has("ship_id") and sc.has_ship(str(data.ship_id)):
  selected_ship_id = str(data.ship_id)
  shuttle_dock.select_ship(selected_ship_id, true)
 if data.has("turret_id") and sc.has_turret(str(data.turret_id)):
  selected_turret_id = str(data.turret_id)
  shuttle_dock.select_turret(selected_turret_id)
 if not shuttle_dock.shuttle.restore(data.flight):
  restoring_shuttle = false
  return false
 if shuttle_dock.shuttle.flight_mode == 1:
  var lp: Vector3 = shuttle_dock.to_local(shuttle_dock.shuttle.global_position)
  if lp.z > -24.5 and lp.z < 24.5 and (absf(lp.x) > 5.0 or lp.y < 0.2 or lp.y > 4.6 or lp.z > 13.5):
   shuttle_dock.shuttle.global_position = shuttle_dock.to_global(Vector3(clampf(lp.x, -4.0, 4.0), clampf(lp.y, 1.4, 3.8), clampf(lp.z, -24.0, 12.0)))
   shuttle_dock.shuttle.linear_velocity = Vector3.ZERO
   shuttle_dock.shuttle.angular_velocity = Vector3.ZERO
 if data.has("flight_assist"):
  shuttle_dock.shuttle.flight_assist = bool(data.flight_assist)
  shuttle_dock.shuttle.control_prefs["flight_assist"] = bool(data.flight_assist)
  shuttle_dock.shuttle._refresh_readout()
 var target_open: float = 1.0 if int(shuttle_dock.shuttle.flight_mode) == 1 else 0.0
 shuttle_dock.bay_doors_target = target_open
 shuttle_dock.bay_door_open = clampf(float(data.get("bay_door_open", target_open)), 0.0, 1.0)
 shuttle_dock._apply_bay_doors()
 if data.has("course") and data.course is Dictionary and is_instance_valid(shuttle_dock.course):
  shuttle_dock.course.restore(data.course)
 if bool(data.get("boarded", false)):
  shuttle_dock.board_from_save()
 else:
  if shuttle_dock.boarded:
   shuttle_dock.exit_shuttle()
  if data.has("dock_pilot_local_pos") and _is_finite_vec3(data.dock_pilot_local_pos):
   pilot.global_position = shuttle_dock.to_global(data.dock_pilot_local_pos)
  if data.has("dock_pilot_yaw"):
   pilot.rotation = Vector3(0.0, float(data.dock_pilot_yaw), 0.0)
  if data.has("dock_head_rot") and _is_finite_vec3(data.dock_head_rot):
   head.rotation = data.dock_head_rot
  pilot.velocity = Vector3.ZERO
  reset_posture_and_traversal()
 restoring_shuttle = false
 return true

var _flight_prefs_cache := {}

func _default_flight_prefs() -> Dictionary:
 return {
  "invert_forward": false,
  "invert_strafe": false,
  "invert_vertical": false,
  "invert_pitch": false,
  "invert_yaw": false,
  "invert_roll": false,
  "thrust_scale": 1.0,
  "rotation_scale": 1.0,
  "rotation_damping": 0.5,
  "voice_tutorial": true,
  "propulsion_mode": "cruise",
  "flight_assist": false,
  "hud_view": "tactical",
  "camera_view": "cockpit",
 }

func flight_settings_dict() -> Dictionary:
 if in_shuttle_dock() and shuttle_dock.shuttle != null:
  return shuttle_dock.shuttle.control_prefs.duplicate(true)
 var prefs := _default_flight_prefs()
 var cfg := ConfigFile.new()
 if cfg.load(_flight_prefs_path()) == OK:
  for key in ["invert_forward", "invert_strafe", "invert_vertical", "invert_pitch", "invert_yaw", "invert_roll", "flight_assist"]:
   prefs[key] = bool(cfg.get_value("flight", key, false))
  prefs["thrust_scale"] = clampf(float(cfg.get_value("flight", "thrust_scale", 1.0)), 0.5, 1.5)
  prefs["rotation_scale"] = clampf(float(cfg.get_value("flight", "rotation_scale", 1.0)), 0.20, 1.5)
  prefs["rotation_damping"] = clampf(float(cfg.get_value("flight", "rotation_damping", 0.5)), 0.0, 1.0)
  prefs["voice_tutorial"] = bool(cfg.get_value("flight", "voice_tutorial", true))
  var pm: String = str(cfg.get_value("flight", "propulsion_mode", "cruise"))
  prefs["propulsion_mode"] = pm if pm in ["cruise", "coupled", "newtonian"] else "cruise"
  var hv: String = str(cfg.get_value("flight", "hud_view", "tactical"))
  prefs["hud_view"] = hv if hv in ["tactical", "classic", "minimal"] else "tactical"
  var cv: String = str(cfg.get_value("flight", "camera_view", "cockpit"))
  prefs["camera_view"] = cv if cv in ["cockpit", "chase"] else "cockpit"
 for key in _flight_prefs_cache:
  prefs[key] = _flight_prefs_cache[key]
 return prefs

func set_flight_setting(key: String, value: Variant, persist := true) -> void:
 if in_shuttle_dock() and shuttle_dock.shuttle != null:
  shuttle_dock.shuttle.set_control_pref(key, value, persist)
  return
 var normalized: Variant = value
 if key == "thrust_scale":
  normalized = clampf(snappedf(float(value), 0.05), 0.50, 1.50)
 elif key == "rotation_scale":
  normalized = clampf(snappedf(float(value), 0.05), 0.20, 1.50)
 elif key == "rotation_damping":
  normalized = clampf(snappedf(float(value), 0.05), 0.00, 1.00)
 elif key == "propulsion_mode":
  var pm: String = str(value)
  normalized = pm if pm in ["cruise", "coupled", "newtonian"] else "cruise"
 elif key == "hud_view":
  var hv: String = str(value)
  normalized = hv if hv in ["tactical", "classic", "minimal"] else "tactical"
 elif key == "camera_view":
  var cv: String = str(value)
  normalized = cv if cv in ["cockpit", "chase"] else "cockpit"
 elif key in ["invert_forward", "invert_strafe", "invert_vertical", "invert_pitch", "invert_yaw", "invert_roll", "voice_tutorial", "flight_assist"]:
  normalized = bool(value)
 else:
  return
 _flight_prefs_cache[key] = normalized
 if not persist:
  return
 var cfg := ConfigFile.new()
 var path := _flight_prefs_path()
 cfg.load(path)
 var prefs := flight_settings_dict()
 for k in prefs:
  cfg.set_value("flight", String(k), prefs[k])
 cfg.save(path)
 _flight_prefs_cache.clear()

func reset_flight_settings() -> void:
 if in_shuttle_dock() and shuttle_dock.shuttle != null:
  shuttle_dock.shuttle.reset_control_prefs()
  return
 var cfg := ConfigFile.new()
 var path := _flight_prefs_path()
 cfg.load(path)
 var prefs := _default_flight_prefs()
 for k in prefs:
  cfg.set_value("flight", String(k), prefs[k])
 cfg.save(path)
 _flight_prefs_cache.clear()

func settings_snapshot() -> Dictionary:
 var snap := {"display": {"map_enabled": map_enabled, "graphics": graphics_prefs.duplicate(true)}}
 if in_shuttle_dock() and shuttle_dock.shuttle != null:
  snap["flight"] = shuttle_dock.shuttle.snapshot_control_settings()
 else:
  var cfg := ConfigFile.new()
  var fprefs := _default_flight_prefs()
  var flayout := {}
  var fswap := false
  if cfg.load(_flight_prefs_path()) == OK:
   for key in ["invert_forward", "invert_strafe", "invert_vertical", "invert_pitch", "invert_yaw", "invert_roll", "flight_assist"]:
    fprefs[key] = bool(cfg.get_value("flight", key, false))
   fprefs["thrust_scale"] = clampf(float(cfg.get_value("flight", "thrust_scale", 1.0)), 0.5, 1.5)
   fprefs["rotation_scale"] = clampf(float(cfg.get_value("flight", "rotation_scale", 1.0)), 0.20, 1.5)
   fprefs["rotation_damping"] = clampf(float(cfg.get_value("flight", "rotation_damping", 0.5)), 0.0, 1.0)
   fprefs["voice_tutorial"] = bool(cfg.get_value("flight", "voice_tutorial", true))
   var pm: String = str(cfg.get_value("flight", "propulsion_mode", "cruise"))
   fprefs["propulsion_mode"] = pm if pm in ["cruise", "coupled", "newtonian"] else "cruise"
   var hv: String = str(cfg.get_value("flight", "hud_view", "tactical"))
   fprefs["hud_view"] = hv if hv in ["tactical", "classic", "minimal"] else "tactical"
   var cv: String = str(cfg.get_value("flight", "camera_view", "cockpit"))
   fprefs["camera_view"] = cv if cv in ["cockpit", "chase"] else "cockpit"
   fswap = bool(cfg.get_value("flight", "swap_pads", false))
   if cfg.has_section("layout"):
    for key in cfg.get_section_keys("layout"):
     var val: Variant = cfg.get_value("layout", key)
     if val is Vector2 and is_finite(val.x) and is_finite(val.y):
      flayout[String(key)] = val
  for key in _flight_prefs_cache:
   fprefs[key] = _flight_prefs_cache[key]
  snap["flight"] = {"control_prefs": fprefs, "swap_pads": fswap, "control_layout": flayout}
 if touch_ui != null:
  snap["touch"] = {
   "sensitivity": float(touch_ui.sensitivity),
   "opacity": float(touch_ui.opacity),
   "toggle_sprint": bool(touch_ui.toggle_sprint),
   "layout": touch_ui.layout.duplicate(true),
  }
 if soundscape != null:
  snap["sound"] = soundscape.levels.duplicate(true)
 return snap

func restore_settings(data: Dictionary, persist_to_cfg := true) -> void:
 if data.has("display") and data.display is Dictionary:
  map_enabled = bool(data.display.get("map_enabled", map_enabled))
  if data.display.has("graphics") and data.display.graphics is Dictionary:
   var gd: Dictionary = data.display.graphics
   graphics_prefs["msaa"] = clampi(int(gd.get("msaa", graphics_prefs.get("msaa", 1))), 0, 2)
   graphics_prefs["render_scale"] = clampf(float(gd.get("render_scale", graphics_prefs.get("render_scale", 0.90))), 0.75, 1.0)
   var sh: String = str(gd.get("shadows", graphics_prefs.get("shadows", "orbital")))
   graphics_prefs["shadows"] = sh if sh in ["off", "standard", "orbital"] else "orbital"
   graphics_prefs["preset"] = str(gd.get("preset", _infer_graphics_preset(graphics_prefs)))
   apply_graphics_settings()
  if persist_to_cfg:
   save_display_prefs()
 if data.has("touch") and data.touch is Dictionary and touch_ui != null:
  var td: Dictionary = data.touch
  touch_ui.sensitivity = clampf(float(td.get("sensitivity", touch_ui.sensitivity)), 0.5, 2.0)
  touch_ui.opacity = clampf(float(td.get("opacity", touch_ui.opacity)), 0.35, 1.0)
  touch_ui.toggle_sprint = bool(td.get("toggle_sprint", touch_ui.toggle_sprint))
  if td.has("layout") and td.layout is Dictionary:
   touch_ui.layout = td.layout.duplicate(true)
  touch_ui.queue_redraw()
  if persist_to_cfg:
   touch_ui.persist()
 if data.has("sound") and data.sound is Dictionary and soundscape != null:
  var sd: Dictionary = data.sound
  for key in soundscape.levels.keys():
   if sd.has(key):
    if persist_to_cfg:
     soundscape.change(key, int(sd[key]))
    else:
     soundscape.levels[key] = clampi(int(sd[key]), 0, 100)
     if key in soundscape.loops:
      soundscape.refresh_loop(key)
 if data.has("flight") and data.flight is Dictionary:
  var fd: Dictionary = data.flight
  if in_shuttle_dock() and shuttle_dock.shuttle != null:
   shuttle_dock.shuttle.apply_control_settings(fd, persist_to_cfg)
  elif persist_to_cfg:
   var cfg := ConfigFile.new()
   var fp: Dictionary = fd.get("control_prefs", {}) if fd.get("control_prefs") is Dictionary else {}
   for key in fp:
    cfg.set_value("flight", String(key), fp[key])
   cfg.set_value("flight", "swap_pads", bool(fd.get("swap_pads", false)))
   var fl: Dictionary = fd.get("control_layout", {}) if fd.get("control_layout") is Dictionary else {}
   for key in fl:
    var val: Variant = fl[key]
    if val is Vector2 and is_finite(val.x) and is_finite(val.y):
     cfg.set_value("layout", String(key), val)
   cfg.save(_flight_prefs_path())

func _on_shuttle_board_changed(is_boarded: bool):
 if is_boarded:
  if not cockpit_ui_state.is_empty():
   return
  var canvas_states := []
  for node in find_children("*", "CanvasLayer", true, false):
   var layer := node as CanvasLayer
   if layer:
    canvas_states.append([layer, layer.visible])
    layer.visible = false
  cockpit_ui_state = {
   "hud_visible": hud.visible,
   "notice_visible": notice.visible,
   "cross_visible": cross.visible,
   "action_hint_visible": action_hint.visible,
   "head_visible": head.visible,
   "suit_visible": suit.visible,
   "touch_ui_visible": touch_ui.visible if touch_ui else false,
   "canvas_states": canvas_states,
  }
  if touch_ui:
   touch_ui.release_all()
   touch_ui.visible = false
  hud.visible = false
  notice.visible = false
  cross.visible = false
  action_hint.visible = false
  head.visible = false
  suit.visible = false
 else:
  if not cockpit_ui_state.is_empty():
   hud.visible = bool(cockpit_ui_state.get("hud_visible", true))
   notice.visible = bool(cockpit_ui_state.get("notice_visible", true))
   cross.visible = bool(cockpit_ui_state.get("cross_visible", true))
   action_hint.visible = bool(cockpit_ui_state.get("action_hint_visible", true))
   head.visible = bool(cockpit_ui_state.get("head_visible", true))
   suit.visible = bool(cockpit_ui_state.get("suit_visible", true))
   for row in cockpit_ui_state.get("canvas_states", []):
    if is_instance_valid(row[0]):
     (row[0] as CanvasLayer).visible = bool(row[1])
   if touch_ui:
    touch_ui.release_all()
    touch_ui.visible = bool(cockpit_ui_state.get("touch_ui_visible", true))
   cockpit_ui_state.clear()
  camera.current = true
  if not touch_mode and not test_mode:
   Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
 if not restoring_shuttle and in_shuttle_dock():
  station.save()

func _on_orbital_dropship_intercepted():
 if has_method("unlock_weapon"):
  var wc = preload("res://weapon_catalog.gd")
  for aid in wc.alien_ids():
   if unlock_weapon(aid):
    station.note("Salvaged from Alien Weaver dropship: " + str(wc.spec(aid).get("label", aid)))
    info("SALVAGED: " + str(wc.spec(aid).get("label", aid)) + " (Armory)")
    break

func return_from_shuttle_dock() -> bool:
 if not in_shuttle_dock():
  return false
 var dock = shuttle_dock
 var trigger_breach: bool = bool(dock.get("pending_station_breach"))
 if dock.boarded:
  dock.exit_shuttle()
 shuttle_dock = null
 if is_instance_valid(dock.encounters) and dock.encounters.has_signal("dropship_intercepted") and dock.encounters.dropship_intercepted.is_connected(_on_orbital_dropship_intercepted):
  dock.encounters.dropship_intercepted.disconnect(_on_orbital_dropship_intercepted)
 if dock.shuttle and dock.shuttle.has_signal("flight_mode_changed") and dock.shuttle.flight_mode_changed.is_connected(_on_shuttle_flight_mode_changed):
  dock.shuttle.flight_mode_changed.disconnect(_on_shuttle_flight_mode_changed)
 if dock.return_requested.is_connected(return_from_shuttle_dock):
  dock.return_requested.disconnect(return_from_shuttle_dock)
 if dock.board_changed.is_connected(_on_shuttle_board_changed):
  dock.board_changed.disconnect(_on_shuttle_board_changed)
 if dock.save_requested.is_connected(save_shuttle_flight):
  dock.save_requested.disconnect(save_shuttle_flight)
 if dock.get_parent():
  dock.get_parent().remove_child(dock)
 dock.queue_free()
 _on_shuttle_board_changed(false)
 camera.far = float(dock_return_state.get("camera_far", 4000.0))
 if is_instance_valid(plaza_env) and dock_return_state.get("plaza_environment") != null:
  plaza_env.environment = dock_return_state["plaza_environment"]
 if is_instance_valid(plaza_sun):
  plaza_sun.visible = bool(dock_return_state.get("plaza_sun_visible", true))
 for node in dock_return_state.get("hidden_world_nodes", []):
  if is_instance_valid(node):
   (node as Node3D).visible = true
 pilot.global_transform = dock_return_state.get("pilot_transform", pilot.global_transform)
 pilot.velocity = dock_return_state.get("pilot_velocity", Vector3.ZERO)
 pilot.motion_mode = int(dock_return_state.get("pilot_motion_mode", CharacterBody3D.MOTION_MODE_GROUNDED))
 pilot.visible = true
 pilot.collision_layer = 1
 pilot.collision_mask = MaterialBody.MASK_SOLID
 head.rotation = dock_return_state.get("head_rotation", Vector3.ZERO)
 reset_posture_and_traversal()
 dock_return_state.clear()
 if touch_ui:
  touch_ui.release_all()
 station.previous = Vector3.INF
 if not restoring_shuttle:
  station.save()
 if trigger_breach and breach == null:
  toggle_breach()
  info("BREACH ALERT: Alien Weaver dropship reached Asterion!")
 else:
  info("Returned to Atrium from Shuttle Dock")
 return true

func switch_location():
 if in_shuttle_dock():
  info("Return to the Atrium before using the shortcut.")
  return
 if held or hands_busy():
  info("Release your grip before using the shortcut.")
  return
 arrive(not in_atrium())

func _notification(what):
 if not is_inside_tree() or not is_node_ready():
  return
 if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_CLOSE_REQUEST]:
  station.save()
 if not OS.has_feature("macos") or DisplayServer.get_name()=="headless":
  return
 if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT] and not _bg_suspended:
  _bg_suspended = true
  _bg_saved_fps = Engine.max_fps
  _bg_saved_low_proc = OS.low_processor_usage_mode
  _bg_saved_paused = get_tree().paused
  _bg_saved_muted = AudioServer.is_bus_mute(0)
  Engine.max_fps = 1
  OS.low_processor_usage_mode = true
  var vp := get_viewport()
  if vp != null:
   RenderingServer.viewport_set_active(vp.get_viewport_rid(), false)
   _bg_vp_disabled = true
  get_tree().paused = true
  AudioServer.set_bus_mute(0, true)
 elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_WM_WINDOW_FOCUS_IN] and _bg_suspended:
  _bg_suspended = false
  Engine.max_fps = _bg_saved_fps
  OS.low_processor_usage_mode = _bg_saved_low_proc
  if _bg_vp_disabled:
   _bg_vp_disabled = false
   var vp := get_viewport()
   if vp != null:
    RenderingServer.viewport_set_active(vp.get_viewport_rid(), true)
  get_tree().paused = _bg_saved_paused
  AudioServer.set_bus_mute(0, _bg_saved_muted)

var _bg_suspended := false
var _bg_vp_disabled := false
var _bg_saved_fps := 0
var _bg_saved_low_proc := false
var _bg_saved_paused := false
var _bg_saved_muted := false

func restart_scene():
 station.save()
 restarting = true
 carried_profile = station
 if recorder:
  if breach:
   recorder.encounter("attack_end","restart")
  recorder.transfer()
  carried_recorder = recorder
  remove_child(recorder)
  recorder = null
 if not in_atrium():
  get_tree().change_scene_to_file("res://hold.tscn")
 else:
  get_tree().reload_current_scene()

func verify():
 await get_tree().physics_frame
 assert(cargo.size()==7 and residents!=null)
 get_tree().quit()

var residents

var breach
var show_decisions := false

func toggle_breach():
 if breach:
  end_breach("Attack cancelled")
  return
 if in_shuttle_dock() or not in_atrium() or not residents or held or hands_busy() or residents.chat.visible:
  info("Enter the populated atrium with hands free")
  return
 station.save()
 station.stats.attacks += 1
 station.note("Alien attack in the atrium")
 residents.cancel()
 breach = preload("res://breach.gd").new()
 residents.add_child(breach)
 if recorder:
  recorder.encounter("attack_start")
 if slot==2:
  equip(0)
 info("Breach!   Unknown contacts   /   Take cover or fire")

func end_breach(message: String):
 if not breach:
  return
 var trail: Array[Vector3] = breach.mind(residents.actors[1]).trail
 if not trail.is_empty():
  trail.reverse()
  residents.anya_route = trail + residents.anya_route.slice(residents.anya_wp)
  residents.anya_wp = 0
  residents.anya_returning = not residents.anya_guiding
 residents.caption.text = ""
 if recorder:
  recorder.encounter("attack_end",message)
 breach.queue_free()
 breach = null
 if message=="Atrium clear":
  station.stats.wins += 1
 station.note(message)
 station.autosave = 15
 info(message)

func resolve_resident_shot(hit: Dictionary, direction: Vector3) -> Dictionary:
 if not residents or not vitality:
  return {}
 var start: Vector3 = head.global_position
 var end: Vector3 = hit.position if hit else start+direction.normalized()*50.0
 var delta := end-start
 var length := delta.length()
 if length<0.001:
  return {}
 if hit and hit.get("collider") is RigidBody3D and (hit.collider as RigidBody3D).has_meta("physics_actor"):
  length += 0.65
 var dir := delta/delta.length()
 var candidates := []
 for i in residents.actors.size():
  var a: Node3D = residents.actors[i]
  if not is_instance_valid(a) or vitality.down(a):
   continue
  var m: float = MaterialBody.mass_of(a, residents)
  for volume in resident_hit_volumes(a,i):
   candidates.append({"actor":a,"center":volume.center,"radius":volume.radius,"mass":m,"phys":residents.phys[i],"parent":residents,"pip":i==0})
 for ci in residents.crew_actors.size():
  var ca: Node3D = residents.crew_actors[ci]
  if not is_instance_valid(ca) or vitality.down(ca):
   continue
  var cm: float = MaterialBody.mass_of(ca, residents)
  for volume in resident_hit_volumes(ca,1):
   candidates.append({"actor":ca,"center":volume.center,"radius":volume.radius,"mass":cm,"phys":residents.crew_phys[ci],"parent":residents,"pip":false})
 var garden = get_node_or_null("WindowGarden")
 if garden and garden.get("keepers"):
  for k in garden.keepers.keepers:
   if not is_instance_valid(k.actor) or vitality.down(k.actor):
    continue
   var km := 16.0
   var k_match := MaterialBody.find_actor_for(get_tree(), k.actor)
   if not k_match.is_empty():
    km = float(k_match.info.get("mass_kg", 16.0))
   candidates.append({"actor":k.actor,"center":k.actor.global_position+Vector3.UP*0.18,"radius":0.25,"mass":km,"phys":k.phys,"parent":garden.keepers,"pip":false})
 var best := {}
 var best_along := length
 for cand in candidates:
  var offset: Vector3 = start-cand.center
  var along := offset.dot(dir)
  var rad: float = cand.radius
  var cc := offset.length_squared()-rad*rad
  var entry := 0.0
  if cc>0.0:
   var disc := along*along-cc
   if disc<0.0:
    continue
   entry = -along-sqrt(disc)
   if entry<0.0 or entry>best_along:
    continue
  elif entry>best_along:
   continue
  best_along = entry
  best = cand
  best["point"] = start+dir*entry
 if best.is_empty():
  return {}
 var actor: Node3D = best.actor
 var hit_world: Vector3 = best.point
 apply_resident_shot(actor,hit_world,direction)
 return {"actor":actor,"point":hit_world}

func apply_resident_shot(actor: Node3D, hit_world: Vector3, direction: Vector3) -> bool:
 var index: int = residents.actors.find(actor)
 var parent_node: Node3D = residents
 var physics
 var mass := 0.0
 var match_info := MaterialBody.find_actor_for(get_tree(), actor)
 if not match_info.is_empty():
  mass = float(match_info.info.get("mass_kg", 0.0))
 if index>=0:
  physics = residents.phys[index]
  if mass <= 0.0:
   mass = MaterialBody.mass_of(actor, residents)
 else:
  var cidx: int = residents.crew_actors.find(actor)
  if cidx>=0 and cidx<residents.crew_phys.size():
   physics = residents.crew_phys[cidx]
   if mass <= 0.0:
    mass = MaterialBody.mass_of(actor, residents)
  else:
   var garden = get_node_or_null("WindowGarden")
   if garden and garden.get("keepers"):
    for keeper in garden.keepers.keepers:
     if keeper.actor==actor:
      physics = keeper.phys
      parent_node = garden.keepers
      if mass <= 0.0:
       mass = 16.0
      break
 if physics==null:
  return false
 if mass <= 0.0:
  mass = 16.0
 var shot_dir := direction.normalized()
 var wspec: Dictionary = active_weapon_spec(slot)
 var mag := float(wspec.get("impulse_ns", MaterialBody.weapon_impulse(slot)))
 var local_impulse: Vector3 = parent_node.global_basis.inverse()*(shot_dir*mag)
 var hit_offset: Vector3 = parent_node.global_basis.inverse()*(hit_world-actor.global_position)
 physics.apply_impulse(local_impulse,mass,hit_offset)
 var res_dmg := float(wspec.get("dmg_resident", 10.0 if slot==0 else 6.0))
 var cause := "rifle fire" if slot==0 else "secondary fire"
 vitality.damage(actor,res_dmg,cause)
 residents.disposition(actor).scare(residents.clock,residents.to_local(actor.global_position),0.45,"shot")
 drill.sparks(hit_world,-shot_dir,12,wspec.get("vfx_color", Color("ff9e38")))
 drill.sound("clang",hit_world,-8)
 if breach and index==0:
  breach.jammed_until = breach.elapsed+1.7
 return true

func resident_hit_volumes(actor: Node3D, index: int) -> Array[Dictionary]:
 # Several short spheres follow each body from feet to head. The actor origin
 # sits at a different height for Pip, Anya, and the skitter.
 var offsets: Array[Vector3]
 var radii: Array[float]
 match index:
  0:
   offsets = [Vector3.DOWN*1.05,Vector3.DOWN*.59,Vector3.DOWN*.15,Vector3.UP*.22]
   radii = [.31,.38,.39,.30]
  1:
   offsets = [Vector3.UP*.23,Vector3.UP*.78,Vector3.UP*1.35]
   radii = [.28,.37,.30]
  _:
   offsets = [Vector3.DOWN*.12,Vector3.UP*.14,Vector3.UP*.38]
   radii = [.23,.26,.22]
 var result: Array[Dictionary] = []
 for i in offsets.size():
  result.append({"center":actor.global_position+offsets[i],"radius":radii[i]})
 return result

func atrium_shot(hit: Dictionary, direction: Vector3):
 drill.shoot(hit,direction,true)
 if breach:
  breach.player_shot(hit,direction)
 else:
  resolve_resident_shot(hit,direction)

func toggle_residents():
 end_breach("Attack cancelled")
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

func tap_world_prompt(point: Vector2) -> bool:
 return world_prompt!=null and world_prompt.tap(point)

func _unhandled_input(event):
 if in_shuttle_dock() and shuttle_dock.boarded:
  return
 if terminal.page!="":
  return
 if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_TAB and not (residents and residents.chat.visible):
  terminal.open()
  return
 if residents and residents.chat and residents.chat.visible:
  return
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_F2:
   terminal.open("Settings")
   return
  if event.keycode==KEY_F3:
   toggle_recording()
   return
  if event.keycode==KEY_F4 and breach:
   show_decisions = not show_decisions
   return
  if event.keycode==KEY_F8:
   toggle_breach()
   return
  if event.keycode==KEY_T:
   call_deferred("restart_scene")
   return
  if event.keycode==KEY_N:
   toggle_residents()
   return
  var passive_crew_only: bool = residents != null and residents.talking < 0 and residents.talking_crew < 0 and residents.nearby < 0 and residents.nearby_crew >= 0
  if passive_crew_only and world_prompt and not world_prompt.actions.is_empty() and world_prompt.handle_key(event.keycode):
   return
  if residents and not breach and residents.handle_key(event.keycode):
   return
  if world_prompt and world_prompt.handle_key(event.keycode):
   return
 super(event)

func _physics_process(dt):
 if vitality.down(pilot):
  return
 if in_shuttle_dock() and shuttle_dock.boarded:
  station.stats.seconds += dt
  station.autosave += dt
  if station.autosave >= 15.0:
   station.save()
  return
 super(dt)
 station.tick(dt)
 if recorder:
  hud.text = "REC    "+hud.text
 var room_id := Rooms.room_at(pilot.global_position,DOCK)
 var plaza := in_atrium()
 if in_shuttle_dock():
  drill.set_active(false)
  drill.counter.visible = false
  drill.result.visible = false
  hud.text = hud.text.replace("04   /   CARGO LAB","01   /   SHUTTLE DOCK")
  if not touch_mode and timer<=0:
   notice.text = "Walk to the shuttle or return arch     Y   Interact     V   View     G   Gravity     B   Boots     Esc   Release mouse"
  return
 if breach:
  breach.update(dt)
 drill.set_active(not plaza and breach==null)
 if not plaza and breach==null and not drill.counter.visible and slot==2:
  info("Cargo bay drill     Choose a weapon in MORE → Actions to start." if touch_mode else "Cargo bay drill     1   Rifle     2   Pistol     Fire to start")
 drill.counter.visible = not plaza and breach==null
 drill.result.visible = not plaza and breach==null
 if not plaza and breach==null:
  var exo_prompt_active: bool = in_exo or (exo_node!=null and pilot.global_position.distance_to(exo_node.global_position)<=3.6)
  if not touch_mode and timer<=0 and not held and not hands_busy() and not exo_prompt_active:
   notice.text = "Atrium through rear door     M   Atrium shortcut     T   Restart drill     F2   Settings"
  return
 hud.text = hud.text.replace("04   /   CARGO LAB",Rooms.room_header(room_id))
 if breach:
  hud.text += "\nBREACH    Shield %d/6    Hostiles %d    Pip %s"%[breach.shield,breach.attackers.size(),"offline" if breach.elapsed<breach.jammed_until else breach.mind(residents.actors[0]).action]
  if show_decisions:
   hud.text += breach.describe_choices()
  if timer<=0:
   notice.text = "MORE → Actions → End attack" if touch_mode else "F4   Decisions     F8   End attack"
  return
 if not touch_mode and timer<=0:
  notice.text = "F8   Attack     F2   Settings     N   Toggle residents     M   Cargo bay drill     V   View     Esc   Release mouse"
  if residents and residents.field:
   var state := "Pause" if residents.field.enabled else "Enable"
   notice.text = "F8   Attack     F7   "+state+" fieldwork     F6   Encounter     F2   Settings     M   Cargo bay     Esc   Release mouse"
