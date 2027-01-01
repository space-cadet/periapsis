extends Node3D

const MaterialBody := preload("res://material_body.gd")
const WeaponCatalog := preload("res://weapon_catalog.gd")
const ThrowableOrdnance := preload("res://throwable_ordnance.gd")
const G = [9.81, 3.71, 1.62, 0.0]
const WORLDS = ["EARTH", "MARS", "MOON", "ZERO G"]
const ITEMS = ["RIFLE", "PISTOL", "SCANNER"]
const STEEL = Color("435870")
const DARK = Color("162633")
const GOLD = Color("f49e38")
const ICE = Color("7dfaff")
const RISER := 0.20
const STEP_LIMIT := RISER + 0.02
const GEAR_POSITION := Vector3(0.21,-0.21,-0.49)
const CAMERA_OFFSET := Vector3(0.6,0.38,2.9)
var posture := CollisionShape3D.new()
var walk_speed := 4.6
var pilot := CharacterBody3D.new()
var head := Node3D.new()
var camera := Camera3D.new()
var suit := preload("res://suit.gd").new()
var hand_contact := Vector3.ZERO
var reaching := false
var slide_pose := false
var equipment := Node3D.new()
var camera_probe := PhysicsShapeQueryParameters3D.new()
var gear_probe := PhysicsShapeQueryParameters3D.new()
var gear_center := Vector3.ZERO
var gun_offset := Vector3.ZERO
var jump_buffer := 0.0
var floor_grace := 0.0
var lamp := SpotLight3D.new()
var hud := Label.new()
var notice := Label.new()
var cross := Label.new()
var cargo: Array[RigidBody3D] = []
var props: Array[RigidBody3D] = []
var held: RigidBody3D
var space_used_for_throw := false
var gravity_index := 0
var station_systems
var boots := true
var third := false
var orbit := false
var orbit_angles := Vector2(PI,.08)
var touch_mode := OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()
var api_settings := preload("res://api_settings.gd").new()
var checkpoint := preload("res://checkpoint.gd").new()
var action_hint := Label.new()
var slot := 0
var drill
var weapon := 0
const MAG_SIZE := [12,8]
const RESERVE_START := [36,24]
const RESERVE_MAX := [60,40]
var ammo := [12,8]
var reserve := [36,24]
var loadout: Array[String] = ["rifle", "pistol", "mag_tool"]
var unlocked_weapons: Array[String] = WeaponCatalog.starter_unlocked()
var utility_ammo := {"human_grenade": 3, "alien_singularity_orb": 2}
var ordnance: Node3D
var weapon_meshes := {}
var _tracer_nodes: Array[Dictionary] = []
var cooldown := 0.0
var timer := 0.0
var gripping := false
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
  MaterialBody.configure_rigid(crate, MaterialBody.KIND_CARGO, "Locker", kg)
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
 var landing_height := 10 * RISER
 solid(Vector3(-5,landing_height/2,-9),Vector3(6,landing_height,7),STEEL)
 for i in 10:
  var height := (i+1) * RISER
  solid(Vector3(-5,height/2,-0.75-i*0.5),Vector3(3,height,0.5),DARK)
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
 var collider := posture
 var capsule := CapsuleShape3D.new()
 capsule.radius = 0.37
 capsule.height = 1.84
 # At a step edge the vertical part of the capsule normal is (radius - rise) / radius.
 pilot.floor_max_angle = acos(1.0 - STEP_LIMIT / capsule.radius)
 pilot.floor_snap_length = STEP_LIMIT
 pilot.floor_constant_speed = true
 collider.shape = capsule
 collider.position.y = 0.92
 pilot.add_child(collider)
 pilot.collision_mask = MaterialBody.MASK_SOLID
 pilot.add_child(suit)
 pilot.add_child(head)
 head.position.y = 1.58
 add_child(camera)
 camera.current = true
 camera.fov = 77
 # Leave room for the corners of the near plane even at grazing angles.
 var lens := SphereShape3D.new()
 lens.radius = 0.15
 camera_probe.shape = lens
 for probe in [camera_probe,gear_probe]:
  probe.exclude = [pilot.get_rid()]
  probe.collision_mask = 1
 head.add_child(lamp)
 lamp.spot_range = 17
 lamp.spot_angle = 24
 lamp.light_energy = 4
 head.add_child(equipment)
 suit.make_sleeves(head)
 equip(0)
 ordnance = ThrowableOrdnance.new()
 ordnance.name = "ThrowableOrdnance"
 add_child(ordnance)
 for label in [hud,notice,cross]:
  add_child(label)
  label.add_theme_font_size_override("font_size",18)
  label.add_theme_color_override("font_color",ICE)
  label.add_theme_constant_override("outline_size",5)
 hud.position = Vector2(26,22)
 notice.position = Vector2(26,646)
 cross.text = "+"
 add_child(action_hint)
 action_hint.position = Vector2(26,683)
 action_hint.add_theme_font_size_override("font_size",17)
 action_hint.add_theme_constant_override("outline_size",5)
 add_child(api_settings)
 if touch_mode:
  add_child(preload("res://touch.gd").new())
  notice.position = Vector2(26,111)
  notice.add_theme_font_size_override("font_size",14)
 elif not test_mode:
  Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
 info("Left pad to move     Drag to aim     MORE → Actions for gear and saves" if touch_mode else "G   Gravity     E   Grab / drop     Space   Jump or throw     Esc   Release mouse")
 if test_mode:
  verify()

