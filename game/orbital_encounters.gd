extends Node3D
## Active Jolt orbital combat encounters & breach dropships (T28c).
## Opt-in (dormant at dock startup): spawns alien_dart interceptors and an
## alien_weaver breach dropship armed with alien_beam_emitter & alien_plasma_mortar.

signal dropship_intercepted
signal breach_escalated

const Art := preload("res://art_model.gd")
const APPROACH_POINT := Vector3(0.0, 18.0, -148.0)
const MONOLITH_TRIGGER_RADIUS := 90.0
const BREACH_DISTANCE := 35.0
const BREACH_COUNTDOWN_S := 45.0
const ASSIST_RADIUS := 4.8

var dock
var active := false
var wave_index := 0
var hostiles: Dictionary = {} # RigidBody3D -> metadata dict
var enemy_bolts: Array[Dictionary] = []
var breach_timer := 0.0
var monolith_triggered := false
var _clock := 0.0
var _bolt_root: Node3D
var _ships_root: Node3D

func setup(dock_ref) -> void:
	dock = dock_ref
	_ships_root = Node3D.new()
	_ships_root.name = "HostileShips"
	add_child(_ships_root)
	_bolt_root = Node3D.new()
	_bolt_root.name = "HostileBolts"
	add_child(_bolt_root)

func start_wave(wave_idx := 1) -> int:
	if dock == null or not is_instance_valid(dock):
		return 0
	if active:
		return hostiles.size()
	active = true
	wave_index = wave_idx
	breach_timer = BREACH_COUNTDOWN_S
	var anchor := APPROACH_POINT
	if dock.course != null and is_instance_valid(dock.course) and dock.course.landmarks_root != null:
		var mono: Node = dock.course.landmarks_root.get_node_or_null("AlienMonolith")
		if mono is Node3D:
			anchor = (mono as Node3D).global_position + Vector3(36.0, 6.0, 42.0)
	_spawn_dart(anchor + Vector3(-22.0, 8.0, 14.0), 0)
	_spawn_dart(anchor + Vector3(24.0, -4.0, 18.0), 1)
	_spawn_weaver(anchor + Vector3(0.0, 6.0, -12.0))
	if dock.has_method("speak_guide"):
		dock.speak_guide("Hostile contacts inbound! Alien Weaver breach dropship detected — intercept before it reaches Asterion.", true)
	if dock.get("input_hint") != null:
		dock.input_hint = "ORBITAL SKIRMISH WAVE %d · Intercept Alien Weaver dropship (%.0fs)" % [wave_index, breach_timer]
	return hostiles.size()

func _spawn_dart(world_pos: Vector3, idx: int) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.name = "AlienDart_%d" % (idx + 1)
	rb.mass = 650.0
	rb.gravity_scale = 0.0
	rb.linear_damp = 0.4
	rb.angular_damp = 1.4
	rb.collision_layer = 6
	rb.collision_mask = 5
	var col := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 2.6
	col.shape = sh
	rb.add_child(col)
	var model: Node3D = Art.load_scene("alien_dart")
	var core_ring: Node3D = null
	var fins: Array[Node3D] = []
	var mandibles: Array[Node3D] = []
	if model != null:
		model.name = "DartModel"
		model.rotation.y = PI
		rb.add_child(model)
		core_ring = model.find_child("CoreRing", true, false) as Node3D
		for nm in ["WingFin_L", "WingFin_R"]:
			var fn := model.find_child(nm, true, false) as Node3D
			if fn != null:
				fins.append(fn)
		for nm in ["Mandible_L", "Mandible_R"]:
			var mn := model.find_child(nm, true, false) as Node3D
			if mn != null:
				mandibles.append(mn)
	_ships_root.add_child(rb)
	rb.global_position = world_pos
	hostiles[rb] = {
		"kind": "alien_dart",
		"hp": 4,
		"max_hp": 4,
		"radius": 2.6,
		"phase": float(idx) * 2.1,
		"fire_cd": 2.4 + float(idx) * 0.9,
		"core_ring": core_ring,
		"fins": fins,
		"mandibles": mandibles,
		"fin_base_z": [fins[0].rotation.z if fins.size() > 0 else 0.0, fins[1].rotation.z if fins.size() > 1 else 0.0],
		"mand_base_y": [mandibles[0].rotation.y if mandibles.size() > 0 else 0.0, mandibles[1].rotation.y if mandibles.size() > 1 else 0.0],
	}
	return rb

