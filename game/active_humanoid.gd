extends Node3D
## Lifelike 15-body Jolt active-muscle humanoid driving a live skinned 53-bone MPFB2 mesh.
## Character local frame at spawn (before chamber rotation):
##   +Z = forward, +Y = up, +X = left, -X = right.
## Every RigidBody3D is spawned with basis = self.global_basis (pure character frame),
## while child CollisionShape3Ds are rotated inside each body to hug the exact MPFB2 limb segment.
## All muscle actuation uses Newton's-3rd-law equal-and-opposite torque pairs between parent and child.

const MaterialBody := preload("res://material_body.gd")

const MOTIONS := ["IDLE", "WALK", "WAVE", "CROUCH", "GUARD"]

var model_id := "crew_scientist"
var fallback_id := "mpfb_anya"
var motion_mode := 0

var model: Node3D
var rig: Skeleton3D
var anim_player: AnimationPlayer
var _rig_rest_world := Transform3D.IDENTITY

# 15 Jolt rigid bodies (total mass ~72.6 kg, max mass ratio 17.5:1)
var parts: Array[RigidBody3D] = []
var rids: Array[RID] = []
var joints: Array[Generic6DOFJoint3D] = []
var total_mass := 72.6

var pelvis: RigidBody3D
var abdomen: RigidBody3D
var chest: RigidBody3D
var head: RigidBody3D
var upperarm_l: RigidBody3D
var forearm_l: RigidBody3D
var hand_l: RigidBody3D
var upperarm_r: RigidBody3D
var forearm_r: RigidBody3D
var hand_r: RigidBody3D
var thigh_l: RigidBody3D
var shin_l: RigidBody3D
var foot_l: RigidBody3D
var thigh_r: RigidBody3D
var shin_r: RigidBody3D
var foot_r: RigidBody3D

# Rest calibrations
var _bone_idx := {}
var _rest_bone_from_body := {} # bone_idx -> Transform3D (in owning body local space)
var _bone_owner := {}           # bone_idx -> RigidBody3D
var _rest_body_q := {}          # body -> Quaternion (spawn world rotation)
var _rest_body_xform := {}      # body -> Transform3D (spawn world transform)
var _rest_rel_q := {}           # child_body -> Quaternion (parent^-1 * child at rest)
var _spine02_rest_pos := Vector3.ZERO
var _neck01_rest_pos := Vector3.ZERO
var _clav_l_rest := Transform3D.IDENTITY
var _clav_r_rest := Transform3D.IDENTITY
var _body_spawn_local := {}

# Motion & reflex state
var clock := 0.0
var gait_phase := 0.0
var walk_target_idx := 0
var walk_home_local := Vector3.ZERO
var walk_dir_local := Vector3(0.0, 0.0, 1.0)
var walk_waypoints_world: Array[Vector3] = []
var flinch_timer := 0.0
var is_held := false
var stun_timer := 0.0
var stagger_timer := 0.0
var _prev_external_vel := {}
var _impact_cooldown := {}
var _s_pelvis_h := 0.96
var _s_fwd := Vector3.ZERO
var _s_walk_vel := Vector3.ZERO
var _s_pose := {}
var _last_g_idx := -1
var is_grounded := true
var current_floor_y := 0.0
var _initialized := false

func setup(spawn_world_xform: Transform3D, model_choice := "crew_scientist", waypoints_world: Array[Vector3] = []):
	global_transform = spawn_world_xform
	model_id = model_choice
	walk_waypoints_world = waypoints_world.duplicate()
	_build()

func _ready():
	if not _initialized:
		_build()

func _build():
	if _initialized:
		return
	_initialized = true
	_load_model()
	_build_rigid_bodies()
	_build_joints()
	_cache_rest_offsets()
	_sync_skeleton()

func _load_model():
	var art_loader = preload("res://art_model.gd")
	model = art_loader.load_scene(model_id)
	if model == null and not fallback_id.is_empty():
		model = art_loader.load_scene(fallback_id)
	if model == null:
		return
	add_child(model)
	model.transform = Transform3D.IDENTITY
	_fix_material_alpha(model)
	var anims := model.find_children("*", "AnimationPlayer", true, false)
	if anims.size() > 0:
		anim_player = anims[0] as AnimationPlayer
		if anim_player != null:
			anim_player.stop()
			anim_player.active = false
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.size() > 0:
		rig = rigs[0] as Skeleton3D
		rig.reset_bone_poses()
		_rig_rest_world = rig.global_transform
		var tracked := [
			"pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
			"clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
			"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
			"thigh_l", "calf_l", "foot_l",
			"thigh_r", "calf_r", "foot_r",
		]
		for bname in tracked:
			var idx := rig.find_bone(bname)
			if idx >= 0:
				_bone_idx[bname] = idx
		if _bone_idx.has("spine_02"):
			_spine02_rest_pos = rig.get_bone_global_rest(_bone_idx["spine_02"]).origin
		if _bone_idx.has("neck_01"):
			_neck01_rest_pos = rig.get_bone_global_rest(_bone_idx["neck_01"]).origin
		if _bone_idx.has("clavicle_l"):
			_clav_l_rest = rig.get_bone_global_rest(_bone_idx["clavicle_l"])
		if _bone_idx.has("clavicle_r"):
			_clav_r_rest = rig.get_bone_global_rest(_bone_idx["clavicle_r"])

func _fix_material_alpha(node: Node):
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		mi.extra_cull_margin = 16.0
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat == null or not (mat is BaseMaterial3D):
				continue
			var bm := mat.duplicate() as BaseMaterial3D
			var mname := (bm.resource_name + " " + mi.name).to_lower()
			if "toigo_female_suit" in mname:
				bm.albedo_color = Color(0.68, 0.67, 0.62, 1.0)
				bm.roughness = 0.72
			if "glasses" in mname:
				bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				bm.cull_mode = BaseMaterial3D.CULL_BACK
			elif "eyebrow" in mname or "eyelash" in mname or "ponytail" in mname or "braid" in mname or "short0" in mname or "hair" in mname:
				bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				bm.alpha_scissor_threshold = 0.45
				bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
				bm.cull_mode = BaseMaterial3D.CULL_DISABLED
			else:
				bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
				bm.cull_mode = BaseMaterial3D.CULL_BACK
			mi.set_surface_override_material(s, bm)

func _bone_pos_local(bname: String, fallback: Vector3) -> Vector3:
	if rig != null and _bone_idx.has(bname):
		var gr := rig.get_bone_global_rest(_bone_idx[bname])
		return to_local(_rig_rest_world * gr.origin)
	return fallback

func _capsule_align_basis(dir: Vector3) -> Basis:
	var y_axis := dir.normalized()
	if y_axis.length_squared() < 0.001:
		return Basis.IDENTITY
	var ref := Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis := ref.cross(y_axis).normalized()
	var z_axis := y_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).orthonormalized()

