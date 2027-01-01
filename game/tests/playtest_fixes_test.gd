extends "res://tests/terminal_test.gd"

func wedge_point(ui, idx: int) -> Vector2:
	var mid := -PI * 0.5 + idx * TAU / 6.0
	return ui.wheel_center() + Vector2(cos(mid), sin(mid)) * ((ui.WHEEL_INNER + ui.WHEEL_OUTER) * 0.5)

func run():
	preload("res://api_settings.gd").loaded = true
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	var ui = lab.touch_ui
	var drill = lab.drill
	await ticks(10)

	# 1. Supply drop pack GLBs loaded
	for kind in ["rifle_ammo", "pistol_ammo", "medkit"]:
		check(lab.supplies.drop_meshes.has(kind), "Drop pack GLB loaded for " + kind)

	# 2. Atrium firing without breach emits surface impact mark & spends ammo
	await start_at(lab.DOCK * Vector3(0.0, 0.0, 0.0), PI)
	lab.equip(0)
	lab.head.rotation.x = -0.35
	await physics_frame
	var before_marks: int = drill.impact_marks.size()
	var before_ammo: int = lab.ammo[0]
	lab.cooldown = 0.0
	lab.fire()
	await ticks(2)
	check(lab.ammo[0] == before_ammo - 1, "Atrium shot spends ammo")
	check(drill.impact_marks.size() > before_marks, "Atrium shot without breach spawns surface impact mark")

	# 3. Cargo bay wall shot spawns surface impact mark
	await start_at(Vector3(0.0, 0.0, 9.0), 0.0)
	lab.head.rotation = Vector3.ZERO
	await physics_frame
	var bay_marks: int = drill.impact_marks.size()
	lab.cooldown = 0.0
	lab.fire()
	await ticks(2)
	check(drill.impact_marks.size() > bay_marks, "Cargo bay shot spawns surface impact mark")

	# 4. Drill result banner auto-dismisses
	drill.shots = 8
	drill.hits = 7
	drill.elapsed = 12.0
	drill.display_result()
	check(drill.result.text != "" and drill.result_timer > 0.0, "Drill banner shows with timer")
	drill._physics_process(6.2)
	check(drill.result.text == "", "Drill banner auto-clears after timer expires")

	# 5. SWAP cycles all 3 slots (0 -> 1 -> 2 -> 0)
	lab.equip(0)
	tap(KEY_X)
	check(lab.slot == 1, "SWAP 0 -> 1 (Pistol)")
	tap(KEY_X)
	check(lab.slot == 2, "SWAP 1 -> 2 (Scanner/Mag-tool)")
	tap(KEY_X)
	check(lab.slot == 0, "SWAP 2 -> 0 (Rifle)")

	# 6. Radial action wheel menu
	var wheel_entry = ui.BUTTONS[-1]
	check(wheel_entry[0] == ui.WHEEL_BTN and ui.allowed(wheel_entry), "WHEEL button placement allowed")
	var wc: Vector2 = ui.center(wheel_entry)
	touch(wc)
	check(ui.wheel_open and ui.wheel_finger == -1, "Tap WHEEL opens latched radial menu")
	touch(wedge_point(ui, 1))
	check(not ui.wheel_open and lab.slot == 1, "Tap Pistol wedge equips slot 1")

	touch(wc)
	var lamp_before: bool = lab.lamp.visible
	touch(wedge_point(ui, 3))
	check(not ui.wheel_open and lab.lamp.visible != lamp_before, "Tap Light wedge toggles lamp")

	# Hold-drag-release onto Scanner wedge
	finger(3, wc, true)
	var drag_ev := InputEventScreenDrag.new()
	drag_ev.index = 3
	drag_ev.position = wedge_point(ui, 2)
	drag_ev.relative = drag_ev.position - wc
	root.push_input(drag_ev, true)
	Input.flush_buffered_events()
	finger(3, drag_ev.position, false)
	check(not ui.wheel_open and lab.slot == 2, "Hold-drag-release onto Scanner wedge equips slot 2")

	# First Aid wedge heals +50 HP and spends 1 medkit
	lab.vitality.damage(pilot, 60.0, "test")
	var kits_before: int = lab.medkits
	touch(wc)
	touch(wedge_point(ui, 4))
	check(not ui.wheel_open and lab.medkits == kits_before - 1 and is_equal_approx(lab.vitality.health(pilot), 90.0), "First Aid wedge heals +50 HP and spends medkit")

	print("PLAYTEST FIXES failures ", failures)
	await finish_test(int(failures > 0))
