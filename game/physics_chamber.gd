extends Node3D
## Isolated East Wing Dynamics Chamber (05 / DYNAMICS CHAMBER).
## Local coordinates match Atrium/East Wing space (DOCK transform applied by atrium.gd):
##   x = 48.0..66.0, z = -11.5..8.5, y = 0.0..7.4
## Every specimen (inanimate cargo, active-balance articulated humanoid,
## thruster-driven drone, and leg-force creature) is a real RigidBody3D on Layer 1 / Mask 1
## running inside Jolt Physics, sharing exact collision and momentum exchange.

const MaterialBody := preload("res://material_body.gd")
const ActiveHumanoid := preload("res://active_humanoid.gd")

const WORLDS := ["EARTH", "MARS", "MOON", "ZERO G"]
const GRAVITY_VALUES := [9.81, 3.71, 1.62, 0.0]
const AUTHORITY_LEVELS := [1.0, 0.35, 0.0]
const AUTHORITY_LABELS := ["100% LIVING", "35% STUNNED", "0% LIMP"]

const CHAMBER_MIN := Vector3(48.2, 0.0, -11.3)
const CHAMBER_MAX := Vector3(65.8, 7.4, 8.3)
const DOOR_CENTER_Z := -5.5
const CONSOLE_POS := Vector3(49.5, 0.0, -2.8)
const DRONE_HOME := Vector3(58.0, 2.1, 1.5)
const HUMANOID_HOME := Vector3(57.5, 0.0, -3.5)
const CREATURE_HOME := Vector3(56.5, 0.35, 4.5)
const CONSOLE_REACH := 2.75

# Station palette accents
const PEARL := Color("d9d8c9")
const BLUE := Color("256078")
const DARK := Color("1f2a33")
const STEEL := Color("506370")
const COPPER := Color("ea944b")
const CYAN := Color("5eeeff")
const ORANGE := Color("ff7a2b")
const SLATE := Color("3b4c5a")

var game
var chamber_gravity := -1 # -1 follows East Wing / station gravity; 0..3 overrides locally.
var muscle_authority := 1.0
var authority_index := 0
var drone_thrusters_on := true

var specimens_root: Node3D
var chamber_bodies: Array[RigidBody3D] = []
var body_gravity := {}
var cargo_bodies: Array[RigidBody3D] = []

# Articulated active-muscle MPFB2 humanoid specimen
var humanoid: Node3D
var humanoid_motion_mode := 0
var humanoid_parts: Array[RigidBody3D] = []
var humanoid_rids: Array[RID] = []
var humanoid_torso: RigidBody3D
var humanoid_head: RigidBody3D
var humanoid_arm_l: RigidBody3D
var humanoid_arm_r: RigidBody3D
var humanoid_leg_l: RigidBody3D
var humanoid_leg_r: RigidBody3D
var humanoid_total_mass := 72.6

# Thruster drone specimen
var drone_body: RigidBody3D
var drone_thruster_mats: Array[StandardMaterial3D] = []

# Leg-force creature specimen
var creature_body: RigidBody3D
var creature_hop_timer := 1.4
var creature_hop_count := 0

# Console & signs
var console_body: StaticBody3D
var status_board: Label3D
var console_screen_mat: StandardMaterial3D
var last_applied_gravity := 0

func _ready():
	if game == null:
		game = get_parent()
	_build_architecture()
	_build_console()
	specimens_root = Node3D.new()
	specimens_root.name = "Specimens"
	add_child(specimens_root)
	last_applied_gravity = effective_gravity_index()
	reset_chamber()

