extends "res://tests/lab_test.gd"

func run():
	var dock = preload("res://shuttle_dock.gd").new()
	root.add_child(dock)
	await ticks(3)
	check(dock.get_node_or_null("ConcourseFloor") != null, "Dock has a walkable concourse floor")
	var floor_mesh: MeshInstance3D = null
	for child in dock.get_node("ConcourseFloor").get_children():
		if child is MeshInstance3D:
			floor_mesh = child as MeshInstance3D
			break
	check(floor_mesh != null and floor_mesh.material_override is ShaderMaterial, "ConcourseFloor uses painted industrial deck shader")
	check((dock.get_node("DockSun") as DirectionalLight3D).shadow_enabled, "DockSun casts shadows so hangar roof shades the interior bay floor")
	var ret_term := dock.get_node_or_null("ReturnTerminal")
	check(ret_term != null and ret_term.find_child("PadRing", true, false) != null and ret_term.find_child("EmitterCore", true, false) != null, "ReturnTerminal uses authored teleport_terminal GLB")
	check(dock.get_node_or_null("AsterionExteriorRing") != null, "Concourse window shows the station exterior")
	check(dock.get_node_or_null("StarField") != null, "Dock includes a starfield dome")
	check(dock.get_node_or_null("BayDoorLeft") != null and dock.get_node_or_null("BayDoorRight") != null, "Dock has sliding hangar bay doors")
	check(dock.get_node_or_null("BayExteriorSign") != null and dock.get_node_or_null("BayHangarCollar") != null, "Exterior Bay 01 sign and hangar_collar GLB exist")
	var collar := dock.get_node_or_null("BayHangarCollar") as Node3D
	check(collar != null and collar.find_child("CollarLights", true, false) != null and is_equal_approx(collar.rotation.y, PI) and collar.position.z < -23.0, "BayHangarCollar loads CollarLights oriented outward at bay aperture")
	var first_runway := dock.get_node_or_null("ApproachRunwayAmber") as Node3D
	check(first_runway != null and first_runway.position.z < -29.5, "Approach funnel starts cleanly ahead of BayHangarCollar")
	check(dock.get_node_or_null("ApproachRunwayAmber") != null and dock.get_node_or_null("ApproachArchCyan") != null and dock.get_node_or_null("ApproachNavPort") != null and dock.get_node_or_null("ApproachNavStbd") != null, "Asymmetric UP/DOWN/PORT/STBD approach funnel exists")
	check(dock.shuttle.get_node_or_null("ChaseView") != null, "Shuttle includes ChaseView external camera")
	dock.apply_graphics_settings({"preset": "balanced", "msaa": 1, "render_scale": 0.90, "shadows": "orbital"})
	check(dock.dock_sun.shadow_enabled and dock.dock_sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "Orbital graphics preset enables 4-split shadows on DockSun")
	dock.apply_graphics_settings({"preset": "performance", "msaa": 0, "render_scale": 0.80, "shadows": "off"})
	check(not dock.dock_sun.shadow_enabled, "Shadows off disables DockSun shadows")
	dock.apply_graphics_settings({"preset": "balanced", "msaa": 1, "render_scale": 0.90, "shadows": "orbital"})
	check(dock.get_node("BayDoorLeft").find_child("BayDoorLeaf", true, false) != null, "Bay doors use authored bay_door GLB")
	check(dock.get_node("AsterionExteriorRing").find_child("StationRing", true, false) != null, "Exterior station uses authored asterion_exterior GLB")
	check(dock.get_node("NavBuoy_1").find_child("BeaconOrb", true, false) != null, "Nav buoys use authored nav_buoy GLB")
	var model := dock.shuttle.get_node_or_null("ShuttleModel") as Node3D
	check(model != null, "Dock uses the authored shuttle GLB")
	check(model != null and is_equal_approx(model.rotation.y, PI), "Shuttle nose faces -Z toward the bay launch lane")
	var hull_col := dock.shuttle.get_node_or_null("HullCollision") as CollisionShape3D
	check(hull_col != null and hull_col.shape is CapsuleShape3D, "Shuttle uses rounded CapsuleShape3D hull to prevent corner wedging")
	check(dock.shuttle.physics_material_override != null and is_zero_approx(dock.shuttle.physics_material_override.friction), "Shuttle hull has zero friction to slide free of walls")
	check(dock.get_node("Ceiling").position.y > 5.5, "Hangar bay ceiling raised above shuttle length to prevent vertical wedging")
	check(dock.shuttle.get_node_or_null("CockpitInterior") != null, "Shuttle includes a 3D cockpit interior")
	var ci: Node = dock.shuttle.get_node("CockpitInterior")
	check(ci.find_child("MFD_Left", true, false) != null and ci.find_child("ControlStick", true, false) != null and ci.find_child("ThrottleLever", true, false) != null, "Cockpit uses authored cockpit_interior GLB with MFD_Left, ControlStick, and ThrottleLever")
	var sat: Node = dock.get_node_or_null("CommSatellite")
	check(sat != null and sat.find_child("Dish", true, false) != null, "CommSatellite GLB with Dish is placed in orbit")
	var rocks: Node = dock.get_node_or_null("AsteroidCluster")
	check(rocks != null and rocks.find_child("Asteroid_01", true, false) != null, "AsteroidCluster GLB with Asteroid_01 is placed in orbit")
	check(dock.shuttle.get_node_or_null("PulseCannon_L") != null and dock.shuttle.get_node_or_null("PulseCannon_R") != null, "Shuttle carries twin nose pulse cannon pods")
	check(dock.course != null and dock.course.gates.size() == 6 and dock.course.targets.size() == 6, "Dock builds a 6-gate tutorial course and 6-target training range")
	check(dock.course.gates[0].find_child("GateLight", true, false) != null, "Tutorial gates use authored orbital_gate GLB")
	check(dock.course.gates[0].visible and dock.course.gates[1].visible and not dock.course.gates[5].visible, "Progressive gate visibility hides distant gates to declutter Bay 01 sightline")
	check(dock.course.get_node_or_null("GuideChevrons") != null, "3D breadcrumb guide chevrons exist")
	var earth_mat := (dock.get_node("Earth") as MeshInstance3D).material_override as ShaderMaterial
	var moon_mat := (dock.get_node("Moon") as MeshInstance3D).material_override as ShaderMaterial
	check(earth_mat != null and bool(earth_mat.get_shader_parameter("use_textures")), "Earth shader loads baked equirectangular textures")
	check(moon_mat != null and bool(moon_mat.get_shader_parameter("use_textures")), "Moon shader loads baked equirectangular textures")
	# Explicit 3D clearance audit: all gates/targets/buoys/landmarks clear of Asterion and each other.
	var st_pos: Vector3 = dock.get_node("AsterionExteriorRing").position
	var obstacles: Array = []
	for i in dock.course.gates.size():
		obstacles.append(["Gate%d" % (i + 1), dock.course.gates[i].position])
	for i in dock.course.RANGE_SPECS.size():
		obstacles.append(["Range%d" % (i + 1), dock.course.RANGE_SPECS[i]])
	obstacles.append(["Buoy1", dock.get_node("NavBuoy_1").position])
	obstacles.append(["Buoy2", dock.get_node("NavBuoy_2").position])
	if sat != null:
		obstacles.append(["CommSat", (sat as Node3D).position])
	if rocks != null:
		obstacles.append(["Asteroids", (rocks as Node3D).position])
	var min_station_edge := INF
	for obs in obstacles:
		var edge: float = (obs[1] as Vector3).distance_to(st_pos) - 43.41
		min_station_edge = minf(min_station_edge, edge)
	check(min_station_edge >= 50.0, "All orbital gates, targets, and landmarks clear Asterion ring by >= 50 m (got %.1f m)" % min_station_edge)
	var min_pair := INF
	for i in obstacles.size():
		for j in range(i + 1, obstacles.size()):
			var d: float = (obstacles[i][1] as Vector3).distance_to(obstacles[j][1] as Vector3)
			min_pair = minf(min_pair, d)
	check(min_pair >= 20.0, "All orbital gates, targets, buoys, and landmarks maintain >= 20 m pairwise clearance (got %.1f m)" % min_pair)
	var first_rt: Node = dock.course.targets.keys()[0]
	check(first_rt.find_child("Core", true, false) != null and first_rt.find_child("HaloRing", true, false) != null, "Range targets use authored range_target GLB")
	check(dock.guide_card != null and dock.voice_coach != null, "Guided tutorial card and voice coach are ready")
	check(dock.touch_mode and dock.walk_pad.visible and dock.look_pad.visible, "Phone controls are visible on foot")
	check(dock.shuttle.launch_enabled, "0.8.8 enables undocking and free flight")

	# Walk around the nose, along the side and into the hatch radius.
	dock.held_keys[KEY_W] = true
	dock._update_walk_axis()
	await ticks(280)
	dock.held_keys[KEY_W] = false
	dock.held_keys[KEY_D] = true
	dock._update_walk_axis()
	await ticks(85)
	dock.held_keys[KEY_D] = false
	dock.held_keys[KEY_W] = true
	dock._update_walk_axis()
	await ticks(245)
	dock.held_keys[KEY_W] = false
	dock._update_walk_axis()
	check(dock.can_board(), "Walking route reaches the shuttle side hatch")
	check(dock.board(), "Visitor can board the docked shuttle")
	check(dock.boarded and not dock.pilot.visible and dock.shuttle.get_node("FlightHUD").visible, "Boarding switches to the cockpit and flight controls")
	check(not dock.last_spoken_line.is_empty(), "Flight Control announces briefing on board")

	# 0.8.8 free flight: undock, open bay doors, block mid-flight exit, return and dock.
	check(dock.launch(), "0.8.8 allows undocking into free flight")
	check(dock.last_spoken_line.contains("Gate one"), "Launch announces Gate 1 coaching line")
	dock.shuttle.toggle_control_pref("voice_tutorial")
	await ticks(2)
	check(dock.guide_header.text.contains("TEXT ONLY"), "Toggling voice tutorial switches guide header to TEXT ONLY")
	dock.shuttle.toggle_control_pref("voice_tutorial")
	await ticks(2)
	check(dock.guide_header.text.contains("VOICE ON"), "Re-enabling voice tutorial restores VOICE ON header")
	check(dock.shuttle.flight_mode == 1 and not dock.shuttle.freeze, "Undocking transitions shuttle to FREE rigid-body flight")
	await ticks(2)
	check(dock.shuttle.tutorial_limiter, "Tutorial mobility limiter activates during uncompleted course")
	check(dock._direction_cue_to(dock.shuttle.global_position + Vector3(-50.0, 0.0, 1.0)).contains("LEFT"), "Direction cue reports TURN LEFT for off-axis target on port side")
	check(dock._direction_cue_to(dock.shuttle.global_position + Vector3(0.0, 0.0, 50.0)).contains("TURN AROUND"), "Direction cue reports TURN AROUND for target behind pilot")
	check(dock._direction_cue_to(dock.shuttle.global_position + Vector3(0.0, 0.0, -50.0)).is_empty(), "Direction cue clears when aligned with target")
	dock.course.toggle_course()
	await ticks(2)
	check(not dock.shuttle.tutorial_limiter, "Toggling course off disables tutorial mobility limiter")
	dock.course.toggle_course()
	await ticks(2)
	check(dock.shuttle.tutorial_limiter, "Re-enabling course re-enables tutorial mobility limiter")
	var start_z: float = dock.shuttle.global_position.z
	await ticks(90)
	check(dock.bay_door_open > 0.8, "Hangar bay doors slide open on launch")
	check(dock.shuttle.global_position.z < start_z - 2.0, "Shuttle launches outward along -Z through Bay 01")
	# Guide chevrons hide inside 28 m to avoid piling into a pyramid.
	dock.shuttle.global_position = dock.course.gates[0].global_position + Vector3(0.0, 0.0, 20.0)
	await ticks(2)
	var any_chev_close := false
	for cn in dock.course.chevron_nodes:
		if cn.visible:
			any_chev_close = true
	check(not any_chev_close, "GuideChevrons hide when closer than 28 m to active gate")
	# Tutorial course Gate 1 clearance.
	dock.shuttle.global_position = dock.course.gates[0].global_position
	await ticks(3)
	check(dock.course.current_gate == 1, "Flying through Gate 1 advances tutorial course")
	check(dock.last_spoken_line.contains("Gate two"), "Clearing Gate 1 advances voice coach to Gate 2")

	# Training range: aim directly at first range target and destroy it with twin pulse cannons.
	var first_target: StaticBody3D = dock.course.targets.keys()[0]
	var tpos: Vector3 = first_target.global_position
	dock.shuttle.global_position = tpos + Vector3(0.0, -1.2, 24.0)
	dock.shuttle.look_at(tpos + Vector3(0.0, -1.2, 0.0), Vector3.UP)
	dock.shuttle.linear_velocity = Vector3.ZERO
	dock.shuttle.angular_velocity = Vector3.ZERO
	await ticks(2)
	var shot1: Dictionary = dock._on_fire_requested()
	check(bool(shot1.fired) and bool(shot1.target_hit), "Twin pulse cannons fire and hit training range target")
	var shot2: Dictionary = shot1
	if not bool(shot1.destroyed):
		shot2 = dock._on_fire_requested()
	check(bool(shot2.destroyed) and dock.course.range_cleared >= 1, "Second pulse cannon hit destroys training range target")

	dock.shuttle.global_position = dock.home.origin + Vector3(0.0, 0.0, -35.0)
	check(not dock.exit_shuttle(), "Visitor cannot disembark while far outside the docking bay")

	dock.shuttle.global_transform = Transform3D(Basis(Vector3.UP, PI), dock.home.origin + Vector3(0.0, 0.0, -6.0))
	dock.shuttle.linear_velocity = Vector3(0.0, 0.0, 0.5)
	dock.shuttle.angular_velocity = Vector3.ZERO
	await ticks(2)
	check(not dock.exit_button.visible, "EXIT SHUTTLE stays hidden during free flight even when dock-ready")
	check(dock.shuttle.can_dock(dock.home), "Nose-in (+Z) approach into Bay 01 is dock-ready")
	dock._on_dock_requested()
	check(dock.shuttle.flight_mode == 0 and dock.shuttle.freeze, "Dock request snaps back inside Bay 01 when within envelope (nose-in)")
	check(dock.launch(), "Re-launch succeeds for emergency recovery check")
	dock.shuttle.global_position = dock.home.origin + Vector3(60.0, 30.0, -120.0)
	check(dock.recover_to_bay(), "Emergency recovery tows shuttle back to Bay 01 from deep space")
	check(dock.shuttle.flight_mode == 0 and dock.shuttle.freeze and dock.shuttle.global_position.distance_to(dock.home.origin) < 0.05, "Recovered shuttle clamps cleanly into Bay 01")
	check(dock.exit_shuttle() and not dock.boarded and dock.pilot.visible, "Visitor can exit back onto the concourse after docking")

	var returns := {"count":0}
	dock.return_requested.connect(func(): returns.count += 1)
	dock.pilot.global_position = dock.to_global(Vector3(0.0,0.02,18.5))
	dock._on_action_pressed()
	check(returns.count == 1, "Return-to-station prompt is reachable from the concourse entrance")
	print("SHUTTLE DOCK failures ", failures)
	await finish_test(int(failures > 0))
