extends Node3D

# 6-gate orbital flight tutorial course (non-blocking) + 6-target training range + twin nose pulse cannons.
const Art := preload("res://art_model.gd")
const ShipCatalog := preload("res://ship_catalog.gd")
const GATE_SPECS := [
	{"pos": Vector3(0.0, 2.0, -62.0), "prompt": "COURSE 1/6 · FORWARD THRUST — Push left pad up to fly through Gate 1", "voice": "Gate one ahead. Push the move pad forward to clear the launch lane."},
	{"pos": Vector3(48.0, 16.0, -118.0), "prompt": "COURSE 2/6 · STRAFE & CLIMB — Strafe right and tap UP through Gate 2", "voice": "Gate two. Strafe right and tap up to climb through the ring."},
	{"pos": Vector3(108.0, 24.0, -210.0), "prompt": "COURSE 3/6 · TURN & COAST — Use right pad to swing around Asterion", "voice": "Gate three. Use the turn pad to swing wide around Asterion."},
	{"pos": Vector3(0.0, 112.0, -215.0), "prompt": "COURSE 4/6 · BOOST ARC — Hold BOOST over the ring, then coast", "voice": "Gate four above the station. Hold boost, then release and coast."},
	{"pos": Vector3(-108.0, 22.0, -210.0), "prompt": "COURSE 5/6 · BRAKE & RANGE — Hold BRAKE to steady, test FIRE on range targets", "voice": "Gate five. Hold brake to steady your drift. Target drones are in your firing lane."},
	{"pos": Vector3(-46.0, 6.0, -92.0), "prompt": "COURSE 6/6 · FINAL APPROACH — Slow under 2.2 m/s, align on BAY 01 and tap DOCK", "voice": "Final approach. Slow below two point two meters per second, align on Bay One, and tap Dock."},
]

const RANGE_SPECS := [
	Vector3(-58.0, 2.0, -76.0),
	Vector3(-78.0, 12.0, -92.0),
	Vector3(-62.0, 22.0, -112.0),
	Vector3(-98.0, 6.0, -118.0),
	Vector3(-84.0, 24.0, -138.0),
	Vector3(-114.0, 14.0, -148.0),
]

const GATE_RADIUS := 7.2
const GATE_CLEAR_DIST := 10.5
const TARGET_RADIUS := 2.4
const CANNON_RANGE := 260.0
const CANNON_ASSIST_RADIUS := 2.6

var dock
var gates: Array[Node3D] = []
var gate_mats: Array[StandardMaterial3D] = []
var course_active := true
var current_gate := 0
var course_started := false
var course_completed := false
var course_elapsed := 0.0

var targets: Dictionary = {} # StaticBody3D -> {index, base, hp, core_mat, ring, phase}
var range_shots := 0
var range_hits := 0
var range_cleared := 0
var range_elapsed := 0.0
var range_started := false
var range_respawn_timer := 0.0
var range_clock := 0.0
var range_root: Node3D
var gates_root: Node3D
var chevrons_root: Node3D
var chevron_nodes: Array[Node3D] = []
var chevron_mats: Array[StandardMaterial3D] = []
var landmarks_root: Node3D
var corvette_turrets: Array[Node3D] = []
var monolith_outer: Node3D
var monolith_inner: Node3D
var monolith_core: Node3D
var sentinel_pods: Dictionary = {} # StaticBody3D -> {hp, petals, eye_mat, base, bloom, phase}
var ambient_freighter: Node3D
var ambient_drone: Node3D

func setup(dock_ref):
	dock = dock_ref
	gates_root = Node3D.new()
	gates_root.name = "TutorialGates"
	add_child(gates_root)
	range_root = Node3D.new()
	range_root.name = "TrainingRange"
	add_child(range_root)
	chevrons_root = Node3D.new()
	chevrons_root.name = "GuideChevrons"
	add_child(chevrons_root)
	_build_gates()
	_build_breadcrumbs()
	spawn_range()
	_build_orbital_landmarks()
	_refresh_gate_visuals()