func _make_mat(color: Color, roughness := 0.65, metallic := 0.15, emissive := false, emission_energy := 1.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emissive:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission_energy
	return mat

func _solid_box(at: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _make_mat(color, 0.72, 0.12)
	body.add_child(mesh)
	add_child(body)
	return body

func _visual_box(parent: Node3D, at: Vector3, size: Vector3, color: Color, emissive := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.material_override = _make_mat(color, 0.55 if not emissive else 0.2, 0.2, emissive, 2.0)
	parent.add_child(mi)
	return mi

func _add_light(at: Vector3, energy := 3.4, rng := 16.0, tint := Color("e6f4ff")):
	var light := OmniLight3D.new()
	light.position = at
	light.omni_range = rng
	light.light_energy = energy
	light.light_color = tint
	add_child(light)

func _build_architecture():
	# Floor, ceiling, back wall, south wall, north wall (x = 48..66, z = -11.5..8.5, y = 0..7.4)
	_solid_box(Vector3(57.0, -0.2, -1.5), Vector3(18.0, 0.4, 20.0), PEARL)
	_solid_box(Vector3(57.0, 7.6, -1.5), Vector3(18.0, 0.4, 20.0), DARK)
	_solid_box(Vector3(66.0, 3.7, -1.5), Vector3(0.4, 7.4, 20.0), PEARL)
	_solid_box(Vector3(57.0, 3.7, -11.5), Vector3(18.0, 7.4, 0.4), BLUE)
	_solid_box(Vector3(57.0, 3.7, 8.5), Vector3(18.0, 7.4, 0.4), BLUE)

	# Ceiling lights
	_add_light(Vector3(53.0, 6.2, -4.5), 3.6, 17.0)
	_add_light(Vector3(59.0, 6.2, 0.0), 4.0, 19.0)
	_add_light(Vector3(57.0, 6.2, 5.2), 3.2, 16.0)

	# Floor lane markings & safety perimeter stripes
	_visual_box(self, Vector3(53.2, 0.008, -3.0), Vector3(3.4, 0.012, 8.6), Color("2b3c47"))
	_visual_box(self, Vector3(57.5, 0.008, -3.5), Vector3(3.2, 0.012, 3.2), Color("3c4f5c"))
	_visual_box(self, Vector3(58.0, 0.008, 1.5), Vector3(3.2, 0.012, 3.2), Color("264252"))
	_visual_box(self, Vector3(56.5, 0.008, 4.5), Vector3(3.2, 0.012, 3.2), Color("3c3329"))
	for z in [-8.8, -5.5, -2.2, 1.1, 4.4, 7.2]:
		_visual_box(self, Vector3(51.4, 0.01, z), Vector3(0.14, 0.012, 1.6), ORANGE, false)
	for x in [52.0, 56.0, 60.0, 64.0]:
		_visual_box(self, Vector3(x, 0.01, -10.4), Vector3(2.2, 0.012, 0.14), COPPER, false)
		_visual_box(self, Vector3(x, 0.01, 7.4), Vector3(2.2, 0.012, 0.14), COPPER, false)

	# Interior return sign above doorway facing +X
	var door_sign := Label3D.new()
	door_sign.text = "RESEARCH LAB  /  03"
	door_sign.font_size = 132
	door_sign.modulate = Color("fff3db")
	door_sign.position = Vector3(48.35, 3.55, DOOR_CENTER_Z)
	door_sign.rotation.y = PI * 0.5
	add_child(door_sign)

	# Back-wall bay stencil
	var bay_sign := Label3D.new()
	bay_sign.text = "DYNAMICS CHAMBER  /  05\nJOLT UNIFIED RIGID-BODY BAY"
	bay_sign.font_size = 128
	bay_sign.modulate = Color("bfefff")
	bay_sign.position = Vector3(65.65, 5.2, -1.5)
	bay_sign.rotation.y = -PI * 0.5
	add_child(bay_sign)

	# Floor zone labels
	for spec in [
		[Vector3(53.2, 0.03, -7.8), "CARGO (8 / 32 / 64 kg)"],
		[Vector3(57.5, 0.03, -5.6), "HUMANOID (68 kg ARTICULATED)"],
		[Vector3(58.0, 0.03, -0.5), "DRONE (35 kg RCS)"],
		[Vector3(56.5, 0.03, 2.5), "CREATURE (18 kg HOPPER)"],
	]:
		var zl := Label3D.new()
		zl.text = str(spec[1])
		zl.font_size = 54
		zl.modulate = Color("ffe6bd")
		zl.position = spec[0]
		zl.rotation.x = -PI * 0.5
		zl.rotation.z = PI * 0.5
		add_child(zl)

func _build_console():
	var root := Node3D.new()
	root.name = "ChamberConsole"
	root.position = CONSOLE_POS
	root.rotation.y = PI * 0.5
	add_child(root)

	console_body = StaticBody3D.new()
	console_body.collision_layer = 1
	console_body.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.86, 1.32, 0.42)
	col.shape = box
	col.position = Vector3(0.0, 0.66, 0.0)
	console_body.add_child(col)
	root.add_child(console_body)

	_visual_box(root, Vector3(0.0, 0.60, 0.0), Vector3(0.82, 1.20, 0.36), DARK)
	var screen := _visual_box(root, Vector3(0.0, 0.96, 0.21), Vector3(0.64, 0.34, 0.04), CYAN, true)
	console_screen_mat = screen.material_override as StandardMaterial3D
	_visual_box(root, Vector3(0.0, 1.24, -0.02), Vector3(0.88, 0.08, 0.42), COPPER)

	# Status board floating cleanly above the doorway console
	status_board = Label3D.new()
	status_board.name = "ChamberStatusBoard"
	status_board.font_size = 64
	status_board.modulate = Color("d8f8ff")
	status_board.outline_size = 8
	status_board.position = Vector3(0.0, 2.05, 0.05)
	root.add_child(status_board)
	_refresh_status_board()

func _refresh_status_board():
	if status_board == null:
		return
	var g_idx := effective_gravity_index()
	var g_mode: String = ("FOLLOW " + str(WORLDS[g_idx])) if chamber_gravity < 0 else str(WORLDS[g_idx])
	var auth_label: String = AUTHORITY_LABELS[authority_index]
	var drone_label := "ON" if drone_thrusters_on else "OFF"
	var motion_str: String = str(ActiveHumanoid.MOTIONS[posmod(humanoid_motion_mode, ActiveHumanoid.MOTIONS.size())])
	status_board.text = "DYNAMICS CHAMBER 05\nGRAV: %s\nMUSCLE: %s\nMOTION: %s\nDRONE RCS: %s" % [g_mode, auth_label, motion_str, drone_label]
	if console_screen_mat != null:
		var col := CYAN if drone_thrusters_on and muscle_authority > 0.5 else (ORANGE if muscle_authority > 0.01 else Color("ff5c5c"))
		console_screen_mat.albedo_color = col
		console_screen_mat.emission = col

func effective_gravity_index() -> int:
	if chamber_gravity >= 0:
		return clampi(chamber_gravity, 0, 3)
	if game != null:
		var sys = game.get("station_systems")
		if sys != null and is_instance_valid(sys):
			if not sys.east_powered:
				return 3
			if sys.east_gravity >= 0:
				return clampi(int(sys.east_gravity), 0, 3)
		return clampi(int(game.gravity_index), 0, 3)
	return 0

func _gravity_accel(g_idx: int) -> float:
	if game != null and game.get("G") != null:
		return float(game.G[clampi(g_idx, 0, 3)])
	return float(GRAVITY_VALUES[clampi(g_idx, 0, 3)])

func _sync_body_gravity(body: RigidBody3D, g_idx: int, allow_lift := true):
	if not is_instance_valid(body):
		return
	var id := body.get_instance_id()
	if not body_gravity.has(id):
		body_gravity[id] = g_idx
	else:
		var prev := int(body_gravity[id])
		if prev != g_idx:
			body.sleeping = false
			if allow_lift and prev != 3 and g_idx == 3 and (game == null or body != game.get("held")):
				var angle := float(id % 997) * 0.017
				body.linear_velocity += Vector3(cos(angle) * 0.06, 0.22, sin(angle) * 0.06)
				body.angular_velocity += Vector3(sin(angle) * 0.14, cos(angle) * 0.10, cos(angle * 1.3) * 0.14)
			body_gravity[id] = g_idx
	var default_g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	body.gravity_scale = _gravity_accel(g_idx) / maxf(default_g, 0.001)
	if g_idx == 3:
		body.linear_damp = 0.08
		body.angular_damp = 0.10
	else:
		body.linear_damp = 0.0
		body.angular_damp = 0.0

func _register_body(body: RigidBody3D, kind: String, label: String, mass_kg: float, weldable := true):
	MaterialBody.configure_rigid(body, kind, label, mass_kg, {
		"layer": 1,
		"mask": 7,
		"ccd": true,
		"contact_monitor": true,
		"max_contacts": 4,
		"weldable": weldable,
		"manage_damp": true,
	})
	body.can_sleep = false
	chamber_bodies.append(body)
	var g_idx := effective_gravity_index()
	body_gravity[body.get_instance_id()] = g_idx
	var default_g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	body.gravity_scale = _gravity_accel(g_idx) / maxf(default_g, 0.001)

func _spawn_cargo(label: String, pos: Vector3, size: Vector3, mass_kg: float, tint: Color, stripe: Color) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = label.replace(" ", "")
	body.position = pos
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	_visual_box(body, Vector3.ZERO, size, tint)
	_visual_box(body, Vector3(0.0, size.y * 0.15, 0.0), Vector3(size.x + 0.012, size.y * 0.14, size.z + 0.012), stripe)
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.65
	phys_mat.bounce = 0.12
	body.physics_material_override = phys_mat
	specimens_root.add_child(body)
	_register_body(body, MaterialBody.KIND_CARGO, label, mass_kg, true)
	cargo_bodies.append(body)
	return body

func _spawn_capsule_part(part_name: String, label: String, pos: Vector3, radius: float, height: float, mass_kg: float, body_color: Color, band_color: Color) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = part_name
	body.position = pos
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	col.shape = cap
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	mi.mesh = cm
	mi.material_override = _make_mat(body_color, 0.58, 0.18)
	body.add_child(mi)
	var band := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius + 0.008
	cyl.bottom_radius = radius + 0.008
	cyl.height = 0.06
	band.mesh = cyl
	band.position = Vector3(0.0, height * 0.18, 0.0)
	band.material_override = _make_mat(band_color, 0.4, 0.3)
	body.add_child(band)
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.7
	phys_mat.bounce = 0.08
	body.physics_material_override = phys_mat
	specimens_root.add_child(body)
	_register_body(body, MaterialBody.KIND_HUMAN, label, mass_kg, false)
	humanoid_parts.append(body)
	humanoid_rids.append(body.get_rid())
	return body

func _add_6dof_joint(joint_name: String, body_a: RigidBody3D, body_b: RigidBody3D, world_pivot_local: Vector3, ang_min_deg: Vector3, ang_max_deg: Vector3) -> Generic6DOFJoint3D:
	var joint := Generic6DOFJoint3D.new()
	joint.name = joint_name
	joint.position = world_pivot_local
	joint.exclude_nodes_from_collision = true
	specimens_root.add_child(joint)
	joint.node_a = body_a.get_path()
	joint.node_b = body_b.get_path()
	# Lock translation on all axes
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	# Angular limits
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(ang_min_deg.x))
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(ang_max_deg.x))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(ang_min_deg.y))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(ang_max_deg.y))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(ang_min_deg.z))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(ang_max_deg.z))
	return joint

