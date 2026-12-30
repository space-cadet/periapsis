extends Node3D

const Rooms := preload("res://station_rooms.gd")
const Art := preload("res://art_model.gd")
const REACH := 2.55
const WORLDS := ["EARTH", "MARS", "MOON", "ZERO G"]
const EAST_ROOMS := ["corridor", "lab", "upper_passage"]
const EAST_DOORS := ["corridor_door", "lab_door", "gallery_door"]

var game
var east_powered := true
var east_gravity := -1 # -1 follows the station console; 0..3 sets a local override.
var controls := {}
var east_lights: Array[OmniLight3D] = []
var light_levels := {}
var body_gravity := {}
var teleport_pulse_mats: Array[StandardMaterial3D] = []
var teleport_pulse_clock := 0.0

func _ready():
 game = get_parent()
 _add_control("breaker_panel", "East Wing Breaker", Vector3(17.7, 0.0, 5.8), 0.0)
 _add_control("gravity_console", "Gravity Console", Vector3(12.5, 0.0, 11.0), PI * 0.5)
 _add_control("shuttle_dock_terminal", "Shuttle Dock", Vector3(-11.5, 0.0, 13.6), PI, "teleport_terminal")
 var sign := Label3D.new()
 sign.name = "ShuttleDockTerminalSign"
 sign.text = "SHUTTLE DOCK"
 sign.font_size = 76
 sign.modulate = Color("8deef2")
 sign.position = Vector3(0.0, 2.68, 0.35)
 controls["shuttle_dock_terminal"].root.add_child(sign)
 _cache_east_lights()
 _apply_power_visuals()

func _collect_cyan_materials(node: Node, out: Array[StandardMaterial3D]):
 if node == null:
  return
 for mi in node.find_children("*", "MeshInstance3D", true, false):
  var mesh_inst := mi as MeshInstance3D
  if mesh_inst.mesh == null:
   continue
  for si in mesh_inst.mesh.get_surface_count():
   var mat := mesh_inst.get_active_material(si) as StandardMaterial3D
   if mat != null and (mat.resource_name.contains("CyanEnergy") or String(node.name) == "PadRing"):
    var dup := mat.duplicate() as StandardMaterial3D
    dup.emission_enabled = true
    dup.albedo_color = Color("5ef2ff")
    dup.emission = Color("4ce4f6")
    mesh_inst.set_surface_override_material(si, dup)
    out.append(dup)
 if node is MeshInstance3D:
  var self_mi := node as MeshInstance3D
  if self_mi.mesh != null:
   for si in self_mi.mesh.get_surface_count():
    var mat := self_mi.get_active_material(si) as StandardMaterial3D
    if mat != null and (mat.resource_name.contains("CyanEnergy") or String(node.name) == "PadRing"):
     var dup := mat.duplicate() as StandardMaterial3D
     dup.emission_enabled = true
     dup.albedo_color = Color("5ef2ff")
     dup.emission = Color("4ce4f6")
     self_mi.set_surface_override_material(si, dup)
     out.append(dup)

