extends Node3D

# Reusable Skeleton3D controller for MPFB2 53-bone game_engine humanoids.
# Combines baked AnimationPlayer NLA clips (Idle, Walk, Talk, Wave, Float)
# with procedural gaze overlay, gravity/physics CoM tilt, and BoneAttachment3D prop sockets.
const COM_Y := 0.92
const MODE_GROUNDED := 0
const MODE_FLOATING := 1
const MODE_FALLING := 2
const MODE_RECOVERING := 3

@export var model_id := "mpfb_anya"
@export var fallback_id := "mpfb_anim"

var pivot := Node3D.new()
var model: Node3D
var rig: Skeleton3D
var anim_player: AnimationPlayer
var active_clip := ""
var clock := 0.0
var head_bone := -1
var neck_bone := -1
var spine_bone := -1
var hand_l_bone := -1
var hand_r_bone := -1
var prop_sockets := {}
var last_aim_yaw := 0.0
var last_aim_pitch := 0.0
var _cur_yaw := 0.0
var _cur_pitch := 0.0
var _smooth_speed := 0.0
var _smooth_speed_scale := 1.0
var _is_walking := false
var _phase_offset := 0.0

func _ready():
	add_child(pivot)
	pivot.position = Vector3.ZERO
	# MPFB2 faces Blender -Y (+Z up), imported as Godot +Z (+Y up). Turn PI so actor forward is -Z.
	pivot.rotation.y = PI
	var art_loader = preload("res://art_model.gd")
	model = art_loader.load_scene(model_id)
	if model == null and fallback_id != "":
		model = art_loader.load_scene(fallback_id)
	if model == null:
		return
	pivot.add_child(model)
	_fix_material_alpha(model)
	_phase_offset = float(abs(model_id.hash()) % 100) * 0.0628
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.size() > 0:
		rig = rigs[0]
		head_bone = rig.find_bone("head")
		neck_bone = rig.find_bone("neck_01")
		spine_bone = rig.find_bone("spine_02")
		hand_l_bone = rig.find_bone("hand_l")
		hand_r_bone = rig.find_bone("hand_r")
	var anims := model.find_children("*", "AnimationPlayer", true, false)
	if anims.size() > 0:
		anim_player = anims[0]
		for clip in anim_player.get_animation_list():
			var anim := anim_player.get_animation(clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
		_play_clip("Idle", 0.0)
		anim_player.seek(_phase_offset, true)

func _fix_material_alpha(node: Node):
	# MPFB2 glTF exports set alphaMode=BLEND + doubleSided=true on skin/clothes/eyes,
	# which disables depth write on faces so backfaces/skull/sockets bleed through.
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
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
				# Skin (.body), eyes (low-poly), clothes, shoes -> strictly opaque with depth write & backface culling
				bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
				bm.cull_mode = BaseMaterial3D.CULL_BACK
			mi.set_surface_override_material(s, bm)

func has_clip(clip_name: String) -> bool:
	return anim_player != null and anim_player.has_animation(clip_name)

func available_clips() -> PackedStringArray:
	return anim_player.get_animation_list() if anim_player != null else PackedStringArray()

func _play_clip(clip_name: String, blend: float = 0.38):
	if anim_player == null or not anim_player.has_animation(clip_name):
		return
	if active_clip == clip_name and anim_player.is_playing():
		return
	active_clip = clip_name
	anim_player.play(clip_name, blend)

func attach_prop(bone_name: String, prop: Node3D, offset := Transform3D.IDENTITY) -> BoneAttachment3D:
	if rig == null:
		return null
	var idx := rig.find_bone(bone_name)
	if idx < 0:
		return null
	var socket: BoneAttachment3D = prop_sockets.get(bone_name)
	if socket == null:
		socket = BoneAttachment3D.new()
		socket.name = "Socket_" + bone_name
		socket.bone_name = bone_name
		rig.add_child(socket)
		prop_sockets[bone_name] = socket
	if prop.get_parent() != null:
		prop.get_parent().remove_child(prop)
	socket.add_child(prop)
	prop.transform = offset
	return socket

func _apply_gaze_overlay(aim_yaw: float, aim_pitch: float):
	if rig == null:
		return
	if neck_bone >= 0:
		var q_neck := Quaternion.from_euler(Vector3(aim_pitch * 0.35, aim_yaw * 0.35, 0.0))
		rig.set_bone_pose_rotation(neck_bone, rig.get_bone_rest(neck_bone).basis.get_rotation_quaternion() * q_neck)
	if head_bone >= 0:
		var q_head := Quaternion.from_euler(Vector3(aim_pitch * 0.65, aim_yaw * 0.65, 0.0))
		rig.set_bone_pose_rotation(head_bone, rig.get_bone_rest(head_bone).basis.get_rotation_quaternion() * q_head)

func animate(
	dt: float,
	speed: float,
	talking: bool,
	studying: bool,
	focus_local: Vector3,
	gravity_mode: int,
	phys_mode: int = 0,
	tilt: Quaternion = Quaternion.IDENTITY,
	recover_t: float = 0.0,
	impact: float = 0.0
):
	if model == null or rig == null:
		return
	clock += dt
	var g := clampi(gravity_mode, 0, 3)

	# 1. Center-of-mass pivot & tilt application matching anya_body.gd
	var tilt_basis := Basis(tilt)
	var up_dot := clampf((tilt_basis * Vector3.UP).dot(Vector3.UP), -1.0, 1.0)
	var upright := (up_dot + 1.0) * 0.5
	if phys_mode == MODE_FLOATING or phys_mode == MODE_FALLING:
		position = Vector3(0.0, COM_Y, 0.0)
		basis = tilt_basis
		pivot.position = Vector3(0.0, -COM_Y, 0.0)
	elif phys_mode == MODE_RECOVERING:
		var push_clear := lerpf(0.32, COM_Y, smoothstep(0.15, 1.0, upright))
		var crouch_dip := clampf(impact * 0.02, 0.0, 0.14) * (1.0 - smoothstep(0.2, 0.9, recover_t))
		position = Vector3(0.0, push_clear - crouch_dip, 0.0)
		basis = tilt_basis
		pivot.position = Vector3(0.0, -COM_Y, 0.0)
	else:
		position = Vector3.ZERO
		basis = Basis.IDENTITY
		pivot.position = Vector3.ZERO

	# 2. Smooth speed & apply hysteresis so Walk/Idle never strobes at pauses
	var alpha_spd := 1.0 - exp(-maxf(dt, 0.001) * 7.5)
	_smooth_speed = lerpf(_smooth_speed, maxf(speed, 0.0), alpha_spd)
	if talking and speed < 0.05:
		_is_walking = false
	elif _smooth_speed > 0.14:
		_is_walking = true
	elif _smooth_speed < 0.06:
		_is_walking = false
	var desired := "Idle"
	if phys_mode == MODE_FLOATING or phys_mode == MODE_FALLING:
		desired = "Float" if has_clip("Float") else "Idle"
		_is_walking = false
	elif phys_mode == MODE_GROUNDED and _is_walking:
		desired = "Walk" if has_clip("Walk") else "Idle"
	elif talking:
		if has_clip("Talk"):
			desired = "Talk"
		elif has_clip("Wave"):
			desired = "Wave"
	elif studying and has_clip("Talk"):
		desired = "Talk"
	_play_clip(desired, 0.38)
	if anim_player != null:
		var target_scale: float = [1.0, 0.85, 0.72, 0.55][g]
		if desired == "Walk":
			target_scale *= clampf(_smooth_speed / 1.15, 0.62, 1.45)
		_smooth_speed_scale = lerpf(_smooth_speed_scale, target_scale, 1.0 - exp(-maxf(dt, 0.001) * 6.0))
		anim_player.speed_scale = _smooth_speed_scale

	# 3. Smoothed procedural gaze tracking overlay on neck_01 & head + gentle breathing
	var t := clock + _phase_offset
	var target_yaw := 0.07 * sin(t * 0.72) + 0.03 * sin(t * 0.31)
	var target_pitch := 0.025 * sin(t * 1.15)
	if focus_local.length_squared() > 0.04:
		var rel := focus_local - Vector3(0.0, 1.52, 0.0)
		var local_f := Vector3(-rel.x, rel.y, -rel.z)
		var flat := Vector2(local_f.x, local_f.z).length()
		target_yaw = clampf(atan2(local_f.x, local_f.z), -0.82, 0.82)
		target_pitch = -clampf(atan2(local_f.y, maxf(flat, 0.1)), -0.42, 0.45)
	if studying:
		target_pitch = lerpf(target_pitch, 0.28, 0.55)
	var gaze_alpha := 1.0 - exp(-maxf(dt, 0.001) * 5.2)
	_cur_yaw = lerpf(_cur_yaw, target_yaw, gaze_alpha)
	_cur_pitch = lerpf(_cur_pitch, target_pitch, gaze_alpha)
	last_aim_yaw = _cur_yaw
	last_aim_pitch = _cur_pitch
	_apply_gaze_overlay(_cur_yaw, _cur_pitch)
	if spine_bone >= 0 and phys_mode == MODE_GROUNDED:
		var breath := sin(t * 1.35) * (0.018 if not _is_walking else 0.010)
		var sway := sin(t * 0.62) * (0.014 if not _is_walking else 0.006)
		var q_spine := Quaternion.from_euler(Vector3(breath, 0.0, sway))
		rig.set_bone_pose_rotation(spine_bone, rig.get_bone_rest(spine_bone).basis.get_rotation_quaternion() * q_spine)
