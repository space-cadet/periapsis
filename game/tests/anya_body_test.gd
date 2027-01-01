extends "res://tests/lab_test.gd"

func run():
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	await start_at(lab.DOCK * Vector3(1, 0, 10), PI)
	var r = lab.residents
	var body = r.anya_body
	var bio: Node3D = r.actors[1]
	check(body.model != null and body.model_id == "mpfb_anya", "Anya uses mpfb_anya model (%s)" % body.model_id)
	check(body.rig != null and body.rig.get_bone_count() == 53, "53-bone game_engine Skeleton3D loaded")
	if body.rig == null:
		await finish_test(1)
		return
	check(body.head_bone >= 0 and body.neck_bone >= 0, "neck_01 and head bones resolved")
	check(body.hand_l_bone >= 0 and body.hand_r_bone >= 0, "hand_l and hand_r bones resolved")
	var clips: PackedStringArray = body.available_clips()
	for req in ["Idle", "Walk", "Talk", "Float"]:
		check(body.has_clip(req), "Clip present: " + req)
		if body.has_clip(req):
			check(body.anim_player.get_animation(req).loop_mode == Animation.LOOP_LINEAR, "Clip loops cleanly: " + req)

	# Verify grounded feet and natural head height on Earth
	var fl: int = body.rig.find_bone("foot_l")
	var fr: int = body.rig.find_bone("foot_r")
	var hb: int = body.head_bone
	var foot_l_y: float = r.to_local(body.rig.global_transform * body.rig.get_bone_global_pose(fl).origin).y
	var foot_r_y: float = r.to_local(body.rig.global_transform * body.rig.get_bone_global_pose(fr).origin).y
	var low_foot_y: float = minf(foot_l_y, foot_r_y)
	check(low_foot_y >= -0.05 and low_foot_y < 0.20, "Anya grounded foot height near deck (%.3f m)" % low_foot_y)
	var head_y: float = bio.to_local(body.rig.global_transform * body.rig.get_bone_global_pose(hb).origin).y
	check(head_y > 1.40, "Anya head height natural (%.3f m)" % head_y)

	# Walk, Talk, Float clip switching and non-accumulating gaze overlay
	r.set_physics_process(false)
	for _i in 60:
		body.animate(1.0 / 60.0, 1.4, false, false, Vector3(0.8, 1.5, -2.5), 0, 0, Quaternion.IDENTITY, 0.0, 0.0)
	check(body.active_clip == "Walk", "Walking switches to Walk clip")
	var q_rest: Quaternion = body.rig.get_bone_rest(hb).basis.get_rotation_quaternion()
	var q_pose: Quaternion = body.rig.get_bone_pose_rotation(hb)
	var head_delta: float = q_rest.angle_to(q_pose)
	check(head_delta < 1.2, "Gaze overlay does not accumulate over 60 frames (delta=%.3f rad)" % head_delta)

	body.animate(0.05, 0.0, true, false, Vector3(0, 1.6, -2.0), 0, 0, Quaternion.IDENTITY, 0.0, 0.0)
	check(body.active_clip == "Talk", "Talking switches to Talk clip")

	var tilt := Quaternion(Vector3(1, 0, 0.4).normalized(), 0.9)
	body.animate(0.05, 0.0, false, false, Vector3.ZERO, 3, 1, tilt, 0.0, 0.0)
	check(absf(body.position.y - body.COM_Y) < 0.01, "Floating pivots around CoM")
	check(body.active_clip == "Float", "Floating switches to Float clip")

	body.animate(0.05, 0.0, false, false, Vector3.ZERO, 0, 3, tilt, 0.1, 2.0)
	var low_y: float = body.position.y
	body.animate(0.05, 0.0, false, false, Vector3.ZERO, 0, 3, Quaternion.IDENTITY, 0.95, 2.0)
	check(body.position.y >= low_y, "Recovering lifts torso up off deck")

	print("ANYA_BODY failures ", failures, " bones ", body.rig.get_bone_count(), " clips ", clips.size())
	await finish_test(int(failures > 0))
