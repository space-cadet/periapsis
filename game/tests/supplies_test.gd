extends "res://tests/terminal_test.gd"

func _cleanup_slot(slot: String):
	var abs_slot := ProjectSettings.globalize_path(slot)
	for name in ["station-auto.save", "atrium-v1.save", "hold-v1.save", "station-auto.save.tmp", "atrium-v1.save.tmp"]:
		var f := abs_slot.path_join(name)
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(abs_slot)

func run():
	preload("res://api_settings.gd").loaded = true
	var slot := "user://supplies-test-" + str(Time.get_ticks_usec())
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(slot))
	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = slot
	root.add_child(lab)
	pilot = lab.pilot
	var s = lab.supplies
	var t = lab.terminal
	var wp = lab.world_prompt
	await ticks(10)

	# 1. Initial state & UI invariants
	check(lab.get_child(-1) == lab.touch_ui, "Touch overlay remains last child")
	check(lab.ammo == [12, 8] and lab.reserve == [36, 24], "Starting ammo and reserves")
	check(lab.medkits == 2, "Starting medkits")
	check(s.locker_stock("med_bay").medkits == 4, "Medical cabinet starts with 4")
	check(s.locker_stock("cargo_armory").rifle == 72 and s.locker_stock("cargo_armory").pistol == 48, "Cargo armory starts full")
	check(t.health_hud.PLAYER.end.y < 111, "Health HUD supply bar stays inside safe area")
	check(lab.cargo.size() == 7 and lab.props.size() == 5, "Cargo and props arrays unchanged")

	# New game spawns 3 seeded scavenger drops
	t.startup = true
	t.open("Start")
	s.set_seed(42)
	press(t, "New game")
	await ticks(4)
	check(not paused and s.drops.size() == 3, "New game spawns 3 scavenger drops")
	s.restore({})
	await ticks(2)

	# 2. Fire & finite reload
	lab.equip(0)
	for i in 4:
		lab.cooldown = 0
		lab.fire()
	check(lab.ammo[0] == 8 and lab.reserve[0] == 36, "Firing spends magazine only")
	tap(KEY_R)
	check(lab.ammo[0] == 12 and lab.reserve[0] == 32, "Reload transfers rounds from reserve")
	lab.ammo[0] = 0
	lab.reserve[0] = 0
	lab.cooldown = 0
	tap(KEY_R)
	check(lab.ammo[0] == 0 and lab.reserve[0] == 0, "Reload does not conjure empty reserve ammo")
	lab.fire()
	check(lab.ammo[0] == 0, "Firing at empty mag and reserve stays zero")

	# 3. Atrium Medical Cabinet
	await start_at(lab.DOCK * Vector3(-6.0, 0.0, 11.5), PI * 0.5)
	await ticks(4)
	check("Medical Cabinet" in wp.active_title and wp.actions.size() == 1, "Medical cabinet prompt appears")
	tap(KEY_Y)
	check(lab.medkits == 3 and s.locker_stock("med_bay").medkits == 3, "Take medkit updates player and locker")
	lab.vitality.damage(pilot, 60.0, "test")
	await ticks(4)
	check(wp.actions.size() == 2, "Treat wounds option appears when injured")
	tap(KEY_H)
	check(is_equal_approx(lab.vitality.health(pilot), 90.0) and s.locker_stock("med_bay").medkits == 2, "Treat wounds heals +50 HP and spends cabinet charge")
	tap(KEY_Y)
	check(lab.medkits == 4 and s.locker_stock("med_bay").medkits == 1, "Can carry up to MEDKIT_MAX (4)")
	tap(KEY_Y)
	check(lab.medkits == 4 and s.locker_stock("med_bay").medkits == 1, "Cap prevents wasting cabinet stock")

	# 4. Cargo Bay Armory via Android touch button
	lab.reserve[1] = 10
	await start_at(Vector3(-6.4, 0.0, 9.0), PI * 0.5)
	await ticks(4)
	check("Cargo Armory" in wp.active_title and wp.actions.size() == 1, "Cargo armory prompt appears")
	touch(wp.choices.get_child(0).get_global_rect().get_center())
	await ticks(2)
	check(lab.reserve == [60, 40], "Touch resupply fills reserves to cap")
	check(s.locker_stock("cargo_armory").rifle == 12 and s.locker_stock("cargo_armory").pistol == 18, "Armory stock decremented accurately")

	# 5. Random drops: full-cap protection, walk-over auto-pickup, Zero-G float + Y prompt, combat drops & cap
	s.spawn_drop("rifle_ammo", pilot.global_position + Vector3(0, 0.5, 0))
	await ticks(6)
	check(s.drops.size() == 1 and lab.reserve[0] == 60, "Full-cap drop is not wasted on walk-over")
	s._remove_drop_at(0)
	await ticks(2)

	lab.reserve[0] = 40
	s.spawn_drop("rifle_ammo", pilot.global_position + Vector3(0, 0.5, 0))
	await ticks(6)
	check(lab.reserve[0] == 52 and s.drops.is_empty(), "Walk-over auto-pickup collects ammo drop")

	# Zero-G float & Y prompt pickup
	await start_at(lab.DOCK * Vector3(0.0, 0.0, 0.0), PI)
	lab.medkits = 2
	lab.set_gravity(0)
	lab.boots = true
	var med_drop: RigidBody3D = s.spawn_drop("medkit", pilot.global_position + Vector3(0.0, 0.18, -1.8))
	await ticks(35)
	var drop_y: float = med_drop.global_position.y
	lab.set_gravity(3)
	await ticks(60)
	check(med_drop.global_position.y > drop_y + 0.10, "Supply drop floats upward in Zero G (dy=%.2f)" % (med_drop.global_position.y - drop_y))
	# Ensure drop is within prompt reach (<= 2.4 m) and outside auto-pickup (1.15 m) if still present
	if s.drops.size() == 1:
		var dist: float = lab.head.global_position.distance_to(med_drop.global_position)
		if dist > 2.4:
			med_drop.global_position = lab.head.global_position + Vector3(0, 0, -1.7)
			await ticks(3)
		check("Medkit" in wp.active_title, "Medkit drop prompt appears in Zero G")
		tap(KEY_Y)
	check(lab.medkits == 3 and s.drops.is_empty(), "Picked up floating medkit drop")
	lab.set_gravity(0)

	# Combat drop chance & MAX_DROPS cap
	s.set_seed(7)
	for i in 30:
		s.on_alien_defeated(lab.DOCK * Vector3(0.0, 1.5, 0.0))
	check(s.drops.size() == s.MAX_DROPS, "Combat drops spawn and respect MAX_DROPS cap (%d)" % s.drops.size())

	# 6. Passive locker restock timer
	s.lockers["med_bay"].stock.medkits = 2
	s.lockers["med_bay"].stock.restock_timer = 179.9
	s.lockers["cargo_armory"].stock.rifle = 12
	s.lockers["cargo_armory"].stock.pistol = 16
	s.lockers["cargo_armory"].stock.restock_timer = 179.9
	s._physics_process(0.2)
	check(s.locker_stock("med_bay").medkits == 3, "Medical cabinet passively restocks +1 after 180s")
	check(s.locker_stock("cargo_armory").rifle == 24 and s.locker_stock("cargo_armory").pistol == 24, "Cargo armory passively restocks +12/+8 after 180s")

	# 7. Save / Restore & v0.8.2 backward compatibility
	s.restore({})
	lab.ammo = [5, 3]
	lab.reserve = [19, 11]
	lab.medkits = 1
	s.lockers["med_bay"].stock.medkits = 2
	s.lockers["cargo_armory"].stock.rifle = 30
	s.lockers["cargo_armory"].stock.pistol = 20
	var saved_drop: RigidBody3D = s.spawn_drop("pistol_ammo", lab.DOCK * Vector3(3.0, 0.25, 2.0))
	await ticks(3)
	var drop_origin: Vector3 = saved_drop.transform.origin
	lab.station.live = true
	lab.station.save()
	lab.queue_free()
	await ticks(3)

	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = slot
	root.add_child(lab)
	pilot = lab.pilot
	s = lab.supplies
	t = lab.terminal
	t.startup = true
	t.open("Start")
	press(t, "Continue")
	await ticks(3)
	check(lab.ammo == [5, 3] and lab.reserve == [19, 11] and lab.medkits == 1, "Ammo, reserve, and medkits restored")
	check(s.locker_stock("med_bay").medkits == 2, "Medical cabinet stock restored")
	check(s.locker_stock("cargo_armory").rifle == 30 and s.locker_stock("cargo_armory").pistol == 20, "Cargo armory stock restored")
	check(s.drops.size() == 1 and s.drops[0].kind == "pistol_ammo", "Active supply drop restored")
	if s.drops.size() == 1:
		check(s.drops[0].body.transform.origin.distance_to(drop_origin) < 0.15, "Supply drop transform restored")

	# Simulate v0.8.2 save (missing reserve & station.supplies)
	var old = FileAccess.open(lab.checkpoint.filename(lab, true), FileAccess.READ).get_var(false)
	old.erase("reserve")
	old.station.erase("supplies")
	var legacy := FileAccess.open(lab.checkpoint.filename(lab, false), FileAccess.WRITE)
	legacy.store_var(old)
	legacy.close()
	check(lab.checkpoint.restore_game(lab, false), "v0.8.2 save without reserve/supplies accepted")
	check(lab.reserve == [36, 24], "v0.8.2 restore defaults reserves to [36, 24]")
	check(s.locker_stock("med_bay").medkits == 4 and s.locker_stock("cargo_armory").rifle == 72 and s.drops.is_empty(), "v0.8.2 restore resets lockers and drops")

	# 8. Dock recovery soft-lock protection
	lab.ammo = [0, 0]
	lab.reserve = [0, 0]
	lab.vitality.damage(pilot, 100.0, "test")
	await process_frame
	await process_frame
	check(paused and t.page == "Recovery", "Recovery screen shown when downed")
	press(t, "Recover at dock")
	await ticks(2)
	check(not paused and lab.vitality.health(pilot) == 100.0, "Recovered at dock with full HP")
	check(lab.ammo[1] == 8, "Emergency pistol magazine issued when completely empty")

	_cleanup_slot(slot)
	print("SUPPLIES failures ", failures)
	await finish_test(int(failures > 0))
