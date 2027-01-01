extends Node3D
## Native 18 kg 6-leg ground-reaction-force (GRF) skitter specimen for the Dynamics Chamber.
## Local frame: +Z forward (skitter GLB nose), +Y up.
## Each stance leg raycasts to the floor/prop, computes a friction-cone-clamped GRF,
## applies equal-and-opposite reaction forces to dynamic RigidBody3D supports underfoot,
## and drives its articulated 2-bone IK directly to the world-space foothold.

const MaterialBody := preload("res://material_body.gd")

const BODY_MASS_KG := 18.0
const TARGET_COM_H := 0.24
const STRIDE_LEN := 0.22
const SWING_LIFT := 0.055
const STANCE_FRAC := 0.55

var body: RigidBody3D
var visual_root: Node3D
var thorax: Node3D
var abdomen: Node3D
var neck: Node3D
var head: Node3D
var feelers: Array[Node3D] = []
var tips: Array[Node3D] = []
var legs: Array[Leg] = []

var patrol_waypoints_world: Array[Vector3] = []
var waypoint_idx := 0
var gait_phase := 0.0
var clock := 0.0
var grounded_legs := 0
var is_held := false
var _last_g_idx := -1
var _initialized := false

class Leg:
	var hip: Node3D
	var thigh: Node3D
	var shin: Node3D
	var pad: Node3D
	var foot_rest_local: Vector3 # local to visual_root (thorax at y=0.17)
	var hip_rest_local: Vector3  # local to body COM
	var bend_local: Vector3      # local to visual_root
	var upper: float
	var lower: float
	var phase: float
	var side_sign: float

	func _init(vis_root: Node3D, body_ref: Node3D, label: String, side: String, offset: float):
		phase = offset
		side_sign = -1.0 if side == "L" else 1.0
		hip = vis_root.find_child(label + "_Hip_" + side, true, false)
		thigh = hip.get_child(0)
		shin = thigh.get_child(0)
		pad = shin.get_child(0)
		var base: Vector3 = vis_root.to_local(thigh.global_position)
		foot_rest_local = vis_root.to_local(pad.global_position)
		hip_rest_local = body_ref.to_local(thigh.global_position)
		bend_local = vis_root.to_local(shin.global_position) - base
		upper = shin.position.length()
		lower = pad.position.length()

	func pose_to_world(vis_root: Node3D, target_world: Vector3, ground_normal: Vector3):
		var target := vis_root.to_local(target_world)
		var origin := vis_root.to_local(thigh.global_position)
		var delta := target - origin
		var d := clampf(delta.length(), absf(upper - lower) + 0.0001, upper + lower - 0.0001)
		var direction := delta.normalized()
		var along := (upper * upper - lower * lower + d * d) / (2.0 * d)
		var bend_perp := bend_local.slide(direction)
		if bend_perp.length_squared() < 0.00001:
			bend_perp = Vector3(side_sign, 0.2, 0.0).slide(direction)
		var knee := direction * along + bend_perp.normalized() * sqrt(maxf(0.0, upper * upper - along * along))
		var parent_basis := vis_root.global_basis.inverse() * hip.global_basis
		thigh.quaternion = Quaternion(shin.position.normalized(), parent_basis.inverse() * knee.normalized())
		var thigh_basis := parent_basis * thigh.basis
		shin.quaternion = Quaternion(pad.position.normalized(), thigh_basis.inverse() * (delta - knee).normalized())
		# Keep pad approximately level with ground normal
		var n_local := (vis_root.global_basis.inverse() * ground_normal).normalized()
		var up_cur := (thigh_basis * shin.basis * Vector3.UP).normalized()
		if up_cur.dot(n_local) > -0.99:
			pad.basis = Basis(Quaternion(up_cur, n_local))
		else:
			pad.basis = Basis.IDENTITY

	func pose_air(time_s: float, leg_idx: int, zero_g: bool):
		var s := sin(time_s * (2.2 if zero_g else 8.0) + phase * TAU + leg_idx * 0.9)
		var c := cos(time_s * (1.8 if zero_g else 6.5) + phase * TAU)
		thigh.quaternion = Quaternion.from_euler(Vector3(0.28 * s, 0.12 * c, side_sign * (0.26 + 0.12 * s)))
		shin.quaternion = Quaternion.from_euler(Vector3(0.40 + 0.20 * c, 0.0, 0.0))
		pad.basis = Basis.IDENTITY

func setup(spawn_world_xform: Transform3D, waypoints_world: Array[Vector3] = []):
	global_transform = spawn_world_xform
	patrol_waypoints_world = waypoints_world.duplicate()
	_build()

func _ready():
	if not _initialized:
		_build()

