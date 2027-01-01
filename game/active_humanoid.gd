extends Node3D
## Active-muscle 16-body Jolt humanoid (v2) driving a live skinned 53-bone MPFB2 mesh.
## Character local frame at spawn (before chamber rotation):
##   +Z = forward, +Y = up, +X = left, -X = right.
## Uses:
##   - Lightweight mesh-stripped CC0 mocap reference Skeleton3D/AnimationPlayer
##   - Jolt implicit Generic6DOFJoint3D angular motor servos (low angular_damp = 0.35)
##   - Foot-contact-gated Ground-Reaction Forces clamped to the Coulomb friction cone
##     (with Newton's-3rd-law reaction on dynamic RigidBody3D supports)
##   - Capture-Point balance & catch-stepping (no skyhook torques on abdomen/chest/head)
##   - Active clavicle sync on the rendered 53-bone Skeleton3D

const MaterialBody := preload("res://material_body.gd")

const MOTIONS := ["IDLE", "WALK", "WAVE", "CROUCH", "GUARD"]

var model_id := "crew_scientist"
var fallback_id := "mpfb_anya"
var motion_mode := 0

var model: Node3D
var rig: Skeleton3D
var anim_player: AnimationPlayer
var _rig_rest_world := Transform3D.IDENTITY

# Lightweight mesh-stripped CC0 mocap reference rig
var _ref_model: Node3D
var _ref_rig: Skeleton3D
var _ref_anim: AnimationPlayer
var _ref_bone_idx := {}
var _rig_to_char_q := Quaternion.IDENTITY
var _ref_rest_char_q := {}
var active_ref_clip := ""

# 16 Jolt rigid bodies (total mass ~72.6 kg)
var parts: Array[RigidBody3D] = []
var rids: Array[RID] = []
var joints: Array[Generic6DOFJoint3D] = []
var _joint_of := {} # child RigidBody3D -> Generic6DOFJoint3D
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
var _neck01_rest_pos := Vector3.ZERO
var _clav_l_from_chest := Transform3D.IDENTITY
var _clav_r_from_chest := Transform3D.IDENTITY
var _body_spawn_local := {}

# Motion, balance & reflex state
var clock := 0.0
var walk_target_idx := 0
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
var _s_q := {}
var _last_g_idx := -1
var is_grounded := true
var current_floor_y := 0.0
var foot_support_frac := 1.0
var capture_point_err := 0.0
var catch_step_active := false
var _initialized := false

const TRACKED_BONES := [
	"pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
	"clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
	"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r",
	"thigh_l", "calf_l", "foot_l",
	"thigh_r", "calf_r", "foot_r",
]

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

func _strip_meshes(node: Node):
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		if is_instance_valid(m) and m.get_parent() != null:
			m.get_parent().remove_child(m)
			m.free()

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
		for bname in TRACKED_BONES:
			var idx := rig.find_bone(bname)
			if idx >= 0:
				_bone_idx[bname] = idx
		if _bone_idx.has("neck_01"):
			_neck01_rest_pos = rig.get_bone_global_rest(_bone_idx["neck_01"]).origin

	# Lightweight mesh-stripped CC0 mocap reference rig (zero GPU cost)
	_ref_model = art_loader.load_scene(model_id)
	if _ref_model == null and not fallback_id.is_empty():
		_ref_model = art_loader.load_scene(fallback_id)
	if _ref_model != null:
		_strip_meshes(_ref_model)
		add_child(_ref_model)
		_ref_model.transform = Transform3D.IDENTITY
		var ref_rigs := _ref_model.find_children("*", "Skeleton3D", true, false)
		if ref_rigs.size() > 0:
			_ref_rig = ref_rigs[0] as Skeleton3D
			_ref_rig.reset_bone_poses()
			_rig_to_char_q = (global_basis.inverse() * _ref_rig.global_basis).get_rotation_quaternion().normalized()
			for bname in TRACKED_BONES:
				var ridx := _ref_rig.find_bone(bname)
				if ridx >= 0:
					_ref_bone_idx[bname] = ridx
					var gr_q: Quaternion = _ref_rig.get_bone_global_rest(ridx).basis.get_rotation_quaternion()
					_ref_rest_char_q[bname] = (_rig_to_char_q * gr_q).normalized()
		var ref_anims := _ref_model.find_children("*", "AnimationPlayer", true, false)
		if ref_anims.size() > 0:
			_ref_anim = ref_anims[0] as AnimationPlayer
			for clip in _ref_anim.get_animation_list():
				var anim := _ref_anim.get_animation(clip)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
			_play_ref_clip("Idle", 0.0, 1.0)

func _play_ref_clip(clip_name: String, blend := 0.30, speed_scale := 1.0):
	if _ref_anim == null:
		return
	var chosen := clip_name if _ref_anim.has_animation(clip_name) else ("Idle" if _ref_anim.has_animation("Idle") else "")
	if chosen.is_empty():
		return
	_ref_anim.speed_scale = speed_scale
	if active_ref_clip == chosen and _ref_anim.is_playing():
		return
	active_ref_clip = chosen
	_ref_anim.play(chosen, blend)

