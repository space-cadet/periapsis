extends Node3D

const MEDKIT_MAX := 4
const LOCKER_REACH := 2.6
const DROP_PROMPT_REACH := 2.4
const DROP_AUTO_REACH := 1.15
const MAX_DROPS := 12
const RESTOCK_INTERVAL := 180.0
const COMBAT_DROP_CHANCE := 0.65
const DEFAULT_AMOUNTS := {"rifle_ammo":12,"pistol_ammo":8,"medkit":1}
const DROP_LABELS := {"rifle_ammo":"rifle ammo","pistol_ammo":"pistol ammo","medkit":"medkit"}
const MINT := Color("5be5b5")
const AMBER := Color("f49e38")
const CYAN := Color("6be8ff")
const LOW_AMBER := Color("ffae52")
const EMPTY_RED := Color("d94c4c")
const DROP_KINDS := ["rifle_ammo","pistol_ammo","medkit"]

var game
var rng := RandomNumberGenerator.new()
var lockers := {}
var drops: Array[Dictionary] = []
var clock := 0.0
var cabinet_meshes: Array = []
var drop_meshes := {}

func _load_drop_meshes():
	var art_loader = preload("res://art_model.gd")
	var mapping := {"rifle_ammo":"ammo_pack_rifle","pistol_ammo":"ammo_pack_pistol","medkit":"medkit_pack"}
	var center_xf := Transform3D(Basis.IDENTITY,Vector3(0,-0.08,0))
	for kind in mapping:
		var scene: Node3D = art_loader.load_scene(mapping[kind])
		if not scene:
			continue
		var entries := []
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
			entries.append({"mesh":mi.mesh,"transform":center_xf*rel,"material":mi.material_override})
		scene.free()
		if not entries.is_empty():
			drop_meshes[kind] = entries

func _load_cabinet_meshes():
	var scene := preload("res://art_model.gd").load_scene("supply_cabinet")
	if not scene:
		return
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi or not mi.mesh:
			continue
		var rel := Transform3D.IDENTITY
		var cur: Node = mi
		while cur and cur != scene:
			if cur is Node3D:
				rel = (cur as Node3D).transform * rel
			cur = cur.get_parent()
		cabinet_meshes.append({"mesh": mi.mesh, "transform": rel, "material": mi.material_override})
	scene.free()

func _ready():
	game = get_parent()
	rng.randomize()
	_load_cabinet_meshes()
	_load_drop_meshes()
	_build_lockers()

func set_seed(seed_val: int):
	rng.seed = seed_val

func _make_locker(id: String, title: String, label_text: String, world_pos: Vector3, yaw: float, size: Vector3, body_color: Color, trim_color: Color, led_color: Color, stock: Dictionary, is_medical := false):
	var body := StaticBody3D.new()
	body.name = id
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	body.position = world_pos
	body.rotation.y = yaw
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var led: MeshInstance3D
	var sign := Label3D.new()
	if not cabinet_meshes.is_empty():
		shape.size = Vector3(1.32, 1.93, 0.53)
		col.shape = shape
		col.position = Vector3(0, 0.965, 0.035)
		body.add_child(col)
		for entry in cabinet_meshes:
			var mi := MeshInstance3D.new()
			mi.mesh = entry.mesh
			mi.transform = entry.transform
			if entry.material:
				mi.material_override = entry.material
			body.add_child(mi)
		led = game.part(body, Vector3(0, 1.84, 0.308), Vector3(0.72, 0.055, 0.02), led_color, true)
		sign.position = Vector3(0, 2.06, 0.25)
	else:
		shape.size = size
		col.shape = shape
		col.position.y = size.y * 0.5
		body.add_child(col)
		game.part(body, Vector3(0, size.y * 0.5, 0), size, body_color)
		game.part(body, Vector3(0, size.y - 0.07, size.z * 0.5 + 0.01), Vector3(size.x * 0.94, 0.12, 0.03), trim_color)
		game.part(body, Vector3(0, 0.10, size.z * 0.5 + 0.01), Vector3(size.x * 0.94, 0.16, 0.03), trim_color)
		led = game.part(body, Vector3(0, size.y * 0.72, size.z * 0.5 + 0.018), Vector3(size.x * 0.58, 0.055, 0.025), led_color, true)
		if is_medical:
			game.part(body, Vector3(0, size.y * 0.48, size.z * 0.5 + 0.016), Vector3(0.32, 0.09, 0.02), MINT, true)
			game.part(body, Vector3(0, size.y * 0.48, size.z * 0.5 + 0.016), Vector3(0.09, 0.32, 0.02), MINT, true)
		else:
			for i in 3:
				game.part(body, Vector3(-0.24 + i * 0.24, size.y * 0.46, size.z * 0.5 + 0.016), Vector3(0.14, 0.26, 0.02), AMBER)
		sign.position = Vector3(0, size.y - 0.26, size.z * 0.5 + 0.022)
	body.add_child(sign)
	sign.font_size = 54
	sign.text = label_text
	sign.modulate = Color("fff3db")
	lockers[id] = {
		"id": id,
		"title": title,
		"body": body,
		"led": led,
		"depth": 0.60 if not cabinet_meshes.is_empty() else size.z,
		"stock": stock,
	}
	refresh_locker_visuals(id)