func _spawn_humanoid():
	var h := ActiveHumanoid.new()
	h.name = "ActiveHumanoid"
	h.model_id = "crew_scientist"
	h.motion_mode = humanoid_motion_mode
	# MPFB2 faces +Z in local space; rotate -PI/2 around Y to face -X (chamber doorway)
	h.position = HUMANOID_HOME
	h.rotation.y = -PI * 0.5
	var wp_a := to_global(Vector3(57.5, 0.0, -5.8))
	var wp_b := to_global(Vector3(57.5, 0.0, -0.5))
	h.walk_waypoints_world = [wp_a, wp_b]
	specimens_root.add_child(h)
	humanoid = h
	humanoid_parts = h.parts
	humanoid_rids = h.rids
	humanoid_torso = h.chest
	humanoid_head = h.head
	humanoid_arm_l = h.forearm_l
	humanoid_arm_r = h.forearm_r
	humanoid_leg_l = h.thigh_l
	humanoid_leg_r = h.thigh_r
	humanoid_total_mass = h.total_mass
	var g_idx := effective_gravity_index()
	var default_g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var g_scale := _gravity_accel(g_idx) / maxf(default_g, 0.001)
	for b in h.parts:
		chamber_bodies.append(b)
		body_gravity[b.get_instance_id()] = g_idx
		b.gravity_scale = g_scale

