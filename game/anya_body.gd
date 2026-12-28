extends Node3D

# Articulated controller for Anya (field biologist).
# Blender GLB faces -Y (+Z up), which imports as +Z forward (+Y up) in Godot.
# Rotate inner pivot by PI so local -Z is actor forward.
const COM_Y := 0.92
const MODE_GROUNDED := 0
const MODE_FLOATING := 1
const MODE_FALLING := 2
const MODE_RECOVERING := 3

var pivot := Node3D.new()
var model: Node3D
var pelvis: Node3D
var coat_back: Node3D
var torso: Node3D
var neck: Node3D
var head: Node3D
var field_tablet: Node3D
var shoulders: Array[Node3D] = []
var elbows: Array[Node3D] = []
var hands: Array[Node3D] = []
var hips: Array[Node3D] = []
var knees: Array[Node3D] = []
var ankles: Array[Node3D] = []
var clock := 0.0
var phase := 0.0
var blend_walk := 0.0

func _ready():
	add_child(pivot)
	pivot.position = Vector3.ZERO
	pivot.rotation.y = PI
	model = preload("res://art_model.gd").load_scene("anya")
	if model == null:
		return
	pivot.add_child(model)
	pelvis = model.find_child("Pelvis", true, false)
	coat_back = model.find_child("CoatBack", true, false)
	torso = model.find_child("Torso", true, false)
	neck = model.find_child("Neck", true, false)
	head = model.find_child("Head", true, false)
	field_tablet = model.find_child("FieldTablet", true, false)
	for side in ["L", "R"]:
		shoulders.append(model.find_child("Shoulder_" + side, true, false))
		elbows.append(model.find_child("Elbow_" + side, true, false))
		hands.append(model.find_child("Hand_" + side, true, false))
		hips.append(model.find_child("Hip_" + side, true, false))
		knees.append(model.find_child("Knee_" + side, true, false))
		ankles.append(model.find_child("Ankle_" + side, true, false))