func _spawn_part(
	part_name: String,
	label: String,
	pos_local: Vector3,
	mass_kg: float,
	shape: Shape3D,
	shape_basis := Basis.IDENTITY,
	shape_offset := Vector3.ZERO,
	friction := 0.72,
	bounce := 0.08
) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = part_name
	body.position = pos_local
	body.basis = Basis.IDENTITY
	MaterialBody.configure_rigid(body, MaterialBody.KIND_HUMAN, label, mass_kg, {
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
	body.set_meta("active_humanoid", self)
	body.set_meta("effective_grab_mass", total_mass)
	var pm := PhysicsMaterial.new()
	pm.friction = friction
	pm.bounce = bounce
	body.physics_material_override = pm
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = Transform3D(shape_basis, shape_offset)
	body.add_child(col)
	add_child(body)
	parts.append(body)
	rids.append(body.get_rid())
	_body_spawn_local[body] = pos_local
	return body

func _spawn_segment_capsule(part_name: String, label: String, p_start: Vector3, p_end: Vector3, radius: float, mass_kg: float, min_h := 0.18) -> RigidBody3D:
	var mid := (p_start + p_end) * 0.5
	var delta := p_end - p_start
	var length := maxf(delta.length(), min_h)
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = maxf(length, radius * 2.15)
	return _spawn_part(part_name, label, mid, mass_kg, cap, _capsule_align_basis(delta))

func _build_rigid_bodies():
	# Rest joint origins in character-local space (+Z forward, +Y up, +X left)
	var p_pelvis := _bone_pos_local("pelvis", Vector3(0.0, 0.986, 0.006))
	var p_sp1 := _bone_pos_local("spine_01", Vector3(0.0, 1.074, -0.028))
	var p_sp3 := _bone_pos_local("spine_03", Vector3(0.0, 1.217, -0.026))
	var p_neck := _bone_pos_local("neck_01", Vector3(0.0, 1.570, 0.010))
	var p_head := _bone_pos_local("head", Vector3(0.0, 1.671, 0.044))

	var p_ua_l := _bone_pos_local("upperarm_l", Vector3(0.190, 1.465, 0.017))
	var p_la_l := _bone_pos_local("lowerarm_l", Vector3(0.368, 1.263, 0.020))
	var p_ha_l := _bone_pos_local("hand_l", Vector3(0.504, 1.131, 0.213))
	var p_ua_r := _bone_pos_local("upperarm_r", Vector3(-0.190, 1.465, 0.017))
	var p_la_r := _bone_pos_local("lowerarm_r", Vector3(-0.368, 1.263, 0.020))
	var p_ha_r := _bone_pos_local("hand_r", Vector3(-0.504, 1.131, 0.213))

	var p_th_l := _bone_pos_local("thigh_l", Vector3(0.114, 0.976, -0.004))
	var p_ca_l := _bone_pos_local("calf_l", Vector3(0.157, 0.526, 0.030))
	var p_fo_l := _bone_pos_local("foot_l", Vector3(0.200, 0.075, 0.011))
	var p_th_r := _bone_pos_local("thigh_r", Vector3(-0.114, 0.976, -0.004))
	var p_ca_r := _bone_pos_local("calf_r", Vector3(-0.157, 0.526, 0.030))
	var p_fo_r := _bone_pos_local("foot_r", Vector3(-0.200, 0.075, 0.011))

	# Pelvis (11 kg)
	var pelvis_box := BoxShape3D.new()
	pelvis_box.size = Vector3(0.30, 0.16, 0.24)
	pelvis = _spawn_part("HumanoidPelvis", "Human Pelvis", p_pelvis, 11.0, pelvis_box)

	# Abdomen (11 kg)
	abdomen = _spawn_segment_capsule("HumanoidAbdomen", "Human Abdomen", p_sp1, p_sp3, 0.135, 11.0, 0.20)

	# Chest (14 kg)
	var chest_box := BoxShape3D.new()
	chest_box.size = Vector3(0.34, 0.30, 0.24)
	chest = _spawn_part("HumanoidChest", "Human Chest", (p_sp3 + p_neck) * 0.5, 14.0, chest_box)

	# Head (5 kg)
	var head_sphere := SphereShape3D.new()
	head_sphere.radius = 0.115
	head = _spawn_part("HumanoidHead", "Human Head", p_head + Vector3(0.0, 0.05, 0.01), 5.0, head_sphere)

	# Arms (2.2 + 1.6 + 0.8 = 4.6 kg each)
	upperarm_l = _spawn_segment_capsule("HumanoidUpperArmL", "Human Left Upper Arm", p_ua_l, p_la_l, 0.055, 2.2, 0.22)
	forearm_l = _spawn_segment_capsule("HumanoidForearmL", "Human Left Forearm", p_la_l, p_ha_l, 0.048, 1.6, 0.20)
	var hand_l_dir := (p_ha_l - p_la_l).normalized()
	var hand_box_l := BoxShape3D.new()
	hand_box_l.size = Vector3(0.075, 0.14, 0.055)
	hand_l = _spawn_part("HumanoidHandL", "Human Left Hand", p_ha_l + hand_l_dir * 0.06, 0.8, hand_box_l, _capsule_align_basis(hand_l_dir))

	upperarm_r = _spawn_segment_capsule("HumanoidUpperArmR", "Human Right Upper Arm", p_ua_r, p_la_r, 0.055, 2.2, 0.22)
	forearm_r = _spawn_segment_capsule("HumanoidForearmR", "Human Right Forearm", p_la_r, p_ha_r, 0.048, 1.6, 0.20)
	var hand_r_dir := (p_ha_r - p_la_r).normalized()
	var hand_box_r := BoxShape3D.new()
	hand_box_r.size = Vector3(0.075, 0.14, 0.055)
	hand_r = _spawn_part("HumanoidHandR", "Human Right Hand", p_ha_r + hand_r_dir * 0.06, 0.8, hand_box_r, _capsule_align_basis(hand_r_dir))

	# Legs (6.6 + 3.2 + 1.2 = 11.0 kg each)
	thigh_l = _spawn_segment_capsule("HumanoidThighL", "Human Left Thigh", p_th_l, p_ca_l, 0.085, 6.6, 0.34)
	shin_l = _spawn_segment_capsule("HumanoidShinL", "Human Left Shin", p_ca_l, p_fo_l, 0.065, 3.2, 0.34)
	var foot_box_l := BoxShape3D.new()
	foot_box_l.size = Vector3(0.10, 0.075, 0.22)
	foot_l = _spawn_part("HumanoidFootL", "Human Left Foot", Vector3(p_fo_l.x, maxf(0.04, p_fo_l.y - 0.03), p_fo_l.z + 0.06), 1.2, foot_box_l, Basis.IDENTITY, Vector3.ZERO, 1.1, 0.04)

	thigh_r = _spawn_segment_capsule("HumanoidThighR", "Human Right Thigh", p_th_r, p_ca_r, 0.085, 6.6, 0.34)
	shin_r = _spawn_segment_capsule("HumanoidShinR", "Human Right Shin", p_ca_r, p_fo_r, 0.065, 3.2, 0.34)
	var foot_box_r := BoxShape3D.new()
	foot_box_r.size = Vector3(0.10, 0.075, 0.22)
	foot_r = _spawn_part("HumanoidFootR", "Human Right Foot", Vector3(p_fo_r.x, maxf(0.04, p_fo_r.y - 0.03), p_fo_r.z + 0.06), 1.2, foot_box_r, Basis.IDENTITY, Vector3.ZERO, 1.1, 0.04)

	# Compute exact total mass and tag every part for unified full-body grabbing
	total_mass = 0.0
	for b in parts:
		total_mass += b.mass
	for b in parts:
		b.set_meta("effective_grab_mass", total_mass)

	# Eliminate internal limb-to-limb self-collision jitter while retaining full Layer 1 world collision
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			parts[i].add_collision_exception_with(parts[j])

func _add_joint(jname: String, body_a: RigidBody3D, body_b: RigidBody3D, pivot_local: Vector3, ang_min_deg: Vector3, ang_max_deg: Vector3) -> Generic6DOFJoint3D:
	var joint := Generic6DOFJoint3D.new()
	joint.name = jname
	joint.position = pivot_local
	joint.basis = Basis.IDENTITY
	joint.exclude_nodes_from_collision = true
	add_child(joint)
	joint.node_a = body_a.get_path()
	joint.node_b = body_b.get_path()
	# Lock translations
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	# Anatomical angular limits (X = pitch/flex, Y = yaw/twist, Z = roll/abduct)
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(ang_min_deg.x))
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(ang_max_deg.x))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(ang_min_deg.y))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(ang_max_deg.y))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(ang_min_deg.z))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(ang_max_deg.z))
	joints.append(joint)
	_rest_rel_q[body_b] = body_a.global_basis.get_rotation_quaternion().inverse() * body_b.global_basis.get_rotation_quaternion()
	return joint