func _spawn_weaver(world_pos: Vector3) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.name = "AlienWeaver_Dropship"
	rb.mass = 2400.0
	rb.gravity_scale = 0.0
	rb.linear_damp = 0.4
	rb.angular_damp = 1.4
	rb.collision_layer = 6
	rb.collision_mask = 5
	var col := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 4.6
	col.shape = sh
	rb.add_child(col)
	var model: Node3D = Art.load_scene("alien_weaver")
	var petals: Array[Node3D] = []
	var tendrils: Array[Node3D] = []
	if model != null:
		model.name = "WeaverModel"
		model.rotation.y = PI
		rb.add_child(model)
		for nm in ["CarapacePetal_L", "CarapacePetal_R"]:
			var pn := model.find_child(nm, true, false) as Node3D
			if pn != null:
				petals.append(pn)
		for nm in ["Tendril_L", "Tendril_R"]:
			var tn := model.find_child(nm, true, false) as Node3D
			if tn != null:
				tendrils.append(tn)
	var beam: Node3D = Art.load_scene("alien_beam_emitter")
	var gimbal: Node3D = null
	var focus: Node3D = null
	if beam != null:
		beam.name = "BeamEmitterMount"
		beam.position = Vector3(0.0, 2.35, -0.4)
		beam.rotation.y = PI
		beam.scale = Vector3.ONE * 0.85
		rb.add_child(beam)
		gimbal = beam.find_child("GimbalCore", true, false) as Node3D
		focus = beam.find_child("FocusPetals", true, false) as Node3D
	var mortar: Node3D = Art.load_scene("alien_plasma_mortar")
	var bio_turret: Node3D = null
	var mandible_barrel: Node3D = null
	if mortar != null:
		mortar.name = "PlasmaMortarMount"
		mortar.position = Vector3(0.0, -2.05, -0.9)
		mortar.rotation.x = PI
		mortar.rotation.y = PI
		mortar.scale = Vector3.ONE * 0.85
		rb.add_child(mortar)
		bio_turret = mortar.find_child("BioTurret", true, false) as Node3D
		mandible_barrel = mortar.find_child("MandibleBarrel", true, false) as Node3D
	_ships_root.add_child(rb)
	rb.global_position = world_pos
	hostiles[rb] = {
		"kind": "alien_weaver",
		"hp": 10,
		"max_hp": 10,
		"radius": 4.6,
		"phase": 0.6,
		"fire_cd": 3.2,
		"petals": petals,
		"tendrils": tendrils,
		"gimbal": gimbal,
		"focus": focus,
		"bio_turret": bio_turret,
		"mandible_barrel": mandible_barrel,
		"petal_base_z": [petals[0].rotation.z if petals.size() > 0 else 0.0, petals[1].rotation.z if petals.size() > 1 else 0.0],
		"tendril_base_x": [tendrils[0].rotation.x if tendrils.size() > 0 else 0.0, tendrils[1].rotation.x if tendrils.size() > 1 else 0.0],
	}
	return rb