func _lerp_rot(node: Node3D, target: Vector3, k: float):
	if node == null:
		return
	node.rotation = Vector3(
		lerp_angle(node.rotation.x, target.x, k),
		lerp_angle(node.rotation.y, target.y, k),
		lerp_angle(node.rotation.z, target.z, k)
	)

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
	if model == null or pelvis == null:
		return
	clock += dt
	var g := clampi(gravity_mode, 0, 3)
	var k := 1.0 - exp(-maxf(dt, 0.001) * 10.0)
	var k_slow := 1.0 - exp(-maxf(dt, 0.001) * 5.0)
	var is_moving := phys_mode == MODE_GROUNDED and speed > 0.05
	blend_walk = move_toward(blend_walk, 1.0 if is_moving else 0.0, dt * 6.0)
	var stride_rate: float = [4.8, 4.0, 3.3, 2.5][g]
	if is_moving:
		phase = fposmod(phase + dt * stride_rate * clampf(speed / 1.2, 0.45, 1.7), TAU)

	# Center-of-mass pivot & tilt application
	var tilt_basis := Basis(tilt)
	var up_dot := clampf((tilt_basis * Vector3.UP).dot(Vector3.UP), -1.0, 1.0)
	var upright := (up_dot + 1.0) * 0.5
	var bob_amp: float = [0.024, 0.042, 0.064, 0.014][g]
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
		var walk_bob := absf(sin(phase)) * bob_amp * blend_walk
		var breath := sin(clock * 2.1) * 0.006
		pivot.position = Vector3(0.0, walk_bob + breath, 0.0)

	# Default target angles (model faces +Z inside pivot after PI turn)
	var pelv_rot := Vector3.ZERO
	var torso_rot := Vector3(0.02 * sin(clock * 2.1), 0.0, 0.0)
	var coat_rot := Vector3.ZERO
	var neck_rot := Vector3.ZERO
	var head_rot := Vector3.ZERO
	var sh_rot := [Vector3(0.0, 0.0, -0.10), Vector3(0.0, 0.0, 0.10)]
	var el_rot := [Vector3(-0.26, 0.0, 0.0), Vector3(-0.24, 0.0, 0.0)]
	var ha_rot := [Vector3.ZERO, Vector3.ZERO]
	var hi_rot := [Vector3.ZERO, Vector3.ZERO]
	var kn_rot := [Vector3(0.05, 0.0, 0.0), Vector3(0.05, 0.0, 0.0)]
	var an_rot := [Vector3.ZERO, Vector3.ZERO]

	# Gaze tracking toward focus point in actor local space
	var aim_yaw := 0.12 * sin(clock * 0.9)
	var aim_pitch := 0.04 * sin(clock * 1.3)
	if focus_local.length_squared() > 0.04:
		var rel := focus_local - Vector3(0.0, 1.56, 0.0)
		# Convert actor space (-Z forward) to pivot space (+Z forward)
		var local_f := Vector3(-rel.x, rel.y, -rel.z)
		var flat := Vector2(local_f.x, local_f.z).length()
		aim_yaw = clampf(atan2(local_f.x, local_f.z), -0.85, 0.85)
		aim_pitch = -clampf(atan2(local_f.y, maxf(flat, 0.1)), -0.45, 0.48)

	if phys_mode == MODE_FLOATING:
		# Weightless neutral-body posture with slow out-of-phase limb drift
		var s0 := sin(clock * 1.45)
		var s1 := sin(clock * 1.15 + 1.9)
		torso_rot = Vector3(0.10 + 0.05 * s0, 0.06 * s1, 0.04 * s0)
		coat_rot = Vector3(0.28 + 0.10 * s1, 0.0, 0.06 * s0)
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var sw := s0 if i == 0 else s1
			hi_rot[i] = Vector3(0.36 + 0.11 * sw, 0.0, side * (0.10 + 0.04 * sw))
			kn_rot[i] = Vector3(-0.56 - 0.12 * sw, 0.0, 0.0)
			an_rot[i] = Vector3(0.28 + 0.08 * sw, 0.0, 0.0)
			sh_rot[i] = Vector3(0.34 + 0.16 * sw, 0.0, side * (0.46 + 0.10 * sw))
			el_rot[i] = Vector3(0.62 + 0.14 * sw, 0.0, 0.0)
		neck_rot = Vector3(aim_pitch * 0.35, aim_yaw * 0.35, 0.0)
		head_rot = Vector3(aim_pitch * 0.65, aim_yaw * 0.65, 0.05 * s1)
	elif phys_mode == MODE_FALLING:
		# Airborne balance / brace reflex
		var flail := sin(clock * 8.5)
		torso_rot = Vector3(-0.14, 0.08 * flail, 0.05 * flail)
		coat_rot = Vector3(0.62 + 0.14 * flail, 0.0, 0.0)
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var off := flail if i == 0 else -flail
			sh_rot[i] = Vector3(-0.55 + 0.22 * off, 0.0, side * (0.76 + 0.12 * off))
			el_rot[i] = Vector3(0.45 + 0.15 * off, 0.0, 0.0)
			hi_rot[i] = Vector3(0.28 + 0.14 * off, 0.0, side * 0.12)
			kn_rot[i] = Vector3(-0.48 - 0.12 * off, 0.0, 0.0)
			an_rot[i] = Vector3(-0.18, 0.0, 0.0)
		head_rot = Vector3(-0.22, aim_yaw * 0.4, 0.0)
	elif phys_mode == MODE_RECOVERING:
		# Early sprawl/crouch -> smooth push-up extension back to upright
		var crouch := 1.0 - smoothstep(0.18, 0.96, recover_t)
		torso_rot = Vector3(0.56 * crouch, 0.0, 0.0)
		coat_rot = Vector3(0.35 * crouch, 0.0, 0.0)
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			hi_rot[i] = Vector3(-0.85 * crouch, 0.0, side * 0.08 * crouch)
			kn_rot[i] = Vector3(1.22 * crouch, 0.0, 0.0)
			an_rot[i] = Vector3(-0.34 * crouch, 0.0, 0.0)
			sh_rot[i] = Vector3(0.75 * crouch, 0.0, side * (0.28 * crouch + 0.10))
			el_rot[i] = Vector3(-0.48 * crouch - 0.22 * (1.0 - crouch), 0.0, 0.0)
		head_rot = Vector3(-0.35 * crouch, aim_yaw * 0.35, 0.0)
	else:
		# Grounded walk cycle + talking / studying expressions
		if blend_walk > 0.001:
			var sw := sin(phase) * blend_walk
			var stride_amp: float = [0.42, 0.48, 0.54, 0.28][g]
			torso_rot.y = -0.09 * sw
			pelv_rot.y = 0.06 * sw
			coat_rot.x = 0.12 * blend_walk + 0.08 * absf(sw)
			for i in 2:
				var sign_l := 1.0 if i == 0 else -1.0
				var leg_ph := phase + (0.0 if i == 0 else PI)
				var hip_x := sin(leg_ph) * stride_amp * blend_walk
				var swing := maxf(0.0, cos(leg_ph))
				hi_rot[i].x = hip_x
				kn_rot[i].x = -(0.08 + 0.68 * swing) * blend_walk
				an_rot[i].x = (-0.18 * swing + 0.12 * (1.0 - swing)) * blend_walk
				sh_rot[i].x = -sign_l * 0.36 * sw
				el_rot[i].x = lerpf(-0.24, -0.54, maxf(0.0, -sign_l * sw))
		if talking:
			# Right arm (index 1) expressive gesture
			sh_rot[1] = Vector3(-0.88 + 0.18 * sin(clock * 3.8), -0.18, 0.22)
			el_rot[1] = Vector3(-0.78 + 0.22 * cos(clock * 4.2), 0.0, 0.0)
			ha_rot[1] = Vector3(0.0, 0.0, 0.14 * sin(clock * 4.0))
		if studying:
			# Lift left forearm (index 0) holding FieldTablet and glance down at it
			sh_rot[0] = Vector3(-0.56, 0.28, -0.14)
			el_rot[0] = Vector3(-1.16, 0.10, 0.0)
			aim_pitch = lerpf(aim_pitch, 0.32, 0.55)
		neck_rot = Vector3(aim_pitch * 0.35, aim_yaw * 0.35, 0.0)
		head_rot = Vector3(aim_pitch * 0.65, aim_yaw * 0.65, 0.0)

	var blend := k_slow if phys_mode == MODE_FLOATING else k
	_lerp_rot(pelvis, pelv_rot, blend)
	_lerp_rot(torso, torso_rot, blend)
	_lerp_rot(coat_back, coat_rot, blend)
	_lerp_rot(neck, neck_rot, blend)
	_lerp_rot(head, head_rot, blend)
	for i in 2:
		_lerp_rot(shoulders[i], sh_rot[i], blend)
		_lerp_rot(elbows[i], el_rot[i], blend)
		_lerp_rot(hands[i], ha_rot[i], blend)
		_lerp_rot(hips[i], hi_rot[i], blend)
		_lerp_rot(knees[i], kn_rot[i], blend)
		_lerp_rot(ankles[i], an_rot[i], blend)
