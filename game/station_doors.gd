extends Node3D

const Rooms := preload("res://station_rooms.gd")
const AUTONOMOUS_GROUP := &"autonomous_actor"
const PROMPT_REACH := 2.45
const AUTO_REACH := 2.65
const MINT := Color("5be5b5")
const CYAN := Color("6be8ff")
const AMBER := Color("f49e38")

var game
var doors := {}
var door_template_meshes := {}

func _ready():
	game = get_parent()
	_build_doors()

func _add_door(id: String, title: String, atrium_pos: Vector3, yaw: float, room_a: String, room_b: String, start_open := false):
	var root := Node3D.new()
	root.name = id
	add_child(root)
	root.transform = game.DOCK * Transform3D(Basis(Vector3.UP, yaw), atrium_pos)
	var leaf_l: Node3D
	var leaf_r: Node3D
	var scene := preload("res://art_model.gd").load_scene("airlock_door")
	if scene:
		root.add_child(scene)
		leaf_l = scene.find_child("DoorLeaf_L", true, false) as Node3D
		leaf_r = scene.find_child("DoorLeaf_R", true, false) as Node3D
	else:
		game.part(root, Vector3(-1.42, 1.6, 0), Vector3(0.96, 3.2, 0.42), game.DARK)
		game.part(root, Vector3(1.42, 1.6, 0), Vector3(0.96, 3.2, 0.42), game.DARK)
		game.part(root, Vector3(0, 2.86, 0), Vector3(2.0, 0.68, 0.44), game.DARK)
		leaf_l = Node3D.new()
		leaf_r = Node3D.new()
		root.add_child(leaf_l)
		root.add_child(leaf_r)
		game.part(leaf_l, Vector3(-0.48, 1.29, 0), Vector3(0.94, 2.46, 0.14), game.PEARL)
		game.part(leaf_r, Vector3(0.48, 1.29, 0), Vector3(0.94, 2.46, 0.14), game.PEARL)
	var led: MeshInstance3D = game.part(root, Vector3(0, 2.74, 0.275), Vector3(0.56, 0.09, 0.04), MINT if start_open else CYAN, true)
	var led_back: MeshInstance3D = game.part(root, Vector3(0, 2.74, -0.275), Vector3(0.56, 0.09, 0.04), MINT if start_open else CYAN, true)
	var col_l := StaticBody3D.new()
	col_l.collision_layer = 1
	col_l.collision_mask = 0
	var sl := CollisionShape3D.new()
	sl.shape = BoxShape3D.new()
	sl.shape.size = Vector3(0.94, 2.50, 0.20)
	col_l.add_child(sl)
	root.add_child(col_l)
	var col_r := StaticBody3D.new()
	col_r.collision_layer = 1
	col_r.collision_mask = 0
	var sr := CollisionShape3D.new()
	sr.shape = BoxShape3D.new()
	sr.shape.size = Vector3(0.94, 2.50, 0.20)
	col_r.add_child(sr)
	root.add_child(col_r)
	doors[id] = {
		"id": id,
		"title": title,
		"root": root,
		"leaf_l": leaf_l,
		"leaf_r": leaf_r,
		"col_l": col_l,
		"col_r": col_r,
		"led": led,
		"led_back": led_back,
		"room_a": room_a,
		"room_b": room_b,
		"open_amount": 1.0 if start_open else 0.0,
		"target_open": start_open,
		"stay_open": start_open,
		"manual_seal": false,
		"manual_override": false,
		"close_delay": 0.0,
		"leaf_l_base_x": leaf_l.position.x if leaf_l else 0.0,
		"leaf_r_base_x": leaf_r.position.x if leaf_r else 0.0,
	}
	_apply_door_visuals(id)

func _build_doors():
	_add_door("dock_door", "Dock 01 Airlock", Vector3(0.0, 0.0, 14.8), 0.0, "atrium", "cargo", true)
	_add_door("corridor_door", "East Corridor Door", Vector3(20.0, 0.0, 9.0), PI * 0.5, "atrium", "corridor", false)
	_add_door("lab_door", "Research Lab Door", Vector3(32.0, 0.0, 9.0), PI * 0.5, "corridor", "lab", false)
	_add_door("gallery_door", "Gallery Passage Door", Vector3(20.0, 4.0, -9.0), PI * 0.5, "atrium", "upper_passage", false)

func _apply_door_visuals(id: String):
	var d: Dictionary = doors[id]
	var amt: float = d.open_amount
	if is_instance_valid(d.leaf_l):
		d.leaf_l.position.x = float(d.leaf_l_base_x) - amt * 0.94
	if is_instance_valid(d.leaf_r):
		d.leaf_r.position.x = float(d.leaf_r_base_x) + amt * 0.94
	d.col_l.position = Vector3(-0.48 - amt * 0.94, 1.29, 0.0)
	d.col_r.position = Vector3(0.48 + amt * 0.94, 1.29, 0.0)
	var tint := AMBER if (d.manual_seal or d.manual_override) else (MINT if amt > 0.6 else CYAN)
	for led in [d.led, d.led_back]:
		var mat := led.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = tint
			mat.emission = tint