func _build_lockers():
	var med_pos: Vector3 = game.DOCK * Vector3(-4.55, 0.0, 11.5)
	_make_locker(
		"med_bay",
		"Medical Cabinet",
		"MEDICAL  /  CABINET",
		med_pos,
		PI * 0.5,
		Vector3(1.25, 1.75, 0.55),
		game.PEARL,
		game.BLUE,
		MINT,
		{"kind": "medical", "medkits": 4, "max_medkits": 4, "restock_timer": 0.0},
		true
	)
	_make_locker(
		"cargo_armory",
		"Cargo Armory",
		"ARMORY  /  AMMO",
		Vector3(-7.98, 0.0, 9.0),
		PI * 0.5,
		Vector3(1.40, 1.80, 0.60),
		game.DARK,
		AMBER,
		AMBER,
		{"kind": "ammo", "rifle": 72, "max_rifle": 72, "pistol": 48, "max_pistol": 48, "restock_timer": 0.0},
		false
	)
	_make_locker(
		"lab_supply",
		"Lab Emergency Locker",
		"LAB  /  SUPPLIES",
		game.DOCK * Vector3(35.5, 0.0, 11.4),
		0.0,
		Vector3(1.32, 1.85, 0.56),
		game.PEARL,
		game.BLUE,
		MINT,
		{"kind": "combined", "medkits": 2, "max_medkits": 2, "rifle": 24, "max_rifle": 24, "pistol": 16, "max_pistol": 16, "restock_timer": 0.0},
		true
	)

func refresh_locker_visuals(id: String):
	if not lockers.has(id):
		return
	var entry: Dictionary = lockers[id]
	var stock: Dictionary = entry.stock
	var mat := entry.led.material_override as StandardMaterial3D
	if not mat:
		return
	var ratio := 0.0
	var full_color := MINT if stock.kind in ["medical", "combined"] else AMBER
	if stock.kind == "medical":
		ratio = float(stock.medkits) / float(stock.max_medkits)
	elif stock.kind == "combined":
		ratio = float(stock.medkits + stock.rifle + stock.pistol) / float(stock.max_medkits + stock.max_rifle + stock.max_pistol)
	else:
		ratio = float(stock.rifle + stock.pistol) / float(stock.max_rifle + stock.max_pistol)
	var tint := EMPTY_RED if ratio <= 0.0 else (LOW_AMBER if ratio < 0.35 else full_color)
	mat.albedo_color = tint
	mat.emission = tint

func locker_stock(id: String) -> Dictionary:
	return lockers[id].stock if lockers.has(id) else {}

func take_medkit(id: String) -> bool:
	if not lockers.has(id):
		return false
	var stock: Dictionary = lockers[id].stock
	if stock.kind not in ["medical", "combined"]:
		return false
	if stock.medkits <= 0:
		game.info("Medical Cabinet empty")
		return false
	if game.medkits >= MEDKIT_MAX:
		game.info("Medkits full (%d/%d)" % [game.medkits, MEDKIT_MAX])
		return false
	stock.medkits -= 1
	game.medkits += 1
	refresh_locker_visuals(id)
	if game.get("soundscape"):
		game.soundscape.cue("Objects", "lift", lockers[id].body.global_position, -5.0, 1.3)
	game.station.note("Took medkit from Medical Cabinet")
	game.info("Medkit taken (%d/%d)" % [game.medkits, MEDKIT_MAX])
	return true