func _mocap_delta_q(bname: String) -> Quaternion:
	if _ref_rig == null or not _ref_bone_idx.has(bname) or not _ref_rest_char_q.has(bname):
		return Quaternion.IDENTITY
	var ridx: int = int(_ref_bone_idx[bname])
	var gp_q: Quaternion = _ref_rig.get_bone_global_pose(ridx).basis.get_rotation_quaternion()
	var rest_char: Quaternion = _ref_rest_char_q[bname]
	return ((_rig_to_char_q * gp_q) * rest_char.inverse()).normalized()

func _mocap_rel_q(parent_bname: String, child_bname: String) -> Quaternion:
	if _ref_rig == null:
		return Quaternion.IDENTITY
	var qp := _mocap_delta_q(parent_bname)
	var qc := _mocap_delta_q(child_bname)
	var qrel := (qp.inverse() * qc).normalized()
	return -qrel if qrel.w < 0.0 else qrel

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
	body.angular_damp = 0.35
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

	var pelvis_box := BoxShape3D.new()
	pelvis_box.size = Vector3(0.30, 0.16, 0.24)
	pelvis = _spawn_part("HumanoidPelvis", "Human Pelvis", p_pelvis, 11.0, pelvis_box)

	abdomen = _spawn_segment_capsule("HumanoidAbdomen", "Human Abdomen", p_sp1, p_sp3, 0.135, 11.0, 0.20)

	var chest_box := BoxShape3D.new()
	chest_box.size = Vector3(0.34, 0.30, 0.24)
	chest = _spawn_part("HumanoidChest", "Human Chest", (p_sp3 + p_neck) * 0.5, 14.0, chest_box)

	var head_sphere := SphereShape3D.new()
	head_sphere.radius = 0.115
	head = _spawn_part("HumanoidHead", "Human Head", p_head + Vector3(0.0, 0.05, 0.01), 5.0, head_sphere)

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

	thigh_l = _spawn_segment_capsule("HumanoidThighL", "Human Left Thigh", p_th_l, p_ca_l, 0.085, 6.6, 0.34)
	shin_l = _spawn_segment_capsule("HumanoidShinL", "Human Left Shin", p_ca_l, p_fo_l, 0.065, 3.2, 0.34)
	var foot_box_l := BoxShape3D.new()
	foot_box_l.size = Vector3(0.10, 0.075, 0.22)
	foot_l = _spawn_part("HumanoidFootL", "Human Left Foot", Vector3(p_fo_l.x, maxf(0.04, p_fo_l.y - 0.03), p_fo_l.z + 0.06), 1.2, foot_box_l, Basis.IDENTITY, Vector3.ZERO, 1.15, 0.04)

	thigh_r = _spawn_segment_capsule("HumanoidThighR", "Human Right Thigh", p_th_r, p_ca_r, 0.085, 6.6, 0.34)
	shin_r = _spawn_segment_capsule("HumanoidShinR", "Human Right Shin", p_ca_r, p_fo_r, 0.065, 3.2, 0.34)
	var foot_box_r := BoxShape3D.new()
	foot_box_r.size = Vector3(0.10, 0.075, 0.22)
	foot_r = _spawn_part("HumanoidFootR", "Human Right Foot", Vector3(p_fo_r.x, maxf(0.04, p_fo_r.y - 0.03), p_fo_r.z + 0.06), 1.2, foot_box_r, Basis.IDENTITY, Vector3.ZERO, 1.15, 0.04)

	total_mass = 0.0
	for b in parts:
		total_mass += b.mass
	for b in parts:
		b.set_meta("effective_grab_mass", total_mass)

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
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	# Verified Godot 4.8 Jolt 6DOF sign convention: Jolt angle = -child_rot_rel_parent.
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-ang_max_deg.x))
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(-ang_min_deg.x))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-ang_max_deg.y))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(-ang_min_deg.y))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-ang_max_deg.z))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(-ang_min_deg.z))
	joints.append(joint)
	_joint_of[body_b] = joint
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

	_add_joint("LumbarJoint", pelvis, abdomen, p_sp1, Vector3(-28, -22, -25), Vector3(32, 22, 25))
	_add_joint("ThoracicJoint", abdomen, chest, p_sp3, Vector3(-25, -25, -22), Vector3(28, 25, 22))
	_add_joint("CervicalJoint", chest, head, p_neck, Vector3(-42, -55, -30), Vector3(42, 55, 30))

	_add_joint("ShoulderL", chest, upperarm_l, p_ua_l, Vector3(-165, -75, -60), Vector3(75, 75, 110))
	_add_joint("ElbowL", upperarm_l, forearm_l, p_la_l, Vector3(-115, -28, -28), Vector3(48, 28, 28))
	_add_joint("WristL", forearm_l, hand_l, p_ha_l, Vector3(-55, -25, -30), Vector3(55, 25, 30))

	_add_joint("ShoulderR", chest, upperarm_r, p_ua_r, Vector3(-165, -75, -110), Vector3(75, 75, 60))
	_add_joint("ElbowR", upperarm_r, forearm_r, p_la_r, Vector3(-115, -28, -28), Vector3(48, 28, 28))
	_add_joint("WristR", forearm_r, hand_r, p_ha_r, Vector3(-55, -25, -30), Vector3(55, 25, 30))

	_add_joint("HipL", pelvis, thigh_l, p_th_l, Vector3(-115, -35, -30), Vector3(45, 35, 45))
	_add_joint("KneeL", thigh_l, shin_l, p_ca_l, Vector3(-6, -18, -10), Vector3(135, 18, 10))
	_add_joint("AnkleL", shin_l, foot_l, p_fo_l, Vector3(-40, -18, -22), Vector3(48, 18, 22))

	_add_joint("HipR", pelvis, thigh_r, p_th_r, Vector3(-115, -35, -45), Vector3(45, 35, 30))
	_add_joint("KneeR", thigh_r, shin_r, p_ca_r, Vector3(-6, -18, -10), Vector3(135, 18, 10))
	_add_joint("AnkleR", shin_r, foot_r, p_fo_r, Vector3(-40, -18, -22), Vector3(48, 18, 22))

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
	if _bone_idx.has("clavicle_l") and is_instance_valid(chest):
		var cl_w := _rig_rest_world * rig.get_bone_global_rest(_bone_idx["clavicle_l"])
		_clav_l_from_chest = chest.global_transform.affine_inverse() * cl_w
	if _bone_idx.has("clavicle_r") and is_instance_valid(chest):
		var cr_w := _rig_rest_world * rig.get_bone_global_rest(_bone_idx["clavicle_r"])
		_clav_r_from_chest = chest.global_transform.affine_inverse() * cr_w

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