func _build_orbital_landmarks():
	landmarks_root = Node3D.new()
	landmarks_root.name = "OrbitalLandmarks"
	add_child(landmarks_root)
	corvette_turrets.clear()
	sentinel_pods.clear()

	# Moored sister-ship expedition corvette east of Asterion (clear of G3 & CommSatellite).
	var corv: Node3D = Art.load_scene("human_corvette")
	if corv != null:
		corv.name = "MooredCorvette"
		corv.position = Vector3(145.0, 28.0, -165.0)
		corv.rotation.y = deg_to_rad(-115.0)
		var cbody := StaticBody3D.new()
		cbody.name = "CorvetteBody"
		cbody.collision_layer = 1
		cbody.collision_mask = 5
		var ccol := CollisionShape3D.new()
		var cs := SphereShape3D.new()
		cs.radius = 10.0
		ccol.shape = cs
		cbody.add_child(ccol)
		corv.add_child(cbody)
		for tname in ["Turret_Dorsal", "Turret_Ventral"]:
			var tn := corv.find_child(tname, true, false) as Node3D
			if tn != null:
				corvette_turrets.append(tn)
		landmarks_root.add_child(corv)

	# Counter-rotating alien geometric relic monolith at the northwest sector edge.
	var mono: Node3D = Art.load_scene("alien_monolith")
	if mono != null:
		mono.name = "AlienMonolith"
		mono.position = Vector3(-195.0, 48.0, -340.0)
		var mbody := StaticBody3D.new()
		mbody.name = "MonolithBody"
		mbody.collision_layer = 1
		mbody.collision_mask = 5
		var mcol := CollisionShape3D.new()
		var ms := SphereShape3D.new()
		ms.radius = 11.0
		mcol.shape = ms
		mbody.add_child(mcol)
		mono.add_child(mbody)
		monolith_outer = mono.find_child("OuterRing", true, false) as Node3D
		monolith_inner = mono.find_child("InnerRing", true, false) as Node3D
		monolith_core = mono.find_child("SingularityCore", true, false) as Node3D
		landmarks_root.add_child(mono)

	# 4 destructible blooming alien sentinel mines ringing AsteroidCluster (-115, 62, -275).
	var pod_offsets := [
		Vector3(26.0, 8.0, 18.0),
		Vector3(-24.0, -10.0, 22.0),
		Vector3(18.0, -14.0, -26.0),
		Vector3(-26.0, 12.0, -20.0),
	]
	var cluster_center := Vector3(-115.0, 62.0, -275.0)
	var pod_tpl: Node3D = Art.load_scene("alien_sentinel_pod")
	for i in pod_offsets.size():
		var body := StaticBody3D.new()
		body.name = "SentinelPod_%d" % (i + 1)
		body.collision_layer = 2
		body.collision_mask = 0
		body.position = cluster_center + pod_offsets[i]
		var col := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 2.2
		col.shape = sh
		body.add_child(col)
		var petals: Array[Node3D] = []
		var eye_mat := StandardMaterial3D.new()
		eye_mat.albedo_color = Color("b64aff")
		eye_mat.emission_enabled = true
		eye_mat.emission = Color("b64aff")
		eye_mat.emission_energy_multiplier = 2.2
		if pod_tpl != null:
			var pmodel := pod_tpl.duplicate() as Node3D
			pmodel.name = "PodModel"
			for pi in 4:
				var pn := pmodel.find_child("Petal_%d" % pi, true, false) as Node3D
				if pn != null:
					petals.append(pn)
			var eye_node := pmodel.find_child("PlasmaEye", true, false)
			if eye_node != null:
				_apply_material_to_subtree(eye_node, eye_mat)
			body.add_child(pmodel)
		landmarks_root.add_child(body)
		sentinel_pods[body] = {
			"hp": 2,
			"petals": petals,
			"eye_mat": eye_mat,
			"base": body.position,
			"bloom": 0.0,
			"phase": float(i) * 1.57,
		}
	if pod_tpl != null:
		pod_tpl.free()

	# Ambient high/low patrol traffic orbiting well outside Asterion & all tutorial gates.
	ambient_freighter = Art.load_scene("human_freighter")
	if ambient_freighter != null:
		ambient_freighter.name = "AmbientFreighter"
		ambient_freighter.rotation.y = PI
		landmarks_root.add_child(ambient_freighter)
	ambient_drone = Art.load_scene("human_recon_drone")
	if ambient_drone != null:
		ambient_drone.name = "AmbientReconDrone"
		ambient_drone.rotation.y = PI
		landmarks_root.add_child(ambient_drone)