func treat_wounds(id: String) -> bool:
	if not lockers.has(id):
		return false
	var stock: Dictionary = lockers[id].stock
	if stock.kind not in ["medical", "combined"]:
		return false
	if stock.medkits <= 0:
		game.info("Medical Cabinet empty")
		return false
	if game.vitality.health(game.pilot) >= 100.0:
		game.info("Health already full")
		return false
	stock.medkits -= 1
	game.vitality.heal(game.pilot, 50.0)
	refresh_locker_visuals(id)
	if game.get("soundscape"):
		game.soundscape.cue("Objects", "lift", lockers[id].body.global_position, -6.0, 1.05)
	game.station.note("Treated wounds at Medical Cabinet")
	game.info("Wounds treated   %d / 100 HP" % ceili(game.vitality.health(game.pilot)))
	return true

func resupply_ammo(id: String) -> bool:
	if not lockers.has(id):
		return false
	var stock: Dictionary = lockers[id].stock
	if stock.kind not in ["ammo", "combined"]:
		return false
	if stock.rifle <= 0 and stock.pistol <= 0:
		game.info("Cargo Armory empty")
		return false
	var max_r: int = game.slot_reserve_max(0) if game.has_method("slot_reserve_max") else int(game.RESERVE_MAX[0])
	var max_p: int = game.slot_reserve_max(1) if game.has_method("slot_reserve_max") else int(game.RESERVE_MAX[1])
	var need_r: int = max_r - game.reserve[0]
	var need_p: int = max_p - game.reserve[1]
	var gren_topped := false
	if game.get("utility_ammo") is Dictionary and int(game.utility_ammo.get("human_grenade", 0)) < 3:
		game.utility_ammo["human_grenade"] = 3
		gren_topped = true
	if need_r <= 0 and need_p <= 0 and not gren_topped:
		game.info("Ammunition reserves full")
		return false
	var got_r: int = mini(need_r, stock.rifle)
	var got_p: int = mini(need_p, stock.pistol)
	if got_r <= 0 and got_p <= 0:
		game.info("Needed ammunition out of stock")
		return false
	game.reserve[0] += got_r
	game.reserve[1] += got_p
	stock.rifle -= got_r
	stock.pistol -= got_p
	refresh_locker_visuals(id)
	if game.get("soundscape"):
		game.soundscape.cue("Objects", "clank", lockers[id].body.global_position, -5.0, 1.15)
	game.station.note("Resupplied ammo at Cargo Armory (+%d rifle, +%d pistol)" % [got_r, got_p])
	game.info("Resupplied   +%d rifle   +%d pistol" % [got_r, got_p])
	return true

func spawn_drop(kind: String, world_pos: Vector3, amount := 0, lin_vel := Vector3.ZERO, ang_vel := Vector3.ZERO) -> RigidBody3D:
	if kind not in DROP_KINDS:
		return null
	if drops.size() >= MAX_DROPS:
		_remove_drop_at(0)
	var qty: int = amount if amount > 0 else int(DEFAULT_AMOUNTS[kind])
	var body := RigidBody3D.new()
	preload("res://material_body.gd").configure_rigid(body, "prop", DROP_LABELS[kind], 1.2, {"layer": 4, "mask": 7, "weldable": false})
	var g_idx: int = clampi(game.gravity_index, 0, 3)
	body.gravity_scale = float(game.G[g_idx]) / float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	body.linear_damp = 0.08 if g_idx == 3 else 0.0
	body.angular_damp = 0.08 if g_idx == 3 else 0.0
	add_child(body)
	if game != null and game.get("pilot") is PhysicsBody3D:
		body.add_collision_exception_with(game.pilot)
	body.position = world_pos
	body.linear_velocity = lin_vel
	body.angular_velocity = ang_vel
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.30, 0.16, 0.22)
	col.shape = shape
	body.add_child(col)
	if drop_meshes.has(kind):
		for entry in drop_meshes[kind]:
			var mi := MeshInstance3D.new()
			mi.mesh = entry.mesh
			mi.transform = entry.transform
			if entry.material:
				mi.material_override = entry.material
			body.add_child(mi)
	else:
		var tint: Color = MINT if kind == "medkit" else (AMBER if kind == "rifle_ammo" else CYAN)
		var base: Color = game.PEARL if kind == "medkit" else game.DARK
		game.part(body, Vector3.ZERO, shape.size, base)
		game.part(body, Vector3(0, 0.015, 0), Vector3(0.315, 0.045, 0.235), tint, true)
		if kind == "medkit":
			game.part(body, Vector3(0, 0.088, 0), Vector3(0.11, 0.02, 0.036), MINT, true)
			game.part(body, Vector3(0, 0.088, 0), Vector3(0.036, 0.02, 0.11), MINT, true)
	drops.append({"body": body, "kind": kind, "amount": qty, "full_notice_at": -10.0})
	return body

