extends "res://tests/terminal_test.gd"

const Rooms := preload("res://station_rooms.gd")

func _cleanup_slot(slot: String):
	var abs_slot := ProjectSettings.globalize_path(slot)
	for name in ["station-auto.save", "atrium-v1.save", "station-auto.save.tmp"]:
		var f := abs_slot.path_join(name)
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(abs_slot)

func run():
	preload("res://api_settings.gd").loaded = true
	var slot := "user://routes-test-" + str(Time.get_ticks_usec())
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(slot))
	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = slot
	root.add_child(lab)
	pilot = lab.pilot
	var doors = lab.doors
	var r = lab.residents
	await ticks(10)

	# 1. Resident shot physics (peace-time shot damages AND applies impulse)
	var skitter: Node3D = r.actors[2]
	var sk_phys = r.phys[2]
	var sk_hp_before: float = lab.vitality.health(skitter)
	lab.equip(0)
	lab.set_gravity(3)
	await ticks(4)
	var sk_vel_before: Vector3 = sk_phys.vel
	pilot.global_position = Vector3(skitter.global_position.x, 0.05, skitter.global_position.z + 3.0)
	await physics_frame
	lab.head.look_at(skitter.global_position + Vector3.UP * 0.18)
	await physics_frame
	lab.cooldown = 0.0
	lab.fire()
	check(lab.vitality.health(skitter) < sk_hp_before, "Shot damages resident outside breach")
	check(sk_phys.vel.distance_to(sk_vel_before) > 0.25, "Shot applies physical impulse to resident in Zero G")
	lab.set_gravity(0)
	await ticks(4)

	# 2. Door sealing blocks auto-open, attenuates sound, and reroutes Dijkstra
	var nav = lab.station_nav
	var open_path: Array[Vector3] = nav.plan_path(Vector3(1.0, 0.0, 6.0), Vector3(40.0, 0.0, 0.0), doors, pilot)
	check(open_path.any(func(p): return p.x > 22.0 and p.y < 1.0), "Unsealed route uses East Corridor")
	doors.toggle_seal("corridor_door")
	check(not doors.is_passable("corridor_door"), "Sealed corridor door is impassable")
	var sealed_path: Array[Vector3] = nav.plan_path(Vector3(1.0, 0.0, 6.0), Vector3(40.0, 0.0, 0.0), doors, pilot)
	check(sealed_path.any(func(p): return p.x > 22.0 and p.y > 3.5), "Sealed route reroutes via Upper Passage")
	var atten: float = doors.sound_attenuation(lab.DOCK * Vector3(15.0, 1.0, 9.0), lab.DOCK * Vector3(25.0, 1.0, 9.0))
	check(is_equal_approx(atten, 0.35), "Sealed closed door attenuates cross-room sound")
	doors.toggle_seal("corridor_door")

	# 3. Walk Atrium -> East Corridor -> Research Lab -> Upper Passage -> Gallery
	check(Rooms.room_at(lab.DOCK * Vector3(25.0, 1.0, 9.0), lab.DOCK) == "corridor", "Room ID corridor")
	check(Rooms.room_at(lab.DOCK * Vector3(38.0, 1.0, 0.0), lab.DOCK) == "lab", "Room ID lab")
	check(Rooms.room_at(lab.DOCK * Vector3(25.0, 5.0, -9.0), lab.DOCK) == "upper_passage", "Room ID upper_passage")
	await start_at(lab.DOCK * Vector3(18.0, 0.0, 9.0), PI * 0.5)
	await ticks(90)
	check(doors.is_open("corridor_door"), "Corridor door auto-opens on approach")
	pilot.global_position = lab.DOCK * Vector3(36.0, 0.05, 0.0)
	await ticks(4)
	check(Rooms.room_at(pilot.global_position, lab.DOCK) == "lab", "Player inside Research Lab")
	check(lab.supplies.lockers.has("lab_supply"), "Lab emergency locker present")

	# 4. Cross-room breach stays active when moving into Research Lab
	pilot.global_position = lab.DOCK * Vector3(0.0, 0.05, 12.0)
	await ticks(4)
	lab.toggle_breach()
	check(lab.breach != null, "Breach started")
	pilot.global_position = lab.DOCK * Vector3(36.0, 0.05, 0.0)
	await ticks(10)
	check(lab.breach != null, "Breach remains active across rooms (Research Lab)")
	lab.end_breach("Attack cancelled")

	# 5. Door states persist across save/restore and v0.8.4 saves without doors still load
	doors.toggle_seal("gallery_door")
	lab.station.live = true
	lab.station.save()
	lab.queue_free()
	await ticks(3)
	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = slot
	root.add_child(lab)
	var t = lab.terminal
	t.startup = true
	t.open("Start")
	press(t, "Continue")
	await ticks(3)
	check(not lab.doors.is_passable("gallery_door"), "Sealed gallery door restored from save")
	var old = FileAccess.open(lab.checkpoint.filename(lab, true), FileAccess.READ).get_var(false)
	old.station.erase("doors")
	var legacy := FileAccess.open(lab.checkpoint.filename(lab, false), FileAccess.WRITE)
	legacy.store_var(old)
	legacy.close()
	check(lab.checkpoint.restore_game(lab, false), "v0.8.4 save without doors accepted")
	check(lab.doors.is_passable("gallery_door") and lab.doors.is_open("dock_door"), "v0.8.4 restore resets doors to defaults")

	_cleanup_slot(slot)
	print("ROUTES failures ", failures)
	await finish_test(int(failures > 0))