func _apply_clavicle(bname: String, arm_body: RigidBody3D, from_chest: Transform3D, rig_world_inv: Transform3D):
	if not _bone_idx.has(bname) or not is_instance_valid(chest) or not is_instance_valid(arm_body):
		return
	var c_idx: int = int(_bone_idx[bname])
	var chest_delta: Quaternion = (chest.global_basis.get_rotation_quaternion() * (_rest_body_q[chest] as Quaternion).inverse()).normalized()
	var arm_delta: Quaternion = (arm_body.global_basis.get_rotation_quaternion() * (_rest_body_q[arm_body] as Quaternion).inverse()).normalized()
	var q_arm_rel: Quaternion = (chest_delta.inverse() * arm_delta).normalized()
	if q_arm_rel.w < 0.0:
		q_arm_rel = -q_arm_rel
	var q_clav_rel := Quaternion.IDENTITY.slerp(q_arm_rel, 0.32).normalized()
	var ang := q_clav_rel.get_angle()
	if ang > 0.42:
		q_clav_rel = Quaternion(q_clav_rel.get_axis(), 0.42).normalized()
	var clav_base_w: Transform3D = chest.global_transform * from_chest
	var q_delta_w: Quaternion = (chest_delta * q_clav_rel * chest_delta.inverse()).normalized()
	var clav_basis_w := (Basis(q_delta_w) * clav_base_w.basis).orthonormalized()
	rig.set_bone_global_pose(c_idx, rig_world_inv * Transform3D(clav_basis_w, clav_base_w.origin))

func _sync_skeleton():
	if rig == null or not is_instance_valid(rig):
		return
	var rig_world_inv := rig.global_transform.affine_inverse()
	_apply_mapped_bone("pelvis", rig_world_inv)
	_apply_mapped_bone("spine_01", rig_world_inv)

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
	_apply_clavicle("clavicle_l", upperarm_l, _clav_l_from_chest, rig_world_inv)
	_apply_clavicle("clavicle_r", upperarm_r, _clav_r_from_chest, rig_world_inv)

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

func _disable_all_motors():
	for j in joints:
		if is_instance_valid(j):
			j.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, false)
			j.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, false)
			j.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, false)

func _smooth_q(key: String, target: Quaternion, alpha: float) -> Quaternion:
	var t := target.normalized()
	if not _s_q.has(key):
		_s_q[key] = t
		return t
	var cur: Quaternion = _s_q[key]
	if cur.dot(t) < 0.0:
		t = -t
	var nxt := cur.slerp(t, alpha).normalized()
	_s_q[key] = nxt
	return nxt

func _drive_joint_q(parent_b: RigidBody3D, child_b: RigidBody3D, q_rel_target: Quaternion, omega_gain: float, max_torque: float, u: float, max_omega := 11.0):
	var joint: Generic6DOFJoint3D = _joint_of.get(child_b)
	if joint == null or not is_instance_valid(joint) or not is_instance_valid(parent_b) or not is_instance_valid(child_b):
		return
	if u <= 0.01 or max_torque <= 0.0:
		joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, false)
		joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, false)
		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, false)
		return
	var rest_q: Quaternion = _rest_rel_q.get(child_b, Quaternion.IDENTITY)
	var q_target := (parent_b.global_basis.get_rotation_quaternion() * rest_q * q_rel_target).normalized()
	var q_cur := child_b.global_basis.get_rotation_quaternion()
	var q_err := q_target * q_cur.inverse()
	if q_err.w < 0.0:
		q_err = -q_err
	var ang := q_err.get_angle()
	var err_world := q_err.get_axis() * ang if ang > 0.0005 else Vector3.ZERO
	var err_local := parent_b.global_basis.inverse() * err_world
	var w_cmd := (err_local * omega_gain).limit_length(max_omega)
	var t_lim := max_torque * u
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
	# Verified Godot 4.8 Jolt 6DOF motor sign convention: target = -w_cmd drives child by +w_cmd in parent frame.
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -w_cmd.x)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -w_cmd.y)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -w_cmd.z)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, t_lim)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, t_lim)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, t_lim)