func active_weapon_id(slot_idx := -1) -> String:
 var idx := slot if slot_idx < 0 else slot_idx
 if idx >= 0 and idx < loadout.size():
  return loadout[idx]
 return WeaponCatalog.DEFAULT_LOADOUT[clampi(idx, 0, 2)]

func active_weapon_spec(slot_idx := -1) -> Dictionary:
 return WeaponCatalog.spec(active_weapon_id(slot_idx))

func slot_mag_size(slot_idx: int) -> int:
 return int(active_weapon_spec(slot_idx).get("mag_size", 0))

func slot_reserve_max(slot_idx: int) -> int:
 return int(active_weapon_spec(slot_idx).get("reserve_max", 0))

func unlock_weapon(id: String) -> bool:
 if not WeaponCatalog.has_id(id) or id in unlocked_weapons:
  return false
 unlocked_weapons.append(id)
 var sp := WeaponCatalog.spec(id)
 if int(sp.get("slot_group", 0)) == 2 and str(sp.get("kind", "")) in ["grenade", "singularity"]:
  utility_ammo[id] = maxi(int(utility_ammo.get(id, 0)), int(sp.get("reserve_start", 2)))
 return true

func set_slot_weapon(slot_idx: int, id: String, refill := true) -> bool:
 if slot_idx < 0 or slot_idx >= 3 or not WeaponCatalog.has_id(id):
  return false
 var sp := WeaponCatalog.spec(id)
 if int(sp.get("slot_group", -1)) != slot_idx:
  return false
 if not (id in unlocked_weapons):
  return false
 loadout[slot_idx] = id
 if slot_idx < 2:
  if refill:
   ammo[slot_idx] = int(sp.get("mag_size", 0))
   reserve[slot_idx] = int(sp.get("reserve_start", 0))
  else:
   ammo[slot_idx] = clampi(ammo[slot_idx], 0, int(sp.get("mag_size", 0)))
   reserve[slot_idx] = clampi(reserve[slot_idx], 0, int(sp.get("reserve_max", 0)))
 elif str(sp.get("kind", "")) in ["grenade", "singularity"] and refill:
  utility_ammo[id] = maxi(int(utility_ammo.get(id, 0)), int(sp.get("reserve_start", 2)))
 if slot == slot_idx:
  equip(slot)
 return true

func cycle_slot_weapon(slot_idx: int) -> String:
 var pool := WeaponCatalog.ids_for_slot(slot_idx)
 var avail: Array[String] = []
 for wid in pool:
  if wid in unlocked_weapons:
   avail.append(wid)
 if avail.is_empty():
  return active_weapon_id(slot_idx)
 var cur := active_weapon_id(slot_idx)
 var next_idx := (avail.find(cur) + 1) % avail.size()
 set_slot_weapon(slot_idx, avail[next_idx], true)
 return avail[next_idx]

