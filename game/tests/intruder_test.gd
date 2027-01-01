extends "res://tests/lab_test.gd"

const Mind := preload("res://intruder_mind.gd")

func run():
	preload("res://api_settings.gd").loaded = true
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	await start_at(lab.DOCK * Vector3(0, 0, 12), PI)
	tap(KEY_F8)
	await ticks(120)
	var b = lab.breach
	check(b != null and b.attackers.size() == 3, "Three breach intruders spawned")
	if b == null:
		print("INTRUDER failures ", failures)
		await finish_test(1)
		return
	check(not b.attacker_meshes.is_empty(), "breach_attacker GLB meshes loaded")
	var kinds := []
	for alien in b.attackers:
		kinds.append(b.attackers[alien].mind.archetype)
	kinds.sort()
	check(kinds == ["flanker", "marksman", "prowler"], "Three distinct intruder archetypes spawned")

	# 2. Finite vision / stealth: pilot behind facing-away alien with wall blocking front cone
	var stealth_alien := Node3D.new()
	b.add_child(stealth_alien)
	stealth_alien.position = Vector3(0.0, 2.0, 0.0)
	stealth_alien.rotation.y = 0.0
	var blocker := StaticBody3D.new()
	var bshape := CollisionShape3D.new()
	bshape.shape = BoxShape3D.new()
	bshape.shape.size = Vector3(14.0, 5.0, 0.5)
	blocker.add_child(bshape)
	b.add_child(blocker)
	blocker.position = Vector3(0.0, 2.5, -2.0)
	pilot.position = lab.DOCK * Vector3(0.0, 0.0, 8.0)
	await physics_frame
	var ai = Mind.new("prowler", 2)
	ai.decide(b, stealth_alien, b.elapsed)
	check(ai.target == null and ai.action != "engage", "Hidden pilot behind intruder is not engaged")

	# 3. Sound investigation: gunshot out of sight triggers investigate and moves toward origin
	b.elapsed += 0.25
	ai.hear(Vector3(0.0, 1.5, 8.0), 24.0, "shot", b.elapsed, stealth_alien.position)
	ai.decide(b, stealth_alien, b.elapsed)
	check(ai.action == "investigate", "Gunshot triggers investigate (%s)" % ai.action)
	var start_dist := stealth_alien.position.distance_to(Vector3(0.0, 1.5, 8.0))
	for i in 15:
		ai.step(b, stealth_alien, 0.05, 0)
	check(stealth_alien.position.distance_to(Vector3(0.0, 1.5, 8.0)) < start_dist - 0.5, "Investigating intruder moves toward sound origin")

	# 4. Flank / search without wall-tracking when LOS breaks
	blocker.queue_free()
	await physics_frame
	lab.equip(0)
	stealth_alien.position = Vector3(0.0, 2.0, 0.0)
	stealth_alien.rotation.y = PI
	pilot.position = lab.DOCK * Vector3(0.0, 0.0, 8.0)
	await physics_frame
	b.elapsed += 0.25
	ai.decide(b, stealth_alien, b.elapsed)
	check(ai.target == pilot and ai.action == "engage", "Exposed pilot in front cone is engaged (%s)" % ai.action)
	var seen_pos: Vector3 = ai.last_seen_pos
	var cover := StaticBody3D.new()
	var cshape := CollisionShape3D.new()
	cshape.shape = BoxShape3D.new()
	cshape.shape.size = Vector3(12.0, 5.0, 0.5)
	cover.add_child(cshape)
	b.add_child(cover)
	cover.position = Vector3(0.0, 2.5, 4.0)
	pilot.position = lab.DOCK * Vector3(4.5, 0.0, 8.0)
	await physics_frame
	b.elapsed += 0.25
	ai.decide(b, stealth_alien, b.elapsed)
	check(ai.target == null and ai.action in ["flank", "search"], "Breaking LOS triggers flank or search (%s)" % ai.action)
	check(ai.last_seen_pos.distance_to(seen_pos) < 0.05, "Intruder tracks last seen position, not hidden pilot")
	cover.queue_free()
	stealth_alien.queue_free()
	await physics_frame

	# 5. Damage evasion: hit from behind triggers evade toward incoming bearing
	var evade_alien := Node3D.new()
	b.add_child(evade_alien)
	evade_alien.position = Vector3(0.0, 2.0, -6.0)
	evade_alien.rotation.y = 0.0
	var eai = Mind.new("flanker", 0)
	eai.on_damaged(Vector3(0.0, 0.0, -1.0), b.elapsed, evade_alien.position)
	eai.decide(b, evade_alien, b.elapsed)
	check(eai.action == "evade", "Damage from behind triggers evade (%s)" % eai.action)
	check(eai.last_heard_pos.z > evade_alien.position.z, "Damage records incoming back-bearing sector")
	evade_alien.queue_free()

	# 6. Gravity disruption triggers hover wobble
	lab.set_gravity(3)
	b.update(0.016)
	var wobbling := true
	for alien in b.attackers:
		if b.attackers[alien].mind.hover_wobble <= 0.0:
			wobbling = false
	check(wobbling, "Gravity transition triggers hover wobble on intruders")

	# 7. F4 readout includes resident responses and intruder archetypes
	lab.set_gravity(0)
	tap(KEY_F4)
	await ticks(3)
	for token in ["Pip", "Anya", "stress", "flanker", "marksman", "prowler"]:
		check(token in lab.hud.text, "F4 readout includes " + token)

	print("INTRUDER failures ", failures)
	await finish_test(int(failures > 0))