func _spawn_drone():
	drone_thruster_mats.clear()
	var body := RigidBody3D.new()
	body.name = "TestDrone"
	body.position = DRONE_HOME
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.48
	col.shape = sphere
	body.add_child(col)

	var hull := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.44
	hm.height = 0.56
	hull.mesh = hm
	hull.material_override = _make_mat(Color("2b3944"), 0.35, 0.65)
	body.add_child(hull)

	# Forward sensor eye facing -X (doorway)
	_visual_box(body, Vector3(-0.39, 0.04, 0.0), Vector3(0.10, 0.14, 0.24), ORANGE, true)

	# 4 corner RCS thruster pods
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_visual_box(body, Vector3(sx * 0.34, -0.05, sz * 0.34), Vector3(0.16, 0.22, 0.16), STEEL)
			var nozzle := _visual_box(body, Vector3(sx * 0.34, -0.19, sz * 0.34), Vector3(0.10, 0.08, 0.10), CYAN, true)
			drone_thruster_mats.append(nozzle.material_override as StandardMaterial3D)

	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.45
	phys_mat.bounce = 0.25
	body.physics_material_override = phys_mat
	specimens_root.add_child(body)
	_register_body(body, MaterialBody.KIND_ROBOT, "Test RCS Drone", 35.0, true)
	drone_body = body