func _remove_drop_at(index: int):
	if index < 0 or index >= drops.size():
		return
	var entry: Dictionary = drops[index]
	if game.held == entry.body:
		game.held = null
	if is_instance_valid(entry.body):
		entry.body.collision_layer = 0
		entry.body.queue_free()
	drops.remove_at(index)

func on_alien_defeated(world_pos: Vector3):
	if game != null and game.has_method("unlock_weapon"):
		var wc = preload("res://weapon_catalog.gd")
		for aid in wc.alien_ids():
			if game.unlock_weapon(aid):
				var label := str(wc.spec(aid).get("label", aid))
				game.station.note("Salvaged alien weapon: " + label)
				game.info("SALVAGED: " + label + " (Armory)")
				break
	if rng.randf() > COMBAT_DROP_CHANCE:
		return
	var w_rifle := 0.45
	var w_pistol := 0.30
	var w_med := 0.25
	if game.vitality.health(game.pilot) < 60.0 or game.medkits == 0:
		w_med += 0.25
	if game.reserve[0] + game.ammo[0] <= 12:
		w_rifle += 0.20
	if game.reserve[1] + game.ammo[1] <= 8:
		w_pistol += 0.15
	var roll := rng.randf() * (w_rifle + w_pistol + w_med)
	var kind := "medkit"
	if roll < w_rifle:
		kind = "rifle_ammo"
	elif roll < w_rifle + w_pistol:
		kind = "pistol_ammo"
	var scatter := Vector3(rng.randf_range(-0.6, 0.6), 0.5, rng.randf_range(-0.6, 0.6))
	var spin := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
	spawn_drop(kind, world_pos, 0, scatter, spin)

func _anchors() -> Array[Vector3]:
	return [
		game.DOCK * Vector3(16.0, 4.18, -11.5),
		game.DOCK * Vector3(-10.5, 0.18, 8.5),
		game.DOCK * Vector3(-12.2, 0.18, -2.5),
		game.DOCK * Vector3(16.5, 0.18, 9.5),
		game.DOCK * Vector3(6.5, 4.18, -12.5),
		Vector3(-6.2, 2.18, -10.5),
		Vector3(6.8, 0.18, -9.5),
		Vector3(-6.8, 0.18, 2.5),
	]

func spawn_initial_drops(count := 3):
	var pool := _anchors()
	var n := mini(count, pool.size())
	var kinds := ["rifle_ammo", "pistol_ammo", "medkit"]
	for i in n:
		var pick := rng.randi_range(i, pool.size() - 1)
		var tmp: Vector3 = pool[i]
		pool[i] = pool[pick]
		pool[pick] = tmp
		spawn_drop(kinds[i % kinds.size()], pool[i])

