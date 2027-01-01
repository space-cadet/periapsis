extends "res://tests/lab_test.gd"

func _count_meshes(node: Node) -> int:
	if node == null:
		return 0
	return node.find_children("*", "MeshInstance3D", true, false).size()

func run():
	preload("res://api_settings.gd").loaded = true
	var dock = preload("res://shuttle_dock.gd").new()
	root.add_child(dock)
	await ticks(4)
	var enc = dock.encounters
	check(enc != null, "OrbitalEncounters child exists on ShuttleDock")
	check(not enc.active and enc.hostiles.is_empty(), "Encounters stay dormant during peaceful dock startup")

	# 2. Spawn wave 1: 2x alien_dart + 1x alien_weaver with beam emitter & plasma mortar mounted
	var spawned: int = enc.start_wave(1)
	await ticks(3)
	check(spawned == 3 and enc.active and enc.hostiles.size() == 3, "Wave 1 spawns 3 active hostiles")
	var darts: Array[RigidBody3D] = []
	var weaver: RigidBody3D = null
	for rb in enc.hostiles.keys():
		if enc.hostiles[rb].kind == "alien_dart":
			darts.append(rb)
		elif enc.hostiles[rb].kind == "alien_weaver":
			weaver = rb
	check(darts.size() == 2 and weaver != null, "Wave contains 2 alien_dart and 1 alien_weaver")
	check(_count_meshes(darts[0]) > 0 and _count_meshes(weaver) > 0, "Hostile craft load authored GLB meshes")
	var beam_node: Node = weaver.get_node_or_null("BeamEmitterMount")
	var mortar_node: Node = weaver.get_node_or_null("PlasmaMortarMount")
	check(beam_node != null and _count_meshes(beam_node) > 0, "Alien Weaver mounts alien_beam_emitter")
	check(mortar_node != null and _count_meshes(mortar_node) > 0, "Alien Weaver mounts alien_plasma_mortar")

	# Verify articulated nodes move under physics ticks
	var cr0: float = enc.hostiles[darts[0]].core_ring.rotation.z
	var petal0: float = enc.hostiles[weaver].petals[0].rotation.z
	var gim0: float = enc.hostiles[weaver].gimbal.rotation.y
	var mand_b0: float = enc.hostiles[weaver].mandible_barrel.rotation.x
	await ticks(25)
	check(enc.hostiles[darts[0]].core_ring.rotation.z != cr0, "alien_dart CoreRing rotates")
	check(enc.hostiles[weaver].petals[0].rotation.z != petal0, "alien_weaver CarapacePetal animates")
	check(enc.hostiles[weaver].gimbal.rotation.y != gim0, "alien_beam_emitter GimbalCore rotates")
	check(enc.hostiles[weaver].mandible_barrel.rotation.x != mand_b0, "alien_plasma_mortar MandibleBarrel articulates")

	# 3. Board, launch, shoot alien_dart & alien_weaver with rail turret & missile pod
	dock.pilot.global_position = dock.home_node.to_global(Vector3(2.65, 0.02, 0.0))
	dock.board()
	dock.launch()
	dock.select_turret("ship_rail_turret")
	var d0 := darts[0]
	var v_before: Vector3 = d0.linear_velocity
	dock.shuttle.global_position = d0.global_position + Vector3(0.0, 0.0, 22.0)
	dock.shuttle.look_at(d0.global_position, Vector3.UP)
	await ticks(2)
	var hit_res: Dictionary = dock.course.fire_cannons()
	check(bool(hit_res.fired) and bool(hit_res.destroyed), "Rail turret destroys alien_dart on direct hit (core_dmg=4)")
	check(not is_instance_valid(d0) or not enc.hostiles.has(d0), "Destroyed alien_dart removed from hostiles")

	# Check Jolt knockback impulse on alien_weaver with missile pod
	var w_vel0: Vector3 = weaver.linear_velocity
	var w_hp0: int = int(enc.hostiles[weaver].hp)
	dock.select_turret("ship_missile_pod")
	dock.shuttle.global_position = weaver.global_position + Vector3(0.0, 0.0, 24.0)
	dock.shuttle.look_at(weaver.global_position, Vector3.UP)
	await ticks(2)
	dock.course.fire_cannons()
	await ticks(1)
	check(int(enc.hostiles[weaver].hp) < w_hp0, "Missile pod damages alien_weaver")
	check(weaver.linear_velocity.distance_to(w_vel0) > 0.5, "Shot applies Jolt knockback impulse to alien_weaver")
	var intercepted := [false]
	enc.dropship_intercepted.connect(func(): intercepted[0] = true)
	for _i in 3:
		if not enc.hostiles.has(weaver):
			break
		dock.shuttle.look_at(weaver.global_position, Vector3.UP)
		await ticks(1)
		dock.course.fire_cannons()
	check(intercepted[0] and not enc.hostiles.has(weaver), "Destroying alien_weaver emits dropship_intercepted")
	enc.clear_wave()
	dock.queue_free()
	await ticks(2)

	# 4. Breach escalation handoff to Atrium
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	await start_at(lab.DOCK * Vector3(0.0, 0.0, 0.0), PI)
	check(lab.enter_shuttle_dock(true), "Entered Bay 01 from Atrium")
	await ticks(3)
	var a_enc = lab.shuttle_dock.encounters
	a_enc.start_wave(1)
	a_enc.breach_timer = 0.01
	var esc := [false]
	a_enc.breach_escalated.connect(func(): esc[0] = true)
	await ticks(15)
	check(esc[0] and lab.shuttle_dock.pending_station_breach, "Expired dropship sets pending_station_breach")
	lab.return_from_shuttle_dock()
	await ticks(3)
	check(lab.breach != null, "Returning from Bay 01 with pending breach triggers interior breach raid")
	lab.end_breach("Orbital encounter test complete")
	await ticks(2)
	lab.queue_free()
	await ticks(2)
	print("ORBITAL_ENCOUNTERS failures ", failures)
	await finish_test(int(failures > 0))