func _load_weapon_meshes(slot_idx: int) -> Array:
 var wid := active_weapon_id(slot_idx)
 if weapon_meshes.has(wid):
  return weapon_meshes[wid]
 var sp := WeaponCatalog.spec(wid)
 var model_id := str(sp.get("model_id", wid))
 var candidates: Array = [model_id]
 if model_id == "mag_tool":
  candidates.append("scanner")
 var art_loader = preload("res://art_model.gd")
 var turn := Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
 var entries := []
 for id in candidates:
  var scene: Node3D = art_loader.load_scene(id)
  if not scene:
   continue
  for node in scene.find_children("*","MeshInstance3D",true,false):
   var mi := node as MeshInstance3D
   if not mi or not mi.mesh:
    continue
   var rel := Transform3D.IDENTITY
   var cur: Node = mi
   while cur and cur!=scene:
    if cur is Node3D:
     rel = (cur as Node3D).transform*rel
    cur = cur.get_parent()
   entries.append({"mesh":mi.mesh,"transform":turn*rel,"material":mi.material_override})
  scene.free()
  if not entries.is_empty():
   break
 weapon_meshes[wid] = entries
 return entries

func equip(index: int):
 slot = posmod(index,3)
 if slot < 2:
  weapon = slot
 for child in equipment.get_children():
  child.queue_free()
 var meshes := _load_weapon_meshes(slot)
 if not meshes.is_empty():
  for entry in meshes:
   var mi := MeshInstance3D.new()
   mi.mesh = entry.mesh
   mi.transform = entry.transform
   if entry.material:
    mi.material_override = entry.material
   equipment.add_child(mi)
 else:
  var length: float = [0.56,0.26,0.16][slot]
  part(equipment,Vector3.ZERO,Vector3(0.13,0.14,length),DARK)
  part(equipment,Vector3(0,.076,0),Vector3(.096,.018,length*.84),STEEL)
  part(equipment,Vector3(0,.088,length*.32),Vector3(.042,.008,.036),ICE if slot==2 else GOLD,true)
  part(equipment,Vector3(0,-.106,.13 if slot==0 else .045),Vector3(.068,.117,.072),DARK)
  if slot==0:
   for i in 5:
    part(equipment,Vector3(0,.09,-.18+i*.052),Vector3(.084,.014,.024),DARK)
   for side in [-1,1]:
    part(equipment,Vector3(side*.051,.108,.13),Vector3(.012,.065,.022),DARK)
   part(equipment,Vector3(0,.14,.13),Vector3(.11,.012,.022),DARK)
   part(equipment,Vector3(0,0,-0.34),Vector3(0.07,0.07,0.16),STEEL)
 # Include the space between the eye and the gear so a thin wall can't split them.
 var bounds := AABB()
 for piece in equipment.get_children():
  if not piece.is_queued_for_deletion():
   var box: AABB = piece.transform * piece.get_aabb()
   box.position += GEAR_POSITION
   bounds = bounds.merge(box)
 var shape := BoxShape3D.new()
 shape.size = bounds.size + Vector3.ONE * 0.02
 gear_center = bounds.get_center()
 gear_probe.shape = shape

func info(msg: String):
 notice.text = msg
 timer = 4

func set_gravity(index: int):
 var prev := gravity_index
 gravity_index = posmod(index,4)
 MaterialBody.sync_all_gravity(get_tree(), Callable(self, "gravity_index_at"), G, held)
 if prev!=3 and gravity_index==3 and not boots and pilot.is_on_floor():
  pilot.velocity.y = maxf(pilot.velocity.y,0.42)
 if gravity_index==3 and boots:
  info("ZERO G    0.00 m/s²    Mag-boots ON ("+("Tap BOOTS or JUMP to float)" if touch_mode else "B or Space to float)"))
 else:
  info(WORLDS[gravity_index]+"    %.2f m/s²"%G[gravity_index])

func gravity_index_at(world_position: Vector3) -> int:
 if station_systems and is_instance_valid(station_systems):
  return station_systems.gravity_index_at(world_position)
 return gravity_index

func ray(offset: Vector3, mask := 1) -> Dictionary:
 var q := PhysicsRayQueryParameters3D.create(head.global_position,head.global_position+head.global_basis*offset,mask,[pilot.get_rid()])
 return get_world_3d().direct_space_state.intersect_ray(q)