func _build_joints():
	var p_sp1 := _bone_pos_local("spine_01", Vector3(0.0, 1.074, -0.028))
	var p_sp3 := _bone_pos_local("spine_03", Vector3(0.0, 1.217, -0.026))
	var p_neck := _bone_pos_local("neck_01", Vector3(0.0, 1.570, 0.010))
	var p_ua_l := _bone_pos_local("upperarm_l", Vector3(0.190, 1.465, 0.017))
	var p_la_l := _bone_pos_local("lowerarm_l", Vector3(0.368, 1.263, 0.020))
	var p_ha_l := _bone_pos_local("hand_l", Vector3(0.504, 1.131, 0.213))
	var p_ua_r := _bone_pos_local("upperarm_r", Vector3(-0.190, 1.465, 0.017))
	var p_la_r := _bone_pos_local("lowerarm_r", Vector3(-0.368, 1.263, 0.020))
	var p_ha_r := _bone_pos_local("hand_r", Vector3(-0.504, 1.131, 0.213))
	var p_th_l := _bone_pos_local("thigh_l", Vector3(0.114, 0.976, -0.004))
	var p_ca_l := _bone_pos_local("calf_l", Vector3(0.157, 0.526, 0.030))
	var p_fo_l := _bone_pos_local("foot_l", Vector3(0.200, 0.075, 0.011))
	var p_th_r := _bone_pos_local("thigh_r", Vector3(-0.114, 0.976, -0.004))
	var p_ca_r := _bone_pos_local("calf_r", Vector3(-0.157, 0.526, 0.030))
	var p_fo_r := _bone_pos_local("foot_r", Vector3(-0.200, 0.075, 0.011))

	# Spine & neck (3 joints)
	_add_joint("LumbarJoint", pelvis, abdomen, p_sp1, Vector3(-25, -20, -25), Vector3(25, 20, 25))
	_add_joint("ThoracicJoint", abdomen, chest, p_sp3, Vector3(-22, -25, -22), Vector3(22, 25, 22))
	_add_joint("CervicalJoint", chest, head, p_neck, Vector3(-40, -55, -30), Vector3(40, 55, 30))

	# Arms (6 joints) — elbows cannot bend backward (rest is ~45 deg pre-bent)
	_add_joint("ShoulderL", chest, upperarm_l, p_ua_l, Vector3(-165, -75, -50), Vector3(70, 75, 110))
	_add_joint("ElbowL", upperarm_l, forearm_l, p_la_l, Vector3(-105, -12, -12), Vector3(42, 12, 12))
	_add_joint("WristL", forearm_l, hand_l, p_ha_l, Vector3(-55, -20, -25), Vector3(55, 20, 25))

	_add_joint("ShoulderR", chest, upperarm_r, p_ua_r, Vector3(-165, -75, -110), Vector3(70, 75, 50))
	_add_joint("ElbowR", upperarm_r, forearm_r, p_la_r, Vector3(-105, -12, -12), Vector3(42, 12, 12))
	_add_joint("WristR", forearm_r, hand_r, p_ha_r, Vector3(-55, -20, -25), Vector3(55, 20, 25))

	# Legs (6 joints) — knees cannot hyperextend (-4 deg min, +135 deg backward bend)
	_add_joint("HipL", pelvis, thigh_l, p_th_l, Vector3(-115, -30, -25), Vector3(35, 30, 45))
	_add_joint("KneeL", thigh_l, shin_l, p_ca_l, Vector3(-4, -8, -8), Vector3(135, 8, 8))
	_add_joint("AnkleL", shin_l, foot_l, p_fo_l, Vector3(-35, -15, -20), Vector3(45, 15, 20))

	_add_joint("HipR", pelvis, thigh_r, p_th_r, Vector3(-115, -30, -45), Vector3(35, 30, 25))
	_add_joint("KneeR", thigh_r, shin_r, p_ca_r, Vector3(-4, -8, -8), Vector3(135, 8, 8))
	_add_joint("AnkleR", shin_r, foot_r, p_fo_r, Vector3(-35, -15, -20), Vector3(45, 15, 20))

func _map_bone(bname: String, owner: RigidBody3D):
	if rig == null or not _bone_idx.has(bname):
		return
	var idx: int = int(_bone_idx[bname])
	var bone_world_rest := _rig_rest_world * rig.get_bone_global_rest(idx)
	_rest_bone_from_body[idx] = owner.global_transform.affine_inverse() * bone_world_rest
	_bone_owner[idx] = owner

func _cache_rest_offsets():
	for b in parts:
		_rest_body_q[b] = b.global_basis.get_rotation_quaternion()
		_rest_body_xform[b] = b.global_transform
	if rig == null:
		return
	_map_bone("pelvis", pelvis)
	_map_bone("spine_01", abdomen)
	_map_bone("spine_03", chest)
	_map_bone("head", head)
	_map_bone("upperarm_l", upperarm_l)
	_map_bone("lowerarm_l", forearm_l)
	_map_bone("hand_l", hand_l)
	_map_bone("upperarm_r", upperarm_r)
	_map_bone("lowerarm_r", forearm_r)
	_map_bone("hand_r", hand_r)
	_map_bone("thigh_l", thigh_l)
	_map_bone("calf_l", shin_l)
	_map_bone("foot_l", foot_l)
	_map_bone("thigh_r", thigh_r)
	_map_bone("calf_r", shin_r)
	_map_bone("foot_r", foot_r)