func _spawn_creature():
	var body := RigidBody3D.new()
	body.name = "TestCreature"
	body.position = CREATURE_HOME
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.30
	col.shape = sphere
	body.add_child(col)

	var shell := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.38
	shell.mesh = sm
	shell.material_override = _make_mat(Color("5b8a6b"), 0.52, 0.15)
	body.add_child(shell)
	_visual_box(body, Vector3(-0.22, 0.08, -0.09), Vector3(0.06, 0.06, 0.06), COPPER, true)
	_visual_box(body, Vector3(-0.22, 0.08, 0.09), Vector3(0.06, 0.06, 0.06), COPPER, true)
	for side in [-1, 1]:
		for dz in [-0.14, 0.0, 0.14]:
			var leg := _visual_box(body, Vector3(dz, -0.16, side * 0.24), Vector3(0.05, 0.20, 0.05), DARK)
			leg.rotation.x = side * 0.45

	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.55
	phys_mat.bounce = 0.22
	body.physics_material_override = phys_mat
	specimens_root.add_child(body)
	_register_body(body, MaterialBody.KIND_CREATURE, "Test Skitter Creature", 18.0, false)
	creature_body = body
	creature_hop_timer = 1.4
	creature_hop_count = 0

func reset_chamber():
	if specimens_root == null:
		return
	# Clear held reference if pointing at a chamber body
	if game != null and game.get("held") != null and chamber_bodies.has(game.get("held")):
		game.held = null
	for child in specimens_root.get_children():
		specimens_root.remove_child(child)
		child.queue_free()
	chamber_bodies.clear()
	body_gravity.clear()
	cargo_bodies.clear()
	humanoid = null
	humanoid_parts = []
	humanoid_rids = []
	humanoid_torso = null
	humanoid_head = null
	humanoid_arm_l = null
	humanoid_arm_r = null
	humanoid_leg_l = null
	humanoid_leg_r = null
	drone_body = null
	creature_body = null

	# 3 inanimate cargo bodies (exact same solver as living/robotic specimens)
	_spawn_cargo("Light Crate", Vector3(53.0, 0.35, -5.5), Vector3(0.6, 0.6, 0.6), 8.0, STEEL, COPPER)
	_spawn_cargo("Heavy Locker", Vector3(53.0, 0.52, -3.2), Vector3(0.95, 0.95, 0.95), 32.0, BLUE, ORANGE)
	_spawn_cargo("Heavy Pallet", Vector3(53.5, 0.50, -0.5), Vector3(1.5, 0.9, 1.0), 64.0, DARK, PEARL)

	_spawn_humanoid()
	_spawn_drone()
	_spawn_creature()
	last_applied_gravity = effective_gravity_index()
	_refresh_status_board()