func _physics_process(dt: float) -> void:
	_clock += dt
	if dock == null or not is_instance_valid(dock) or dock.shuttle == null:
		return
	var ship = dock.shuttle
	var in_free: bool = (ship.flight_mode == 1)

	# Opt-in monolith proximity trigger (only when player flies near sector-edge AlienMonolith).
	if not active and not monolith_triggered and in_free and dock.course != null and is_instance_valid(dock.course) and dock.course.landmarks_root != null:
		var mono: Node = dock.course.landmarks_root.get_node_or_null("AlienMonolith")
		if mono is Node3D and ship.global_position.distance_to((mono as Node3D).global_position) <= MONOLITH_TRIGGER_RADIUS:
			monolith_triggered = true
			start_wave(1)

	# Step active enemy bolts regardless of whether wave just ended.
	for i in range(enemy_bolts.size() - 1, -1, -1):
		var eb: Dictionary = enemy_bolts[i]
		var node: Node3D = eb.node
		if not is_instance_valid(node):
			enemy_bolts.remove_at(i)
			continue
		eb.life = float(eb.life) - dt
		node.global_position += (eb.vel as Vector3) * dt
		if in_free and node.global_position.distance_to(ship.global_position) <= 2.8:
			ship.hull_health = maxf(1.0, float(ship.hull_health) - float(eb.dmg))
			if dock.course != null and is_instance_valid(dock.course):
				dock.course._spawn_sparks(node.global_position, Vector3.UP, 10, eb.color)
			node.queue_free()
			enemy_bolts.remove_at(i)
			continue
		if float(eb.life) <= 0.0:
			node.queue_free()
			enemy_bolts.remove_at(i)

	if not active:
		return

	var weaver_alive := false
	for rb in hostiles.keys().duplicate():
		if not is_instance_valid(rb):
			hostiles.erase(rb)
			continue
		var info: Dictionary = hostiles[rb]
		var ph := _clock + float(info.phase)
		if info.kind == "alien_dart":
			var offset := Vector3(cos(ph * 0.7) * 32.0, sin(ph * 0.9) * 10.0, sin(ph * 0.7) * 32.0)
			var target_pt: Vector3 = ship.global_position + offset
			var to_t: Vector3 = target_pt - rb.global_position
			var desired_v: Vector3 = to_t.normalized() * clampf(to_t.length() * 0.5, 4.0, 22.0) if to_t.length() > 0.2 else Vector3.ZERO
			rb.apply_central_force((desired_v - rb.linear_velocity) * rb.mass * 1.4)
			var cr: Node3D = info.get("core_ring")
			if is_instance_valid(cr):
				cr.rotation.z += dt * 3.8
			var fins: Array = info.get("fins", [])
			var fbz: Array = info.get("fin_base_z", [0.0, 0.0])
			for fi in fins.size():
				var fn := fins[fi] as Node3D
				if is_instance_valid(fn):
					fn.rotation.z = float(fbz[fi]) + sin(ph * 3.2) * 0.22 * (1.0 if fi == 0 else -1.0)
			var mands: Array = info.get("mandibles", [])
			var mby: Array = info.get("mand_base_y", [0.0, 0.0])
			for mi in mands.size():
				var mn := mands[mi] as Node3D
				if is_instance_valid(mn):
					mn.rotation.y = float(mby[mi]) + sin(ph * 2.4) * 0.16 * (1.0 if mi == 0 else -1.0)
		elif info.kind == "alien_weaver":
			weaver_alive = true
			var to_app: Vector3 = APPROACH_POINT - rb.global_position
			var dist_app: float = to_app.length()
			var des_v: Vector3 = to_app.normalized() * clampf(dist_app * 0.35, 1.5, 12.0) if dist_app > 4.0 else Vector3.ZERO
			rb.apply_central_force((des_v - rb.linear_velocity) * rb.mass * 0.9)
			var petals: Array = info.get("petals", [])
			var pbz: Array = info.get("petal_base_z", [0.0, 0.0])
			for pi in petals.size():
				var pn := petals[pi] as Node3D
				if is_instance_valid(pn):
					pn.rotation.z = float(pbz[pi]) + (0.28 + 0.18 * sin(ph * 1.9)) * (1.0 if pi == 0 else -1.0)
			var tendrils: Array = info.get("tendrils", [])
			var tbx: Array = info.get("tendril_base_x", [0.0, 0.0])
			for ti in tendrils.size():
				var tn := tendrils[ti] as Node3D
				if is_instance_valid(tn):
					tn.rotation.x = float(tbx[ti]) + sin(ph * 2.6 + float(ti)) * 0.25
			var gimbal: Node3D = info.get("gimbal")
			if is_instance_valid(gimbal):
				gimbal.rotation.y += dt * 0.95
			var focus: Node3D = info.get("focus")
			if is_instance_valid(focus):
				focus.rotation.z -= dt * 2.4
			var bt: Node3D = info.get("bio_turret")
			if is_instance_valid(bt):
				bt.rotation.y = sin(ph * 1.1) * 0.65
			var mb: Node3D = info.get("mandible_barrel")
			if is_instance_valid(mb):
				mb.rotation.x = sin(ph * 2.1) * 0.18
			if dist_app <= BREACH_DISTANCE:
				breach_timer = maxf(0.0, breach_timer - dt)
			else:
				breach_timer = maxf(0.0, breach_timer - dt * 0.35)
			if breach_timer <= 0.0:
				_escalate_breach()
				return

		# Gently face player shuttle & fire periodic bolts during active free flight.
		var to_ship: Vector3 = ship.global_position - rb.global_position
		if in_free and to_ship.length() > 1.0 and to_ship.length() < 160.0:
			info.fire_cd = float(info.fire_cd) - dt
			if float(info.fire_cd) <= 0.0:
				info.fire_cd = 2.6 if info.kind == "alien_dart" else 3.4
				_spawn_enemy_bolt(rb.global_position, to_ship.normalized(), info.kind)

	if not weaver_alive and hostiles.is_empty():
		active = false
		if dock.get("input_hint") != null:
			dock.input_hint = "ORBITAL SKIRMISH CLEAR · Return to Bay 01"

func _spawn_enemy_bolt(from_pos: Vector3, dir: Vector3, kind: String) -> void:
	var is_weaver := (kind == "alien_weaver")
	var col := Color("ff8038") if is_weaver else Color("c850ff")
	var bolt := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.42 if is_weaver else 0.24
	bolt.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	bolt.material_override = mat
	_bolt_root.add_child(bolt)
	bolt.global_position = from_pos + dir * 3.5
	enemy_bolts.append({
		"node": bolt,
		"vel": dir * (58.0 if is_weaver else 74.0),
		"life": 3.5,
		"dmg": 4.0 if is_weaver else 2.0,
		"color": col,
	})