func _apply_mapped_bone(bname: String, rig_world_inv: Transform3D):
	if not _bone_idx.has(bname):
		return
	var idx: int = int(_bone_idx[bname])
	if not _bone_owner.has(idx):
		return
	var owner: RigidBody3D = _bone_owner[idx]
	if not is_instance_valid(owner):
		return
	var bone_world: Transform3D = owner.global_transform * _rest_bone_from_body[idx]
	rig.set_bone_global_pose(idx, rig_world_inv * bone_world)

func _sync_skeleton():
	if rig == null or not is_instance_valid(rig):
		return
	# Keep Skeleton3D anchored at spawn transform; drive bones in top-down parent-first order.
	var rig_world_inv := rig.global_transform.affine_inverse()
	_apply_mapped_bone("pelvis", rig_world_inv)
	_apply_mapped_bone("spine_01", rig_world_inv)

	# Smooth intermediate spine_02 halfway between abdomen and chest
	if _bone_idx.has("spine_02") and is_instance_valid(abdomen) and is_instance_valid(chest):
		var s2_idx: int = int(_bone_idx["spine_02"])
		var qa: Quaternion = abdomen.global_basis.get_rotation_quaternion() * (_rest_body_q[abdomen] as Quaternion).inverse()
		var qc: Quaternion = chest.global_basis.get_rotation_quaternion() * (_rest_body_q[chest] as Quaternion).inverse()
		var q_mid := qa.slerp(qc, 0.5).normalized()
		var rest_s2 := rig.get_bone_global_rest(s2_idx)
		var pos_a: Vector3 = (rig_world_inv * (abdomen.global_transform * _rest_bone_from_body[_bone_idx["spine_01"]])).origin if _bone_idx.has("spine_01") else rest_s2.origin
		var pos_c: Vector3 = (rig_world_inv * (chest.global_transform * _rest_bone_from_body[_bone_idx["spine_03"]])).origin if _bone_idx.has("spine_03") else rest_s2.origin
		var local_q_mid := (rig_world_inv.basis.get_rotation_quaternion() * q_mid * _rig_rest_world.basis.get_rotation_quaternion()).normalized()
		rig.set_bone_global_pose(s2_idx, Transform3D(Basis(local_q_mid * rest_s2.basis.get_rotation_quaternion()), pos_a.lerp(pos_c, 0.52)))

	_apply_mapped_bone("spine_03", rig_world_inv)

	# Smooth intermediate neck_01 halfway between chest and head
	if _bone_idx.has("neck_01") and is_instance_valid(chest) and is_instance_valid(head):
		var n_idx: int = int(_bone_idx["neck_01"])
		var qch: Quaternion = chest.global_basis.get_rotation_quaternion() * (_rest_body_q[chest] as Quaternion).inverse()
		var qhe: Quaternion = head.global_basis.get_rotation_quaternion() * (_rest_body_q[head] as Quaternion).inverse()
		var q_n := qch.slerp(qhe, 0.45).normalized()
		var rest_n := rig.get_bone_global_rest(n_idx)
		var n_pos_world := chest.global_transform * ((_rest_body_xform[chest] as Transform3D).affine_inverse() * (_rig_rest_world * _neck01_rest_pos))
		var n_origin_rig := rig_world_inv * n_pos_world
		var local_q_n := (rig_world_inv.basis.get_rotation_quaternion() * q_n * _rig_rest_world.basis.get_rotation_quaternion()).normalized()
		rig.set_bone_global_pose(n_idx, Transform3D(Basis(local_q_n * rest_n.basis.get_rotation_quaternion()), n_origin_rig))

	_apply_mapped_bone("head", rig_world_inv)
	_apply_mapped_bone("upperarm_l", rig_world_inv)
	_apply_mapped_bone("lowerarm_l", rig_world_inv)
	_apply_mapped_bone("hand_l", rig_world_inv)
	_apply_mapped_bone("upperarm_r", rig_world_inv)
	_apply_mapped_bone("lowerarm_r", rig_world_inv)
	_apply_mapped_bone("hand_r", rig_world_inv)
	_apply_mapped_bone("thigh_l", rig_world_inv)
	_apply_mapped_bone("calf_l", rig_world_inv)
	_apply_mapped_bone("foot_l", rig_world_inv)
	_apply_mapped_bone("thigh_r", rig_world_inv)
	_apply_mapped_bone("calf_r", rig_world_inv)
	_apply_mapped_bone("foot_r", rig_world_inv)

func motion_label() -> String:
	return str(MOTIONS[clampi(motion_mode, 0, MOTIONS.size() - 1)])

func set_motion(idx: int):
	motion_mode = posmod(idx, MOTIONS.size())

func cycle_motion() -> String:
	motion_mode = (motion_mode + 1) % MOTIONS.size()
	return motion_label()

func _drive_joint(parent_b: RigidBody3D, child_b: RigidBody3D, delta_euler: Vector3, kp: float, kd: float, max_torque: float, u: float):
	if u <= 0.01 or max_torque <= 0.0 or not is_instance_valid(parent_b) or not is_instance_valid(child_b):
		return
	var rest_q: Quaternion = _rest_rel_q.get(child_b, Quaternion.IDENTITY)
	var q_target := (parent_b.global_basis.get_rotation_quaternion() * rest_q * Quaternion.from_euler(delta_euler)).normalized()
	var q_cur := child_b.global_basis.get_rotation_quaternion()
	var q_err := q_target * q_cur.inverse()
	if q_err.w < 0.0:
		q_err = -q_err
	var ang := q_err.get_angle()
	var err_vec := q_err.get_axis() * ang if ang > 0.0005 else Vector3.ZERO
	var rel_w := child_b.angular_velocity - parent_b.angular_velocity
	# Scale torque per-axis safely below Jolt's explicit Nyquist threshold using child's actual local axis inertia.
	var inv_b := child_b.global_basis.inverse()
	var local_err := inv_b * err_vec
	var local_rw := inv_b * rel_w
	var local_tau := (local_err * kp - local_rw * kd) * u
	# Prevent thin capsule long-axis spin explosion: attenuate axial twist torque around capsule Y axis.
	var is_limb := (child_b != abdomen and child_b != chest and child_b != head)
	if is_limb:
		var axial_scale := 0.06
		var col_shape := child_b.get_child(0) as CollisionShape3D if child_b.get_child_count() > 0 else null
		if col_shape != null and col_shape.shape is CapsuleShape3D:
			var long_axis := col_shape.basis.y.normalized()
			var axial := long_axis * local_tau.dot(long_axis)
			var perp := local_tau - axial
			local_tau = perp + axial * axial_scale
		elif child_b == hand_l or child_b == hand_r or child_b == foot_l or child_b == foot_r:
			local_tau *= 0.28
	var tau := child_b.global_basis * local_tau
	var cap := max_torque * u
	if tau.length() > cap:
		tau = tau.normalized() * cap
	# Newton's 3rd law: equal and opposite internal muscle torque pair!
	child_b.apply_torque(tau)
	parent_b.apply_torque(-tau)