func _set_held(rb: RigidBody3D):
 if rb == null:
  return
 held = rb
 if is_instance_valid(pilot):
  pilot.add_collision_exception_with(rb)
 if rb.has_meta("physics_actor"):
  var pa = rb.get_meta("physics_actor")
  if pa != null:
   pa.is_held = true

func _release_held():
 if held != null and is_instance_valid(held):
  if is_instance_valid(pilot):
   pilot.remove_collision_exception_with(held)
  if held.has_meta("physics_actor"):
   var pa = held.get_meta("physics_actor")
   if pa != null:
    pa.is_held = false
 held = null

func grab():
 if held:
  _release_held()
  return
 var hit := ray(Vector3.FORWARD*4.5,5)
 if hit.get("collider") is RigidBody3D:
  _set_held(hit.collider)
  info("Cargo   %.0f kg   /   Throw or drop"%held.mass)
 else:
  info("Aim at cargo within 4.5 m")

func pilot_mass_kg() -> float:
 return MaterialBody.PILOT_MASS_KG

func impulse(force: Vector3):
 if not boots or not pilot.is_on_floor():
  pilot.velocity -= force/pilot_mass_kg()

func _spawn_beam(start_pt: Vector3, end_pt: Vector3, tint: Color, radius := 0.018):
 var delta := end_pt - start_pt
 var dist := delta.length()
 if dist < 0.05:
  return
 var mi := MeshInstance3D.new()
 var cm := CylinderMesh.new()
 cm.top_radius = radius
 cm.bottom_radius = radius
 cm.height = dist
 mi.mesh = cm
 var mat := StandardMaterial3D.new()
 mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.albedo_color = tint
 mi.material_override = mat
 add_child(mi)
 var mid := (start_pt + end_pt) * 0.5
 var up := delta.normalized()
 var basis := Basis()
 basis.y = up
 var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
 basis.x = up.cross(ref).normalized()
 basis.z = basis.x.cross(up).normalized()
 mi.global_transform = Transform3D(basis, mid)
 var tw := create_tween()
 tw.tween_property(mi, "scale", Vector3(0.05, 1.0, 0.05), 0.14)
 tw.tween_callback(mi.queue_free)

func _dispatch_shot_hit(hit: Dictionary, shot_dir: Vector3, wspec: Dictionary, apply_rigid_imp := true):
 if get("station"):
  var stats = get("station").stats
  if drill.counter.visible and get("breach")==null and drill.bots.has(hit.get("collider")):
   stats.hits += 1
 if get("breach")!=null and has_method("atrium_shot"):
  call("atrium_shot",hit,shot_dir)
 elif drill and drill.counter.visible:
  drill.shoot(hit,shot_dir)
 elif has_method("atrium_shot"):
  call("atrium_shot",hit,shot_dir)
 if apply_rigid_imp and hit.get("collider") is RigidBody3D:
  var hit_rb: RigidBody3D = hit.collider
  var managed: bool = hit_rb.has_meta("physics_actor") or (get("drill") != null and drill.bots.has(hit_rb)) or (get("breach") != null and get("breach").attackers.has(hit_rb))
  if not managed:
   var imp_ns := float(wspec.get("impulse_ns", MaterialBody.weapon_impulse(slot)))
   hit_rb.apply_impulse(shot_dir * imp_ns, hit.position - hit_rb.global_position)
  if hit_rb.has_meta("active_humanoid"):
   var ah_hit = hit_rb.get_meta("active_humanoid")
   if ah_hit != null and ah_hit.has_method("on_external_impact"):
    var imp_len := float(wspec.get("impulse_ns", MaterialBody.weapon_impulse(slot)))
    ah_hit.on_external_impact(imp_len, hit_rb == ah_hit.head)