func _add_control(id: String, title: String, at: Vector3, yaw: float, model_id := ""):
 var root := Node3D.new()
 root.name = id
 add_child(root)
 root.transform = game.DOCK * Transform3D(Basis(Vector3.UP, yaw), at)
 var model: Node3D = Art.load_scene(model_id if not model_id.is_empty() else id)
 var body := StaticBody3D.new()
 body.collision_layer = 1
 body.collision_mask = 0
 var collider := CollisionShape3D.new()
 var box := BoxShape3D.new()
 if id == "shuttle_dock_terminal":
  if model:
   root.add_child(model)
   _collect_cyan_materials(model.find_child("PadRing", true, false), teleport_pulse_mats)
   _collect_cyan_materials(model.find_child("EmitterCore", true, false), teleport_pulse_mats)
  else:
   game.part(root, Vector3(0.0, 0.04, 0.0), Vector3(2.0, 0.08, 2.0), game.DARK)
   game.part(root, Vector3(0.0, 0.085, 0.0), Vector3(1.4, 0.015, 1.4), game.ICE, true)
   game.part(root, Vector3(-0.95, 1.4, -0.65), Vector3(0.24, 2.8, 0.30), game.DARK)
   game.part(root, Vector3(0.95, 1.4, -0.65), Vector3(0.24, 2.8, 0.30), game.DARK)
   game.part(root, Vector3(0.0, 2.8, -0.65), Vector3(2.14, 0.24, 0.36), game.DARK)
  # Keep the circular pad walkable: collide only rear arch base and right-front podium.
  var arch_body := StaticBody3D.new()
  arch_body.collision_layer = 1
  arch_body.collision_mask = 0
  var arch_col := CollisionShape3D.new()
  var arch_box := BoxShape3D.new()
  arch_box.size = Vector3(1.9, 2.9, 0.34)
  arch_col.shape = arch_box
  arch_col.position = Vector3(0.0, 1.45, -0.80)
  arch_body.add_child(arch_col)
  root.add_child(arch_body)
  box.size = Vector3(0.42, 1.2, 0.42)
  collider.shape = box
  collider.position = Vector3(0.93, 0.60, 0.45)
  body.add_child(collider)
  root.add_child(body)
  controls[id] = {"title": title, "root": root, "body": body, "screen": null}
  return
 if model:
  root.add_child(model)
 else:
  game.part(root, Vector3(0.0, 0.65, 0.0), Vector3(0.75, 1.3, 0.28), game.DARK)
 box.size = Vector3(0.82, 1.25, 0.30)
 collider.shape = box
 collider.position = Vector3(0.0, 0.62, 0.0)
 body.add_child(collider)
 root.add_child(body)
 var screen: MeshInstance3D = game.part(root, Vector3(0.0, 0.78, 0.20), Vector3(0.48, 0.20, 0.035), game.ICE, true)
 controls[id] = {"title": title, "root": root, "body": body, "screen": screen}

func _cache_east_lights():
 for node in game.find_children("*", "OmniLight3D", true, false):
  var light := node as OmniLight3D
  if Rooms.room_at(light.global_position, game.DOCK) in EAST_ROOMS:
   east_lights.append(light)
   light_levels[light.get_instance_id()] = light.light_energy

func room_at(world_position: Vector3) -> String:
 return Rooms.room_at(world_position, game.DOCK)

func gravity_index_at(world_position: Vector3) -> int:
 if room_at(world_position) in EAST_ROOMS:
  if not east_powered:
   return 3
  return east_gravity if east_gravity>=0 else game.gravity_index
 return game.gravity_index

func door_powered(door_id: String) -> bool:
 return door_id not in EAST_DOORS or east_powered

func _apply_power_visuals():
 for light in east_lights:
  if not is_instance_valid(light):
   continue
  var baseline: float = float(light_levels.get(light.get_instance_id(), light.light_energy))
  light.light_energy = baseline if east_powered else minf(0.16, baseline * 0.05)
 _refresh_controls()

func _refresh_controls():
 if controls.has("breaker_panel"):
  var panel: Dictionary = controls.breaker_panel
  var mat := panel.screen.material_override as StandardMaterial3D
  if mat:
   mat.albedo_color = Color("5be5b5") if east_powered else Color("f49e38")
   mat.emission = mat.albedo_color
 if controls.has("gravity_console"):
  var console: Dictionary = controls.gravity_console
  var mat := console.screen.material_override as StandardMaterial3D
  if mat:
   mat.albedo_color = Color("6be8ff") if east_powered else Color("6a7180")
   mat.emission = mat.albedo_color
 if controls.has("shuttle_dock_terminal"):
  var shuttle_term: Dictionary = controls.shuttle_dock_terminal
  if shuttle_term.screen != null and is_instance_valid(shuttle_term.screen):
   var mat := shuttle_term.screen.material_override as StandardMaterial3D
   if mat:
    mat.albedo_color = Color("69dbe6")
    mat.emission = mat.albedo_color

func toggle_east_power() -> bool:
 east_powered = not east_powered
 if east_powered and game.get("doors"):
  game.doors.clear_emergency_overrides()
 _apply_power_visuals()
 if game.get("station"):
  game.station.note("East Wing power restored" if east_powered else "East Wing power failed")
 game.info("East Wing power restored" if east_powered else "East Wing power failed — doors stop and the wing enters zero gravity")
 if game.get("soundscape"):
  game.soundscape.cue("Objects", "clank", controls.breaker_panel.root.global_position, -5.0, 0.7)
 return east_powered

func cycle_east_gravity() -> int:
 if not east_powered:
  game.info("Gravity console offline — restore East Wing power at the breaker")
  return 3
 var current: int = game.gravity_index if east_gravity<0 else east_gravity
 east_gravity = (current + 1) % 4
 _refresh_controls()
 var name: String = WORLDS[east_gravity]
 if game.get("station"):
  game.station.note("East Wing gravity set to "+name)
 game.info("East Wing gravity   "+name+"   %.2f m/s²" % game.G[east_gravity])
 return east_gravity