func _align_pelvis_torque(target_forward_world: Vector3, kp_up: float, kd_up: float, kp_yaw: float, kd_yaw: float, max_torque: float, u: float):
	if u <= 0.01 or not is_instance_valid(pelvis):
		return
	var up_axis := pelvis.global_basis.y.cross(Vector3.UP)
	var tau := up_axis * kp_up
	# Yaw alignment toward target_forward_world (projected onto XZ plane)
	var cur_fwd := pelvis.global_basis.z
	cur_fwd.y = 0.0
	var tgt_fwd := target_forward_world
	tgt_fwd.y = 0.0
	if cur_fwd.length_squared() > 0.01 and tgt_fwd.length_squared() > 0.01:
		cur_fwd = cur_fwd.normalized()
		tgt_fwd = tgt_fwd.normalized()
		var yaw_err := cur_fwd.signed_angle_to(tgt_fwd, Vector3.UP)
		tau += Vector3.UP * (yaw_err * kp_yaw)
	tau -= pelvis.angular_velocity * Vector3(kd_up, kd_yaw, kd_up)
	tau *= u
	var cap := max_torque * u
	if tau.length() > cap:
		tau = tau.normalized() * cap
	pelvis.apply_torque(tau)

func _check_ground() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var best_y := -INF
	var hit_any := false
	for probe_body in [pelvis, foot_l, foot_r]:
		if not is_instance_valid(probe_body):
			continue
		var ray_len := 1.28 if probe_body == pelvis else 0.28
		var q := PhysicsRayQueryParameters3D.create(
			probe_body.global_position,
			probe_body.global_position + Vector3.DOWN * ray_len,
			1,
			rids
		)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_any = true
			best_y = maxf(best_y, float(hit.position.y))
	return {"grounded": hit_any, "floor_y": best_y if hit_any else 0.0}

func on_thrown(world_impulse: Vector3):
	stun_timer = maxf(stun_timer, 0.95)
	stagger_timer = 0.0
	is_held = false
	var core_mass := pelvis.mass + abdomen.mass + chest.mass
	for seg in [pelvis, abdomen, chest]:
		if is_instance_valid(seg):
			seg.sleeping = false
			seg.apply_central_impulse(world_impulse * (seg.mass / maxf(core_mass, 1.0)))

func on_external_impact(impulse_mag: float, is_head := false):
	if impulse_mag >= 26.0 or (is_head and impulse_mag >= 12.0):
		stun_timer = maxf(stun_timer, 1.45)
	elif impulse_mag >= 6.0:
		stagger_timer = maxf(stagger_timer, 0.65)

func _smooth_euler(key: String, target: Vector3, alpha: float) -> Vector3:
	var cur: Vector3 = _s_pose.get(key, target)
	var next := cur.lerp(target, alpha)
	_s_pose[key] = next
	return next

func _align_body_up(body: RigidBody3D, target_up: Vector3, kp: float, kd: float, max_torque: float, scale_u: float):
	if not is_instance_valid(body) or scale_u <= 0.01:
		return
	var axis := body.global_basis.y.cross(target_up.normalized())
	var tau := (axis * kp - body.angular_velocity * kd) * scale_u
	var cap := max_torque * scale_u
	if tau.length() > cap:
		tau = tau.normalized() * cap
	body.apply_torque(tau)

func _check_incoming_threat(threat_bodies: Array, dt: float):
	flinch_timer = maxf(0.0, flinch_timer - dt)
	for key in _impact_cooldown.keys():
		var left := float(_impact_cooldown[key]) - dt
		if left <= 0.0:
			_impact_cooldown.erase(key)
		else:
			_impact_cooldown[key] = left
	# Detect real collisions from external RigidBody3D objects across all 16 parts
	for part in parts:
		if not is_instance_valid(part):
			continue
		for col in part.get_colliding_bodies():
			if not (col is RigidBody3D):
				continue
			var rb := col as RigidBody3D
			if parts.has(rb):
				continue
			var cid := rb.get_instance_id()
			if _impact_cooldown.has(cid):
				continue
			var prev_v: Vector3 = _prev_external_vel.get(cid, rb.linear_velocity)
			var rel_v := (prev_v - part.linear_velocity).length()
			if rel_v < 1.2:
				continue
			var p_imp := rb.mass * rel_v
			if p_imp >= 10.0:
				on_external_impact(p_imp, part == head)
				_impact_cooldown[cid] = 0.22
	if not is_instance_valid(chest):
		return
	for tb in threat_bodies:
		if not is_instance_valid(tb) or not (tb is RigidBody3D):
			continue
		var rb := tb as RigidBody3D
		if parts.has(rb):
			continue
		_prev_external_vel[rb.get_instance_id()] = rb.linear_velocity
		var to_chest := chest.global_position - rb.global_position
		var dist := to_chest.length()
		if dist > 0.2 and dist < 3.4:
			var approach := rb.linear_velocity.dot(to_chest / dist)
			if approach > 2.5:
				flinch_timer = 0.65