func cycle_gravity() -> int:
	var cur := effective_gravity_index() if chamber_gravity < 0 else chamber_gravity
	chamber_gravity = (cur + 1) % 4
	_refresh_status_board()
	if game != null and game.has_method("info"):
		game.info("Dynamics Chamber gravity   %s   %.2f m/s²" % [WORLDS[chamber_gravity], _gravity_accel(chamber_gravity)])
	return chamber_gravity

func set_muscle_authority(value: float):
	muscle_authority = clampf(value, 0.0, 1.0)
	var best_idx := 0
	var best_diff := INF
	for i in AUTHORITY_LEVELS.size():
		var d := absf(AUTHORITY_LEVELS[i] - muscle_authority)
		if d < best_diff:
			best_diff = d
			best_idx = i
	authority_index = best_idx
	_refresh_status_board()

func cycle_muscle_authority() -> float:
	authority_index = (authority_index + 1) % AUTHORITY_LEVELS.size()
	muscle_authority = AUTHORITY_LEVELS[authority_index]
	_refresh_status_board()
	if game != null and game.has_method("info"):
		game.info("Chamber humanoid muscle authority   " + AUTHORITY_LABELS[authority_index])
	return muscle_authority

func toggle_drone_thrusters() -> bool:
	drone_thrusters_on = not drone_thrusters_on
	_refresh_status_board()
	if game != null and game.has_method("info"):
		game.info("Chamber drone RCS thrusters   " + ("ON" if drone_thrusters_on else "OFF"))
	return drone_thrusters_on

func cycle_humanoid_motion() -> String:
	humanoid_motion_mode = (humanoid_motion_mode + 1) % ActiveHumanoid.MOTIONS.size()
	if is_instance_valid(humanoid):
		humanoid.set_motion(humanoid_motion_mode)
	var label: String = str(ActiveHumanoid.MOTIONS[humanoid_motion_mode])
	_refresh_status_board()
	if game != null and game.has_method("info"):
		game.info("Chamber humanoid motion   " + label)
	return label

func set_humanoid_motion(idx: int):
	humanoid_motion_mode = posmod(idx, ActiveHumanoid.MOTIONS.size())
	if is_instance_valid(humanoid):
		humanoid.set_motion(humanoid_motion_mode)
	_refresh_status_board()

func _align_torque(body: RigidBody3D, cur_dir: Vector3, target_dir: Vector3, kp: float, kd: float, max_torque: float):
	if not is_instance_valid(body) or max_torque <= 0.0:
		return
	var axis := cur_dir.cross(target_dir)
	var torque := axis * kp - body.angular_velocity * kd
	if torque.length() > max_torque:
		torque = torque.normalized() * max_torque
	body.apply_torque(torque)

func _step_humanoid(dt: float, g_idx: int, g: float):
	if not is_instance_valid(humanoid):
		return
	var look_target := Vector3.ZERO
	var held_body: RigidBody3D = null
	var threats: Array = []
	threats.append_array(cargo_bodies)
	if is_instance_valid(drone_body):
		threats.append(drone_body)
	if is_instance_valid(creature_body):
		threats.append(creature_body)
	if game != null:
		if game.get("head") != null and is_instance_valid(game.get("head")):
			look_target = game.head.global_position
		if game.get("held") is RigidBody3D:
			held_body = game.get("held")
		if game.get("cargo") != null:
			threats.append_array(game.cargo)
		if game.get("props") != null:
			threats.append_array(game.props)
	humanoid.step(dt, g_idx, g, muscle_authority, look_target, threats, held_body)

