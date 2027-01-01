extends "res://tests/lab_test.gd"

func _count_nodes_of_class(node: Node, klass: String) -> int:
	return node.find_children("*", klass, true, false).size()

func run():
	preload("res://api_settings.gd").loaded = true
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	await ticks(5)

	# Keep tests isolated from the player's real save slot and from parallel test runs.
	var save_dir := "user://test-shuttle-save-" + ("touch" if lab.touch_mode else "desktop")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save_dir))
	lab.checkpoint.directory = save_dir

	var systems = lab.station_systems
	check(systems != null and systems.controls.has("shuttle_dock_terminal"), "Atrium has a Shuttle Dock transport terminal")
	var term: Dictionary = systems.controls["shuttle_dock_terminal"]
	var sign_node := term.root.get_node_or_null("ShuttleDockTerminalSign") as Label3D
	check(sign_node != null and sign_node.text == "SHUTTLE DOCK", "Shuttle Dock terminal is clearly labelled")
	check(term.root.find_child("PadRing", true, false) != null and term.root.find_child("EmitterCore", true, false) != null, "Atrium Shuttle Dock terminal uses authored teleport_terminal GLB")

	# Prepare distinctive station state & save to verify preservation across trips.
	systems.east_powered = false
	systems.east_gravity = 2
	lab.gravity_index = 0
	lab.boots = true
	lab.station.note("Pre-shuttle-dock marker")
	var saved_before: Dictionary = lab.station.snapshot()
	check(_count_nodes_of_class(root, "WorldEnvironment") == 1, "Atrium starts with exactly one WorldEnvironment")
	check(_count_nodes_of_class(root, "CharacterBody3D") == 1, "Atrium starts with exactly one CharacterBody3D pilot")

	# Approach terminal and verify Y prompt appears.
	var stand_at: Vector3 = term.root.global_position + term.root.global_basis.z * 1.5
	pilot.global_position = Vector3(stand_at.x, 0.05, stand_at.z)
	pilot.rotation = Vector3(0.0, PI, 0.0)
	var return_pos := pilot.global_position
	await ticks(3)
	var prompt: Dictionary = systems.best_prompt()
	check(not prompt.is_empty() and str(prompt.title).contains("Shuttle Dock"), "Shuttle Dock terminal exposes a world prompt")
	check(lab.world_prompt.actions.size() == 1 and int(lab.world_prompt.actions[0].key) == KEY_Y, "Shuttle Dock prompt uses Y key")

	# Trip 1: Enter via Y key.
	check(lab.world_prompt.handle_key(KEY_Y), "Pressing Y enters the Shuttle Dock")
	await ticks(6)
	check(lab.in_shuttle_dock(), "Atrium reports pilot is in Shuttle Dock")
	check(lab.plaza_env.environment.background_mode == Environment.BG_SKY, "Orbital space uses skybox reflection environment")
	check(lab.process_mode == Node.PROCESS_MODE_INHERIT, "Main game loop stays active for unified controls and physics")
	check(lab.hud.visible and lab.hud.text.contains("SHUTTLE DOCK"), "Main HUD remains active and shows SHUTTLE DOCK header")
	check(_count_nodes_of_class(root, "WorldEnvironment") == 1, "No duplicate WorldEnvironment created in dock")
	check(_count_nodes_of_class(root, "CharacterBody3D") == 1, "No duplicate CharacterBody3D pilot created in dock")

	var dock = lab.shuttle_dock
	check(dock != null and dock.embedded, "ShuttleDock runs in embedded mode")
	check(dock.shuttle != null and dock.shuttle.get_node_or_null("ShuttleModel") != null, "Shuttle GLB is loaded in dock")
	check(dock.get_node("BayDoorLeft").find_child("BayDoorLeaf", true, false) != null, "Authored bay_door GLB loaded in integrated dock")
	var collar := dock.get_node_or_null("BayHangarCollar") as Node3D
	check(collar != null and collar.find_child("CollarLights", true, false) != null, "Authored hangar_collar GLB with CollarLights loaded in integrated dock")
	check(dock.get_node("AsterionExteriorRing").find_child("StationRing", true, false) != null, "Authored asterion_exterior GLB loaded in integrated dock")
	check(dock.get_node("NavBuoy_1").find_child("BeaconOrb", true, false) != null, "Authored nav_buoy GLB loaded in integrated dock")
	check(dock.course.gates[0].find_child("GateLight", true, false) != null, "Authored orbital_gate GLB loaded in integrated dock")
	check(dock.course.targets.keys()[0].find_child("Core", true, false) != null, "Authored range_target GLB loaded in integrated dock")
	check(dock.voice_coach == lab.api_settings.audio, "Shuttle dock reuses Atrium station_audio voice coach")
	check(dock.shuttle.get_node_or_null("CockpitInterior") != null, "3D cockpit interior is built")
	var ci: Node = dock.shuttle.get_node("CockpitInterior")
	check(ci.find_child("MFD_Left", true, false) != null, "Authored cockpit_interior GLB loaded in integrated dock")
	check(dock.get_node_or_null("CommSatellite") != null and dock.get_node_or_null("AsteroidCluster") != null, "CommSatellite and AsteroidCluster loaded in integrated dock")
	var em := (dock.get_node("Earth") as MeshInstance3D).material_override as ShaderMaterial
	var mm := (dock.get_node("Moon") as MeshInstance3D).material_override as ShaderMaterial
	check(em != null and bool(em.get_shader_parameter("use_textures")) and mm != null and bool(mm.get_shader_parameter("use_textures")), "Earth and Moon use baked planetary textures in integrated dock")
	var wg := lab.get_node_or_null("WindowGarden") as Node3D
	check(wg != null and not wg.visible, "Atrium WindowGarden is hidden while in Shuttle Dock")
	check(dock.shuttle.launch_enabled, "Launch is enabled in 0.8.8")
	check(not dock.walk_pad.visible and not dock.look_pad.visible, "Dock does not show duplicate joysticks on foot")
	if lab.touch_ui:
		check(lab.touch_ui.visible, "Main game touch controls remain active in Shuttle Dock")

	# Verify main game movement, jump, and gravity physics inside the Shuttle Dock.
	var z_start := pilot.global_position.z
	key(KEY_W, true)
	await ticks(30)
	key(KEY_W, false)
	check(pilot.global_position.z < z_start - 0.5, "Standard W movement works in Shuttle Dock")

	await ticks(10)
	var floor_y := pilot.global_position.y
	key(KEY_SPACE, true)
	await ticks(2)
	key(KEY_SPACE, false)
	await ticks(30)
	check(pilot.global_position.y > floor_y + 0.4, "Standard Space jump physics work in Shuttle Dock")
	await ticks(65)

	lab.set_gravity(3)
	lab.boots = false
	await ticks(3)
	check(pilot.motion_mode == CharacterBody3D.MOTION_MODE_FLOATING, "Standard Zero G floating physics work in Shuttle Dock")
	lab.set_gravity(0)
	lab.boots = true
	await ticks(10)
	check(pilot.motion_mode == CharacterBody3D.MOTION_MODE_GROUNDED, "Restoring Earth gravity returns to grounded movement in dock")

	# Start-screen Continue restores on-foot position inside the Shuttle Dock even while terminal menu is open.
	var dock_foot_pos: Vector3 = dock.to_global(Vector3(-2.5, 0.05, 8.0))
	pilot.global_position = dock_foot_pos
	pilot.rotation = Vector3(0.0, 0.4, 0.0)
	await ticks(3)
	check(lab.checkpoint.save_game(lab, true), "Autosave captures on-foot Shuttle Dock state")
	lab.terminal.open("Start")
	check(lab.terminal.page == "Start", "Start menu opens before resume")
	lab.terminal.load_slot(true)
	await ticks(2)
	check(lab.in_shuttle_dock() and not lab.shuttle_dock.boarded and lab.terminal.page == "", "Continue resumes on foot inside Shuttle Dock and closes Start menu")
	check(pilot.global_position.distance_to(dock_foot_pos) < 0.15, "On-foot dock position restores accurately from Continue")

	# Board via unified world_prompt (Y key), verify CockpitView, reticle, and non-overlapping exit bar.
	pilot.global_position = dock.home_node.to_global(Vector3(2.8, 0.05, 0.0))
	await ticks(3)
	var board_prompt: Dictionary = dock.best_prompt()
	check(not board_prompt.is_empty() and str(board_prompt.title).contains("Shuttle"), "Shuttle hatch exposes unified world_prompt")
	check(lab.world_prompt.handle_key(KEY_Y), "Pressing Y boards the shuttle via world_prompt")
	await ticks(2)
	var cockpit := dock.shuttle.get_node_or_null("CockpitView") as Camera3D
	check(dock.boarded and not pilot.visible and cockpit != null and cockpit.current and not lab.camera.current, "Boarding activates CockpitView and hides pilot")
	check(cockpit != null and cockpit.position.y > 1.2 and cockpit.rotation.is_zero_approx(), "CockpitView sits inside canopy facing forward (-Z)")
	check(dock.shuttle.touch_layer.visible and dock.shuttle.get("hud_reticle") != null, "FlightHUD and diegetic reticle are visible when boarded")
	check(not lab.hud.visible, "Main HUD hides while inside shuttle cockpit")
	if lab.touch_ui:
		check(not lab.touch_ui.visible, "Main touch controls hide while inside shuttle cockpit")
	check(dock.exit_button.visible and dock.buttons_box.anchor_top < 0.1, "EXIT SHUTTLE button sits at top-center clear of bottom flight pads")

	# 0.8.8 free flight: launch, open bay doors, thrust, brake (linear+angular), flight assist toggle.
	check(dock.launch(), "Launch undocks shuttle into free flight")
	check(dock.shuttle.flight_mode == 1 and not dock.shuttle.freeze, "Shuttle enters FREE rigid-body flight")
	await ticks(95)
	check(dock.bay_door_open > 0.8, "Bay doors open on launch")
	check(dock.shuttle.global_position.z < dock.home.origin.z - 2.5, "Shuttle clears Bay 01 along -Z")

	dock.shuttle.set_control(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))
	await ticks(40)
	dock.shuttle.set_control(Vector3.ZERO, Vector3.ZERO)
	var speed_after_thrust: float = dock.shuttle.linear_velocity.length()
	var spin_after_torque: float = dock.shuttle.angular_velocity.length()
	check(speed_after_thrust > 3.0 and spin_after_torque > 0.2, "Thrust and rotation respond in free flight")
	dock.shuttle.set_control(Vector3.ZERO, Vector3.ZERO, true)
	await ticks(45)
	dock.shuttle.set_control(Vector3.ZERO, Vector3.ZERO, false)
	check(dock.shuttle.linear_velocity.length() < speed_after_thrust, "Brake reduces linear velocity")
	check(dock.shuttle.angular_velocity.length() < spin_after_torque, "Brake arrests angular spin")
	check(dock.shuttle.toggle_flight_assist() and dock.shuttle.flight_assist, "Flight assist toggles on")
	dock.shuttle.toggle_flight_assist()

	# Unified Settings panel opens from inside Atrium-hosted flight (single Settings UI for station + shuttle).
	check(dock.shuttle.external_settings_handler, "Integrated shuttle delegates Settings to unified station terminal")
	dock.shuttle.toggle_controls_panel(1)
	await ticks(2)
	check(lab.terminal.visible and lab.terminal.page == "Settings" and lab.terminal.section == "Shuttle flight", "Unified Settings panel opens on Shuttle flight inside cockpit")
	dock.shuttle.toggle_controls_panel(0)
	await ticks(2)
	check(lab.terminal.page == "" and not lab.terminal.visible, "Closing unified Settings returns cleanly to cockpit")
	dock.shuttle.toggle_control_pref("invert_forward")
	dock.shuttle.linear_velocity = Vector3.ZERO
	dock.shuttle.set_control(Vector3(0.0, 0.0, 1.0), Vector3.ZERO)
	await ticks(20)
	check(dock.shuttle.linear_velocity.z > 0.5, "Forward sense inversion works in integrated flight")
	dock.shuttle.set_control(Vector3.ZERO, Vector3.ZERO)
	dock.shuttle.reset_control_prefs()
	if dock.shuttle.touch_enabled:
		dock.shuttle.enter_layout_edit()
		check(dock.shuttle.layout_edit_mode, "Layout editor opens inside integrated flight")
		check(dock.shuttle.swap_flight_pads(), "Swap pads works inside integrated flight")
		check(dock.shuttle.reassign_control_slots("FIRE", "BRAKE"), "Slot reassignment works inside integrated flight")
		check(dock.shuttle.finish_layout_edit(), "Layout editor saves cleanly")
		dock.shuttle.reset_layout()

	dock.shuttle.global_position = dock.course.gates[0].global_position
	await ticks(3)
	check(dock.course.current_gate == 1, "Course Gate 1 clears in integrated flight")
	var tgt: StaticBody3D = dock.course.targets.keys()[0]
	dock.shuttle.global_position = tgt.global_position + Vector3(0.0, -1.2, 22.0)
	dock.shuttle.look_at(tgt.global_position + Vector3(0.0, -1.2, 0.0), Vector3.UP)
	dock.shuttle.linear_velocity = Vector3.ZERO
	dock.shuttle.angular_velocity = Vector3.ZERO
	await ticks(2)
	var fire1: Dictionary = dock._on_fire_requested()
	check(bool(fire1.fired) and bool(fire1.target_hit), "Pulse cannons hit training target in integrated flight")
	if not bool(fire1.destroyed):
		var fire2: Dictionary = dock._on_fire_requested()
		check(bool(fire2.destroyed), "Second cannon shot destroys training target in integrated flight")
	check(dock.course.range_cleared >= 1, "Training range cleared count updates")

	# Save in flight with customized flight/touch/sound/display settings, cold-restart, and resume via Start Continue!
	dock.shuttle.global_transform = Transform3D(Basis(Vector3.UP, 0.35), dock.home.origin + Vector3(12.0, 4.0, -48.0))
	dock.shuttle.linear_velocity = Vector3(4.5, -0.5, -3.2)
	dock.shuttle.angular_velocity = Vector3(0.05, -0.1, 0.02)
	dock.shuttle.set_control_pref("propulsion_mode", "coupled")
	dock.shuttle.set_control_pref("invert_forward", true)
	dock.shuttle.set_control_pref("flight_assist", true)
	dock.shuttle.set_control_pref("rotation_scale", 0.35)
	dock.shuttle.set_control_pref("rotation_damping", 0.80)
	dock.shuttle.set_control_pref("hud_view", "classic")
	dock.shuttle.set_control_pref("camera_view", "chase")
	lab.set_graphics_preset("high", false)
	lab.soundscape.levels["Music"] = 35
	lab.map_enabled = false
	var had_touch: bool = lab.touch_ui != null
	if had_touch:
		lab.touch_ui.sensitivity = 1.4
	var saved_flight_xform: Transform3D = dock.shuttle.global_transform
	var saved_flight_vel: Vector3 = dock.shuttle.linear_velocity
	var saved_flight_ang: Vector3 = dock.shuttle.angular_velocity
	check(lab.save_shuttle_flight(), "In-flight save succeeds (manual + autosave)")

	var bad_snap: Dictionary = lab.shuttle_save_snapshot().duplicate(true)
	bad_snap.flight["linear_velocity"] = Vector3(INF, 0.0, 0.0)
	check(not lab.valid_shuttle_save(bad_snap), "Malformed shuttle flight save is rejected")

	# Reset live cfg so cold-resume proves settings came from the checkpoint file.
	dock.shuttle.reset_control_prefs()
	lab.queue_free()
	await ticks(3)
	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = save_dir
	root.add_child(lab)
	pilot = lab.pilot
	systems = lab.station_systems
	await ticks(5)
	lab.terminal.startup = true
	lab.terminal.open("Start")
	lab.terminal.load_slot(true)
	check(lab.in_shuttle_dock() and lab.shuttle_dock.boarded and lab.shuttle_dock.shuttle.flight_mode == 1, "Cold-start Continue resumes inside shuttle in FREE flight")
	check(lab.shuttle_dock.shuttle.global_transform.is_equal_approx(saved_flight_xform), "In-flight shuttle transform restored accurately")
	check(lab.shuttle_dock.shuttle.linear_velocity.is_equal_approx(saved_flight_vel), "In-flight velocity restored accurately")
	check(lab.shuttle_dock.shuttle.angular_velocity.is_equal_approx(saved_flight_ang), "In-flight angular velocity restored accurately")
	check(lab.terminal.page == "" and not lab.terminal.visible, "Atrium terminal stays hidden behind cockpit HUD after Continue")
	check(lab.shuttle_dock.course.current_gate == 1, "Course gate progress restored across cold resume")
	check(str(lab.shuttle_dock.shuttle.control_prefs.propulsion_mode) == "coupled", "Saved propulsion_mode restored across cold resume")
	check(bool(lab.shuttle_dock.shuttle.control_prefs.invert_forward), "Saved invert_forward restored across cold resume")
	check(bool(lab.shuttle_dock.shuttle.flight_assist), "Saved flight_assist restored across cold resume")
	check(is_equal_approx(float(lab.shuttle_dock.shuttle.control_prefs.rotation_scale), 0.35), "Saved rotation_scale restored across cold resume")
	check(is_equal_approx(float(lab.shuttle_dock.shuttle.control_prefs.rotation_damping), 0.80), "Saved rotation_damping restored across cold resume")
	check(str(lab.shuttle_dock.shuttle.control_prefs.hud_view) == "classic", "Saved hud_view restored across cold resume")
	check(str(lab.shuttle_dock.shuttle.control_prefs.camera_view) == "chase" and lab.shuttle_dock.chase_cam.current, "Saved camera_view chase restored across cold resume")
	check(str(lab.graphics_prefs.preset) == "high" and int(lab.graphics_prefs.msaa) == 2, "Saved graphics preset restored across cold resume")
	lab.set_graphics_preset("balanced", false)
	check(int(lab.soundscape.levels["Music"]) == 35, "Saved sound level restored across cold resume")
	check(not lab.map_enabled, "Saved display map_enabled restored across cold resume")
	if had_touch and lab.touch_ui:
		check(is_equal_approx(float(lab.touch_ui.sensitivity), 1.4), "Saved touch sensitivity restored across cold resume")
	await ticks(3)
	check(lab.shuttle_dock.bay_door_open > 0.9, "Bay doors stay open when restoring in FREE flight")
	check(lab.checkpoint.restore_game(lab, false), "Load manual save also restores in-flight state")
	check(lab.shuttle_dock.shuttle.global_transform.is_equal_approx(saved_flight_xform), "Manual save shuttle transform restored accurately")
	lab.shuttle_dock.shuttle.reset_control_prefs()
	cockpit = lab.shuttle_dock.shuttle.get_node_or_null("CockpitView") as Camera3D

	# Verify emergency recovery tows shuttle cleanly to Bay 01 and persists to dock save.
	dock = lab.shuttle_dock
	dock.shuttle.global_position = dock.home.origin + Vector3(45.0, 20.0, -90.0)
	check(dock.recover_to_bay() and dock.shuttle.flight_mode == 0 and dock.shuttle.freeze, "Emergency recovery docks shuttle inside integrated Atrium dock")
	check(dock.launch(), "Re-launch after recovery succeeds")

	# Verify end-to-end Auto-Dock from outside Bay 01 approach cone with roll tilt.
	dock = lab.shuttle_dock
	dock.shuttle.global_transform = Transform3D(Basis(Vector3.BACK, 0.7), dock.home.origin + Vector3(10.0, 4.0, -42.0))
	dock.shuttle.linear_velocity = Vector3.ZERO
	dock.shuttle.angular_velocity = Vector3.ZERO
	check(dock.shuttle.start_auto_dock(), "Auto-dock starts from integrated orbital approach")
	for step_i in 1080:
		await physics_frame
		if dock.shuttle.flight_mode == 0:
			break
	check(dock.shuttle.flight_mode == 0 and dock.shuttle.freeze, "Auto-dock completes approach and clamps into Bay 01")
	check(dock.launch(), "Re-launch after auto-dock succeeds")

	# Fly back into docking envelope, dock, close bay doors, exit shuttle, and return to Atrium.
	dock = lab.shuttle_dock
	dock.shuttle.global_transform = Transform3D(Basis.IDENTITY, dock.home.origin + Vector3(0.0, 0.0, -5.0))
	dock.shuttle.linear_velocity = Vector3(0.0, 0.0, 0.4)
	dock.shuttle.angular_velocity = Vector3.ZERO
	dock._on_dock_requested()
	check(dock.shuttle.flight_mode == 0 and dock.shuttle.freeze, "Docking succeeds inside Bay 01 envelope")
	await ticks(105)
	check(dock.bay_door_open < 0.15, "Bay doors close after docking")
	check(dock.exit_shuttle(), "Disembarking succeeds after docking")
	await ticks(2)
	check(not dock.boarded and pilot.visible and lab.camera.current and not cockpit.current, "Disembarking restores walk view and pilot")
	check(lab.hud.visible and not dock.exit_button.visible, "Disembarking restores main HUD and hides exit button")
	if lab.touch_ui:
		check(lab.touch_ui.visible, "Disembarking restores main touch controls")

	# Return via unified world_prompt (Y key).
	pilot.global_position = dock.to_global(Vector3(0.0, 0.05, 18.5))
	await ticks(3)
	var ret_prompt: Dictionary = dock.best_prompt()
	check(not ret_prompt.is_empty() and str(ret_prompt.title).contains("Return"), "Return arch exposes unified world_prompt")
	check(lab.world_prompt.handle_key(KEY_Y), "Pressing Y returns to the Atrium")
	await ticks(4)
	check(not lab.in_shuttle_dock(), "Return signal exits Shuttle Dock")
	check(lab.plaza_env.environment.background_mode == Environment.BG_COLOR, "Atrium indoor environment restored on return")
	var wg_back := lab.get_node_or_null("WindowGarden") as Node3D
	check(wg_back != null and wg_back.visible, "Atrium WindowGarden visibility restored on return")
	check(pilot.global_position.distance_to(return_pos) < 0.05, "Pilot returns to saved Atrium terminal position")
	check(lab.camera.current and pilot.visible and lab.hud.visible, "Atrium camera, pilot, and HUD restored")
	check(not systems.east_powered and systems.east_gravity == 2, "Station systems preserved across trip")
	check(lab.station.valid(saved_before, lab), "Station save snapshot remains valid after return")
	check(_count_nodes_of_class(root, "WorldEnvironment") == 1, "No leaked WorldEnvironment after return")
	check(_count_nodes_of_class(root, "CharacterBody3D") == 1, "No leaked pilot after return")

	# Trip 2: Enter and return via touch prompt taps.
	await ticks(3)
	var btn := lab.world_prompt.choices.get_child(0) as Button if lab.world_prompt.choices.get_child_count() > 0 else null
	check(btn != null, "World prompt button exists for touch tap")
	if btn != null:
		check(lab.tap_world_prompt(btn.get_global_rect().get_center()), "Tapping world prompt enters Shuttle Dock a second time")
	await ticks(4)
	check(lab.in_shuttle_dock(), "Second trip enters Shuttle Dock cleanly")
	var dock2 = lab.shuttle_dock
	pilot.global_position = dock2.to_global(Vector3(0.0, 0.05, 18.5))
	await ticks(3)
	var ret_btn := lab.world_prompt.choices.get_child(0) as Button if lab.world_prompt.choices.get_child_count() > 0 else null
	check(ret_btn != null, "Return prompt button exists for touch tap")
	if ret_btn != null:
		check(lab.tap_world_prompt(ret_btn.get_global_rect().get_center()), "Tapping return prompt exits Shuttle Dock a second time")
	await ticks(4)
	check(not lab.in_shuttle_dock(), "Second return completes cleanly")
	check(not systems.east_powered and systems.east_gravity == 2, "Station state intact after repeated trips")

	# Cleanup isolated test save files.
	for fn in DirAccess.get_files_at(save_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_dir.path_join(fn)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_dir))

	lab.queue_free()
	await process_frame
	print("SHUTTLE DOCK INTEGRATION failures ", failures)
	await finish_test(int(failures > 0))