func _build():
	if _initialized:
		return
	_initialized = true

	body = RigidBody3D.new()
	body.name = "TestCreature"
	MaterialBody.configure_rigid(body, MaterialBody.KIND_CREATURE, "Test Skitter Creature", BODY_MASS_KG, {
		"layer": 1,
		"mask": 7,
		"ccd": true,
		"contact_monitor": true,
		"max_contacts": 4,
		"weldable": false,
		"manage_damp": false,
		"no_zero_g_kick": true,
	})
	body.can_sleep = false
	body.linear_damp = 0.08
	body.angular_damp = 0.40
	var pm := PhysicsMaterial.new()
	pm.friction = 0.65
	pm.bounce = 0.12
	body.physics_material_override = pm
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.20
	cap.height = 0.60
	col.shape = cap
	col.rotation.x = PI * 0.5 # align lengthwise along local Z (nose forward)
	body.add_child(col)
	add_child(body)

	var model: Node3D = preload("res://art_model.gd").load_scene("skitter")
	if model == null:
		return
	visual_root = Node3D.new()
	visual_root.name = "SkitterVisual"
	visual_root.position = Vector3(0.0, -0.17, 0.0) # center thorax at body COM
	body.add_child(visual_root)
	visual_root.add_child(model)
	thorax = model.find_child("Thorax", true, false)
	abdomen = model.find_child("Abdomen", true, false)
	neck = model.find_child("Neck", true, false)
	head = model.find_child("Head", true, false)
	for i in 2:
		var side := "L" if i == 0 else "R"
		var f := model.find_child("Feeler_" + side, true, false)
		var t := model.find_child("FeelerTip_" + side, true, false)
		if f != null:
			feelers.append(f)
		if t != null:
			tips.append(t)
		for j in 3:
			var leg_label: String = ["Front", "Middle", "Hind"][j]
			legs.append(Leg.new(visual_root, body, leg_label, side, 0.5 * ((i + j) % 2)))

func _desired_velocity_and_yaw(u: float) -> Dictionary:
	var fwd := body.global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.BACK
	else:
		fwd = fwd.normalized()
	if patrol_waypoints_world.size() < 2:
		return {"vel": Vector3.ZERO, "fwd": fwd}
	var wp: Vector3 = patrol_waypoints_world[waypoint_idx % patrol_waypoints_world.size()]
	var to_wp := wp - body.global_position
	to_wp.y = 0.0
	if to_wp.length() < 0.55:
		waypoint_idx = (waypoint_idx + 1) % patrol_waypoints_world.size()
		wp = patrol_waypoints_world[waypoint_idx]
		to_wp = wp - body.global_position
		to_wp.y = 0.0
	if to_wp.length_squared() < 0.01:
		return {"vel": Vector3.ZERO, "fwd": fwd}
	var dir := to_wp.normalized()
	return {"vel": dir * (0.85 * u), "fwd": dir}