func fire():
 if orbit:
  orbit = false
 if cooldown>0 and not held:
  return
 var direction := -head.global_basis.z
 if held:
  var held_rb := held
  if held_rb.has_meta("active_humanoid"):
   var ah = held_rb.get_meta("active_humanoid")
   var throw_imp := direction * 320.0
   _release_held()
   if ah != null and ah.has_method("on_thrown"):
    ah.on_thrown(throw_imp)
   impulse(throw_imp)
  elif held_rb.has_meta("physics_actor"):
   var pa = held_rb.get_meta("physics_actor")
   var throw_imp := direction * maxf(160.0, held_rb.mass * 3.8)
   var com_w := held_rb.to_global(held_rb.center_of_mass)
   _release_held()
   if pa != null and pa.has_method("apply_world_impulse"):
    pa.apply_world_impulse(throw_imp, com_w)
   else:
    held_rb.apply_central_impulse(throw_imp)
   impulse(throw_imp)
  else:
   var push := direction * MaterialBody.THROW_IMPULSE
   held_rb.apply_central_impulse(push)
   impulse(push)
   _release_held()
  cooldown = 0.4
  return
 var wid := active_weapon_id(slot)
 var wspec := WeaponCatalog.spec(wid)
 var kind := str(wspec.get("kind", "hitscan"))
 if kind == "scanner":
  var hit := ray(Vector3.FORWARD*50,7)
  if hit:
   var target: Node = hit.collider
   var mass := "   %.0f kg"%target.mass if target is RigidBody3D else "   fixed"
   info("%.2f m"%head.global_position.distance_to(hit.position)+mass)
  cooldown = float(wspec.get("cooldown", 0.3))
  return
 if kind in ["grenade", "singularity"]:
  var left := int(utility_ammo.get(wid, 0))
  if left <= 0:
   if get("soundscape"):
    get("soundscape").cue("Objects","clank",head.global_position,-12.0,1.9)
   info("No %s left — resupply at armory" % str(wspec.get("label", wid)).to_lower())
   return
  utility_ammo[wid] = left - 1
  if ordnance != null:
   ordnance.launch(wid, head.global_position + direction * 0.55, direction)
  suit.recoil_rate += float(wspec.get("recoil_rate", 1.5))
  cooldown = float(wspec.get("cooldown", 0.75))
  impulse(direction * float(wspec.get("impulse_ns", 10.0)))
  info("%s thrown (%d left)" % [str(wspec.get("label", wid)), utility_ammo[wid]])
  return
 if kind == "melee":
  var reach := float(wspec.get("range_m", 2.8))
  var mhit := ray(Vector3.FORWARD * reach, 7)
  if get("breach") != null:
   get("breach").emit_sound(head.global_position, float(wspec.get("noise", 8.0)), "shot")
  if get("station"):
   get("station").stats.shots += 1
  if mhit:
   _dispatch_shot_hit(mhit, direction, wspec, true)
  elif get("drill") != null:
   drill.sparks(head.global_position + direction * 1.4, -direction, 8, wspec.get("vfx_color", Color("b64aff")))
  if get("soundscape"):
   get("soundscape").cue("Objects","lift",head.global_position,-6.0,float(wspec.get("pitch", 1.9)))
  suit.recoil_rate += float(wspec.get("recoil_rate", 2.2))
  cooldown = float(wspec.get("cooldown", 0.4))
  impulse(direction * float(wspec.get("impulse_ns", 14.0)))
  head.rotation.x = minf(1.45, head.rotation.x + float(wspec.get("kick", 0.014)))
  return
 if ammo[slot]==0:
  if reserve[slot]>0:
   info("Tap RELOAD" if touch_mode else "R   Reload")
  else:
   if get("soundscape"):
    get("soundscape").cue("Objects","clank",head.global_position,-12.0,1.9)
   info("Empty — resupply at locker or switch weapon")
  return
 ammo[slot]-=1
 if get("breach")!=null:
  get("breach").emit_sound(head.global_position, float(wspec.get("noise", 24.0 if slot==0 else 16.0)), "shot")
 if get("station"):
  get("station").stats.shots += 1
 var imp_ns := float(wspec.get("impulse_ns", MaterialBody.weapon_impulse(slot)))
 if kind == "pellet":
  var pellets := maxi(1, int(wspec.get("pellets", 6)))
  var spread := float(wspec.get("spread", 0.06))
  for i in pellets:
   var ang := TAU * float(i) / float(pellets)
   var ring_r := spread * (0.35 if i == 0 else 1.0)
   var local_dir := Vector3(cos(ang) * ring_r, sin(ang) * ring_r, -1.0).normalized()
   var world_dir := (head.global_basis * local_dir).normalized()
   var phit := ray(local_dir * 50.0, 7)
   _dispatch_shot_hit(phit, world_dir, wspec, true)
 elif kind == "pierce":
  var pierce_max := maxi(1, int(wspec.get("pierce_max", 4)))
  var excludes: Array = [pilot.get_rid()]
  var last_end := head.global_position + direction * 50.0
  for p_i in pierce_max:
   var q := PhysicsRayQueryParameters3D.create(head.global_position, head.global_position + direction * 50.0, 7, excludes)
   var phit := get_world_3d().direct_space_state.intersect_ray(q)
   if phit.is_empty():
    break
   last_end = phit.position
   _dispatch_shot_hit(phit, direction, wspec, true)
   var col_obj = phit.get("collider")
   if col_obj is StaticBody3D and (col_obj as StaticBody3D).collision_layer == 1:
    break
   if col_obj is CollisionObject3D:
    excludes.append((col_obj as CollisionObject3D).get_rid())
   else:
    break
  _spawn_beam(head.global_position + head.global_basis * Vector3(0.14, -0.10, -0.45), last_end, wspec.get("vfx_color", Color("62f2ff")), 0.018)
 else:
  var hit := ray(Vector3.FORWARD*50,7)
  _dispatch_shot_hit(hit, direction, wspec, true)
 suit.recoil_rate += float(wspec.get("recoil_rate", 2.1 if slot==0 else 1.45))
 cooldown = float(wspec.get("cooldown", 0.17 if slot==0 else 0.32))
 impulse(direction * imp_ns)
 head.rotation.x = minf(1.45,head.rotation.x + float(wspec.get("kick", 0.021)))

