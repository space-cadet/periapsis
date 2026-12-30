extends SceneTree

const ShuttleFlight = preload("res://shuttle_flight.gd")

var failures := 0
var ship

func _initialize():
 run.call_deferred()

func check(ok: bool, message: String):
 if not ok:
  failures += 1
  push_error(message)

func ticks(count: int):
 for i in count:
  await physics_frame

func make_ship(force_touch := false):
 var flight = ShuttleFlight.new()
 flight.flight_mode = 1
 flight.freeze = false
 flight.touch_enabled = force_touch
 flight.launch_enabled = true
 var collider := CollisionShape3D.new()
 var sphere := SphereShape3D.new()
 sphere.radius = 1.4
 collider.shape = sphere
 flight.add_child(collider)
 return flight

func run():
 ship = make_ship(true)
 root.add_child(ship)
 await ticks(3)

 # Six-axis thrust accelerates, then preserves momentum while coasting.
 ship.global_position = Vector3(100.0,100.0,100.0)
 ship.linear_velocity = Vector3.ZERO
 ship.set_control(Vector3(0.0,0.0,1.0),Vector3.ZERO)
 await ticks(60)
 var thrust_speed: float = ship.linear_velocity.length()
 check(thrust_speed>4.0 and ship.linear_velocity.z<0.0,"Forward thrust accelerates the shuttle in its local -Z direction")
 ship.set_control(Vector3.ZERO,Vector3.ZERO)
 await ticks(300)
 check(absf(ship.linear_velocity.length()-thrust_speed)<0.3,"Shuttle coasts without artificial drag")

 # Rotation input changes attitude and free spin continues after input release.
 var basis_before: Basis = ship.global_basis
 ship.set_control(Vector3.ZERO,Vector3(0.0,1.0,0.0))
 await ticks(45)
 var spin_speed: float = ship.angular_velocity.length()
 check(spin_speed>0.25 and not ship.global_basis.is_equal_approx(basis_before),"Yaw input rotates the shuttle and builds angular momentum")
 ship.set_control(Vector3.ZERO,Vector3.ZERO)
 var spun_basis: Basis = ship.global_basis
 await ticks(30)
 check(not ship.global_basis.is_equal_approx(spun_basis),"Shuttle keeps rotating after the pilot releases the controls")

 # The phone HUD uses two touch pads and hold buttons to drive the same axes.
 check(ship.touch_layer!=null and ship.translation_pad!=null and ship.rotation_pad!=null,"Phone flight controls are built in touch mode")
 var trans_pad: Control = ship.translation_pad
 var press := InputEventScreenTouch.new()
 press.index = 4
 press.pressed = true
 press.position = trans_pad.size*0.5
 trans_pad._gui_input(press)
 var drag := InputEventScreenDrag.new()
 drag.index = 4
 drag.position = trans_pad.size*0.5+Vector2(58.0,-24.0)
 trans_pad._gui_input(drag)
 check(ship.touch_translation.x>0.45 and ship.touch_translation.y>0.15,"Translation touch pad produces strafe and forward input")
 press.pressed = false
 trans_pad._gui_input(press)
 check(ship.touch_translation.is_zero_approx(),"Translation pad releases to neutral")
 var rot_pad: Control = ship.rotation_pad
 var rot_press := InputEventScreenTouch.new()
 rot_press.index = 5
 rot_press.pressed = true
 rot_press.position = rot_pad.size*0.5
 rot_pad._gui_input(rot_press)
 var rot_drag := InputEventScreenDrag.new()
 rot_drag.index = 5
 rot_drag.position = rot_pad.size*0.5+Vector2(-48.0,-35.0)
 rot_pad._gui_input(rot_drag)
 check(ship.touch_rotation.x< -0.4 and ship.touch_rotation.y>0.25,"Rotation touch pad produces pitch and yaw input")
 rot_press.pressed = false
 rot_pad._gui_input(rot_press)
 ship.set_touch_control(Vector2(0.2,0.8),1.0,Vector2(-0.7,0.1),1.0,true,true)
 check(ship.touch_translation.is_equal_approx(Vector2(0.2,0.8)) and ship.touch_rotation.is_equal_approx(Vector2(-0.7,0.1)),"Phone control API carries translation and rotation axes")
 check(ship._button_value("up")==1.0 and ship._button_value("roll_right")==1.0 and ship._button_value("brake")==1.0 and ship._button_value("boost")==1.0,"Phone buttons hold vertical thrust, roll, brake and boost")
 ship.set_touch_control(Vector2.ZERO,0.0,Vector2.ZERO,0.0)

 # Readout reports relative velocity, home distance and bearing; docking has a safe speed envelope.
 var home := Transform3D(Basis.IDENTITY,Vector3(120.0,100.0,100.0))
 ship.set_home_transform(home)
 ship.global_transform = Transform3D(Basis.IDENTITY,home.origin+Vector3(10.0,0.0,0.0))
 ship.linear_velocity = Vector3(1.0,0.5,0.0)
 ship.angular_velocity = Vector3.ZERO
 var readout: Dictionary = ship.flight_readout(home)
 check(is_equal_approx(float(readout.home_distance_m),10.0),"Home distance is measured in metres")
 check(is_equal_approx(float(readout.relative_velocity.x),1.0) and absf(float(readout.bearing_yaw_deg)+90.0)<0.1,"Readout shows station-relative velocity and a home bearing")
 check(bool(readout.dock_ready) and ship.can_dock(home),"A slow approach inside the dock radius is ready")
 ship.linear_velocity = Vector3(0.0,0.0,3.0)
 check(not ship.can_dock(home),"Fast approaches cannot dock")
 ship.linear_velocity = Vector3.ZERO
 ship.global_basis = Basis(Vector3.UP,1.0)
 check(not ship.can_dock(home),"Misaligned approaches cannot dock")
 check(ship.dock_blocker_reason(home).contains("align"),"Dock blocker explains alignment issue")
 ship.global_basis = Basis(Vector3.UP, PI)
 check(ship.can_dock(home),"Nose-in (+Z) approach inside the dock radius is also ready")
 check(ship.dock_blocker_reason(home).is_empty(),"No dock blocker when ready nose-in")
 ship.global_basis = Basis.IDENTITY
 var requests := {"launch":0,"dock":0,"save":0,"recover":0}
 ship.launch_requested.connect(func(): requests.launch+=1)
 ship.dock_requested.connect(func(): requests.dock+=1)
 ship.save_requested.connect(func(): requests.save+=1)
 ship.recover_requested.connect(func(): requests.recover+=1)
 ship.request_recover()
 check(requests.recover==1,"Recover request signal emits cleanly")
 check(ship.dock(home) and ship.flight_mode==0 and ship.freeze,"Docking snaps to the home frame and freezes the shuttle")
 check(ship.transform.is_equal_approx(home),"Docked shuttle uses the stable dock transform")
 (ship.touch_root.get_node("LAUNCH") as Button).pressed.emit()
 check(requests.launch==1,"Phone launch button requests undocking")
 check(ship.undock() and ship.flight_mode==1 and not ship.freeze,"Undocking returns to free flight")
 check(absf(ship.linear_velocity.length()-1.5)<0.001,"Undocking starts with a gentle outward push")
 (ship.touch_root.get_node("DOCK") as Button).pressed.emit()
 (ship.touch_root.get_node("SAVEFLIGHT") as Button).pressed.emit()
 check(requests.dock==1 and requests.save==1,"Phone return and save buttons send requests to the dock/save owner")

 # Flight saves preserve transform and both momenta, and reject malformed snapshots.
 ship.global_transform = Transform3D(Basis(Vector3.UP,0.4),Vector3(140.0,102.0,95.0))
 ship.home_transform = home
 ship.linear_velocity = Vector3(12.0,-1.0,4.0)
 ship.angular_velocity = Vector3(0.1,0.2,-0.1)
 ship.hull_health = 63.0
 var saved: Dictionary = ship.snapshot()
 ship.global_transform = Transform3D.IDENTITY
 ship.linear_velocity = Vector3.ZERO
 ship.angular_velocity = Vector3.ZERO
 ship.hull_health = 100.0
 check(ship.restore(saved),"Valid in-flight save restores")
 check(ship.global_transform.is_equal_approx(saved.transform) and ship.linear_velocity.is_equal_approx(saved.linear_velocity),"Flight position and relative velocity are restored")
 check(ship.angular_velocity.is_equal_approx(saved.angular_velocity) and is_equal_approx(ship.hull_health,63.0),"Flight rotation and shuttle health are restored")
 var malformed: Dictionary = saved.duplicate(true)
 malformed["linear_velocity"] = Vector3(INF,0.0,0.0)
 check(not ship.valid(malformed),"Non-finite saved flight velocity is rejected")
 malformed = saved.duplicate(true)
 malformed["version"] = 2
 check(not ship.valid(malformed),"Unknown flight save versions are rejected")

 # Adjustable flight control sense, sensitivity, persistence, and ControlsPanel UI.
 ship.reset_control_prefs()
 ship.global_transform = Transform3D(Basis.IDENTITY,Vector3(100.0,100.0,100.0))
 ship.linear_velocity = Vector3.ZERO
 ship.angular_velocity = Vector3.ZERO
 ship.set_touch_control(Vector2(0.0,1.0),0.0,Vector2.ZERO,0.0)
 await ticks(20)
 check(ship.linear_velocity.z < -1.0,"Default touch propulsion UP accelerates forward (-Z)")

 ship.toggle_control_pref("invert_forward")
 ship.linear_velocity = Vector3.ZERO
 await ticks(20)
 check(ship.linear_velocity.z > 1.0,"Inverting forward propulsion reverses thrust sense (+Z)")
 ship.set_touch_control(Vector2.ZERO,0.0,Vector2.ZERO,0.0)

 ship.linear_velocity = Vector3.ZERO
 ship.angular_velocity = Vector3.ZERO
 ship.set_touch_control(Vector2.ZERO,0.0,Vector2(1.0,1.0),0.0)
 await ticks(20)
 var default_pitch_x: float = ship.angular_velocity.x
 var default_yaw_y: float = ship.angular_velocity.y
 check(default_pitch_x > 0.1 and default_yaw_y < -0.1,"Default touch pitch UP noses up and yaw RIGHT turns right")

 ship.toggle_control_pref("invert_pitch")
 ship.toggle_control_pref("invert_yaw")
 ship.angular_velocity = Vector3.ZERO
 await ticks(20)
 check(ship.angular_velocity.x < -0.1 and ship.angular_velocity.y > 0.1,"Inverting pitch and yaw flips rotation sense")
 ship.set_touch_control(Vector2.ZERO,0.0,Vector2.ZERO,0.0)

 check(is_equal_approx(ship.step_control_scale("thrust_scale",0.25),1.25),"Thrust scale steps cleanly")
 check(is_equal_approx(ship.step_control_scale("rotation_scale",-0.25),0.75),"Rotation scale steps cleanly")
 check(ship.save_control_prefs(),"Control preferences save to test file")
 ship.control_prefs["invert_forward"] = false
 ship.control_prefs["thrust_scale"] = 1.0
 ship.load_control_prefs()
 check(bool(ship.control_prefs.invert_forward) and is_equal_approx(float(ship.control_prefs.thrust_scale),1.25),"Saved control preferences reload accurately")
 ship.reset_control_prefs()
 check(not bool(ship.control_prefs.invert_forward) and is_equal_approx(float(ship.control_prefs.thrust_scale),1.0),"Reset restores default control preferences")

 check(ship.touch_root.get_node_or_null("FIRE") != null and ship.touch_root.get_node_or_null("CONTROLS") != null and ship.touch_root.get_node_or_null("COURSE") != null,"Touch HUD includes FIRE, CONTROLS, and COURSE buttons")
 check(ship.toggle_controls_panel(1) and ship.controls_panel.visible,"ControlsPanel opens")
 # Verify reorganized 3-tab Shuttle Settings panel bounds & non-overlap across tabs.
 await process_frame
 for tid in ["handling", "axes", "hud"]:
  ship.select_controls_tab(tid)
  await process_frame
  var seen_btns: Array[Rect2] = []
  var panel_rect: Rect2 = ship.controls_panel.get_global_rect()
  check(root.get_visible_rect().encloses(panel_rect), "ControlsPanel fits in viewport on tab " + tid)
  for node in ship.controls_panel.find_children("*", "Button", true, false):
   var btn := node as Button
   if not btn or not btn.is_visible_in_tree():
    continue
   var br := btn.get_global_rect()
   check(panel_rect.grow(1.0).encloses(br), "Button fits inside ControlsPanel: " + btn.text + " (" + tid + ")")
   for prev in seen_btns:
    check(not br.intersects(prev), "No overlapping button in ControlsPanel: " + btn.text + " (" + tid + ")")
   seen_btns.append(br)
 ship.select_controls_tab("handling")
 check(ship.toggle_flight_assist() and ship.assist_panel_button.text.begins_with("ON"), "FlightAssistButton syncs when toggled")
 ship.toggle_flight_assist()
 check(not ship.assist_panel_button.text.begins_with("ON"), "FlightAssistButton syncs back to OFF")
 check(not ship.toggle_controls_panel(0) and not ship.controls_panel.visible,"ControlsPanel closes")

 # Orientation sensitivity (0.20-1.50x), angular damping (0-100%), deadzone & expo curve.
 ship.reset_control_prefs()
 check(is_equal_approx(float(ship.control_prefs.rotation_damping), 0.5), "Default rotation_damping is 0.50")
 check(is_equal_approx(ship.step_control_scale("rotation_scale", -0.75), 0.25), "rotation_scale steps below 0.50 down to 0.25")
 check(is_equal_approx(ship.step_control_scale("rotation_scale", -0.50), 0.20), "rotation_scale clamps at 0.20")
 check(is_equal_approx(ship.step_control_scale("rotation_damping", 0.30), 0.80), "rotation_damping steps cleanly")
 check(is_equal_approx(ship.step_control_scale("rotation_damping", 0.50), 1.00), "rotation_damping clamps at 1.00")
 check(is_equal_approx(ship.step_control_scale("rotation_damping", -2.00), 0.00), "rotation_damping clamps at 0.00")
 ship.set_control_pref("rotation_scale", 0.35)
 ship.set_control_pref("rotation_damping", 0.80)
 check(ship.save_control_prefs(), "Orientation prefs save cleanly")
 ship.control_prefs["rotation_scale"] = 1.0
 ship.control_prefs["rotation_damping"] = 0.5
 ship.load_control_prefs()
 check(is_equal_approx(float(ship.control_prefs.rotation_scale), 0.35) and is_equal_approx(float(ship.control_prefs.rotation_damping), 0.80), "Orientation prefs reload accurately")

 ship.reset_control_prefs()
 ship.set_control_pref("rotation_damping", 0.0)
 ship.set_control_pref("rotation_scale", 1.0)
 ship.angular_velocity = Vector3.ZERO
 ship.set_touch_control(Vector2.ZERO, 0.0, Vector2(0.05, 0.0), 0.0)
 await ticks(25)
 check(ship.angular_velocity.length() < 0.001, "Touch rotation inside deadzone produces zero spin")

 ship.set_touch_control(Vector2.ZERO, 0.0, Vector2(0.4, 0.0), 0.0)
 await ticks(30)
 var partial_spin: float = ship.angular_velocity.length()
 ship.angular_velocity = Vector3.ZERO
 ship.set_touch_control(Vector2.ZERO, 0.0, Vector2(1.0, 0.0), 0.0)
 await ticks(30)
 var full_spin: float = ship.angular_velocity.length()
 check(partial_spin > 0.0 and partial_spin < full_spin * 0.32, "Expo curve softens partial stick deflection")
 ship.set_touch_control(Vector2.ZERO, 0.0, Vector2.ZERO, 0.0)

 ship.set_control_pref("rotation_scale", 0.25)
 ship.angular_velocity = Vector3.ZERO
 ship.set_control(Vector3.ZERO, Vector3(0.0, 1.0, 0.0))
 await ticks(35)
 var slow_spin: float = ship.angular_velocity.length()
 ship.set_control_pref("rotation_scale", 1.0)
 ship.angular_velocity = Vector3.ZERO
 await ticks(35)
 var normal_spin: float = ship.angular_velocity.length()
 check(slow_spin > 0.02 and slow_spin < normal_spin * 0.45, "0.25x Turn Sensitivity turns markedly slower than 1.00x")

 ship.set_control_pref("rotation_damping", 0.0)
 ship.angular_velocity = Vector3(0.0, 0.6, 0.0)
 ship.set_control(Vector3.ZERO, Vector3.ZERO)
 await ticks(45)
 check(absf(ship.angular_velocity.y - 0.6) < 0.02, "0% damping preserves steady Newtonian spin after release")

 ship.set_control_pref("rotation_damping", 1.0)
 ship.angular_velocity = Vector3(0.0, 0.6, 0.0)
 await ticks(45)
 check(ship.angular_velocity.length() < 0.05, "100% damping arrests spin cleanly on release")
 ship.reset_control_prefs()

 # Drag/rearrange/reassign flight layout editor & persistence.
 ship.reset_layout()
 ship.toggle_controls_panel(1)
 ship.enter_layout_edit()
 check(ship.layout_edit_mode and ship.layout_editor.visible and not ship.controls_panel.visible,"Layout editor opens and closes ControlsPanel")
 var open_spot := Vector2(400.0, 320.0)
 check(ship.move_control_to("FIRE", open_spot),"Moving FIRE to open space succeeds")
 check((ship.fire_button.position + ship.fire_button.size * 0.5).distance_to(open_spot) < 2.0,"FIRE button moves to dragged position")
 var rot_center: Vector2 = ship.rotation_pad.position + ship.rotation_pad.size * 0.5
 check(not ship.move_control_to("FIRE", rot_center),"Moving FIRE onto RotationPad is rejected")
 check(not ship.move_control_to("FIRE", Vector2(120.0, 60.0)),"Moving FIRE into top-left telemetry area is rejected")

 var brake_btn := ship.touch_root.get_node("BRAKE") as Control
 var fire_before: Vector2 = ship.fire_button.position + ship.fire_button.size * 0.5
 var brake_before: Vector2 = brake_btn.position + brake_btn.size * 0.5
 check(ship.reassign_control_slots("FIRE", "BRAKE"),"Reassigning swaps FIRE and BRAKE slots")
 check(absf((ship.fire_button.position.x + ship.fire_button.size.x * 0.5) - brake_before.x) < 2.0 and (ship.fire_button.position + ship.fire_button.size * 0.5).distance_to(brake_before) < 10.0,"FIRE moves to BRAKE slot")
 check((brake_btn.position + brake_btn.size * 0.5).distance_to(fire_before) < 2.0,"BRAKE moves to FIRE slot")

 var t_before_x: float = ship.translation_pad.position.x
 var r_before_x: float = ship.rotation_pad.position.x
 check(ship.swap_flight_pads(),"Swapping pads toggles swap_pads")
 check(is_equal_approx(ship.translation_pad.position.x, r_before_x) and is_equal_approx(ship.rotation_pad.position.x, t_before_x),"Translation and Rotation pads swap sides")

 check(ship.finish_layout_edit() and not ship.layout_edit_mode and not ship.layout_editor.visible,"Finishing layout edit saves and closes editor")
 ship.control_layout.clear()
 ship.swap_pads = false
 ship.load_control_prefs()
 check(ship.swap_pads and ship.control_layout.has("FIRE") and ship.control_layout.has("BRAKE"),"Saved flight layout and swapped pads reload accurately")

 ship.enter_layout_edit()
 ship.move_control_to("FIRE", Vector2(640.0, 300.0))
 ship.cancel_layout_edit()
 check(not ship.layout_edit_mode and ship.controls_panel.visible and (ship.fire_button.position + ship.fire_button.size * 0.5).distance_to(Vector2(640.0, 300.0)) > 20.0,"Cancelling layout edit reverts unsaved moves")

 ship.reset_layout()
 check(not ship.swap_pads and ship.control_layout.is_empty(),"Resetting layout clears saved positions and pad swap")

 # Tutorial mode mobility limiter caps speed and spin when enabled, unlocks cleanly when disabled.
 ship.tutorial_limiter = true
 ship.linear_velocity = Vector3.ZERO
 ship.angular_velocity = Vector3.ZERO
 ship.set_control(Vector3(0.0,0.0,1.0),Vector3.ZERO)
 await ticks(360)
 check(ship.linear_velocity.length() <= 18.5,"Tutorial limiter caps normal flight speed at or below 18 m/s")
 var limited_speed: float = ship.linear_velocity.length()
 ship.tutorial_limiter = false
 await ticks(150)
 check(ship.linear_velocity.length() > limited_speed + 4.0,"Disabling tutorial limiter restores full Newtonian acceleration")
 ship.tutorial_limiter = true
 ship.linear_velocity = Vector3.ZERO
 ship.angular_velocity = Vector3.ZERO
 ship.set_control(Vector3.ZERO,Vector3(0.0,1.0,0.0))
 await ticks(240)
 check(ship.angular_velocity.length() <= 1.1,"Tutorial limiter caps angular spin rate")
 ship.tutorial_limiter = false
 ship.set_control(Vector3.ZERO,Vector3.ZERO)

 # Propulsion modes: CRUISE COUPLED (default), FULL COUPLED, NEWTONIAN, and persistence.
 check(str(ship.control_prefs.propulsion_mode) == "cruise","Default propulsion mode is cruise coupled")
 ship.global_transform = Transform3D(Basis.IDENTITY,Vector3(100.0,100.0,100.0))
 ship.linear_velocity = Vector3.ZERO
 ship.angular_velocity = Vector3.ZERO
 ship.set_control(Vector3(1.0,0.0,0.0),Vector3.ZERO)
 await ticks(40)
 check(ship.linear_velocity.x > 2.0,"Cruise coupled mode accelerates laterally on stick input")
 ship.set_control(Vector3.ZERO,Vector3.ZERO)
 await ticks(40)
 check(absf(ship.linear_velocity.x) < 0.2,"Cruise coupled mode auto-brakes lateral drift on release")

 ship.set_control(Vector3(0.0,1.0,0.0),Vector3.ZERO)
 await ticks(40)
 check(ship.linear_velocity.y > 2.0,"Cruise coupled mode accelerates vertically on input")
 ship.set_control(Vector3.ZERO,Vector3.ZERO)
 await ticks(40)
 check(absf(ship.linear_velocity.y) < 0.2,"Cruise coupled mode auto-brakes vertical drift on release")

 ship.set_control(Vector3(0.0,0.0,1.0),Vector3.ZERO)
 await ticks(40)
 ship.set_control(Vector3.ZERO,Vector3.ZERO)
 await ticks(40)
 check(ship.linear_velocity.z < -2.0,"Cruise coupled mode lets forward velocity coast")

 check(ship.cycle_propulsion_mode() == "coupled","Cycling from cruise switches to full coupled mode")
 ship.linear_velocity = Vector3.ZERO
 ship.set_control(Vector3(0.0,0.0,1.0),Vector3.ZERO)
 await ticks(40)
 ship.set_control(Vector3.ZERO,Vector3.ZERO)
 await ticks(60)
 check(absf(ship.linear_velocity.z) < 0.2,"Full coupled mode auto-brakes forward drift on release")

 check(ship.cycle_propulsion_mode() == "newtonian","Cycling from coupled switches to newtonian mode")
 ship.linear_velocity = Vector3.ZERO
 ship.set_control(Vector3(1.0,0.0,0.0),Vector3.ZERO)
 await ticks(40)
 ship.set_control(Vector3.ZERO,Vector3.ZERO)
 await ticks(40)
 check(absf(ship.linear_velocity.x) > 2.0,"Newtonian mode preserves lateral drift on release")
 check(ship.cycle_propulsion_mode() == "cruise","Cycling from newtonian wraps back to cruise mode")

 ship.set_control_pref("propulsion_mode","coupled")
 ship.set_control_pref("flight_assist",true)
 check(ship.save_control_prefs(),"Propulsion mode and flight assist save to prefs")
 ship.control_prefs["propulsion_mode"] = "newtonian"
 ship.control_prefs["flight_assist"] = false
 ship.flight_assist = false
 ship.load_control_prefs()
 check(str(ship.control_prefs.propulsion_mode) == "coupled" and ship.flight_assist,"Reloading prefs restores propulsion_mode and flight_assist")
 ship.reset_control_prefs()
 check(str(ship.control_prefs.propulsion_mode) == "cruise" and not ship.flight_assist,"Reset restores cruise mode and flight_assist default")

 # HUD views, camera view toggle, persistence, and Approach Auto-Dock.
 check(str(ship.control_prefs.hud_view) == "tactical" and str(ship.control_prefs.camera_view) == "cockpit","Default hud_view is tactical and camera_view is cockpit")
 check(ship.cycle_hud_view() == "classic","HUD view cycles tactical -> classic")
 check(ship.cycle_hud_view() == "minimal","HUD view cycles classic -> minimal")
 check(ship.cycle_hud_view() == "tactical","HUD view cycles minimal -> tactical")
 check(ship.cycle_camera_view() == "chase","Camera view toggles cockpit -> chase")
 check(ship.save_control_prefs(),"HUD and camera view prefs save cleanly")
 ship.control_prefs["hud_view"] = "minimal"
 ship.control_prefs["camera_view"] = "cockpit"
 ship.load_control_prefs()
 check(str(ship.control_prefs.hud_view) == "tactical" and str(ship.control_prefs.camera_view) == "chase","Reload restores hud_view and camera_view")
 ship.reset_control_prefs()
 check(str(ship.control_prefs.hud_view) == "tactical" and str(ship.control_prefs.camera_view) == "cockpit","Reset restores tactical HUD and cockpit camera")

 var ad_home := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0))
 ship.set_home_transform(ad_home)
 ship.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -45.0))
 check(ship.can_auto_dock(ad_home),"In-range forward approach enables auto-dock")
 ship.global_position = Vector3(0.0, 0.0, -80.0)
 check(not ship.can_auto_dock(ad_home),"Beyond 65 m disables auto-dock")
 ship.global_position = Vector3(0.0, 0.0, 20.0)
 check(not ship.can_auto_dock(ad_home),"Behind rear bulkhead disables auto-dock")
 ship.global_transform = Transform3D(Basis(Vector3.BACK, 0.9), Vector3(8.0, 4.0, -38.0))
 ship.linear_velocity = Vector3.ZERO
 ship.angular_velocity = Vector3.ZERO
 var dist_before: float = ship.global_position.distance_to(ad_home.origin)
 check(ship.start_auto_dock() and ship.auto_dock_active,"Auto-dock engages inside approach cone")
 var tilt_before: float = ship._dock_alignment_rad(ad_home)
 await ticks(120)
 check(ship._dock_alignment_rad(ad_home) < tilt_before * 0.5,"Auto-dock levels tilted roll toward Bay 01 UP")
 check(ship.global_position.distance_to(ad_home.origin) < dist_before - 2.0,"Auto-dock guides shuttle toward Bay 01")
 ship.set_control(Vector3(1.0, 0.0, 0.0), Vector3.ZERO)
 await ticks(4)
 check(not ship.auto_dock_active,"Manual thrust immediately cancels auto-dock")
 ship.set_control(Vector3.ZERO, Vector3.ZERO)

 ship.queue_free()
 await process_frame
 print("SHUTTLE FLIGHT failures ",failures)
 quit(int(failures>0))