func collect_drop(index: int, silent_if_full := false) -> bool:
	if index < 0 or index >= drops.size():
		return false
	var entry: Dictionary = drops[index]
	var kind: String = entry.kind
	var gained := 0
	match kind:
		"rifle_ammo":
			var max_r: int = game.slot_reserve_max(0) if game.has_method("slot_reserve_max") else int(game.RESERVE_MAX[0])
			var need_r: int = max_r - game.reserve[0]
			if need_r <= 0:
				if not silent_if_full:
					game.info("Rifle reserve full")
				return false
			gained = mini(int(entry.amount), need_r)
			game.reserve[0] += gained
		"pistol_ammo":
			var max_p: int = game.slot_reserve_max(1) if game.has_method("slot_reserve_max") else int(game.RESERVE_MAX[1])
			var need_p: int = max_p - game.reserve[1]
			if need_p <= 0:
				if not silent_if_full:
					game.info("Pistol reserve full")
				return false
			gained = mini(int(entry.amount), need_p)
			game.reserve[1] += gained
		"medkit":
			if game.medkits >= MEDKIT_MAX:
				if not silent_if_full:
					game.info("Medkits full")
				return false
			gained = mini(int(entry.amount), MEDKIT_MAX - game.medkits)
			game.medkits += gained
	var pos: Vector3 = entry.body.global_position if is_instance_valid(entry.body) else game.pilot.global_position
	_remove_drop_at(index)
	if game.get("soundscape"):
		game.soundscape.cue("Objects", "lift", pos, -5.0, 1.35)
	var label := "+%d %s" % [gained, DROP_LABELS[kind]]
	game.info("Picked up " + label)
	game.station.note("Picked up " + label)
	if game.recorder:
		game.recorder.record({"event": "supply_pickup", "kind": kind, "amount": gained})
	return true

func on_gravity_changed(_prev_g: int, _next_g: int):
	# Gravity sync & Zero-G release impulses are handled globally by MaterialBody.sync_all_gravity.
	pass

func _physics_process(dt: float):
	clock += dt
	for id in lockers:
		var stock: Dictionary = lockers[id].stock
		var needs_restock := false
		if stock.kind == "medical":
			needs_restock = stock.medkits < stock.max_medkits
		elif stock.kind == "combined":
			needs_restock = stock.medkits < stock.max_medkits or stock.rifle < stock.max_rifle or stock.pistol < stock.max_pistol
		else:
			needs_restock = stock.rifle < stock.max_rifle or stock.pistol < stock.max_pistol
		if not needs_restock:
			stock.restock_timer = 0.0
			continue
		stock.restock_timer += dt
		if stock.restock_timer >= RESTOCK_INTERVAL:
			stock.restock_timer -= RESTOCK_INTERVAL
			if stock.kind == "medical":
				stock.medkits = mini(stock.max_medkits, stock.medkits + 1)
			elif stock.kind == "combined":
				stock.medkits = mini(stock.max_medkits, stock.medkits + 1)
				stock.rifle = mini(stock.max_rifle, stock.rifle + 12)
				stock.pistol = mini(stock.max_pistol, stock.pistol + 8)
			else:
				stock.rifle = mini(stock.max_rifle, stock.rifle + 12)
				stock.pistol = mini(stock.max_pistol, stock.pistol + 8)
			refresh_locker_visuals(id)
	if game.vitality and game.vitality.down(game.pilot):
		return
	var pilot_center: Vector3 = game.pilot.global_position + Vector3.UP * 0.7
	for i in range(drops.size() - 1, -1, -1):
		var entry: Dictionary = drops[i]
		if not is_instance_valid(entry.body):
			drops.remove_at(i)
			continue
		if entry.body.global_position.distance_to(pilot_center) <= DROP_AUTO_REACH:
			var silent: bool = clock - float(entry.full_notice_at) < 2.5
			if not collect_drop(i, silent) and not silent:
				entry.full_notice_at = clock