func _step_drone(g: float):
	if not is_instance_valid(drone_body):
		return
	for mat in drone_thruster_mats:
		mat.emission_energy_multiplier = 2.4 if drone_thrusters_on else 0.08
	if not drone_thrusters_on:
		return
	var target_world := to_global(DRONE_HOME)
	var pos_err := target_world - drone_body.global_position
	var force := drone_body.mass * (Vector3.UP * g + pos_err * 9.0 - drone_body.linear_velocity * 4.2)
	var max_thrust := drone_body.mass * maxf(g * 2.5, 18.0)
	if force.length() > max_thrust:
		force = force.normalized() * max_thrust
	drone_body.apply_central_force(force)

	# Attitude RCS: keep upright and nose (-X local) facing doorway
	var desired_up := Vector3.UP
	var desired_right := global_basis.x.normalized()
	_align_torque(drone_body, drone_body.global_basis.y, desired_up, 110.0, 16.0, 95.0)
	_align_torque(drone_body, drone_body.global_basis.x, desired_right, 40.0, 8.0, 45.0)

func _step_creature(dt: float, g_idx: int):
	if not is_instance_valid(creature_body) or muscle_authority <= 0.01:
		return
	creature_hop_timer -= dt
	if g_idx != 3:
		_align_torque(creature_body, creature_body.global_basis.y, Vector3.UP, 26.0 * muscle_authority, 4.0 * muscle_authority, 28.0 * muscle_authority)
	if creature_hop_timer > 0.0:
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		creature_body.global_position,
		creature_body.global_position + Vector3.DOWN * 0.58,
		1,
		[creature_body.get_rid()]
	)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	creature_hop_timer = 2.2
	creature_hop_count += 1
	var angle := float(creature_hop_count) * 2.094 + 0.35
	var n: Vector3 = hit.normal
	var tangent := Vector3(cos(angle), 0.0, sin(angle)).normalized()
	var dir := (n * 0.82 + tangent * 0.45).normalized()
	creature_body.apply_central_impulse(dir * 68.0 * muscle_authority)

func _physics_process(dt: float):
	if specimens_root == null:
		return
	var g_idx := effective_gravity_index()
	if g_idx != last_applied_gravity:
		last_applied_gravity = g_idx
		_refresh_status_board()
	var g := _gravity_accel(g_idx)
	_step_humanoid(dt, g_idx, g)
	_step_drone(g)
	_step_creature(dt, g_idx)

func best_prompt() -> Dictionary:
	if game == null or game.get("head") == null or game.get("pilot") == null or console_body == null:
		return {}
	var point := to_global(CONSOLE_POS + Vector3(0.0, 1.0, 0.0))
	var dist: float = game.head.global_position.distance_to(point)
	if dist > CONSOLE_REACH:
		return {}
	var q := PhysicsRayQueryParameters3D.create(
		game.head.global_position,
		point,
		1,
		[game.pilot.get_rid(), console_body.get_rid()]
	)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return {}
	var g_idx := effective_gravity_index()
	var g_name: String = ("FOLLOW " + str(WORLDS[g_idx])) if chamber_gravity < 0 else str(WORLDS[g_idx])
	var pct := roundi(muscle_authority * 100.0)
	var motion_str: String = str(ActiveHumanoid.MOTIONS[posmod(humanoid_motion_mode, ActiveHumanoid.MOTIONS.size())])
	var title := "Dynamics Chamber · %s · %s · MUSCLE %d%% · DRONE %s" % [g_name, motion_str, pct, "ON" if drone_thrusters_on else "OFF"]
	var actions: Array[Dictionary] = [
		{"key": KEY_Y, "label": "Y  Cycle chamber gravity", "action": cycle_gravity},
		{"key": KEY_K, "label": "K  Cycle muscle authority (%d%%)" % pct, "action": cycle_muscle_authority},
		{"key": KEY_M, "label": "M  Cycle motion (%s)" % motion_str, "action": cycle_humanoid_motion},
		{"key": KEY_O, "label": "O  Toggle drone thrusters", "action": toggle_drone_thrusters},
		{"key": KEY_P, "label": "P  Reset chamber", "action": reset_chamber},
	]
	return {"title": title, "actions": actions, "distance": dist}