func reload() -> bool:
 var w := slot if slot<2 else weapon
 var mag_max := slot_mag_size(w)
 if mag_max <= 0:
  info("No reload needed")
  return false
 var need: int = mag_max - ammo[w]
 if need<=0:
  info("Magazine full")
  return false
 if reserve[w]<=0:
  if get("soundscape"):
   get("soundscape").cue("Objects","clank",head.global_position,-12.0,1.9)
  info("No %s reserve ammo"%str(active_weapon_spec(w).get("label", ITEMS[w])).to_lower())
  return false
 var take: int = mini(need,reserve[w])
 ammo[w] += take
 reserve[w] -= take
 cooldown = maxf(cooldown,0.45)
 if get("soundscape"):
  get("soundscape").cue("Objects","clank",head.global_position,-8.0,1.45)
 info("Reloaded %s   %d / %d"%[str(active_weapon_spec(w).get("label", ITEMS[w])).to_lower(),ammo[w],reserve[w]])
 return true

func _unhandled_input(event):
 if event is InputEventKey and event.pressed and not event.echo:
  match event.keycode:
   KEY_SPACE:
    # Reserve the whole keypress even after fire() clears held.
    space_used_for_throw = held != null
    if not held and gravity_index_at(pilot.global_position)==3 and boots:
     boots = false
     pilot.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
     pilot.velocity.y = maxf(pilot.velocity.y,1.35)
     jump_buffer = 0.0
     info("Mag-boots released — floating free")
    else:
     jump_buffer = .105 if not held and gravity_index!=3 else 0.0
    if space_used_for_throw:
     fire()
   KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
   KEY_G: set_gravity(gravity_index+1)
   KEY_B: boots = not boots
   KEY_V:
    third = not third
    orbit = false
   KEY_O:
    orbit = not orbit
    third = true
    orbit_angles = Vector2(PI,.08)
   KEY_F5,KEY_K: checkpoint.save_game(self)
   KEY_F9,KEY_P: checkpoint.restore_game(self)
   KEY_E: grab()
   KEY_F: fire()
   KEY_L: lamp.visible = not lamp.visible
   KEY_X: equip(slot+1)
   KEY_R: reload()
   KEY_1,KEY_2,KEY_3: equip(event.keycode-KEY_1)
   KEY_F2: api_settings.open()
   KEY_M: switch_location()
   KEY_T: get_tree().reload_current_scene()
 if event is InputEventMouseMotion and not touch_mode and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
  look(event.relative)
 if event is InputEventMouseButton and event.pressed and not touch_mode:
  if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
   Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
  elif event.button_index==MOUSE_BUTTON_WHEEL_UP:
   equip(slot-1)
  elif event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
   equip(slot+1)
  elif event.button_index==MOUSE_BUTTON_LEFT:
   fire()