func _has_los(point: Vector3, exclude_rids: Array) -> bool:
	var query := PhysicsRayQueryParameters3D.create(game.head.global_position, point, 1, exclude_rids)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func best_prompt() -> Dictionary:
	var best_dist := INF
	var best := {}
	var head_pos: Vector3 = game.head.global_position
	var pilot_rid: RID = game.pilot.get_rid()
	for id in lockers:
		var entry: Dictionary = lockers[id]
		var body: StaticBody3D = entry.body
		var front: Vector3 = body.global_position + body.global_basis.z * (float(entry.depth) * 0.5 + 0.08) + Vector3.UP * 1.0
		var dist: float = head_pos.distance_to(front)
		if dist > LOCKER_REACH or dist >= best_dist:
			continue
		if not _has_los(front, [pilot_rid, body.get_rid()]):
			continue
		best_dist = dist
		var stock: Dictionary = entry.stock
		if stock.kind == "medical":
			if stock.medkits > 0:
				var items: Array = [{"key": KEY_Y, "label": "Y  Take medkit (%d)" % stock.medkits, "action": take_medkit.bind(id)}]
				if game.vitality.health(game.pilot) < 100.0:
					items.append({"key": KEY_H, "label": "H  Treat wounds", "action": treat_wounds.bind(id)})
				best = {"title": "Medical Cabinet · %d / %d medkits" % [stock.medkits, stock.max_medkits], "actions": items, "distance": dist}
			else:
				best = {"title": "Medical Cabinet · Empty (restocking)", "actions": [], "distance": dist}
		elif stock.kind == "combined":
			var items: Array = []
			if stock.rifle > 0 or stock.pistol > 0:
				items.append({"key": KEY_Y, "label": "Y  Resupply ammo", "action": resupply_ammo.bind(id)})
			if stock.medkits > 0:
				items.append({"key": KEY_H, "label": "H  Take medkit (%d)" % stock.medkits, "action": take_medkit.bind(id)})
			best = {"title": "Lab Locker · Rifle %d · Pistol %d · Med %d" % [stock.rifle, stock.pistol, stock.medkits], "actions": items, "distance": dist}
		else:
			if stock.rifle > 0 or stock.pistol > 0:
				best = {
					"title": "Cargo Armory · Rifle %d · Pistol %d" % [stock.rifle, stock.pistol],
					"actions": [{"key": KEY_Y, "label": "Y  Resupply ammo", "action": resupply_ammo.bind(id)}],
					"distance": dist
				}
			else:
				best = {"title": "Cargo Armory · Empty (restocking)", "actions": [], "distance": dist}
	for i in drops.size():
		var entry: Dictionary = drops[i]
		if not is_instance_valid(entry.body):
			continue
		var pos: Vector3 = entry.body.global_position
		var dist: float = head_pos.distance_to(pos)
		if dist > DROP_PROMPT_REACH or dist >= best_dist:
			continue
		if not _has_los(pos, [pilot_rid]):
			continue
		best_dist = dist
		var label_name := "medkit" if entry.kind == "medkit" else ("+%d rifle" % entry.amount if entry.kind == "rifle_ammo" else "+%d pistol" % entry.amount)
		var title := "Supply pack · " + ("Medkit (%d)" % entry.amount if entry.kind == "medkit" else ("%d rifle rounds" % entry.amount if entry.kind == "rifle_ammo" else "%d pistol rounds" % entry.amount))
		best = {
			"title": title,
			"actions": [{"key": KEY_Y, "label": "Y  Pick up " + label_name, "action": collect_drop.bind(i, false)}],
			"distance": dist
		}
	return best

func snapshot() -> Dictionary:
	var locker_data := {
		"med_bay": {
			"medkits": int(lockers["med_bay"].stock.medkits),
			"restock_timer": float(lockers["med_bay"].stock.restock_timer),
		},
		"cargo_armory": {
			"rifle": int(lockers["cargo_armory"].stock.rifle),
			"pistol": int(lockers["cargo_armory"].stock.pistol),
			"restock_timer": float(lockers["cargo_armory"].stock.restock_timer),
		},
		"lab_supply": {
			"medkits": int(lockers["lab_supply"].stock.medkits),
			"rifle": int(lockers["lab_supply"].stock.rifle),
			"pistol": int(lockers["lab_supply"].stock.pistol),
			"restock_timer": float(lockers["lab_supply"].stock.restock_timer),
		},
	}
	var drop_data := []
	for entry in drops:
		if is_instance_valid(entry.body):
			drop_data.append([
				str(entry.kind),
				int(entry.amount),
				entry.body.transform,
				entry.body.linear_velocity,
				entry.body.angular_velocity,
			])
	return {"lockers": locker_data, "drops": drop_data}