func apply_player_shot(origin: Vector3, forward: Vector3, hit_point: Vector3, tspec: Dictionary) -> Dictionary:
	if hostiles.is_empty():
		return {"hit": false, "destroyed": false}
	var base_dmg := int(tspec.get("dmg", 1))
	var core_dmg := int(tspec.get("core_dmg", 2))
	var splash_r := float(tspec.get("splash_radius", 0.0))
	var range_m := float(tspec.get("range_m", 260.0))
	var seg_end := origin + forward.normalized() * range_m
	var best_rb: RigidBody3D = null
	var best_d := ASSIST_RADIUS
	var best_pt := hit_point
	for rb in hostiles.keys():
		if not is_instance_valid(rb):
			continue
		var info: Dictionary = hostiles[rb]
		var r := float(info.get("radius", 2.6))
		var closest := Geometry3D.get_closest_point_to_segment(rb.global_position, origin, seg_end)
		var d := closest.distance_to(rb.global_position)
		if d <= r + best_d:
			best_d = d - r
			best_rb = rb
			best_pt = closest
	var any_hit := false
	var any_destroyed := false
	if best_rb != null:
		any_hit = true
		any_destroyed = _damage_hostile(best_rb, core_dmg, best_pt, forward) or any_destroyed
	if splash_r > 0.0:
		for rb in hostiles.keys().duplicate():
			if rb != best_rb and is_instance_valid(rb):
				var sp_center := best_pt if best_rb != null else hit_point
				if rb.global_position.distance_to(sp_center) <= splash_r:
					any_hit = true
					any_destroyed = _damage_hostile(rb, maxi(1, base_dmg), rb.global_position, forward) or any_destroyed
	return {"hit": any_hit, "destroyed": any_destroyed}

func _damage_hostile(rb: RigidBody3D, dmg: int, hit_pt: Vector3, forward: Vector3) -> bool:
	if not hostiles.has(rb) or not is_instance_valid(rb):
		return false
	var info: Dictionary = hostiles[rb]
	info.hp = int(info.hp) - dmg
	rb.sleeping = false
	var imp_mag := 4200.0 if info.kind == "alien_dart" else 5600.0
	rb.apply_central_impulse(forward.normalized() * imp_mag)
	if dock != null and dock.course != null and is_instance_valid(dock.course):
		dock.course._spawn_sparks(hit_pt, -forward.normalized(), 16, Color("c850ff"))
		dock.course._spawn_flash(hit_pt, Color("c850ff"), 6.5, 0.14)
	if dock != null and dock.shuttle != null:
		dock.shuttle.show_hit_marker()
	if int(info.hp) <= 0:
		var was_weaver: bool = (info.kind == "alien_weaver")
		var burst_at: Vector3 = rb.global_position
		hostiles.erase(rb)
		rb.collision_layer = 0
		rb.queue_free()
		if dock != null and dock.course != null and is_instance_valid(dock.course):
			dock.course._spawn_sparks(burst_at, Vector3.UP, 32, Color("ff7a28"))
			dock.course._spawn_flash(burst_at, Color("ff8038"), 15.0, 0.30)
		if dock != null and dock.has_method("_play_sfx"):
			dock._play_sfx("lift", -3.0, 0.44)
		if was_weaver:
			if dock != null and dock.get("pending_station_breach") != null:
				dock.pending_station_breach = false
			dropship_intercepted.emit()
			if dock != null and dock.has_method("speak_guide"):
				dock.speak_guide("Alien Weaver dropship destroyed! Interior breach averted.", true)
		if hostiles.is_empty():
			active = false
		return true
	return false

func _escalate_breach() -> void:
	if dock != null and dock.get("pending_station_breach") != null:
		dock.pending_station_breach = true
	breach_escalated.emit()
	if dock != null and dock.has_method("speak_guide"):
		dock.speak_guide("Warning! Alien Weaver reached Asterion hull. Return to Atrium immediately to repel the breach!", true)
	if dock != null and dock.get("input_hint") != null:
		dock.input_hint = "BREACH IN PROGRESS · Dock in Bay 01 and return to Atrium!"
	clear_wave()

func clear_wave() -> void:
	active = false
	for rb in hostiles.keys().duplicate():
		if is_instance_valid(rb):
			rb.queue_free()
	hostiles.clear()
	for eb in enemy_bolts:
		if is_instance_valid(eb.node):
			eb.node.queue_free()
	enemy_bolts.clear()