func look(delta: Vector2):
 if orbit:
  orbit_angles.x -= delta.x*.006
  orbit_angles.y = clampf(orbit_angles.y+delta.y*.004,-.85,1.2)
  return
 pilot.rotate_y(-delta.x*.0025)
 head.rotation.x = clampf(head.rotation.x-delta.y*.0025,-1.45,1.45)

func gear_fits(scale_factor: float) -> bool:
 gear_probe.transform = head.global_transform * Transform3D(
  Basis.IDENTITY.scaled(Vector3.ONE * scale_factor),(gear_center+gun_offset) * scale_factor)
 return get_world_3d().direct_space_state.intersect_shape(gear_probe,1).is_empty()

func update_view():
 var eye := head.global_position
 camera.global_transform = head.global_transform
 suit.visible = false
 if third:
  var anchor := eye
  var target := head.to_global(Vector3(.35,-.57,-.2))
  camera_probe.motion = head.global_basis * CAMERA_OFFSET
  if orbit:
   anchor = eye-Vector3.UP*.48
   target = anchor
   camera_probe.motion = pilot.basis * Vector3.BACK.rotated(Vector3.RIGHT,-orbit_angles.y).rotated(Vector3.UP,orbit_angles.x)*2.65
  camera_probe.transform = Transform3D(Basis.IDENTITY,anchor)
  var travel := get_world_3d().direct_space_state.cast_motion(camera_probe)[0]
  var offset := camera_probe.motion * travel
  if offset.length()>0.8:
   suit.visible = true
   camera.global_position = anchor+offset
   camera.look_at(target,Vector3.UP if orbit else head.global_basis.y)
 cross.visible = not orbit
 var aim := ray(Vector3.FORWARD*50,3)
 cross.position = camera.unproject_position(aim.get("position",eye-head.global_basis.z*50))-Vector2(6,13)
 var fit := 1.0
 if not gear_fits(fit):
  fit = 0.12
  var blocked := 1.0
  for i in 5:
   var mid := (fit+blocked)/2
   if gear_fits(mid):
    fit = mid
   else:
    blocked = mid
 equipment.scale = Vector3.ONE * fit
 equipment.position = (GEAR_POSITION+gun_offset) * fit

func can_jump() -> bool:
 return true

func move_pilot(dt: float):
 var move := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
 var local_gravity_index: int = gravity_index_at(pilot.global_position)
 var gravity: float = G[local_gravity_index]
 var drifting := gravity==0 and not boots
 pilot.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING if drifting else CharacterBody3D.MOTION_MODE_GROUNDED
 var lift := Input.is_key_pressed(KEY_SPACE) and not space_used_for_throw and can_jump()
 if pilot.is_on_floor():
  floor_grace = .075
 if drifting and gripping:
  pilot.velocity = Vector3.ZERO
 elif drifting:
  move.y = int(lift)-int(Input.is_key_pressed(KEY_CTRL))
  pilot.velocity += head.global_basis*move.normalized()*dt*3.5
 else:
  var desired := pilot.basis*move.normalized()*walk_speed
  if pilot.is_on_floor() or boots and gravity==0:
   # Limit the total force, including when moving diagonally.
   var flat := Vector3(pilot.velocity.x,0,pilot.velocity.z).move_toward(desired,dt*22)
   pilot.velocity.x = flat.x
   pilot.velocity.z = flat.z
  if jump_buffer>0 and floor_grace>0 and gravity>0 and can_jump() and not held:
   pilot.velocity.y = 4.4
   jump_buffer = 0.0
   floor_grace = 0.0
  pilot.velocity.y -= (gravity if gravity>0 else 6.0)*dt
 pilot.velocity = pilot.velocity.limit_length(12)
 pilot.move_and_slide()
 # Solid horizontal push when walking into dynamic RigidBody3D objects (crates, props, bodies)
 for ci in pilot.get_slide_collision_count():
  var s_col := pilot.get_slide_collision(ci)
  var collider := s_col.get_collider()
  if collider is RigidBody3D and collider != held and absf(s_col.get_normal().y) < 0.55:
   var push_dir := -s_col.get_normal()
   push_dir.y = 0.0
   if push_dir.length_squared() > 0.001:
    var rb := collider as RigidBody3D
    var imp_mag := clampf(pilot.velocity.length() * 14.0, 4.0, 32.0) * dt * 10.0
    rb.apply_impulse(push_dir.normalized() * imp_mag, s_col.get_position() - rb.global_position)