func _powered(id: String) -> bool:
	return not game.station_systems or game.station_systems.door_powered(id)

func is_passable(id: String) -> bool:
	if not doors.has(id):
		return true
	var d: Dictionary = doors[id]
	return not bool(d.manual_seal) and (_powered(id) or (bool(d.get("manual_override", false)) and float(d.open_amount) > 0.35))

func is_open(id: String) -> bool:
	return doors.has(id) and float(doors[id].open_amount) > 0.6

func sound_attenuation(world_a: Vector3, world_b: Vector3) -> float:
	var start_room := Rooms.room_at(world_a, game.DOCK)
	var goal_room := Rooms.room_at(world_b, game.DOCK)
	if start_room == goal_room:
		return 1.0
	var best := {start_room: 1.0}
	var settled := {}
	for _step in Rooms.ADJACENCY.size():
		var current := ""
		var current_gain := -1.0
		for room in best:
			if not settled.has(room) and float(best[room]) > current_gain:
				current = str(room)
				current_gain = float(best[room])
		if current.is_empty():
			break
		if current == goal_room:
			return current_gain
		settled[current] = true
		for neighbor in Rooms.ADJACENCY[current]:
			var door_id = Rooms.ADJACENCY[current][neighbor]
			var edge_gain := 1.0
			if door_id != null:
				var door: Dictionary = doors.get(str(door_id), {})
				edge_gain = 1.0 if float(door.get("open_amount", 0.0)) > 0.35 else 0.35
			var candidate := current_gain * edge_gain
			if candidate > float(best.get(neighbor, 0.0)):
				best[neighbor] = candidate
	return float(best.get(goal_room, 0.35))

func toggle_open(id: String) -> bool:
	if not doors.has(id):
		return false
	var d: Dictionary = doors[id]
	if d.manual_seal:
		game.info("Door sealed — unseal first")
		return false
	var powered := _powered(id)
	var next_open: bool
	if not powered:
		next_open = not bool(d.get("manual_override", false))
		d.manual_override = next_open
		game.info(d.title + (" emergency release opening" if next_open else " emergency release closing"))
	else:
		next_open = not (d.target_open or d.stay_open)
		d.manual_override = false
		game.info(d.title + (" opening" if next_open else " closing"))
	d.stay_open = next_open
	d.target_open = next_open
	d.close_delay = 0.0
	if game.get("soundscape"):
		game.soundscape.cue("Objects", "clank", d.root.global_position + Vector3.UP * 1.4, -7.0, 0.82)
	if game.get("breach"):
		game.breach.emit_sound(d.root.global_position, 10.0, "door")
	_apply_door_visuals(id)
	return true

func toggle_seal(id: String) -> bool:
	if not doors.has(id):
		return false
	var d: Dictionary = doors[id]
	d.manual_seal = not bool(d.manual_seal)
	if d.manual_seal:
		d.manual_override = false
		d.stay_open = false
		d.target_open = false
		d.close_delay = 0.0
	if game.get("soundscape"):
		game.soundscape.cue("Objects", "clank", d.root.global_position + Vector3.UP * 1.4, -6.0, 0.65)
	if game.get("breach"):
		game.breach.emit_sound(d.root.global_position, 10.0, "door")
	game.station.note(("Sealed " if d.manual_seal else "Unsealed ") + d.title)
	game.info(d.title + (" sealed" if d.manual_seal else " unsealed"))
	_apply_door_visuals(id)
	return true

func clear_emergency_overrides():
	for id in doors:
		var d: Dictionary = doors[id]
		if bool(d.get("manual_override", false)):
			d.manual_override = false
			d.target_open = false
			d.stay_open = false
			d.close_delay = 0.0
			_apply_door_visuals(id)

func _someone_near(center: Vector3) -> bool:
	if game.pilot.global_position.distance_to(center) <= AUTO_REACH and absf(game.pilot.global_position.y - center.y) < 2.0:
		return true
	var vit = game.get("vitality")
	for node in get_tree().get_nodes_in_group(AUTONOMOUS_GROUP):
		if not (node is Node3D) or not is_instance_valid(node) or not (node as Node3D).is_visible_in_tree():
			continue
		if vit != null and vit.down(node):
			continue
		var np := (node as Node3D).global_position
		if np.distance_to(center) <= AUTO_REACH and absf(np.y - center.y) < 2.2:
			return true
	return false

func open_door_rids() -> Array[RID]:
	# Retracted door leaves occupy real side pockets (|offset| >= 0.95 m), so keep them solid
	# to whisker rays; StationNav routes strictly through the clear center doorway throat.
	return []

