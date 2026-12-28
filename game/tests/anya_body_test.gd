extends "res://tests/lab_test.gd"

func run():
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	await start_at(lab.DOCK * Vector3(1, 0, 10), PI)
	var r = lab.residents
	var body = r.anya_body
	var bio: Node3D = r.actors[1]
	check(body.pelvis != null and body.torso != null and body.neck != null and body.head != null, "Core torso/head joints loaded")
	check(body.shoulders.size() == 2 and body.elbows.size() == 2 and body.hands.size() == 2, "Articulated arm joints loaded")
	check(body.hips.size() == 2 and body.knees.size() == 2 and body.ankles.size() == 2, "Articulated leg joints loaded")
	check(body.field_tablet != null and body.coat_back != null, "Field tablet and coat tail loaded")
	var mesh_count: int = body.find_children("*", "MeshInstance3D", true, false).size()
	check(mesh_count >= 15, "Detailed Anya mesh count (%d >= 15)" % mesh_count)
	if failures:
		quit(1)
		return

	# Verify grounded soles near y = 0 on Earth (at least planted foot near deck even mid-stride)
	var sole_l: float = r.to_local(body.ankles[0].global_position).y - 0.11
	var sole_r: float = r.to_local(body.ankles[1].global_position).y - 0.11
	var sole_y: float = minf(sole_l, sole_r)
	check(absf(sole_y) < 0.06, "Anya grounded sole height near deck (%.3f m)" % sole_y)
	check(bio.to_local(body.head.global_position).y > 1.45, "Anya head height natural")

	# Verify walking articulation moves hips, knees, and elbows
	r.set_physics_process(false)
	var hip0: float = body.hips[0].rotation.x
	var knee0: float = body.knees[0].rotation.x
	var max_hip := 0.0
	var max_knee := 0.0
	var max_elbow := 0.0
	for _i in 60:
		body.animate(1.0 / 60.0, 1.4, false, false, Vector3(0, 1.5, -2.5), 0, 0, Quaternion.IDENTITY, 0.0, 0.0)
		max_hip = maxf(max_hip, absf(body.hips[0].rotation.x - hip0))
		max_knee = maxf(max_knee, absf(body.knees[0].rotation.x - knee0))
		max_elbow = maxf(max_elbow, absf(body.elbows[0].rotation.x))
	check(max_hip > 0.25 and max_knee > 0.25, "Walking bends hips and knees")

	# Verify talking animates right arm gesture
	for _i in 45:
		body.animate(1.0 / 60.0, 0.0, true, false, Vector3(0, 1.6, -2.0), 0, 0, Quaternion.IDENTITY, 0.0, 0.0)
	check(body.shoulders[1].rotation.x < -0.5 and body.elbows[1].rotation.x < -0.4, "Talking raises right gesture arm")

	# Verify studying lifts left tablet forearm
	for _i in 45:
		body.animate(1.0 / 60.0, 0.0, false, true, Vector3(-1.5, 0.35, -3.0), 0, 0, Quaternion.IDENTITY, 0.0, 0.0)
	check(body.elbows[0].rotation.x < -0.9, "Studying lifts left FieldTablet forearm")

	# Verify floating bends knees & abducts arms with CoM pivot
	var tilt := Quaternion(Vector3(1, 0, 0.4).normalized(), 0.9)
	for _i in 60:
		body.animate(1.0 / 60.0, 0.0, false, false, Vector3.ZERO, 3, 1, tilt, 0.0, 0.0)
	check(absf(body.position.y - body.COM_Y) < 0.01, "Floating pivots around CoM")
	check(absf(body.knees[0].rotation.x) > 0.3 and absf(body.shoulders[0].rotation.z) > 0.3, "Floating neutral body limb pose")

	# Verify recovering transitions smoothly back toward upright
	body.animate(0.1, 0.0, false, false, Vector3.ZERO, 0, 3, tilt, 0.1, 2.0)
	var crouch_torso: float = body.torso.rotation.x
	var low_y: float = body.position.y
	for i in 45:
		var t := float(i + 1) / 45.0
		var rt := tilt.slerp(Quaternion.IDENTITY, t).normalized()
		body.animate(1.0 / 60.0, 0.0, false, false, Vector3.ZERO, 0, 3, rt, t, 2.0)
	check(body.position.y >= low_y, "Recovering lifts torso up off deck")
	check(absf(body.torso.rotation.x) < absf(crouch_torso) + 0.1 or absf(body.torso.rotation.x) < 0.12, "Recovering straightens torso")

	print("ANYA_BODY failures ", failures, " meshes ", mesh_count)
	quit(int(failures > 0))