func _align_pelvis_torque(target_forward_world: Vector3, kp_up: float, kd_up: float, kp_yaw: float, kd_yaw: float, max_torque: float, u: float):
	if u <= 0.01 or not is_instance_valid(pelvis):
		return
	var up_axis := pelvis.global_basis.y.cross(Vector3.UP)
	var tau := up_axis * kp_up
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

func _check_foot_contacts() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var planted_l := false
	var planted_r := false
	var floor_y := -INF
	var dyn_supports: Array[Dictionary] = []
	var sup_points: Array[Vector3] = []

	for pair in [[foot_l, true], [foot_r, false]]:
		var fb: RigidBody3D = pair[0]
		if not is_instance_valid(fb):
			continue
		var hit_found := false
		var f_pos := fb.global_position
		var hit_body: Object = null
		var q := PhysicsRayQueryParameters3D.create(f_pos + Vector3.UP * 0.06, f_pos + Vector3.DOWN * 0.22, 1, rids)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_found = true
			floor_y = maxf(floor_y, float(hit.position.y))
			f_pos = hit.position
			hit_body = hit.get("collider")
		else:
			for col in fb.get_colliding_bodies():
				if not (col is RigidBody3D and parts.has(col)):
					hit_found = true
					floor_y = maxf(floor_y, fb.global_position.y - 0.04)
					hit_body = col
					break
		if hit_found:
			if pair[1]:
				planted_l = true
			else:
				planted_r = true
			sup_points.append(f_pos)
			if hit_body is RigidBody3D and not parts.has(hit_body):
				dyn_supports.append({"body": hit_body, "pos": f_pos})

	var torso_contact := false
	for tb in [pelvis, abdomen, chest, hand_l, hand_r]:
		if not is_instance_valid(tb):
			continue
		for col in tb.get_colliding_bodies():
			if not (col is RigidBody3D and parts.has(col)):
				torso_contact = true
				floor_y = maxf(floor_y, tb.global_position.y - 0.12)
				break
		if torso_contact:
			break
	if not torso_contact and is_instance_valid(pelvis):
		var qp := PhysicsRayQueryParameters3D.create(pelvis.global_position, pelvis.global_position + Vector3.DOWN * 0.35, 1, rids)
		var hp := space.intersect_ray(qp)
		if not hp.is_empty():
			torso_contact = true
			floor_y = maxf(floor_y, float(hp.position.y))

	return {
		"planted_l": planted_l,
		"planted_r": planted_r,
		"torso_contact": torso_contact,
		"grounded": planted_l or planted_r,
		"floor_y": floor_y if floor_y > -9999.0 else 0.0,
		"sup_points": sup_points,
		"dyn_supports": dyn_supports,
	}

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
	if impulse_mag >= 36.0 or (is_head and impulse_mag >= 18.0):
		stun_timer = maxf(stun_timer, 1.45)
	elif impulse_mag >= 8.0:
		stagger_timer = maxf(stagger_timer, 0.65)

func _check_incoming_threat(threat_bodies: Array, dt: float):
	flinch_timer = maxf(0.0, flinch_timer - dt)
	for key in _impact_cooldown.keys():
		var left := float(_impact_cooldown[key]) - dt
		if left <= 0.0:
			_impact_cooldown.erase(key)
		else:
			_impact_cooldown[key] = left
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
			if p_imp >= 8.0:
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

func _compute_com() -> Dictionary:
	var m_sum := 0.0
	var p_sum := Vector3.ZERO
	var v_sum := Vector3.ZERO
	for b in parts:
		if is_instance_valid(b):
			m_sum += b.mass
			p_sum += b.global_position * b.mass
			v_sum += b.linear_velocity * b.mass
	var inv_m := 1.0 / maxf(m_sum, 0.1)
	return {"pos": p_sum * inv_m, "vel": v_sum * inv_m}

