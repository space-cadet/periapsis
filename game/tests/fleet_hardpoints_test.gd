extends "res://tests/terminal_test.gd"

const ShipCatalog := preload("res://ship_catalog.gd")

func _cleanup_slot(slot: String):
	var abs_slot := ProjectSettings.globalize_path(slot)
	for name in ["station-auto.save", "atrium-v1.save", "hold-v1.save", "station-auto.save.tmp", "atrium-v1.save.tmp"]:
		var f := abs_slot.path_join(name)
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(abs_slot)

func _count_meshes(node: Node) -> int:
	if node == null:
		return 0
	return node.find_children("*", "MeshInstance3D", true, false).size()

func run():
	preload("res://api_settings.gd").loaded = true
	var dock = preload("res://shuttle_dock.gd").new()
	root.add_child(dock)
	await ticks(4)

	# 1. Default ship & turret invariants
	check(dock.active_ship_id == "shuttle" and dock.active_turret_id == "ship_autocannon", "Defaults remain shuttle + ship_autocannon")
	check(is_equal_approx(dock.shuttle.mass, 1800.0) and is_equal_approx(dock.shuttle.ship_thrust_mult, 1.0), "Default shuttle mass and thrust preserved")

	# 2. All 4 playable hulls swap cleanly in Bay 01
	var masses := {}
	for sid in ShipCatalog.ship_ids():
		check(dock.select_ship(sid, false), "Swapped Bay 01 hull to %s" % sid)
		await ticks(2)
		var model := dock.shuttle.get_node_or_null("ShuttleModel") as Node3D
		check(model != null and is_equal_approx(model.rotation.y, PI), "%s ShuttleModel oriented -Z" % sid)
		check(_count_meshes(model) > 0, "%s loads >=1 MeshInstance3D (%d)" % [sid, _count_meshes(model)])
		var hc := dock.shuttle.get_node_or_null("HullCollision") as CollisionShape3D
		var sp := ShipCatalog.ship_spec(sid)
		check(hc != null and hc.shape is CapsuleShape3D and is_equal_approx((hc.shape as CapsuleShape3D).radius, float(sp.capsule_radius)), "%s updates HullCollision capsule" % sid)
		masses[sid] = dock.shuttle.mass
	check(masses["human_freighter"] > masses["shuttle"] and masses["shuttle"] > masses["human_interceptor"] and masses["human_interceptor"] > masses["human_recon_drone"], "Distinct ship masses freighter > shuttle > interceptor > drone")

	# Refuse hull swap while in FREE flight
	dock.pilot.global_position = dock.home_node.to_global(Vector3(2.65, 0.02, 0.0))
	check(dock.board(), "Boarded ship for free-flight swap lock check")
	check(dock.launch(), "Undocked for free-flight swap lock check")
	await ticks(2)
	check(not dock.select_ship("human_freighter", false), "Refuses ship swap while in FREE flight")
	check(dock.active_ship_id == "human_recon_drone", "Active ship stays unchanged when FREE-flight swap rejected")
	dock.recover_to_bay()
	dock.exit_shuttle()
	dock.select_ship("shuttle", true)
	await ticks(2)

	# 3. All 3 turrets mount into PulseCannon_L/R with articulated nodes
	for tid in ShipCatalog.turret_ids():
		check(dock.select_turret(tid), "Mounted turret %s" % tid)
		await ticks(2)
		var pl: Node = dock.shuttle.get_node_or_null("PulseCannon_L")
		var pr: Node = dock.shuttle.get_node_or_null("PulseCannon_R")
		check(pl != null and pr != null and _count_meshes(pl) > 0 and _count_meshes(pr) > 0, "%s loads meshes in PulseCannon_L/R" % tid)
		var left_mesh = pl.find_children("*","MeshInstance3D",true,false)[0]
		var right_mesh = pr.find_children("*","MeshInstance3D",true,false)[0]
		check(left_mesh != right_mesh and left_mesh.mesh == right_mesh.mesh, "Independent mounts share %s geometry" % tid)
		var has_art: bool = pl.find_child("BarrelAssembly", true, false) != null or pl.find_child("PodHousing", true, false) != null
		check(has_art, "%s includes articulated barrel/pod node" % tid)
		if tid != "ship_missile_pod":
			check(pl.find_child("YawTurret", true, false) != null, "%s includes YawTurret node" % tid)

	# 4. External orbital landmarks exist, clear Asterion & neighbours, and articulate
	var lm := dock.course.get_node_or_null("OrbitalLandmarks") as Node3D
	check(lm != null, "OrbitalLandmarks root exists")
	var corv := lm.get_node_or_null("MooredCorvette") as Node3D
	var mono := lm.get_node_or_null("AlienMonolith") as Node3D
	var afr := lm.get_node_or_null("AmbientFreighter") as Node3D
	var adrone := lm.get_node_or_null("AmbientReconDrone") as Node3D
	check(corv != null and _count_meshes(corv) > 0, "MooredCorvette loaded")
	check(mono != null and _count_meshes(mono) > 0, "AlienMonolith loaded")
	check(afr != null and adrone != null, "AmbientFreighter and AmbientReconDrone loaded")
	check(dock.course.sentinel_pods.size() == 4, "4 SentinelPods spawned around AsteroidCluster")

	var st_pos: Vector3 = dock.get_node("AsterionExteriorRing").position
	var obstacles: Array = []
	for i in dock.course.gates.size():
		obstacles.append(["Gate%d" % (i + 1), dock.course.gates[i].position])
	for i in dock.course.RANGE_SPECS.size():
		obstacles.append(["Range%d" % (i + 1), dock.course.RANGE_SPECS[i]])
	obstacles.append(["Buoy1", dock.get_node("NavBuoy_1").position])
	obstacles.append(["Buoy2", dock.get_node("NavBuoy_2").position])
	obstacles.append(["CommSat", dock.get_node("CommSatellite").position])
	obstacles.append(["Asteroids", dock.get_node("AsteroidCluster").position])
	obstacles.append(["MooredCorvette", corv.position])
	obstacles.append(["AlienMonolith", mono.position])
	var pod_idx := 0
	for pbody in dock.course.sentinel_pods.keys():
		pod_idx += 1
		obstacles.append(["SentinelPod%d" % pod_idx, pbody.position])
	var min_edge := INF
	for o in obstacles:
		min_edge = minf(min_edge, (o[1] as Vector3).distance_to(st_pos) - 43.41)
	check(min_edge >= 50.0, "All landmarks clear Asterion ring by >= 50 m (got %.1f m)" % min_edge)
	var min_pair := INF
	for i in obstacles.size():
		for j in range(i + 1, obstacles.size()):
			min_pair = minf(min_pair, (obstacles[i][1] as Vector3).distance_to(obstacles[j][1] as Vector3))
	check(min_pair >= 20.0, "All landmarks maintain >= 20 m pairwise clearance (got %.1f m)" % min_pair)

	# Articulation: AlienMonolith counter-rotates & SentinelPod blooms when ship approaches
	var outer_y0: float = dock.course.monolith_outer.rotation.y
	var inner_y0: float = dock.course.monolith_inner.rotation.y
	var test_pod: StaticBody3D = dock.course.sentinel_pods.keys()[0]
	var test_petal: Node3D = dock.course.sentinel_pods[test_pod].petals[0]
	var petal_x0: float = test_petal.rotation.x
	dock.board()
	dock.launch()
	dock.shuttle.global_position = test_pod.global_position + Vector3(0.0, 0.0, 18.0)
	dock.shuttle.linear_velocity = Vector3.ZERO
	await ticks(30)
	check(dock.course.monolith_outer.rotation.y > outer_y0 and dock.course.monolith_inner.rotation.y < inner_y0, "AlienMonolith rings counter-rotate")
	check(test_petal.rotation.x > petal_x0 + 0.1, "SentinelPod petals bloom when ship nears")

	# Missile pod splash & turret destruction on SentinelPod + RangeTarget
	dock.select_turret("ship_missile_pod")
	dock.shuttle.global_position = test_pod.global_position + Vector3(0.0, 0.0, 16.0)
	dock.shuttle.look_at(test_pod.global_position, Vector3.UP)
	dock.shuttle.linear_velocity = Vector3.ZERO
	dock.shuttle.angular_velocity = Vector3.ZERO
	await ticks(2)
	var fire_res: Dictionary = dock.course.fire_cannons()
	check(bool(fire_res.fired) and bool(fire_res.destroyed), "Missile pod destroys SentinelPod directly (core_dmg=4)")
	check(dock.course.sentinel_pods.size() == 3, "Destroyed SentinelPod removed (3 remain)")
	# Check distinct range between autocannon (260 m) and rail turret (360 m)
	check(float(ShipCatalog.turret_spec("ship_rail_turret").range_m) > float(ShipCatalog.turret_spec("ship_autocannon").range_m), "Rail turret outranges autocannon")

	dock.queue_free()
	await ticks(2)

	# 5. Terminal Armory -> Bay 01 Fleet & Turrets UI + Checkpoint persistence
	var slot := "user://fleet-test-" + str(Time.get_ticks_usec())
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(slot))
	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = slot
	root.add_child(lab)
	pilot = lab.pilot
	var t = lab.terminal
	await ticks(6)
	t.open("Armory")
	await ticks(2)
	bounds(t.panel)
	press(t, "Bay 01 Fleet & Turrets")
	await ticks(2)
	bounds(t.panel)
	press(t, "Valkyrie Interceptor")
	await ticks(2)
	press(t, "EM Rail Turret")
	await ticks(2)
	check(lab.selected_ship_id == "human_interceptor" and lab.selected_turret_id == "ship_rail_turret", "Terminal updates selected ship and turret")
	press(t, "Handheld Weapons")
	await ticks(2)
	check(t.armory_mode == "weapons", "Returns to handheld weapons Armory view")
	t.close()

	check(lab.checkpoint.save_game(lab, false), "Saves selected fleet/turret in checkpoint")
	lab.selected_ship_id = "shuttle"
	lab.selected_turret_id = "ship_autocannon"
	check(lab.checkpoint.restore_game(lab, false), "Restores selected fleet/turret from checkpoint")
	check(lab.selected_ship_id == "human_interceptor" and lab.selected_turret_id == "ship_rail_turret", "Fleet & turret persisted accurately")

	# Verify entering Bay 01 applies selected ship & turret
	await start_at(lab.DOCK * Vector3(0.0, 0.0, 0.0), PI)
	check(lab.enter_shuttle_dock(true), "Entered Bay 01 with persisted selection")
	await ticks(3)
	check(lab.shuttle_dock.active_ship_id == "human_interceptor" and lab.shuttle_dock.active_turret_id == "ship_rail_turret", "Bay 01 applies persisted ship & turret on entry")
	lab.return_from_shuttle_dock()
	await ticks(2)

	lab.queue_free()
	await ticks(2)
	_cleanup_slot(slot)
	print("FLEET_HARDPOINTS failures ", failures)
	await finish_test(int(failures > 0))
