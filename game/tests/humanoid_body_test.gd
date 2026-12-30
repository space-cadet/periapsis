extends SceneTree

var failures := 0

func check(ok: bool, msg: String):
	if not ok:
		failures += 1
		printerr("FAIL: ", msg)
	else:
		print("PASS: ", msg)

func _init():
	call_deferred("run")

func run():
	var Body = load("res://humanoid_body.gd")
	var body = Body.new()
	root.add_child(body)
	await process_frame

	check(body.model != null, "Humanoid model loaded (%s)" % body.model_id)
	check(body.rig != null, "Skeleton3D found")
	if body.rig == null:
		quit(1)
		return

	var bone_count: int = body.rig.get_bone_count()
	check(bone_count == 53, "Standard 53-bone game_engine rig (%d)" % bone_count)
	check(body.head_bone >= 0 and body.neck_bone >= 0, "neck_01 and head bones resolved")
	check(body.hand_l_bone >= 0 and body.hand_r_bone >= 0, "hand_l and hand_r bones resolved")

	var clips: PackedStringArray = body.available_clips()
	print("CLIPS: ", clips)
	check(body.has_clip("Idle"), "Idle clip present")
	check(body.has_clip("Walk") or body.has_clip("Wave"), "Motion clip present (Walk or Wave)")
	for clip in clips:
		check(body.anim_player.get_animation(clip).loop_mode == Animation.LOOP_LINEAR, "Clip loops linearly: " + clip)

	# Prop socket attachment
	var prop := MeshInstance3D.new()
	prop.mesh = BoxMesh.new()
	var socket: BoneAttachment3D = body.attach_prop("hand_l", prop)
	check(socket != null and prop.get_parent() == socket, "BoneAttachment3D prop socket attached to hand_l")

	# Grounded Walk + Gaze (verify non-accumulating over 60 frames)
	for _i in 60:
		body.animate(1.0 / 60.0, 1.4, false, false, Vector3(0.8, 1.6, -2.0), 0, 0, Quaternion.IDENTITY, 0.0, 0.0)
	check(absf(body.position.y) < 0.001, "Grounded keeps root at deck y=0")
	check(absf(body.last_aim_yaw) > 0.05, "Gaze overlay tracks focus_local yaw")
	var q_rest: Quaternion = body.rig.get_bone_rest(body.head_bone).basis.get_rotation_quaternion()
	var head_delta: float = q_rest.angle_to(body.rig.get_bone_pose_rotation(body.head_bone))
	check(head_delta < 1.2, "Gaze does not accumulate past 1.2 rad (got %.3f)" % head_delta)
	if body.has_clip("Walk"):
		check(body.active_clip == "Walk", "Grounded speed switches to Walk clip")

	# Talking clip
	body.animate(0.05, 0.0, true, false, Vector3(0.0, 1.6, -2.0), 0, 0, Quaternion.IDENTITY, 0.0, 0.0)
	if body.has_clip("Talk"):
		check(body.active_clip == "Talk", "Talking switches to Talk clip")

	# Floating CoM pivot
	var tilt := Quaternion(Vector3(1, 0, 0.3).normalized(), 0.85)
	body.animate(0.05, 0.0, false, false, Vector3.ZERO, 3, 1, tilt, 0.0, 0.0)
	check(absf(body.position.y - body.COM_Y) < 0.01, "Floating pivots around CoM")
	if body.has_clip("Float"):
		check(body.active_clip == "Float", "Floating switches to Float clip")

	# Recovering transition lifts torso toward upright
	body.animate(0.05, 0.0, false, false, Vector3.ZERO, 0, 3, tilt, 0.1, 2.0)
	var low_y: float = body.position.y
	body.animate(0.05, 0.0, false, false, Vector3.ZERO, 0, 3, Quaternion.IDENTITY, 0.95, 2.0)
	check(body.position.y >= low_y, "Recovering lifts torso back toward upright")

	print("HUMANOID_BODY failures ", failures, " bones ", bone_count, " clips ", clips.size())
	quit(int(failures > 0))