func step(dt: float, g_idx: int, g: float, authority: float, look_target_world: Vector3 = Vector3.ZERO, held_body: RigidBody3D = null):
	if not is_instance_valid(body):
		return
	clock += dt
	is_held = (held_body != null and held_body == body)
	var u := clampf(authority, 0.0, 1.0)

	if _last_g_idx >= 0 and _last_g_idx != 3 and g_idx == 3 and not is_held:
		body.sleeping = false
		body.linear_velocity += Vector3(0.04, 0.22, -0.05)
		body.apply_torque_impulse(Vector3(0.06, 0.05, -0.08))
	_last_g_idx = g_idx

	if u <= 0.01 or g_idx == 3 or is_held:
		grounded_legs = 0
		body.linear_damp = 0.08 if g_idx == 3 else 0.02
		body.angular_damp = 0.25 if g_idx == 3 else 0.12
		if is_instance_valid(visual_root):
			for li in legs.size():
				legs[li].pose_air(clock, li % 3, g_idx == 3)
		return

	body.linear_damp = 0.05
	body.angular_damp = 0.55

	var space := get_world_3d().direct_space_state
	var body_rid := [body.get_rid()]
	var nav := _desired_velocity_and_yaw(u)
	var desired_vel: Vector3 = nav["vel"]
	var desired_fwd: Vector3 = nav["fwd"]
	var horiz_spd := Vector2(body.linear_velocity.x, body.linear_velocity.z).length()
	gait_phase = fposmod(gait_phase + dt * maxf(1.4, horiz_spd * 3.2 + 0.8), 1.0)

	# Ground-contact-gated self-righting if flipped upside down / on side
	var up_dot := body.global_basis.y.dot(Vector3.UP)
	if up_dot < 0.35:
		var flip_contact := false
		for col in body.get_colliding_bodies():
			if col != null:
				flip_contact = true
				break
		if flip_contact:
			var roll_axis := body.global_basis.y.cross(Vector3.UP)
			body.apply_torque((roll_axis * 16.0 - body.angular_velocity * 1.2) * u)

	grounded_legs = 0
	var kp_leg := 1050.0 # total 6-leg ~6300 N/m; 3 stance legs support 18 kg cleanly
	var kd_leg := 95.0
	var yaw_axis_err := 0.0
	var cur_fwd := body.global_basis.z
	cur_fwd.y = 0.0
	if cur_fwd.length_squared() > 0.01 and desired_fwd.length_squared() > 0.01:
		yaw_axis_err = cur_fwd.normalized().signed_angle_to(desired_fwd.normalized(), Vector3.UP)

	var body_state_vel := body.linear_velocity
	var body_state_w := body.angular_velocity
	var body_up := body.global_basis.y

	for li in legs.size():
		var leg := legs[li]
		var t := fposmod(gait_phase + leg.phase, 1.0)
		var hip_world := body.to_global(leg.hip_rest_local)
		var rest_foot_local_body := leg.foot_rest_local + Vector3(0.0, -0.17, 0.0)
		var foot_nom_world := body.to_global(rest_foot_local_body)

		if t < STANCE_FRAC and up_dot >= 0.35:
			# Stance: raycast downward along world -Y from hip/nominal foot X,Z
			var ray_start := Vector3(foot_nom_world.x, hip_world.y + 0.08, foot_nom_world.z)
			var rest_len := TARGET_COM_H + 0.08
			var q := PhysicsRayQueryParameters3D.create(ray_start, ray_start + Vector3.DOWN * (rest_len + 0.18), 1, body_rid)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				grounded_legs += 1
				var hit_pos: Vector3 = hit.position
				var n: Vector3 = (hit.normal as Vector3).normalized()
				var d := ray_start.distance_to(hit_pos)
				var comp := clampf(rest_len - d, -0.05, 0.22)
				var r_off := hit_pos - body.global_position
				var v_pt := body_state_vel + body_state_w.cross(r_off)
				var f_n := maxf(0.0, (kp_leg * comp - kd_leg * v_pt.dot(n)) * u)
				# Share equilibrium gravity support gently so suspension rides level across Earth/Mars/Moon
				var eq_share := (BODY_MASS_KG * g / 3.0) * u * clampf(0.5 + comp * 4.0, 0.0, 1.5)
				f_n = maxf(f_n, eq_share)
				f_n = minf(f_n, BODY_MASS_KG * maxf(g, 2.0) * 1.6 * u)

				# Tangential drive + yaw-turn traction clamped to Coulomb friction cone
				var v_t := v_pt - n * v_pt.dot(n)
				var d_t := desired_vel - n * desired_vel.dot(n)
				var yaw_tang := Vector3.UP.cross(r_off) * (yaw_axis_err * 2.2)
				var f_t := (d_t + yaw_tang - v_t) * (18.0 * u)
				var f_t_max := 0.95 * f_n
				if f_t.length() > f_t_max:
					f_t = f_t.normalized() * f_t_max

				var f_total := n * f_n + f_t
				body.apply_force(f_total, r_off)
				var hit_col = hit.get("collider")
				if hit_col is RigidBody3D and hit_col != body:
					(hit_col as RigidBody3D).apply_force(-f_total, hit_pos - (hit_col as RigidBody3D).global_position)

				leg.pose_to_world(visual_root, hit_pos + n * 0.02, n)
			else:
				leg.pose_air(clock, li % 3, false)
		else:
			# Swing: raise pad along parabolic arc toward next foothold
			var swing_u := clampf((t - STANCE_FRAC) / maxf(1.0 - STANCE_FRAC, 0.05), 0.0, 1.0)
			var stride_dir := desired_vel.normalized() if desired_vel.length_squared() > 0.04 else body.global_basis.z
			var lead := stride_dir * (STRIDE_LEN * (swing_u - 0.5) * clampf(desired_vel.length() / 0.85, 0.25, 1.0))
			var lift := Vector3.UP * (SWING_LIFT * sin(PI * swing_u))
			var swing_target := foot_nom_world + lead + lift
			swing_target.y = maxf(swing_target.y, body.global_position.y - TARGET_COM_H + 0.02 + lift.y)
			leg.pose_to_world(visual_root, swing_target, Vector3.UP)

	# Gentle attitude leveling torque strictly gated by stance contacts (no airborne skyhook!)
	if grounded_legs >= 2:
		var up_err := body_up.cross(Vector3.UP)
		var g_scale := float(grounded_legs) / 6.0
		body.apply_torque((up_err * 28.0 - body_state_w * 3.8) * u * g_scale)

	# Alive head gaze, antennae sweep & breathing
	if abdomen != null:
		abdomen.rotation.x = 0.04 * sin(clock * 2.6)
	if head != null and look_target_world != Vector3.ZERO:
		var local_look := visual_root.to_local(look_target_world)
		var yaw_g := clampf(atan2(local_look.x, local_look.z), -0.65, 0.65)
		var pitch_g := -clampf(atan2(local_look.y - 0.18, maxf(Vector2(local_look.x, local_look.z).length(), 0.2)), -0.35, 0.35)
		head.rotation = head.rotation.lerp(Vector3(pitch_g, yaw_g, 0.0), 1.0 - exp(-dt * 6.0))
	for i in feelers.size():
		var sgn := -1.0 if i == 0 else 1.0
		var sw := sin(clock * (3.1 + i * 0.6) + i * 2.2)
		feelers[i].rotation = Vector3(0.28 * sw, 0.0, sgn * 0.16 * sw)
		if i < tips.size():
			tips[i].rotation.x = 0.32 * sin(clock * 4.8 + i * 1.8)