func valid(data) -> bool:
	if not data is Dictionary or not data.has_all(["lockers", "drops"]):
		return false
	if not data.lockers is Dictionary or not data.drops is Array or data.drops.size() > MAX_DROPS:
		return false
	if data.lockers.has("med_bay"):
		var med = data.lockers["med_bay"]
		if not med is Dictionary:
			return false
		var m = med.get("medkits", 4)
		var t = med.get("restock_timer", 0.0)
		if not (m is int) or m < 0 or m > 4:
			return false
		if not (t is float or t is int) or not is_finite(float(t)) or float(t) < 0.0:
			return false
	if data.lockers.has("cargo_armory"):
		var arm = data.lockers["cargo_armory"]
		if not arm is Dictionary:
			return false
		var r = arm.get("rifle", 72)
		var p = arm.get("pistol", 48)
		var t = arm.get("restock_timer", 0.0)
		if not (r is int) or r < 0 or r > 72 or not (p is int) or p < 0 or p > 48:
			return false
		if not (t is float or t is int) or not is_finite(float(t)) or float(t) < 0.0:
			return false
	if data.lockers.has("lab_supply"):
		var lab = data.lockers["lab_supply"]
		if not lab is Dictionary:
			return false
		var m = lab.get("medkits", 2)
		var r = lab.get("rifle", 24)
		var p = lab.get("pistol", 16)
		var t = lab.get("restock_timer", 0.0)
		if not (m is int) or m < 0 or m > 2 or not (r is int) or r < 0 or r > 24 or not (p is int) or p < 0 or p > 16:
			return false
		if not (t is float or t is int) or not is_finite(float(t)) or float(t) < 0.0:
			return false
	for row in data.drops:
		if not row is Array or row.size() != 5:
			return false
		if row[0] not in DROP_KINDS:
			return false
		if not (row[1] is int) or row[1] <= 0 or row[1] > 60:
			return false
		if not row[2] is Transform3D or not row[3] is Vector3 or not row[4] is Vector3:
			return false
	return true

func restore(data: Dictionary):
	for i in range(drops.size() - 1, -1, -1):
		_remove_drop_at(i)
	if data.is_empty():
		lockers["med_bay"].stock.medkits = 4
		lockers["med_bay"].stock.restock_timer = 0.0
		lockers["cargo_armory"].stock.rifle = 72
		lockers["cargo_armory"].stock.pistol = 48
		lockers["cargo_armory"].stock.restock_timer = 0.0
		lockers["lab_supply"].stock.medkits = 2
		lockers["lab_supply"].stock.rifle = 24
		lockers["lab_supply"].stock.pistol = 16
		lockers["lab_supply"].stock.restock_timer = 0.0
		refresh_locker_visuals("med_bay")
		refresh_locker_visuals("cargo_armory")
		refresh_locker_visuals("lab_supply")
		return
	var saved_lockers: Dictionary = data.get("lockers", {})
	if saved_lockers.has("med_bay"):
		var med: Dictionary = saved_lockers["med_bay"]
		lockers["med_bay"].stock.medkits = clampi(int(med.get("medkits", 4)), 0, 4)
		lockers["med_bay"].stock.restock_timer = maxf(0.0, float(med.get("restock_timer", 0.0)))
	if saved_lockers.has("cargo_armory"):
		var arm: Dictionary = saved_lockers["cargo_armory"]
		lockers["cargo_armory"].stock.rifle = clampi(int(arm.get("rifle", 72)), 0, 72)
		lockers["cargo_armory"].stock.pistol = clampi(int(arm.get("pistol", 48)), 0, 48)
		lockers["cargo_armory"].stock.restock_timer = maxf(0.0, float(arm.get("restock_timer", 0.0)))
	if saved_lockers.has("lab_supply"):
		var lab_s: Dictionary = saved_lockers["lab_supply"]
		lockers["lab_supply"].stock.medkits = clampi(int(lab_s.get("medkits", 2)), 0, 2)
		lockers["lab_supply"].stock.rifle = clampi(int(lab_s.get("rifle", 24)), 0, 24)
		lockers["lab_supply"].stock.pistol = clampi(int(lab_s.get("pistol", 16)), 0, 16)
		lockers["lab_supply"].stock.restock_timer = maxf(0.0, float(lab_s.get("restock_timer", 0.0)))
	refresh_locker_visuals("med_bay")
	refresh_locker_visuals("cargo_armory")
	refresh_locker_visuals("lab_supply")
	for row in data.get("drops", []):
		var body := spawn_drop(str(row[0]), Vector3.ZERO, int(row[1]), row[3], row[4])
		if body:
			body.transform = row[2]
			body.sleeping = false