func _build_breadcrumbs():
	chevron_nodes.clear()
	chevron_mats.clear()
	for i in 6:
		var node := Node3D.new()
		node.name = "Chevron_%d" % (i + 1)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.98, 0.72, 0.28, 0.45)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		chevron_mats.append(mat)
		for side in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(1.5, 0.14, 0.18)
			arm.mesh = bm
			arm.position = Vector3(side * 0.56, 0.0, 0.28)
			arm.rotation.y = side * 0.58
			arm.material_override = mat
			node.add_child(arm)
		node.visible = false
		chevrons_root.add_child(node)
		chevron_nodes.append(node)

func _apply_material_to_subtree(node: Node, mat: Material):
	if node == null:
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat

func announce_current_gate(force := false):
	if dock == null or not is_instance_valid(dock):
		return
	if course_active and not course_completed and current_gate < GATE_SPECS.size():
		dock.speak_guide(str(GATE_SPECS[current_gate].voice), force)

func _build_gates():
	gates.clear()
	gate_mats.clear()
	var gate_tpl: Node3D = Art.load_scene("orbital_gate")
	for i in GATE_SPECS.size():
		var spec: Dictionary = GATE_SPECS[i]
		var gpos: Vector3 = spec.pos
		var gate := Node3D.new()
		gate.name = "CourseGate_%d" % (i + 1)
		gate.position = gpos
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("5be2f5")
		mat.emission_enabled = true
		mat.emission = Color("5be2f5")
		mat.emission_energy_multiplier = 1.4
		gate_mats.append(mat)
		if gate_tpl != null:
			var model := gate_tpl.duplicate() as Node3D
			model.scale = Vector3.ONE * 1.35
			var light_node := model.find_child("GateLight", true, false)
			if light_node != null:
				_apply_material_to_subtree(light_node, mat)
			gate.add_child(model)
		else:
			for seg in 8:
				var ang := TAU * float(seg) / 8.0
				var bar := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(5.6, 0.42, 0.42)
				bar.mesh = bm
				bar.position = Vector3(cos(ang) * GATE_RADIUS, sin(ang) * GATE_RADIUS, 0.0)
				bar.rotation.z = ang + PI * 0.5
				bar.material_override = mat
				gate.add_child(bar)
		var lbl := Label3D.new()
		lbl.text = "%02d" % (i + 1)
		lbl.font_size = 96
		lbl.pixel_size = 0.025
		lbl.modulate = Color("d8fbff")
		lbl.position = Vector3(0.0, GATE_RADIUS * 1.35 + 2.2, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		gate.add_child(lbl)
		gates_root.add_child(gate)
		# Orient gate toward next waypoint (or back into Bay 01 on gate 6).
		var look_target: Vector3 = GATE_SPECS[i + 1].pos if i < GATE_SPECS.size() - 1 else Vector3(0.0, 1.5, -8.5)
		if look_target.distance_squared_to(gpos) > 1.0:
			gate.look_at(to_global(look_target), Vector3.UP)
		gates.append(gate)
	if gate_tpl != null:
		gate_tpl.free()

func _refresh_gate_visuals():
	if is_instance_valid(gates_root):
		gates_root.visible = course_active
	for i in gates.size():
		var mat := gate_mats[i]
		# Show only active gate brightly and next gate softly so rings never tangle.
		if not course_active or course_completed:
			gates[i].visible = false
		elif i == current_gate:
			gates[i].visible = true
			mat.albedo_color = Color("f4b04c")
			mat.emission = Color("f49e38")
			mat.emission_energy_multiplier = 2.0
		elif i == current_gate + 1:
			gates[i].visible = true
			mat.albedo_color = Color("46bfd4")
			mat.emission = Color("3ea7bc")
			mat.emission_energy_multiplier = 0.55
		else:
			gates[i].visible = false

func reset_course():
	current_gate = 0
	course_elapsed = 0.0
	course_started = false
	course_completed = false
	course_active = true
	_refresh_gate_visuals()

func toggle_course() -> bool:
	if course_completed:
		reset_course()
		return true
	course_active = not course_active
	_refresh_gate_visuals()
	return course_active

func spawn_range():
	for body in targets.keys():
		if is_instance_valid(body):
			body.queue_free()
	targets.clear()
	range_cleared = 0
	range_elapsed = 0.0
	range_started = false
	range_respawn_timer = 0.0

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color("1f2e3a")
	frame_mat.metallic = 0.72
	frame_mat.roughness = 0.34
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color("5be2f5")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("5be2f5")
	ring_mat.emission_energy_multiplier = 1.5

	var target_tpl: Node3D = Art.load_scene("range_target")
	for i in RANGE_SPECS.size():
		var body := StaticBody3D.new()
		body.name = "RangeTarget_%d" % (i + 1)
		body.collision_layer = 2
		body.collision_mask = 0
		body.position = RANGE_SPECS[i]
		var col := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = TARGET_RADIUS
		col.shape = shape
		body.add_child(col)

		var core_mat := StandardMaterial3D.new()
		core_mat.albedo_color = Color("ff651d")
		core_mat.emission_enabled = true
		core_mat.emission = Color("ff651d")
		core_mat.emission_energy_multiplier = 2.0
		var ring: Node3D = null

		if target_tpl != null:
			var model := target_tpl.duplicate() as Node3D
			var core_node := model.find_child("Core", true, false)
			if core_node != null:
				_apply_material_to_subtree(core_node, core_mat)
			ring = model.find_child("HaloRing", true, false) as Node3D
			body.add_child(model)
		else:
			var core := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(2.2, 2.2, 2.2)
			core.mesh = cm
			core.rotation = Vector3(PI * 0.25, PI * 0.25, 0.0)
			core.material_override = core_mat
			body.add_child(core)

			var ring_mesh := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 2.2
			tm.outer_radius = 2.55
			tm.rings = 24
			tm.ring_segments = 8
			ring_mesh.mesh = tm
			ring_mesh.material_override = ring_mat
			body.add_child(ring_mesh)
			ring = ring_mesh

			for side in [-1, 1]:
				var fin := MeshInstance3D.new()
				var fm := BoxMesh.new()
				fm.size = Vector3(0.45, 3.8, 0.45)
				fin.mesh = fm
				fin.position = Vector3(side * 2.5, 0.0, 0.0)
				fin.material_override = frame_mat
				body.add_child(fin)

		range_root.add_child(body)
		targets[body] = {
			"index": i,
			"base": RANGE_SPECS[i],
			"hp": 2,
			"core_mat": core_mat,
			"ring": ring,
			"phase": float(i) * 1.37,
		}
	if target_tpl != null:
		target_tpl.free()

func reset_range():
	range_shots = 0
	range_hits = 0
	spawn_range()

func _physics_process(dt: float):
	if dock == null or not is_instance_valid(dock) or dock.shuttle == null:
		return
	range_clock += dt
	if range_started and not targets.is_empty():
		range_elapsed += dt

	# Animate training range targets with gentle orbital bob + spinning halo.
	for body in targets.keys():
		if not is_instance_valid(body):
			targets.erase(body)
			continue
		var info: Dictionary = targets[body]
		var t: float = range_clock + float(info.phase)
		var base: Vector3 = info.base
		body.position = base + Vector3(sin(t * 0.55) * 1.6, sin(t * 0.9) * 1.1, cos(t * 0.45) * 1.2)
		var ring: Node3D = info.ring
		if is_instance_valid(ring):
			ring.rotation.y += dt * 1.1
			ring.rotation.x = sin(t * 0.7) * 0.35

	if range_respawn_timer > 0.0:
		range_respawn_timer -= dt
		if range_respawn_timer <= 0.0:
			spawn_range()

	# Animate external orbital landmarks (corvette turrets, alien monolith rings, sentinel mines, ambient traffic).
	for i in corvette_turrets.size():
		var ct := corvette_turrets[i]
		if is_instance_valid(ct):
			ct.rotation.y = sin(range_clock * 0.25 + float(i) * 2.1) * 0.65
	if is_instance_valid(monolith_outer):
		monolith_outer.rotation.y += dt * 0.35
	if is_instance_valid(monolith_inner):
		monolith_inner.rotation.y -= dt * 0.62
		monolith_inner.rotation.x += dt * 0.18
	if is_instance_valid(monolith_core):
		monolith_core.rotation.y += dt * 1.15
	var ship_pos_lm: Vector3 = dock.shuttle.global_position
	for pbody in sentinel_pods.keys():
		if not is_instance_valid(pbody):
			sentinel_pods.erase(pbody)
			continue
		var pinfo: Dictionary = sentinel_pods[pbody]
		var dist_ship: float = ship_pos_lm.distance_to(pbody.global_position)
		var target_bloom := 1.0 if dist_ship <= 55.0 else 0.0
		pinfo.bloom = move_toward(float(pinfo.bloom), target_bloom, dt * 1.8)
		var bloom := float(pinfo.bloom)
		var base_p: Vector3 = pinfo.base
		pbody.position = base_p + Vector3(0.0, sin(range_clock * 0.8 + float(pinfo.phase)) * 0.7, 0.0)
		pbody.rotation.y += dt * (0.35 + bloom * 0.9)
		var petals: Array = pinfo.petals
		for pi in petals.size():
			var pn := petals[pi] as Node3D
			if is_instance_valid(pn):
				var open_ang := bloom * 0.68
				pn.rotation.x = open_ang if pi == 0 else (-open_ang if pi == 2 else 0.0)
				pn.rotation.z = open_ang if pi == 3 else (-open_ang if pi == 1 else 0.0)
		var emat: StandardMaterial3D = pinfo.eye_mat
		if emat != null:
			emat.emission_energy_multiplier = 1.6 + bloom * 2.2 + 0.6 * sin(range_clock * 4.5 + float(pinfo.phase))
	var orbit_center := Vector3(0.0, 18.0, -210.0)
	if is_instance_valid(ambient_freighter):
		var fa := range_clock * 0.065
		var fpos := orbit_center + Vector3(cos(fa) * 175.0, 82.0, sin(fa) * 175.0)
		ambient_freighter.position = fpos
		ambient_freighter.look_at(orbit_center + Vector3(cos(fa + 0.05) * 175.0, 82.0, sin(fa + 0.05) * 175.0), Vector3.UP)
		ambient_freighter.rotate_y(PI)
	if is_instance_valid(ambient_drone):
		var da := -range_clock * 0.14 + 1.8
		var dpos := orbit_center + Vector3(cos(da) * 175.0, -48.0, sin(da) * 175.0)
		ambient_drone.position = dpos
		ambient_drone.look_at(orbit_center + Vector3(cos(da - 0.06) * 175.0, -48.0, sin(da - 0.06) * 175.0), Vector3.UP)
		ambient_drone.rotate_y(PI)

	# Update pulsing 3D breadcrumb chevrons toward active gate or Bay 01.
	var show_chevs: bool = dock.shuttle.flight_mode == 1
	var chev_target := Vector3.ZERO
	var chev_col := Color(0.98, 0.72, 0.28)
	if show_chevs:
		if course_active and not course_completed and current_gate < gates.size():
			chev_target = gates[current_gate].global_position
		else:
			chev_target = dock.home.origin
			chev_col = Color(0.37, 0.95, 0.66)
		var ship_pos: Vector3 = dock.shuttle.global_position
		var span := chev_target - ship_pos
		var dist := span.length()
		if dist < 28.0:
			show_chevs = false
		else:
			var dir := span / dist
			var max_ahead := dist - 12.0
			for i in chevron_nodes.size():
				var cn := chevron_nodes[i]
				var cm := chevron_mats[i]
				var along := 18.0 + float(i) * 12.0
				if along > max_ahead:
					cn.visible = false
					continue
				var pos := ship_pos + dir * along
				cn.visible = true
				cn.global_position = pos
				var up := Vector3.RIGHT if absf(dir.y) > 0.98 else Vector3.UP
				cn.look_at(chev_target, up)
				var wave := 0.20 + 0.65 * (0.5 + 0.5 * sin(range_clock * 6.0 - float(i) * 0.9))
				cm.albedo_color = Color(chev_col.r, chev_col.g, chev_col.b, wave)
	if not show_chevs:
		for cn in chevron_nodes:
			cn.visible = false

	# Check tutorial course gate progression in FREE flight.
	if dock.shuttle.flight_mode == 1 and course_active and not course_completed and current_gate < gates.size():
		if course_started:
			course_elapsed += dt
		var gate := gates[current_gate]
		if dock.shuttle.global_position.distance_to(gate.global_position) <= GATE_CLEAR_DIST:
			if not course_started:
				course_started = true
			current_gate += 1
			if current_gate >= gates.size():
				course_completed = true
				dock.input_hint = "FLIGHT COURSE COMPLETE · %.1fs · Tap COURSE to run again" % course_elapsed
				dock._play_sfx("lift", -4.0, 1.45)
				dock.speak_guide("Flight course complete in %.0f seconds. Bay One is cleared for docking, or keep flying free." % course_elapsed, true)
			else:
				dock._play_sfx("lift", -6.0, 1.25 + float(current_gate) * 0.08)
				announce_current_gate(true)
			_refresh_gate_visuals()

func fire_cannons() -> Dictionary:
	if dock == null or not is_instance_valid(dock) or dock.shuttle == null:
		return {"fired": false, "hit": false, "destroyed": false, "target_hit": false}
	var ship = dock.shuttle
	if ship.flight_mode != 1:
		dock.input_hint = "Undock from Bay 01 to arm pulse cannons."
		return {"fired": false, "hit": false, "destroyed": false, "target_hit": false}

	var tspec := ShipCatalog.turret_spec(str(dock.active_turret_id) if dock.get("active_turret_id") != null else ShipCatalog.DEFAULT_TURRET)
	var cannon_range := float(tspec.get("range_m", CANNON_RANGE))
	var bolt_col: Color = tspec.get("bolt_color", Color("a6fbff"))
	var base_dmg := int(tspec.get("dmg", 1))
	var core_dmg := int(tspec.get("core_dmg", 2))
	var splash_r := float(tspec.get("splash_radius", 0.0))
	var shot_pitch := float(tspec.get("pitch", 1.85))

	var cam: Camera3D = dock.cockpit_cam
	var origin: Vector3 = cam.global_position if is_instance_valid(cam) else ship.global_position + Vector3.UP * 1.2
	var forward: Vector3 = -cam.global_basis.z if is_instance_valid(cam) else -ship.global_basis.z
	forward = forward.normalized()
	var end_pos: Vector3 = origin + forward * cannon_range

	var query := PhysicsRayQueryParameters3D.create(origin, end_pos, 7, [ship.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var hit_body: Node = hit.get("collider") if not hit.is_empty() else null
	var hit_point: Vector3 = hit.get("position", end_pos) if not hit.is_empty() else end_pos
	var hit_normal: Vector3 = hit.get("normal", -forward) if not hit.is_empty() else -forward

	# Generous halo-ring aim assist for moving 6-DOF shots on phone.
	if not targets.has(hit_body) and not sentinel_pods.has(hit_body):
		var best_dist := CANNON_ASSIST_RADIUS
		var best_body: StaticBody3D = null
		var best_pt := Vector3.ZERO
		for body in targets.keys():
			if not is_instance_valid(body):
				continue
			var closest := Geometry3D.get_closest_point_to_segment(body.global_position, origin, hit_point)
			var d := closest.distance_to(body.global_position)
			if d < best_dist:
				best_dist = d
				best_body = body
				best_pt = closest
		for body in sentinel_pods.keys():
			if not is_instance_valid(body):
				continue
			var closest := Geometry3D.get_closest_point_to_segment(body.global_position, origin, hit_point)
			var d := closest.distance_to(body.global_position)
			if d < best_dist:
				best_dist = d
				best_body = body
				best_pt = closest
		if best_body != null:
			hit_body = best_body
			hit_point = best_pt
			hit_normal = (origin - best_pt).normalized()

	range_shots += 1
	range_started = true
	dock._play_sfx("clank", -7.0, shot_pitch)
	if dock.has_method("kick_turret_recoil"):
		dock.kick_turret_recoil()

	# Spawn twin hardpoint turret bolts + muzzle flash.
	var muzzles: Array = dock.get_turret_muzzle_positions() if dock.has_method("get_turret_muzzle_positions") else [ship.to_global(Vector3(-0.52, 0.56, -2.35)), ship.to_global(Vector3(0.52, 0.56, -2.35))]
	for muzzle in muzzles:
		_spawn_bolt(muzzle, hit_point, bolt_col)
		_spawn_flash(muzzle, bolt_col, 3.2, 0.06)

	var target_hit := targets.has(hit_body)
	var pod_hit := sentinel_pods.has(hit_body)
	var enc_hit := false
	var destroyed := false
	if dock.get("encounters") != null and is_instance_valid(dock.encounters) and dock.encounters.has_method("apply_player_shot"):
		var eres: Dictionary = dock.encounters.apply_player_shot(origin, forward, hit_point, tspec)
		enc_hit = bool(eres.get("hit", false))
		destroyed = destroyed or bool(eres.get("destroyed", false))
	if target_hit:
		range_hits += 1
		ship.show_hit_marker()
		var core_dist := hit_point.distance_to(hit_body.global_position)
		destroyed = _damage_range_target(hit_body, core_dmg if core_dist < 1.25 else base_dmg, hit_point, hit_normal) or destroyed
	elif pod_hit:
		ship.show_hit_marker()
		destroyed = _damage_sentinel_pod(hit_body, core_dmg, hit_point, hit_normal) or destroyed
	elif not hit.is_empty():
		_spawn_sparks(hit_point, hit_normal, 10, bolt_col)
		_spawn_flash(hit_point, bolt_col, 3.5, 0.08)

	if splash_r > 0.0:
		for other in targets.keys().duplicate():
			if other != hit_body and is_instance_valid(other) and other.global_position.distance_to(hit_point) <= splash_r:
				destroyed = _damage_range_target(other, maxi(1, base_dmg - 1), other.global_position, Vector3.UP) or destroyed
		for pother in sentinel_pods.keys().duplicate():
			if pother != hit_body and is_instance_valid(pother) and pother.global_position.distance_to(hit_point) <= splash_r:
				destroyed = _damage_sentinel_pod(pother, maxi(1, base_dmg - 1), pother.global_position, Vector3.UP) or destroyed

	return {"fired": true, "hit": target_hit or pod_hit or enc_hit or not hit.is_empty(), "destroyed": destroyed, "target_hit": target_hit}

func _damage_range_target(body: Node, dmg: int, hit_point: Vector3, hit_normal: Vector3) -> bool:
	if not targets.has(body):
		return false
	var info: Dictionary = targets[body]
	info.hp = int(info.hp) - dmg
	_spawn_sparks(hit_point, hit_normal, 14, Color("ff9e38"))
	_spawn_flash(hit_point, Color("ffb555"), 5.5, 0.12)
	if int(info.hp) <= 0:
		var burst_at: Vector3 = body.global_position
		targets.erase(body)
		(body as CollisionObject3D).collision_layer = 0
		body.queue_free()
		range_cleared += 1
		_spawn_sparks(burst_at, Vector3.UP, 28, Color("ff6b28"))
		_spawn_flash(burst_at, Color("ff9238"), 12.0, 0.25)
		dock._play_sfx("lift", -4.0, 0.55)
		if targets.is_empty():
			var acc := (100.0 * float(range_hits) / maxf(1.0, float(range_shots)))
			dock.input_hint = "RANGE CLEAR · %.1fs · %.0f%% ACC · Respawning..." % [range_elapsed, acc]
			dock.speak_guide("All six range targets destroyed. Resetting orbital target drones.", true)
			range_respawn_timer = 5.0
		return true
	var cmat: StandardMaterial3D = info.core_mat
	cmat.albedo_color = Color("ffd94a")
	cmat.emission = Color("ffc436")
	cmat.emission_energy_multiplier = 3.2
	dock._play_sfx("clank", -5.0, 1.35)
	return false

func _damage_sentinel_pod(body: Node, dmg: int, hit_point: Vector3, hit_normal: Vector3) -> bool:
	if not sentinel_pods.has(body):
		return false
	var info: Dictionary = sentinel_pods[body]
	info.hp = int(info.hp) - dmg
	_spawn_sparks(hit_point, hit_normal, 14, Color("c850ff"))
	_spawn_flash(hit_point, Color("c850ff"), 6.0, 0.14)
	if int(info.hp) <= 0:
		var burst_at: Vector3 = body.global_position
		sentinel_pods.erase(body)
		(body as CollisionObject3D).collision_layer = 0
		body.queue_free()
		_spawn_sparks(burst_at, Vector3.UP, 28, Color("b64aff"))
		_spawn_flash(burst_at, Color("b64aff"), 12.0, 0.26)
		dock._play_sfx("lift", -4.0, 0.48)
		if dock.get("encounters") != null and is_instance_valid(dock.encounters) and not bool(dock.encounters.active):
			dock.encounters.start_wave(1)
		return true
	return false

func _spawn_bolt(from: Vector3, to: Vector3, col := Color("a6fbff")):
	var delta := to - from
	var length := delta.length()
	if length < 0.2:
		return
	var bolt := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.08, length)
	bolt.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	bolt.material_override = mat
	add_child(bolt)
	bolt.global_position = from + delta * 0.5
	var up := Vector3.RIGHT if absf((delta / length).y) > 0.98 else Vector3.UP
	bolt.look_at(to, up)
	var tw := bolt.create_tween()
	tw.tween_property(bolt, "scale", Vector3(0.05, 0.05, 1.0), 0.11)
	tw.tween_callback(bolt.queue_free)

func _spawn_flash(at: Vector3, col: Color, radius: float, duration: float):
	var light := OmniLight3D.new()
	light.light_color = col
	light.omni_range = radius
	light.light_energy = 4.5
	add_child(light)
	light.global_position = at
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, duration)
	tw.tween_callback(light.queue_free)

func _spawn_sparks(at: Vector3, normal: Vector3, count: int, col: Color):
	var spray := CPUParticles3D.new()
	spray.amount = count
	spray.one_shot = true
	spray.explosiveness = 1.0
	spray.lifetime = 0.55
	spray.direction = normal
	spray.spread = 180.0
	spray.initial_velocity_min = 4.0
	spray.initial_velocity_max = 16.0
	spray.gravity = Vector3.ZERO
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.42, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mesh.material = mat
	spray.mesh = mesh
	spray.particle_flag_align_y = true
	spray.finished.connect(spray.queue_free)
	add_child(spray)
	spray.global_position = at
	spray.emitting = true

func snapshot() -> Dictionary:
	return {
		"course_active": course_active,
		"current_gate": current_gate,
		"course_started": course_started,
		"course_completed": course_completed,
		"course_elapsed": course_elapsed,
		"range_cleared": range_cleared,
	}

func restore(data: Dictionary) -> void:
	course_active = bool(data.get("course_active", true))
	current_gate = clampi(int(data.get("current_gate", 0)), 0, gates.size())
	course_started = bool(data.get("course_started", false))
	course_completed = bool(data.get("course_completed", false))
	course_elapsed = maxf(0.0, float(data.get("course_elapsed", 0.0)))
	range_cleared = clampi(int(data.get("range_cleared", 0)), 0, RANGE_SPECS.size())
	_refresh_gate_visuals()

func get_hud_state() -> Dictionary:
	var has_gate: bool = course_active and not course_completed and current_gate < gates.size()
	var tpos: Array = []
	for body in targets.keys():
		if is_instance_valid(body):
			tpos.append(body.global_position)
	return {
		"active": course_active,
		"gate_index": current_gate,
		"gate_total": gates.size(),
		"gate_pos": gates[current_gate].global_position if has_gate else Vector3.ZERO,
		"has_gate": has_gate,
		"prompt": str(GATE_SPECS[current_gate].prompt) if has_gate else "",
		"course_time": course_elapsed,
		"course_done": course_completed,
		"range_cleared": range_cleared,
		"range_total": RANGE_SPECS.size(),
		"target_positions": tpos,
	}