func _physics_process(dt):
 timer -= dt
 cooldown -= dt
 if timer<=0 and not touch_mode:
  notice.text = "WASD   Move     Space / Ctrl   Up / down     B   Boots     V   View     G   Gravity     E   Grab     T   Reset"
 var local_gravity_index: int = gravity_index_at(pilot.global_position)
 var gravity: float = G[local_gravity_index]
 MaterialBody.sync_all_gravity(get_tree(), Callable(self, "gravity_index_at"), G, held)
 move_pilot(dt)
 jump_buffer = maxf(0,jump_buffer-dt)
 floor_grace = maxf(0,floor_grace-dt)
 if held:
  if not is_instance_valid(held):
   held = null
  else:
   var eff_mass: float = float(held.get_meta("effective_grab_mass", held.mass))
   var is_human_grab := held.has_meta("active_humanoid")
   var is_actor_grab := held.has_meta("physics_actor")
   var hold_dist := 2.2 if is_human_grab else (2.05 if is_actor_grab else 2.0)
   var max_err := 5.5 if is_human_grab else (5.0 if is_actor_grab else 4.0)
   var target_pt := head.global_position-head.global_basis.z*hold_dist
   var grab_pt := held.global_position
   if is_actor_grab:
    target_pt.y = maxf(0.95, target_pt.y)
    grab_pt = held.to_global(held.center_of_mass)
   var offset := target_pt-grab_pt
   if offset.length()>max_err:
    _release_held()
   elif is_human_grab:
    var ah_hold = held.get_meta("active_humanoid")
    var hold_force := eff_mass * (offset * 28.0 + 8.0 * (pilot.velocity - held.linear_velocity) + Vector3.UP * gravity)
    var f_cap := eff_mass * maxf(gravity * 3.8, 34.0)
    if hold_force.length() > f_cap:
     hold_force = hold_force.normalized() * f_cap
    held.apply_central_force(hold_force * 0.55)
    var core_body: RigidBody3D = ah_hold.pelvis if held != ah_hold.pelvis else ah_hold.chest
    if is_instance_valid(core_body):
     core_body.apply_central_force(hold_force * 0.45)
   else:
    held.apply_central_force(eff_mass*(offset*30+9*(pilot.velocity-held.linear_velocity)+Vector3.UP*gravity))
 gun_offset = suit.sway(dt)
 update_view()
 equipment.visible = not reaching and not held
 suit.animate(dt,pilot,head,equipment,local_gravity_index==3 and not boots,held!=null,slide_pose,reaching,hand_contact)
 suit.first_person(head,equipment,slot,reaching,held!=null,hand_contact)
 action_hint.visible = not touch_mode
 action_hint.text = "F   Fire     L   Light     V   View     O   Orbit     K   Save     P   Restore"
 if orbit:
  action_hint.text = "Move mouse to orbit     O   Return to shoulder view"
 hud.text = "04   /   CARGO LAB      %s     %.2f m/s²      %s     %.2f m/s\n1   RIFLE  %d/%d     2   PISTOL  %d/%d     3   SCANNER       [ %s ]"%[WORLDS[local_gravity_index],gravity,"BOOTS" if boots else "FREE",pilot.velocity.length(),ammo[0],reserve[0],ammo[1],reserve[1],ITEMS[slot]]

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

func movement_snapshot() -> Dictionary:
 return {}

func valid_movement(data: Dictionary) -> bool:
 return data.is_empty()

func restore_movement(_data: Dictionary):
 pass

func switch_location():
 pass