func step(dt: float, g_idx: int, g: float, authority: float, look_target_world: Vector3, threat_bodies: Array = [], held_body: RigidBody3D = null):
	if not is_instance_valid(pelvis):
		return
	clock += dt
	stun_timer = maxf(0.0, stun_timer - dt)
	stagger_timer = maxf(0.0, stagger_timer - dt)
	is_held = (held_body != null and parts.has(held_body))
	var u := clampf(authority, 0.0, 1.0)
	_check_incoming_threat(threat_bodies, dt)

	var ginfo := _check_ground()
	is_grounded = bool(ginfo["grounded"])
	current_floor_y = float(ginfo["floor_y"])

	# Sync visual Skeleton3D to Jolt bodies every physics tick regardless of muscle authority
	_sync_skeleton()

	# Limp (0%): literally ZERO forces, ZERO torques, minimal damping — pure passive 16-body ragdoll.
	if u <= 0.01:
		for b in parts:
			b.angular_damp = 0.05 if g_idx != 3 else 0.10
		return

	# Stunned / knocked down (not held): full ragdoll tumble until recovery timer finishes.
	if stun_timer > 0.0 and not is_held:
		for b in parts:
			b.angular_damp = 0.15
		return

	# Held by player: release ground lock, traction & upright torque; dangle softly!
	var u_eff := u
	var balance_scale := 1.0
	var brace_scale := 1.0
	if is_held:
		stun_timer = maxf(stun_timer, 0.35)
		u_eff = u * 0.16
		balance_scale = 0.0
		brace_scale = 0.0
		for b in parts:
			b.angular_damp = 0.85
	else:
		if stagger_timer > 0.0:
			brace_scale = 0.20
			balance_scale = 0.30
		# Implicit Jolt angular damping scales with muscle authority (unconditionally stable at 90 Hz)
		var damp_val := (2.2 if g_idx == 3 else (3.2 * u if stagger_timer > 0.0 else 10.0 * u))
		for b in parts:
			b.angular_damp = damp_val

	var mode := motion_label()
	var breath := sin(clock * 1.5)
	var sway := sin(clock * 0.72)

	# Compute facing direction & gaze offsets
	var default_fwd := global_basis.z.normalized()
	var desired_fwd := default_fwd
	var gaze_yaw := 0.0
	var gaze_pitch := 0.0
	if look_target_world != Vector3.ZERO and is_instance_valid(head):
		var to_look := look_target_world - head.global_position
		var flat := Vector3(to_look.x, 0.0, to_look.z)
		if flat.length() > 0.4 and flat.length() < 12.0:
			if mode in ["IDLE", "WAVE", "GUARD"]:
				desired_fwd = flat.normalized()
			var local_dir := chest.global_basis.inverse() * to_look.normalized()
			gaze_yaw = clampf(atan2(local_dir.x, local_dir.z), -0.82, 0.82)
			gaze_pitch = clampf(-asin(clampf(local_dir.y, -0.75, 0.75)), -0.42, 0.42)

	# --- Pose targets (delta_euler in character frame: X=pitch/flex, Y=yaw/twist, Z=roll/abduct) ---
	var d_abd := Vector3(0.03 * breath, 0.0, 0.015 * sway)
	var d_che := Vector3(0.025 * breath, 0.0, -0.01 * sway)
	var d_hea := Vector3(gaze_pitch, gaze_yaw, 0.0)
	var d_ual := Vector3(-0.04, 0.0, -0.22 + 0.02 * breath)
	var d_fal := Vector3(0.10, 0.0, 0.0)
	var d_hal := Vector3.ZERO
	var d_uar := Vector3(-0.04, 0.0, 0.22 - 0.02 * breath)
	var d_far := Vector3(0.10, 0.0, 0.0)
	var d_har := Vector3.ZERO
	var d_thl := Vector3.ZERO
	var d_shl := Vector3(0.03, 0.0, 0.0)
	var d_fol := Vector3.ZERO
	var d_thr := Vector3.ZERO
	var d_shr := Vector3(0.03, 0.0, 0.0)
	var d_for := Vector3.ZERO

	var target_pelvis_h := 0.96
	var walk_vel_desired := Vector3.ZERO
	var pelvis_upright := pelvis.global_basis.y.dot(Vector3.UP)
	var chest_h := (chest.global_position.y - current_floor_y) if is_instance_valid(chest) else 1.0
	var pelvis_h := pelvis.global_position.y - current_floor_y
	if _last_g_idx >= 0 and _last_g_idx != 3 and g_idx == 3 and not is_held:
		# Apply ONE coherent whole-body Zero-G lift (uniform linear vel + gentle torque on pelvis only,
		# never independent per-limb angular_velocity jumps which shear joint sockets!).
		var lift_v := Vector3(0.05, 0.22, -0.04)
		for b in parts:
			b.sleeping = false
			b.linear_velocity += lift_v
		pelvis.apply_torque_impulse(Vector3(0.18, 0.08, -0.12))
	_last_g_idx = g_idx
	var in_getup := (g_idx != 3 and u >= 0.35 and not is_held and (
		pelvis_upright < 0.62 or chest_h < 0.72 or (mode != "CROUCH" and pelvis_h < 0.52)
	))

	var alpha_pose := 1.0 - exp(-maxf(dt, 0.001) * 8.0)
	var alpha_turn := 1.0 - exp(-maxf(dt, 0.001) * 5.0)
	var alpha_vel := 1.0 - exp(-maxf(dt, 0.001) * 6.0)
	if _s_fwd.length_squared() < 0.01:
		_s_fwd = default_fwd

	if g_idx == 3:
		# ZERO G: disable floor support & traction completely; smooth NASA Neutral Body Posture!
		var f0 := sin(clock * 1.1)
		var f1 := sin(clock * 0.85 + 1.8)
		var s_abd := _smooth_euler("abd", Vector3(0.12 + 0.04 * f0, 0.03 * f1, 0.03 * f0), alpha_pose)
		var s_che := _smooth_euler("che", Vector3(0.10 + 0.03 * f1, -0.03 * f0, 0.0), alpha_pose)
		var s_hea := _smooth_euler("hea", Vector3(-0.08 + 0.05 * f0, gaze_yaw * 0.65, 0.04 * f1), alpha_pose)
		var s_ual := _smooth_euler("ual", Vector3(-0.35 + 0.12 * f0, 0.0, 0.25 + 0.06 * f1), alpha_pose)
		var s_fal := _smooth_euler("fal", Vector3(-0.38 + 0.08 * f1, 0.0, 0.0), alpha_pose)
		var s_uar := _smooth_euler("uar", Vector3(-0.32 + 0.12 * f1, 0.0, -0.25 - 0.06 * f0), alpha_pose)
		var s_far := _smooth_euler("far", Vector3(-0.36 + 0.08 * f0, 0.0, 0.0), alpha_pose)
		var s_thl := _smooth_euler("thl", Vector3(-0.32 + 0.08 * f0, 0.0, 0.06), alpha_pose)
		var s_shl := _smooth_euler("shl", Vector3(0.45 + 0.10 * f1, 0.0, 0.0), alpha_pose)
		var s_fol := _smooth_euler("fol", Vector3(0.18, 0.0, 0.0), alpha_pose)
		var s_thr := _smooth_euler("thr", Vector3(-0.28 + 0.08 * f1, 0.0, -0.06), alpha_pose)
		var s_shr := _smooth_euler("shr", Vector3(0.42 + 0.10 * f0, 0.0, 0.0), alpha_pose)
		var s_for := _smooth_euler("for", Vector3(0.18, 0.0, 0.0), alpha_pose)
		for b in parts:
			b.angular_damp = 2.2
		var zu := u_eff * 0.18
		_drive_joint(pelvis, abdomen, s_abd, 14.0, 0.35, 10.0, zu)
		_drive_joint(abdomen, chest, s_che, 14.0, 0.35, 10.0, zu)
		_drive_joint(chest, head, s_hea, 6.0, 0.12, 4.0, zu)
		_drive_joint(chest, upperarm_l, s_ual, 6.0, 0.08, 3.5, zu)
		_drive_joint(upperarm_l, forearm_l, s_fal, 3.5, 0.05, 2.0, zu)
		_drive_joint(chest, upperarm_r, s_uar, 6.0, 0.08, 3.5, zu)
		_drive_joint(upperarm_r, forearm_r, s_far, 3.5, 0.05, 2.0, zu)
		_drive_joint(pelvis, thigh_l, s_thl, 10.0, 0.25, 8.0, zu)
		_drive_joint(thigh_l, shin_l, s_shl, 6.0, 0.16, 5.0, zu)
		_drive_joint(shin_l, foot_l, s_fol, 2.0, 0.04, 1.5, zu)
		_drive_joint(pelvis, thigh_r, s_thr, 10.0, 0.25, 8.0, zu)
		_drive_joint(thigh_r, shin_r, s_shr, 6.0, 0.16, 5.0, zu)
		_drive_joint(shin_r, foot_r, s_for, 2.0, 0.04, 1.5, zu)
		return

	# Motion repertoire in gravity
	if in_getup:
		# Get-up recovery: tuck into crouch push-up
		target_pelvis_h = 0.88
		d_abd = Vector3(0.28, 0.0, 0.0)
		d_che = Vector3(0.22, 0.0, 0.0)
		d_hea = Vector3(-0.26, 0.0, 0.0)
		d_ual = Vector3(-0.62, 0.0, -0.20)
		d_fal = Vector3(-0.45, 0.0, 0.0)
		d_uar = Vector3(-0.62, 0.0, 0.20)
		d_far = Vector3(-0.45, 0.0, 0.0)
	elif not is_grounded:
		# Airborne / falling brace reflex
		d_abd = Vector3(-0.14, 0.0, 0.0)
		d_che = Vector3(-0.10, 0.0, 0.0)
		d_ual = Vector3(-0.55, 0.0, 0.45)
		d_fal = Vector3(-0.42, 0.0, 0.0)
		d_uar = Vector3(-0.55, 0.0, -0.45)
		d_far = Vector3(-0.42, 0.0, 0.0)
		d_thl = Vector3(-0.42, 0.0, 0.10)
		d_shl = Vector3(0.62, 0.0, 0.0)
		d_thr = Vector3(-0.36, 0.0, -0.10)
		d_shr = Vector3(0.55, 0.0, 0.0)
	elif mode == "WALK":
		if walk_waypoints_world.size() >= 2:
			var wp: Vector3 = walk_waypoints_world[walk_target_idx % walk_waypoints_world.size()]
			var to_wp := wp - pelvis.global_position
			to_wp.y = 0.0
			if to_wp.length() < 0.65:
				walk_target_idx = (walk_target_idx + 1) % walk_waypoints_world.size()
				wp = walk_waypoints_world[walk_target_idx]
				to_wp = wp - pelvis.global_position
				to_wp.y = 0.0
			if to_wp.length_squared() > 0.01:
				desired_fwd = to_wp.normalized()
				walk_vel_desired = desired_fwd * (1.35 * u)
		else:
			walk_vel_desired = default_fwd * (1.15 * u)
		var horiz_spd := Vector3(pelvis.linear_velocity.x, 0.0, pelvis.linear_velocity.z).length()
		gait_phase = fposmod(gait_phase + dt * maxf(2.6, horiz_spd * 3.8 + 1.4), TAU)
		var s := sin(gait_phase)
		var c := cos(gait_phase)
		var swing_l := maxf(0.0, c)
		var swing_r := maxf(0.0, -c)
		target_pelvis_h = 0.94 + absf(s) * 0.024
		d_abd = Vector3(0.06, -0.09 * s, 0.03 * s)
		d_che = Vector3(0.04, 0.11 * s, -0.02 * s)
		d_thl = Vector3(-0.48 * s, 0.0, 0.02)
		d_shl = Vector3(0.06 + 0.72 * swing_l, 0.0, 0.0)
		d_fol = Vector3(-0.16 * swing_l + 0.10 * (1.0 - swing_l), 0.0, 0.0)
		d_thr = Vector3(0.48 * s, 0.0, -0.02)
		d_shr = Vector3(0.06 + 0.72 * swing_r, 0.0, 0.0)
		d_for = Vector3(-0.16 * swing_r + 0.10 * (1.0 - swing_r), 0.0, 0.0)
		d_ual = Vector3(0.42 * s, 0.0, -0.18)
		d_fal = Vector3(-0.22 - 0.25 * maxf(0.0, -s), 0.0, 0.0)
		d_uar = Vector3(-0.42 * s, 0.0, 0.18)
		d_far = Vector3(-0.22 - 0.25 * maxf(0.0, s), 0.0, 0.0)
	elif mode == "WAVE":
		var wv := sin(clock * 6.0)
		d_abd = Vector3(0.02, -0.05, 0.02)
		d_che = Vector3(-0.02, 0.08, 0.02)
		# Euler YXZ: tuck A-pose inward (+0.32 Z), then raise overhead forward (-2.25 X) — avoids 90-deg Z clamp.
		d_uar = Vector3(-2.25, 0.0, 0.32 + 0.12 * wv)
		d_far = Vector3(-0.65, 0.0, 0.38 * wv)
		d_har = Vector3(0.0, 0.0, 0.25 * wv)
		d_ual = Vector3(-0.06, 0.0, -0.22)
		d_fal = Vector3(-0.14, 0.0, 0.0)
	elif mode == "CROUCH":
		target_pelvis_h = 0.56
		d_abd = Vector3(0.28, 0.0, 0.0)
		d_che = Vector3(0.20, 0.0, 0.0)
		d_hea = Vector3(gaze_pitch - 0.32, gaze_yaw, 0.0)
		d_ual = Vector3(-0.48, 0.0, -0.12)
		d_fal = Vector3(-0.48, 0.0, 0.0)
		d_uar = Vector3(-0.48, 0.0, 0.12)
		d_far = Vector3(-0.48, 0.0, 0.0)
	elif mode == "GUARD":
		target_pelvis_h = 0.88
		d_abd = Vector3(0.12, 0.18, 0.0)
		d_che = Vector3(0.10, -0.14, 0.0)
		d_ual = Vector3(-0.98, 0.18, -0.25)
		d_fal = Vector3(-0.88, 0.0, 0.0)
		d_uar = Vector3(-0.88, -0.18, 0.25)
		d_far = Vector3(-0.82, 0.0, 0.0)

	# Threat flinch/brace overlay (overrides arms & head when cargo flies toward chest!)
	if flinch_timer > 0.0:
		var fw := clampf(flinch_timer / 0.35, 0.0, 1.0)
		d_che = d_che.lerp(Vector3(0.28, 0.0, 0.0), fw)
		d_hea = d_hea.lerp(Vector3(0.35, 0.0, 0.0), fw)
		d_ual = d_ual.lerp(Vector3(-1.25, 0.35, -0.25), fw)
		d_fal = d_fal.lerp(Vector3(-0.85, 0.0, 0.0), fw)
		d_uar = d_uar.lerp(Vector3(-1.25, -0.35, 0.25), fw)
		d_far = d_far.lerp(Vector3(-0.85, 0.0, 0.0), fw)

	# Velocity-capped pelvis height transition (prevents crouch->stand rocket launches!)
	_s_pelvis_h = move_toward(_s_pelvis_h, target_pelvis_h, maxf(dt, 0.001) * 0.85)
	_s_fwd = _s_fwd.lerp(desired_fwd, alpha_turn)
	if _s_fwd.length_squared() < 0.01:
		_s_fwd = default_fwd
	else:
		_s_fwd = _s_fwd.normalized()
	_s_walk_vel = _s_walk_vel.lerp(walk_vel_desired, alpha_vel)

	# Geometric 2-bone leg flexion locked to current smoothed pelvis height during non-walk grounded states
	if is_grounded and mode != "WALK":
		var leg_ratio := clampf((_s_pelvis_h - 0.14) / 0.82, 0.48, 1.0)
		var base_knee := clampf(2.0 * acos(leg_ratio), 0.04, 1.48)
		var base_hip := -0.56 * base_knee
		var base_ankle := -0.44 * base_knee
		var abd_spread := 0.12 if mode == "CROUCH" or in_getup else 0.02
		d_thl = Vector3(base_hip, 0.0, abd_spread)
		d_shl = Vector3(base_knee, 0.0, 0.0)
		d_fol = Vector3(base_ankle, 0.0, 0.0)
		d_thr = Vector3(base_hip, 0.0, -abd_spread)
		d_shr = Vector3(base_knee, 0.0, 0.0)
		d_for = Vector3(base_ankle, 0.0, 0.0)
		if mode == "GUARD":
			d_thl += Vector3(-0.18, 0.0, 0.14)
			d_thr += Vector3(0.22, 0.0, -0.16)
			d_shl += Vector3(0.10, 0.0, 0.0)
			d_shr += Vector3(-0.08, 0.0, 0.0)

	# Smooth ALL 15 joint Euler targets so state switches never apply 1-frame step wrenches
	var s_abd := _smooth_euler("abd", d_abd, alpha_pose)
	var s_che := _smooth_euler("che", d_che, alpha_pose)
	var s_hea := _smooth_euler("hea", d_hea, alpha_pose)
	var s_ual := _smooth_euler("ual", d_ual, alpha_pose)
	var s_fal := _smooth_euler("fal", d_fal, alpha_pose)
	var s_hal := _smooth_euler("hal", d_hal, alpha_pose)
	var s_uar := _smooth_euler("uar", d_uar, alpha_pose)
	var s_far := _smooth_euler("far", d_far, alpha_pose)
	var s_har := _smooth_euler("har", d_har, alpha_pose)
	var s_thl := _smooth_euler("thl", d_thl, alpha_pose)
	var s_shl := _smooth_euler("shl", d_shl, alpha_pose)
	var s_fol := _smooth_euler("fol", d_fol, alpha_pose)
	var s_thr := _smooth_euler("thr", d_thr, alpha_pose)
	var s_shr := _smooth_euler("shr", d_shr, alpha_pose)
	var s_for := _smooth_euler("for", d_for, alpha_pose)

	# Ground support force & bracing on pelvis (disabled while held; reduced when staggered!)
	if is_grounded and not is_held:
		var err_y := clampf((current_floor_y + _s_pelvis_h) - pelvis.global_position.y, -0.18, 0.18)
		var f_y := total_mass * (g + 60.0 * err_y - 14.0 * pelvis.linear_velocity.y)
		var max_fy := total_mass * g * (2.4 * u * balance_scale)
		pelvis.apply_central_force(Vector3.UP * clampf(f_y, 0.0, max_fy))

		var horiz_v := Vector3(pelvis.linear_velocity.x, 0.0, pelvis.linear_velocity.z)
		var drive_err := _s_walk_vel - horiz_v
		var horiz_f := drive_err * (240.0 * u * brace_scale)
		var max_hf := total_mass * (6.2 * u * brace_scale)
		if horiz_f.length() > max_hf:
			horiz_f = horiz_f.normalized() * max_hf
		pelvis.apply_central_force(horiz_f)

		# Upright & facing PD torque on pelvis (safe explicit kd + implicit Jolt angular_damp)
		var bal_u := u * balance_scale
		_align_pelvis_torque(_s_fwd, 260.0, 2.0, 45.0, 1.2, 380.0, bal_u)
		# Pose-aligned vestibular spine torques so forward lean (CROUCH/GUARD/WALK) is reinforced, not fought!
		var upright_yaw := Basis.looking_at(-_s_fwd, Vector3.UP)
		var abd_target_up := (upright_yaw * Basis.from_euler(s_abd)).y
		var che_target_up := (upright_yaw * Basis.from_euler(s_abd + s_che)).y
		_align_body_up(abdomen, abd_target_up, 145.0, 1.4, 210.0, bal_u)
		_align_body_up(chest, che_target_up, 225.0, 1.8, 320.0, bal_u)
		# Gentle world-space head stabilization so gaze stays calm during quick posture transitions
		_align_body_up(head, Vector3.UP, 18.0, 0.45, 22.0, bal_u)

	# Critically damped Newton's-3rd-law internal PD muscle torques across all 15 joints.
	# Thin capsule axial twist is attenuated in _drive_joint; implicit Jolt angular_damp supplies unconditional stability.
	_drive_joint(pelvis, abdomen, s_abd, 75.0, 0.45, 140.0, u_eff)
	_drive_joint(abdomen, chest, s_che, 75.0, 0.45, 140.0, u_eff)
	_drive_joint(chest, head, s_hea, 10.0, 0.12, 18.0, u_eff)

	_drive_joint(chest, upperarm_l, s_ual, 24.0, 0.08, 42.0, u_eff)
	_drive_joint(upperarm_l, forearm_l, s_fal, 7.5, 0.03, 15.0, u_eff)
	_drive_joint(forearm_l, hand_l, s_hal, 0.6, 0.01, 1.5, u_eff)

	_drive_joint(chest, upperarm_r, s_uar, 24.0, 0.08, 42.0, u_eff)
	_drive_joint(upperarm_r, forearm_r, s_far, 7.5, 0.03, 15.0, u_eff)
	_drive_joint(forearm_r, hand_r, s_har, 0.6, 0.01, 1.5, u_eff)

	_drive_joint(pelvis, thigh_l, s_thl, 28.0, 0.25, 58.0, u_eff)
	_drive_joint(thigh_l, shin_l, s_shl, 16.0, 0.14, 34.0, u_eff)
	_drive_joint(shin_l, foot_l, s_fol, 1.8, 0.02, 5.0, u_eff)

	_drive_joint(pelvis, thigh_r, s_thr, 28.0, 0.25, 58.0, u_eff)
	_drive_joint(thigh_r, shin_r, s_shr, 16.0, 0.14, 34.0, u_eff)
	_drive_joint(shin_r, foot_r, s_for, 1.8, 0.02, 5.0, u_eff)