func follow_station_gravity():
 east_gravity = -1
 _refresh_controls()
 game.info("East Wing gravity follows station gravity")

func snapshot() -> Dictionary:
 return {"version": 1, "east_powered": east_powered, "east_gravity": east_gravity}

func valid(data) -> bool:
 if not data is Dictionary or data.get("version") != 1:
  return false
 if not data.get("east_powered", true) is bool:
  return false
 var gravity = data.get("east_gravity", -1)
 return (gravity is int) and gravity in range(-1, 4)

func restore(data: Dictionary):
 east_powered = bool(data.get("east_powered", true))
 east_gravity = int(data.get("east_gravity", -1))
 body_gravity.clear()
 _apply_power_visuals()

func _sync_body(body: RigidBody3D):
 if not is_instance_valid(body):
  return
 var idx := gravity_index_at(body.global_position)
 var id := body.get_instance_id()
 if not body_gravity.has(id):
  body_gravity[id] = idx
 else:
  var previous: int = int(body_gravity[id])
  if previous != idx:
   body.sleeping = false
   if previous != 3 and idx == 3 and body != game.held:
    var angle := float(id % 997) * 0.017
    body.linear_velocity += Vector3(cos(angle) * 0.08, 0.20, sin(angle) * 0.08)
    body.angular_velocity += Vector3(sin(angle) * 0.2, cos(angle) * 0.16, cos(angle * 1.3) * 0.2)
   body_gravity[id] = idx
 var scale_g: float = float(game.G[idx]) / float(ProjectSettings.get_setting("physics/3d/default_gravity"))
 body.gravity_scale = scale_g
 body.linear_damp = 0.08 if idx == 3 else 0.0
 body.angular_damp = 0.08 if idx == 3 else 0.0

func _physics_process(dt: float):
 teleport_pulse_clock += dt
 var glow: float = 0.9 + 0.65 * (0.5 + 0.5 * sin(teleport_pulse_clock * 2.8))
 for mat in teleport_pulse_mats:
  if mat != null:
   mat.emission_energy_multiplier = glow
 for body in game.cargo:
  _sync_body(body)
 for body in game.props:
  _sync_body(body)

func _control_prompt(id: String, pilot_rid: RID) -> Dictionary:
 var control: Dictionary = controls[id]
 var root: Node3D = control.root
 var body: StaticBody3D = control.body
 var point: Vector3 = root.global_position + root.global_basis.z * 0.78 + Vector3.UP * 0.78
 var distance: float = game.head.global_position.distance_to(point)
 var max_reach: float = 3.0 if id == "shuttle_dock_terminal" else REACH
 if distance > max_reach:
  return {}
 var query := PhysicsRayQueryParameters3D.create(game.head.global_position, point, 1, [pilot_rid, body.get_rid()])
 if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
  return {}
 var title := str(control.title)
 var actions: Array[Dictionary] = []
 if id == "breaker_panel":
  title += " · " + ("POWER ON" if east_powered else "POWER FAILURE")
  actions.append({"key": KEY_Y, "label": "Y  Cut East Wing power" if east_powered else "Y  Restore East Wing power", "action": toggle_east_power})
 elif id == "shuttle_dock_terminal":
  title += " · BAY 01"
  actions.append({"key": KEY_Y, "label": "Y  Enter Shuttle Dock", "action": func(): game.enter_shuttle_dock()})
 else:
  var gravity_name: String = "FOLLOW STATION" if east_gravity<0 else WORLDS[east_gravity]
  title += " · " + (gravity_name if east_powered else "OFFLINE")
  if east_powered:
   actions.append({"key": KEY_Y, "label": "Y  Cycle East Wing gravity", "action": cycle_east_gravity})
   if east_gravity>=0:
    actions.append({"key": KEY_H, "label": "H  Follow station gravity", "action": follow_station_gravity})
 return {"title": title, "actions": actions, "distance": distance}

func best_prompt() -> Dictionary:
 var best := {}
 var best_distance := INF
 var pilot_rid: RID = game.pilot.get_rid()
 for id in ["breaker_panel", "gravity_console", "shuttle_dock_terminal"]:
  var candidate := _control_prompt(id, pilot_rid)
  if candidate.is_empty() or float(candidate.distance)>=best_distance:
   continue
  best = candidate
  best_distance = float(candidate.distance)
 return best
