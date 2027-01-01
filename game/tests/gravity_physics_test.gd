extends "res://tests/lab_test.gd"

const Phys = preload("res://physics_actor.gd")

func total_water(g) -> float:
	var amount: float = g.reservoir + g.vapour
	for k in g.keepers:
		amount += k.water + k.moisture
	return amount

func up_dot(q: Quaternion) -> float:
	return (Basis(q) * Vector3.UP).dot(Vector3.UP)

func run():
	preload("res://api_settings.gd").loaded = true
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	var r = lab.residents
	var wg = lab.get_node("WindowGarden").keepers
	var initial_water := total_water(wg)

	await start_at(lab.DOCK * Vector3(1, 0, 10), PI)
	check(not lab.boots, "Atrium starts with mag-boots released")
	check(lab.props.size() >= 5, "Atrium has loose physics props")

	# 1. Grounded Earth baseline
	await ticks(15)
	for i in 3:
		check(r.phys[i].mode == Phys.Mode.GROUNDED, "Actor %d grounded on Earth" % i)
		check(up_dot(r.phys[i].tilt) > 0.999, "Actor %d upright on Earth" % i)
	for k in wg.keepers:
		check(k.phys.mode == Phys.Mode.GROUNDED, "Keeper %s grounded on Earth" % k.label)
	var live_e: String = r.directory.describe_live_state(r, "anya")
	check("Earth" in live_e and "9.81" in live_e and "grounded" in live_e, "Live state reports Earth grounded")

	# Record prop baseline positions
	var prop_starts: Array[Vector3] = []
	for p in lab.props:
		prop_starts.append(p.position)

	# 2. Start active tasks before turning gravity off
	r.start_guide(0, "anya")
	r.start_guide(1, "gallery")
	check(r.guiding and r.anya_guiding, "Pip and Anya guiding before Zero G")

	# 3. Turn gravity OFF (ZERO G)
	lab.set_gravity(3)
	await ticks(90)
	check(pilot.motion_mode == CharacterBody3D.MOTION_MODE_FLOATING and pilot.position.y > 0.25, "Player floats in Zero G (y=%.2f)" % pilot.position.y)
	var moved_props := 0
	for i in lab.props.size():
		if lab.props[i].position.distance_to(prop_starts[i]) > 0.10:
			moved_props += 1
	check(moved_props >= 3, "At least 3 Atrium props lift and drift in Zero G (%d moved)" % moved_props)
	for i in 3:
		var p = r.phys[i]
		check(p.mode == Phys.Mode.FLOATING, "Actor %d floating in Zero G" % i)
		check(p.height_above_deck(r.actors[i].position) > 0.20, "Actor %d lifted off deck in Zero G (h=%.2f)" % [i, p.height_above_deck(r.actors[i].position)])
		check(up_dot(p.tilt) < 0.985, "Actor %d tumbled in Zero G (up=%.3f)" % [i, up_dot(p.tilt)])
	for k in wg.keepers:
		check(k.phys.mode == Phys.Mode.FLOATING, "Keeper %s floating in Zero G" % k.label)
		check(k.phys.height_above_deck(k.actor.position) > 0.20, "Keeper %s lifted in Zero G" % k.label)
		check(up_dot(k.phys.tilt) < 0.985, "Keeper %s tumbled in Zero G" % k.label)
	var live_z_pip: String = r.directory.describe_live_state(r, "pip")
	var live_z_anya: String = r.directory.describe_live_state(r, "anya")
	check("Zero G" in live_z_pip and "floating" in live_z_pip, "Pip live state reports Zero G floating")
	check("Zero G" in live_z_anya and "floating" in live_z_anya, "Anya live state reports Zero G floating")
	check(absf(total_water(wg) - initial_water) < 0.00001, "Water conserved while keepers float")

	# 4. Turn gravity ON (EARTH) -> fall, recover upright, resume tasks!
	var saw_recover := [false, false, false]
	var saw_fall := [false, false, false]
	lab.set_gravity(0)
	await ticks(12)
	for i in 3:
		check(r.phys[i].mode == Phys.Mode.FALLING and r.phys[i].vel.y < -0.5, "Actor %d falls under Earth gravity (vy=%.2f)" % [i, r.phys[i].vel.y])
		saw_fall[i] = true
	for k in wg.keepers:
		check(k.phys.mode == Phys.Mode.FALLING and k.phys.vel.y < -0.5, "Keeper %s falls under Earth gravity (vy=%.2f)" % [k.label, k.phys.vel.y])

	var all_done := false
	for _t in 540:
		await ticks(1)
		var grounded_count := 0
		for i in 3:
			if r.phys[i].mode == Phys.Mode.RECOVERING:
				saw_recover[i] = true
			if r.phys[i].mode == Phys.Mode.GROUNDED:
				grounded_count += 1
			check(r.actors[i].position.y - r.phys[i].deck_offset >= -0.02, "Actor %d did not sink below deck" % i)
		var k_grounded := 0
		for k in wg.keepers:
			if k.phys.mode == Phys.Mode.GROUNDED:
				k_grounded += 1
		if grounded_count == 3 and k_grounded == wg.keepers.size():
			all_done = true
			break
	check(all_done, "All residents and keepers finished falling & self-righting")
	for i in 3:
		check(saw_recover[i], "Actor %d passed through self-righting recovery" % i)
		check(up_dot(r.phys[i].tilt) > 0.999, "Actor %d upright after recovery" % i)

	# Keepers return to lanes and water stays conserved
	for _t in 240:
		var on_lane := true
		for k in wg.keepers:
			if absf(k.actor.position.x - k.lane) > 0.05:
				on_lane = false
		if on_lane:
			break
		await ticks(1)
	for k in wg.keepers:
		check(absf(k.actor.position.x - k.lane) < 0.06, "Keeper %s returned to lane after recovery (dx=%.2f)" % [k.label, absf(k.actor.position.x - k.lane)])
	check(absf(total_water(wg) - initial_water) < 0.00001, "Water conserved after fall & recovery")

	# Task resumption check
	check(r.guiding or r.returning, "Pip resumed escort task after recovery")
	check(r.anya_guiding or r.anya_returning, "Anya resumed escort task after recovery")

	# 5. Moon vs Earth fall speed comparison
	lab.set_gravity(3)
	await ticks(50)
	var start_y_m: float = r.actors[1].position.y
	lab.set_gravity(2) # Moon 1.62 m/s^2
	await ticks(45)
	var drop_moon: float = start_y_m - r.actors[1].position.y

	lab.set_gravity(3)
	await ticks(50)
	var start_y_e: float = r.actors[1].position.y
	lab.set_gravity(0) # Earth 9.81 m/s^2
	await ticks(45)
	var drop_earth: float = start_y_e - r.actors[1].position.y
	print("FALL 45 ticks Anya moon=%.3f earth=%.3f" % [drop_moon, drop_earth])
	check(drop_earth > drop_moon + 0.15, "Earth falls significantly faster than Moon")

	# 6. Mars live state snapshot
	lab.set_gravity(1)
	var live_m: String = r.directory.describe_live_state(r, "anya")
	check("Mars" in live_m and "3.71" in live_m, "Live state reports Mars 3.71 m/s^2")

	print("GRAVITY_PHYSICS failures ", failures)
	await finish_test(int(failures > 0))