func is_waiting_for_door(actor_world: Vector3, desired_world_dir: Vector3) -> bool:
	var dir_flat := Vector2(desired_world_dir.x, desired_world_dir.z)
	if dir_flat.length_squared() < 0.0001:
		return false
	dir_flat = dir_flat.normalized()
	for id in doors:
		if not is_passable(id):
			continue
		var d: Dictionary = doors[id]
		if float(d.open_amount) >= 0.82:
			continue
		var dp: Vector3 = d.root.global_position
		if absf(actor_world.y - dp.y) >= 1.8:
			continue
		var to_door := Vector2(dp.x - actor_world.x, dp.z - actor_world.z)
		var dist := to_door.length()
		if dist <= 2.35 and (dist < 0.05 or to_door.normalized().dot(dir_flat) > 0.20):
			return true
	return false

func _physics_process(dt: float):
	for id in doors:
		var d: Dictionary = doors[id]
		var center: Vector3 = d.root.global_position
		var powered := _powered(id)
		if not powered and not bool(d.get("manual_override", false)):
			d.target_open = false
			d.stay_open = false
			d.close_delay = 0.0
		elif powered and not d.manual_seal and not d.stay_open:
			if _someone_near(center):
				if not d.target_open and game.get("breach"):
					game.breach.emit_sound(center, 10.0, "door")
				d.target_open = true
				d.close_delay = 3.2
			elif d.close_delay > 0.0:
				d.close_delay -= dt
				if d.close_delay <= 0.0:
					d.target_open = false
		var want := 1.0 if (not d.manual_seal and ((powered and (d.target_open or d.stay_open)) or bool(d.get("manual_override", false)))) else 0.0
		var next := move_toward(float(d.open_amount), want, dt * 1.55)
		if next != float(d.open_amount):
			d.open_amount = next
			_apply_door_visuals(id)

func best_prompt() -> Dictionary:
	var best_dist := INF
	var best := {}
	var head_pos: Vector3 = game.head.global_position
	var pilot_rid: RID = game.pilot.get_rid()
	for id in doors:
		var d: Dictionary = doors[id]
		var center: Vector3 = d.root.global_position + Vector3.UP * 1.3
		var dist := head_pos.distance_to(center)
		if dist > PROMPT_REACH or dist >= best_dist:
			continue
		var q := PhysicsRayQueryParameters3D.create(head_pos, center, 1, [pilot_rid, d.col_l.get_rid(), d.col_r.get_rid()])
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		best_dist = dist
		var powered := _powered(id)
		var state_txt := "Sealed" if d.manual_seal else ("No power" if not powered and not bool(d.get("manual_override", false)) else ("Open" if d.open_amount > 0.6 else "Closed"))
		var items := []
		if not d.manual_seal:
			var open_label := "Y  Emergency close" if bool(d.get("manual_override", false)) else "Y  Emergency release" if not powered else ("Y  Close door" if (d.target_open or d.stay_open) else "Y  Open door")
			items.append({"key": KEY_Y, "label": open_label, "action": toggle_open.bind(id)})
		items.append({"key": KEY_H, "label": "H  Unseal door" if d.manual_seal else "H  Seal door", "action": toggle_seal.bind(id)})
		best = {"title": "%s · %s" % [d.title, state_txt], "actions": items, "distance": dist}
	return best

func snapshot() -> Dictionary:
	var out := {}
	for id in doors:
		var d: Dictionary = doors[id]
		out[id] = {
			"open": bool(d.target_open or d.stay_open),
			"stay_open": bool(d.stay_open),
			"manual_seal": bool(d.manual_seal),
			"manual_override": bool(d.get("manual_override", false)),
		}
	return out

func valid(data) -> bool:
	if not data is Dictionary:
		return false
	for id in data:
		if not doors.has(id) or not data[id] is Dictionary:
			return false
		var row: Dictionary = data[id]
		if not row.get("open", false) is bool or not row.get("manual_seal", false) is bool or not row.get("manual_override", false) is bool:
			return false
	return true

func restore(data: Dictionary):
	for id in doors:
		var d: Dictionary = doors[id]
		if data.has(id):
			var row: Dictionary = data[id]
			d.manual_seal = bool(row.get("manual_seal", false))
			d.manual_override = bool(row.get("manual_override", false)) and not _powered(id) and not d.manual_seal
			d.stay_open = bool(row.get("stay_open", row.get("open", false))) and not d.manual_seal
			d.target_open = bool(row.get("open", false)) and not d.manual_seal
		else:
			var default_open: bool = (id == "dock_door")
			d.manual_seal = false
			d.manual_override = false
			d.stay_open = default_open
			d.target_open = default_open
		d.open_amount = 1.0 if (not d.manual_seal and (d.target_open or d.stay_open)) else 0.0
		d.close_delay = 0.0
		_apply_door_visuals(id)