func step(dt: float, g_idx: int, g: float, authority: float, look_target_world: Vector3, threat_bodies: Array = [], held_body: RigidBody3D = null):
	if not is_instance_valid(pelvis):
		return
	clock += dt
	stun_timer = maxf(0.0, stun_timer - dt)
	stagger_timer = maxf(0.0, stagger_timer - dt)
	is_held = (held_body != null and parts.has(held_body))
	var u := clampf(authority, 0.0, 1.0)
	_check_incoming_threat(threat_bodies, dt)

	var contacts := _check_foot_contacts()
	var planted_l := bool(contacts["planted_l"])
	var planted_r := bool(contacts["planted_r"])
	var torso_contact := bool(contacts["torso_contact"])
	is_grounded = bool(contacts["grounded"])
	current_floor_y = float(contacts["floor_y"])
	var sup_points: Array = contacts["sup_points"]
	var dyn_supports: Array = contacts["dyn_supports"]

	_sync_skeleton()

	# Limp (0%): pure passive 16-body ragdoll — zero motors, zero forces, zero torques.
	if u <= 0.01:
		foot_support_frac = 0.0
		catch_step_active = false
		_disable_all_motors()
		for b in parts:
			b.angular_damp = 0.08 if g_idx != 3 else 0.12
		return

	# Stunned / knocked down (not held): full ragdoll tumble until recovery timer finishes.
	if stun_timer > 0.0 and not is_held:
		foot_support_frac = 0.0
		catch_step_active = false
		_disable_all_motors()
		for b in parts:
			b.angular_damp = 0.10
		return

	var pelvis_upright := pelvis.global_basis.y.dot(Vector3.UP)
	var chest_h := (chest.global_position.y - current_floor_y) if is_instance_valid(chest) else 1.0
	var pelvis_h := pelvis.global_position.y - current_floor_y
	var mode := motion_label()

	if _last_g_idx >= 0 and _last_g_idx != 3 and g_idx == 3 and not is_held:
		var lift_v := Vector3(0.06, 0.42, -0.05)
		for b in parts:
			b.sleeping = false
			b.linear_velocity += lift_v
		for core_b in [pelvis, abdomen, chest]:
			if is_instance_valid(core_b):
				core_b.apply_torque_impulse(Vector3(0.04, 0.02, -0.025))
	_last_g_idx = g_idx

	var in_getup := (g_idx != 3 and u >= 0.35 and not is_held and (
		pelvis_upright < 0.62 or chest_h < 0.72 or (mode != "CROUCH" and pelvis_h < 0.52)
	))

	# Foot-contact-gated support fraction (zero in midair, zero while held, zero in Zero G)
	if is_held or g_idx == 3:
		foot_support_frac = 0.0
	elif planted_l and planted_r:
		foot_support_frac = 1.0
	elif planted_l or planted_r:
		foot_support_frac = 0.85
	elif in_getup and torso_contact:
		foot_support_frac = 0.55
	else:
		foot_support_frac = 0.0

	# Low realistic angular damping enabled by Jolt's implicit motor solver
	var u_eff := u
	var brace_scale := 1.0
	var damp_val := 0.35
	if is_held:
		stun_timer = maxf(stun_timer, 0.35)
		u_eff = u * 0.14
		brace_scale = 0.0
		damp_val = 0.75
	elif g_idx == 3:
		damp_val = 1.25
	elif stagger_timer > 0.0:
		brace_scale = 0.35
		damp_val = 0.30
	for b in parts:
		b.angular_damp = damp_val

	# Facing & gaze offsets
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

	var q_rate := 16.0 if mode == "WALK" else 11.0
	var alpha_q := 1.0 - exp(-maxf(dt, 0.001) * q_rate)
	var alpha_turn := 1.0 - exp(-maxf(dt, 0.001) * 6.0)
	var alpha_vel := 1.0 - exp(-maxf(dt, 0.001) * 7.0)
	if _s_fwd.length_squared() < 0.01:
		_s_fwd = default_fwd

	# --- ZERO G: CC0 Float clip, ZERO ground/pelvis world forces or torques ---
	if g_idx == 3:
		catch_step_active = false
		capture_point_err = 0.0
		_play_ref_clip("Float", 0.35, 0.65)
		var q_hea_z := Quaternion.from_euler(Vector3(gaze_pitch * 0.5, gaze_yaw * 0.65, 0.0)) * _mocap_rel_q("spine_03", "head")
		var zu := u_eff * 0.12
		_drive_joint_q(pelvis, abdomen, _smooth_q("abd", _mocap_rel_q("pelvis", "spine_01"), alpha_q), 2.6, 80.0, zu, 1.7)
		_drive_joint_q(abdomen, chest, _smooth_q("che", _mocap_rel_q("spine_01", "spine_03"), alpha_q), 2.6, 80.0, zu, 1.7)
		_drive_joint_q(chest, head, _smooth_q("hea", q_hea_z, alpha_q), 2.4, 18.0, zu, 1.6)
		_drive_joint_q(chest, upperarm_l, _smooth_q("ual", _mocap_rel_q("spine_03", "upperarm_l"), alpha_q), 2.4, 32.0, zu, 1.6)
		_drive_joint_q(upperarm_l, forearm_l, _smooth_q("fal", _mocap_rel_q("upperarm_l", "lowerarm_l"), alpha_q), 2.2, 16.0, zu, 1.6)
		_drive_joint_q(forearm_l, hand_l, _smooth_q("hal", _mocap_rel_q("lowerarm_l", "hand_l"), alpha_q), 1.8, 5.0, zu, 1.5)
		_drive_joint_q(chest, upperarm_r, _smooth_q("uar", _mocap_rel_q("spine_03", "upperarm_r"), alpha_q), 2.4, 32.0, zu, 1.6)
		_drive_joint_q(upperarm_r, forearm_r, _smooth_q("far", _mocap_rel_q("upperarm_r", "lowerarm_r"), alpha_q), 2.2, 16.0, zu, 1.6)
		_drive_joint_q(forearm_r, hand_r, _smooth_q("har", _mocap_rel_q("lowerarm_r", "hand_r"), alpha_q), 1.8, 5.0, zu, 1.5)
		_drive_joint_q(pelvis, thigh_l, _smooth_q("thl", _mocap_rel_q("pelvis", "thigh_l"), alpha_q), 2.6, 70.0, zu, 1.7)
		_drive_joint_q(thigh_l, shin_l, _smooth_q("shl", _mocap_rel_q("thigh_l", "calf_l"), alpha_q), 2.4, 50.0, zu, 1.7)
		_drive_joint_q(shin_l, foot_l, _smooth_q("fol", _mocap_rel_q("calf_l", "foot_l"), alpha_q), 2.0, 14.0, zu, 1.5)
		_drive_joint_q(pelvis, thigh_r, _smooth_q("thr", _mocap_rel_q("pelvis", "thigh_r"), alpha_q), 2.6, 70.0, zu, 1.7)
		_drive_joint_q(thigh_r, shin_r, _smooth_q("shr", _mocap_rel_q("thigh_r", "calf_r"), alpha_q), 2.4, 50.0, zu, 1.7)
		_drive_joint_q(shin_r, foot_r, _smooth_q("for", _mocap_rel_q("calf_r", "foot_r"), alpha_q), 2.0, 14.0, zu, 1.5)
		return

	# --- True 16-body CoM & Capture-Point calculation ---
	var com := _compute_com()
	var com_pos: Vector3 = com["pos"]
	var com_vel: Vector3 = com["vel"]
	var sup_xz := Vector2(pelvis.global_position.x, pelvis.global_position.z)
	if not sup_points.is_empty():
		var acc := Vector2.ZERO
		for pt in sup_points:
			acc += Vector2(pt.x, pt.z)
		sup_xz = acc / float(sup_points.size())
	var omega_0 := sqrt(maxf(g, 0.5) / maxf(_s_pelvis_h, 0.45))
	var v_cp := com_vel - _s_walk_vel if mode == "WALK" else com_vel
	var cp_xz := Vector2(com_pos.x, com_pos.z) + Vector2(v_cp.x, v_cp.z) / omega_0
	var cp_err_vec := cp_xz - sup_xz
	capture_point_err = cp_err_vec.length()

	var balance_scale := 1.0 - smoothstep(0.55, 0.90, capture_point_err) * 0.75
	if is_held:
		balance_scale = 0.0
	elif pelvis_upright < 0.45 and not in_getup:
		balance_scale = 0.0

	catch_step_active = (
		not is_held
		and not in_getup
		and mode != "WALK"
		and foot_support_frac > 0.0
		and capture_point_err >= 0.22
		and capture_point_err < 0.65
	)

	# --- Select CC0 mocap base clip ---
	var target_pelvis_h := 0.96
	var walk_vel_desired := Vector3.ZERO
	var horiz_spd := Vector2(com_vel.x, com_vel.z).length()
	if mode == "WALK" and not in_getup and foot_support_frac > 0.0:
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
				var cur_f := pelvis.global_basis.z
				cur_f.y = 0.0
				var align_f := clampf(cur_f.normalized().dot(desired_fwd), 0.25, 1.0) if cur_f.length_squared() > 0.01 else 1.0
				walk_vel_desired = desired_fwd * (1.30 * u * align_f)
		else:
			walk_vel_desired = default_fwd * (1.15 * u)
		_play_ref_clip("Walk", 0.28, clampf(horiz_spd / 1.15, 0.55, 1.45))
	elif g_idx != 3 and foot_support_frac <= 0.0 and not in_getup:
		_play_ref_clip("Float", 0.25, 0.9)
	else:
		_play_ref_clip("Idle", 0.28, 1.0)

	# Start from live CC0 mocap relative orientations (soften static rest-to-clip thoracic hunch)
	var q_abd := Quaternion.IDENTITY.slerp(_mocap_rel_q("pelvis", "spine_01"), 0.55)
	var q_che := Quaternion.IDENTITY.slerp(_mocap_rel_q("spine_01", "spine_03"), 0.35)
	var q_hea := Quaternion.from_euler(Vector3(gaze_pitch, gaze_yaw, 0.0)) * _mocap_rel_q("spine_03", "head")
	var q_ual := _mocap_rel_q("spine_03", "upperarm_l")
	var q_fal := _mocap_rel_q("upperarm_l", "lowerarm_l")
	var q_hal := _mocap_rel_q("lowerarm_l", "hand_l")
	var q_uar := _mocap_rel_q("spine_03", "upperarm_r")
	var q_far := _mocap_rel_q("upperarm_r", "lowerarm_r")
	var q_har := _mocap_rel_q("lowerarm_r", "hand_r")
	var q_thl := _mocap_rel_q("pelvis", "thigh_l")
	var q_shl := _mocap_rel_q("thigh_l", "calf_l")
	var q_fol := _mocap_rel_q("calf_l", "foot_l")
	var q_thr := _mocap_rel_q("pelvis", "thigh_r")
	var q_shr := _mocap_rel_q("thigh_r", "calf_r")
	var q_for := _mocap_rel_q("calf_r", "foot_r")

	# Procedural mode overlays on top of CC0 mocap
	if in_getup:
		target_pelvis_h = 0.88
		q_abd = Quaternion.from_euler(Vector3(0.28, 0.0, 0.0))
		q_che = Quaternion.from_euler(Vector3(0.22, 0.0, 0.0))
		q_hea = Quaternion.from_euler(Vector3(-0.26, 0.0, 0.0))
		q_ual = Quaternion.from_euler(Vector3(-0.62, 0.0, -0.20))
		q_fal = Quaternion.from_euler(Vector3(-0.45, 0.0, 0.0))
		q_uar = Quaternion.from_euler(Vector3(-0.62, 0.0, 0.20))
		q_far = Quaternion.from_euler(Vector3(-0.45, 0.0, 0.0))
	elif mode == "WAVE":
		var wv := sin(clock * 6.0)
		q_abd = Quaternion.from_euler(Vector3(0.02, -0.04, -0.07))
		q_che = Quaternion.from_euler(Vector3(-0.02, 0.05, -0.05))
		q_uar = Quaternion.from_euler(Vector3(-1.18, 0.0, -0.78 + 0.08 * wv))
		q_far = Quaternion.from_euler(Vector3(-1.42, 0.0, 0.30 * wv))
		q_har = Quaternion.from_euler(Vector3(0.0, 0.0, 0.22 * wv))
	elif mode == "CROUCH":
		target_pelvis_h = 0.58
		q_abd = Quaternion.from_euler(Vector3(0.22, 0.0, 0.0))
		q_che = Quaternion.from_euler(Vector3(0.16, 0.0, 0.0))
		q_hea = Quaternion.from_euler(Vector3(gaze_pitch - 0.32, gaze_yaw, 0.0))
		q_ual = Quaternion.from_euler(Vector3(-0.48, 0.0, -0.12))
		q_fal = Quaternion.from_euler(Vector3(-0.48, 0.0, 0.0))
		q_uar = Quaternion.from_euler(Vector3(-0.48, 0.0, 0.12))
		q_far = Quaternion.from_euler(Vector3(-0.48, 0.0, 0.0))
	elif mode == "GUARD":
		target_pelvis_h = 0.88
		q_abd = Quaternion.from_euler(Vector3(0.10, 0.14, 0.0))
		q_che = Quaternion.from_euler(Vector3(0.08, -0.10, 0.0))
		q_ual = Quaternion.from_euler(Vector3(-0.50, -1.00, -0.10))
		q_fal = Quaternion.from_euler(Vector3(-1.30, -0.35, 0.0))
		q_uar = Quaternion.from_euler(Vector3(-0.50, 1.00, 0.10))
		q_far = Quaternion.from_euler(Vector3(-1.30, 0.35, 0.0))

	# Threat flinch/brace overlay
	if flinch_timer > 0.0:
		var fw := clampf(flinch_timer / 0.35, 0.0, 1.0)
		q_che = q_che.slerp(Quaternion.from_euler(Vector3(0.28, 0.0, 0.0)), fw)
		q_hea = q_hea.slerp(Quaternion.from_euler(Vector3(0.35, 0.0, 0.0)), fw)
		q_ual = q_ual.slerp(Quaternion.from_euler(Vector3(-1.25, 0.35, -0.25)), fw)
		q_fal = q_fal.slerp(Quaternion.from_euler(Vector3(-0.85, 0.0, 0.0)), fw)
		q_uar = q_uar.slerp(Quaternion.from_euler(Vector3(-1.25, -0.35, 0.25)), fw)
		q_far = q_far.slerp(Quaternion.from_euler(Vector3(-0.85, 0.0, 0.0)), fw)

	# Velocity-capped pelvis height transition (prevents crouch->stand rocket launches)
	_s_pelvis_h = move_toward(_s_pelvis_h, target_pelvis_h, maxf(dt, 0.001) * 0.85)
	_s_fwd = _s_fwd.lerp(desired_fwd, alpha_turn)
	if _s_fwd.length_squared() < 0.01:
		_s_fwd = default_fwd
	else:
		_s_fwd = _s_fwd.normalized()
	_s_walk_vel = _s_walk_vel.lerp(walk_vel_desired, alpha_vel)

	# Geometric 2-bone leg flexion locked to smoothed pelvis height during crouch/getup/guard/catch-step
	if foot_support_frac > 0.0 and (in_getup or mode == "CROUCH" or mode == "GUARD" or catch_step_active):
		var leg_ratio := clampf((_s_pelvis_h - 0.14) / 0.82, 0.48, 1.0)
		var base_knee := clampf(2.0 * acos(leg_ratio), 0.04, 1.48)
		var base_hip := -0.56 * base_knee
		var base_ankle := -0.44 * base_knee
		var abd_spread := 0.12 if mode == "CROUCH" or in_getup else 0.02
		var e_thl := Vector3(base_hip, 0.0, abd_spread)
		var e_shl := Vector3(base_knee, 0.0, 0.0)
		var e_fol := Vector3(base_ankle, 0.0, 0.0)
		var e_thr := Vector3(base_hip, 0.0, -abd_spread)
		var e_shr := Vector3(base_knee, 0.0, 0.0)
		var e_for := Vector3(base_ankle, 0.0, 0.0)
		if mode == "GUARD":
			e_thl += Vector3(-0.18, 0.0, 0.14)
			e_thr += Vector3(0.22, 0.0, -0.16)
			e_shl += Vector3(0.10, 0.0, 0.0)
			e_shr += Vector3(-0.08, 0.0, 0.0)
		if catch_step_active:
			var cp_w := Vector3(cp_err_vec.x, 0.0, cp_err_vec.y)
			var cp_local := pelvis.global_basis.inverse() * cp_w
			var step_pitch := clampf(-cp_local.z * 1.1, -0.55, 0.45)
			var step_roll := clampf(cp_local.x * 0.9, -0.35, 0.35)
			if cp_local.x >= 0.0:
				e_thl += Vector3(step_pitch, 0.0, step_roll)
				e_shl += Vector3(0.32, 0.0, 0.0)
			else:
				e_thr += Vector3(step_pitch, 0.0, step_roll)
				e_shr += Vector3(0.32, 0.0, 0.0)
		q_thl = Quaternion.from_euler(e_thl)
		q_shl = Quaternion.from_euler(e_shl)
		q_fol = Quaternion.from_euler(e_fol)
		q_thr = Quaternion.from_euler(e_thr)
		q_shr = Quaternion.from_euler(e_shr)
		q_for = Quaternion.from_euler(e_for)

	# Smooth quaternion joint targets
	q_abd = _smooth_q("abd", q_abd, alpha_q)
	q_che = _smooth_q("che", q_che, alpha_q)
	q_hea = _smooth_q("hea", q_hea, alpha_q)
	q_ual = _smooth_q("ual", q_ual, alpha_q)
	q_fal = _smooth_q("fal", q_fal, alpha_q)
	q_hal = _smooth_q("hal", q_hal, alpha_q)
	q_uar = _smooth_q("uar", q_uar, alpha_q)
	q_far = _smooth_q("far", q_far, alpha_q)
	q_har = _smooth_q("har", q_har, alpha_q)
	q_thl = _smooth_q("thl", q_thl, alpha_q)
	q_shl = _smooth_q("shl", q_shl, alpha_q)
	q_fol = _smooth_q("fol", q_fol, alpha_q)
	q_thr = _smooth_q("thr", q_thr, alpha_q)
	q_shr = _smooth_q("shr", q_shr, alpha_q)
	q_for = _smooth_q("for", q_for, alpha_q)

	# Foot-contact-gated GRF clamped to Coulomb friction cone (no skyhook torques on torso/head!)
	if foot_support_frac > 0.0 and not is_held:
		var err_y := clampf((current_floor_y + _s_pelvis_h) - pelvis.global_position.y, -0.24, 0.18)
		var f_y_raw := total_mass * (g + 52.0 * err_y - 13.0 * com_vel.y)
		var max_fy := total_mass * g * (2.2 * u * foot_support_frac * balance_scale)
		var f_y := clampf(f_y_raw, 0.0, max_fy)

		var horiz_v := Vector3(com_vel.x, 0.0, com_vel.z)
		var horiz_f := (_s_walk_vel - horiz_v) * (220.0 * u * brace_scale * foot_support_frac)
		var max_hf := 0.85 * f_y
		if horiz_f.length() > max_hf:
			horiz_f = horiz_f.normalized() * max_hf
		var total_grf := horiz_f + Vector3.UP * f_y
		pelvis.apply_central_force(total_grf)

		# Newton's 3rd law reaction on any dynamic RigidBody3D underfoot
		if not dyn_supports.is_empty():
			var share := -total_grf / float(dyn_supports.size())
			for sup in dyn_supports:
				var sb: RigidBody3D = sup["body"]
				if is_instance_valid(sb):
					sb.apply_force(share, (sup["pos"] as Vector3) - sb.global_position)

		# Single foot-contact-gated pelvis balance torque; implicit spine/neck motors carry upper body!
		_align_pelvis_torque(_s_fwd, 420.0, 30.0, 62.0, 7.0, 420.0, u * balance_scale * foot_support_frac)

	# Jolt implicit angular motor servos across all 15 joints
	_drive_joint_q(pelvis, abdomen, q_abd, 8.5, 130.0, u_eff)
	_drive_joint_q(abdomen, chest, q_che, 8.5, 130.0, u_eff)
	_drive_joint_q(chest, head, q_hea, 7.5, 24.0, u_eff)

	_drive_joint_q(chest, upperarm_l, q_ual, 9.0, 55.0, u_eff, 10.0)
	_drive_joint_q(upperarm_l, forearm_l, q_fal, 5.5, 28.0, u_eff, 4.5)
	_drive_joint_q(forearm_l, hand_l, q_hal, 4.5, 8.0, u_eff, 3.5)

	_drive_joint_q(chest, upperarm_r, q_uar, 7.5 if mode == "WAVE" else 9.0, 44.0 if mode == "WAVE" else 55.0, u_eff, 5.5 if mode == "WAVE" else 10.0)
	_drive_joint_q(upperarm_r, forearm_r, q_far, 5.5, 28.0, u_eff, 4.5)
	_drive_joint_q(forearm_r, hand_r, q_har, 4.5, 8.0, u_eff, 3.5)

	_drive_joint_q(pelvis, thigh_l, q_thl, 9.5, 145.0, u_eff)
	_drive_joint_q(thigh_l, shin_l, q_shl, 11.0, 130.0, u_eff)
	_drive_joint_q(shin_l, foot_l, q_fol, 8.0, 32.0, u_eff)

	_drive_joint_q(pelvis, thigh_r, q_thr, 9.5, 145.0, u_eff)
	_drive_joint_q(thigh_r, shin_r, q_shr, 11.0, 130.0, u_eff)
	_drive_joint_q(shin_r, foot_r, q_for, 8.0, 32.0, u_eff)
