extends "res://tests/lab_test.gd"

func add_test_alien(raid, at: Vector3) -> StaticBody3D:
	var alien := StaticBody3D.new()
	alien.collision_layer = 2
	alien.collision_mask = 0
	raid.add_child(alien)
	alien.global_position = at
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = .63
	alien.add_child(shape)
	var eye := Node3D.new()
	alien.add_child(eye)
	var mind = preload("res://intruder_mind.gd").new("flanker", 0)
	raid.attackers[alien] = {"hp":4,"index":0,"fire":999.0,"mind":mind,"eye":eye}
	return alien

func run():
	preload("res://api_settings.gd").loaded = true
	lab = load("res://atrium.tscn").instantiate()
	root.add_child(lab)
	pilot = lab.pilot
	await start_at(lab.DOCK * Vector3(0.0, 0.0, 12.0), PI)
	lab.set_gravity(0)
	check(lab.terminal.health_hud.RANGE_M >= 12.0, "Resident HP tags reach beyond the old 6 m cutoff")
	var drill_clock: float = lab.drill.clock
	await ticks(2)
	check(is_equal_approx(lab.drill.clock, drill_clock), "Cargo drill stops ticking in the Atrium")

	# A hit near Anya's head must land even though it misses the old torso sphere.
	var anya: Node3D = lab.residents.actors[1]
	var origin: Vector3 = lab.head.global_position
	var target := origin + Vector3.RIGHT * 5.0
	var old_anya: Transform3D = anya.global_transform
	var old_pip: Transform3D = lab.residents.actors[0].global_transform
	var old_skitter: Transform3D = lab.residents.actors[2].global_transform
	lab.residents.actors[0].global_position = origin + Vector3(0, 15, 0)
	lab.residents.actors[2].global_position = origin + Vector3(0, 15, 4)
	anya.global_position = target - Vector3.UP * 1.35
	lab.slot = 0
	var hp_before: float = lab.vitality.health(anya)
	var vel_before: Vector3 = lab.residents.phys[1].vel
	var shot: Dictionary = lab.resolve_resident_shot({}, Vector3.RIGHT)
	check(shot.get("actor") == anya and lab.vitality.health(anya) < hp_before, "Multi-sphere hit volume catches Anya's upper body")
	check(lab.residents.phys[1].vel.distance_to(vel_before) > 0.10, "Rifle impulse moves a full-size resident proportionally to J/m")
	check(lab.residents.disposition(anya).last_threat_kind == "shot", "Resident disposition remembers a direct shot")
	check(lab.residents.disposition(anya).last_threat_at == lab.residents.clock, "Shot awareness stores resident-clock time")
	anya.global_transform = old_anya
	lab.residents.actors[0].global_transform = old_pip
	lab.residents.actors[2].global_transform = old_skitter
	var garden = lab.get_node("WindowGarden")
	var keeper_group = garden.keepers
	var keeper = keeper_group.keepers[0]
	var keeper_old: Transform3D = keeper.actor.global_transform
	var keeper_others := {}
	for other in keeper_group.keepers:
		if other==keeper:
			continue
		keeper_others[other] = other.actor.global_transform
		other.actor.global_position = origin + Vector3(0, 20, 0)
	for resident in lab.residents.actors:
		resident.global_position = origin + Vector3(0, 18, 0)
	keeper.actor.global_position = target - Vector3.UP * 0.18
	lab.slot = 0
	var keeper_hp_before: float = lab.vitality.health(keeper.actor)
	var keeper_vel_before: Vector3 = keeper.phys.vel
	var keeper_shot: Dictionary = lab.resolve_resident_shot({}, Vector3.RIGHT)
	check(keeper_shot.get("actor") == keeper.actor and lab.vitality.health(keeper.actor) < keeper_hp_before, "Garden Keeper receives resident shot damage")
	check(keeper.phys.vel.distance_to(keeper_vel_before) > 0.45, "Garden Keeper receives physical shot impulse proportional to J/m")
	keeper.actor.global_transform = keeper_old
	for other in keeper_others:
		other.actor.global_transform = keeper_others[other]

	# During a breach, an alien in front wins over a resident farther down the ray.
	lab.toggle_breach()
	var raid = lab.breach
	var ray_start: Vector3 = lab.head.global_position
	var world_dir := Vector3.RIGHT
	anya.global_position = ray_start + world_dir * 6.0 - Vector3.UP * 1.35
	var alien := add_test_alien(raid, ray_start + world_dir * 4.0)
	var local_dir: Vector3 = raid.global_basis.inverse() * world_dir
	var anya_before: float = lab.vitality.health(anya)
	lab.slot = 0
	lab.atrium_shot({"collider":alien,"position":alien.global_position,"normal":-world_dir}, world_dir)
	check(is_equal_approx(float(raid.attackers[alien].hp), 2.0), "Closest alien receives the rifle hit")
	check(is_equal_approx(lab.vitality.health(anya), anya_before), "Resident behind the alien does not absorb the shot")
	check(raid.attackers[alien].mind.hurt_dir.distance_to(-local_dir.normalized()) < 0.001, "Alien damage direction is converted into Atrium coordinates")

	# Bolts remain alive in the East Wing, and a live breach keeps its firing route past Dock 01.
	var bolt := Node3D.new()
	raid.add_child(bolt)
	bolt.position = Vector3(40.0, 5.5, 8.0)
	raid.bolts[bolt] = Vector3.RIGHT * 10.0
	raid.update(0.01)
	check(raid.bolts.has(bolt), "Plasma bolt survives inside East Wing station bounds")
	var prop_alien := add_test_alien(raid, raid.to_global(Vector3(-4.5, 1.5, -9.0)))
	var prop := RigidBody3D.new()
	prop.mass = 10.0
	root.add_child(prop)
	prop.global_position = raid.to_global(Vector3(-2.5, 1.5, -9.0))
	prop.linear_velocity = raid.global_basis * Vector3.RIGHT * 10.0
	lab.props.append(prop)
	raid.prop_positions[prop] = Vector3(-6.5, 1.5, -9.0)
	raid.check_prop_impacts()
	check(prop_alien.position.x > -4.5, "Fast prop knockback uses Atrium-local velocity direction")
	check(float(raid.attackers[prop_alien].hp) < 4.0, "Fast prop impact damages the alien")
	lab.props.erase(prop)
	prop.queue_free()
	lab.set_physics_process(false)
	var blocked_alien := add_test_alien(raid, raid.to_global(Vector3(4.5, 1.5, 0.0)))
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	raid.add_child(wall)
	wall.position = Vector3(5.05, 1.5, 0.0)
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(0.1, 2.0, 2.0)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	var blocked_prop := RigidBody3D.new()
	blocked_prop.mass = 10.0
	root.add_child(blocked_prop)
	blocked_prop.global_position = raid.to_global(Vector3(6.0, 1.5, 0.0))
	blocked_prop.linear_velocity = raid.global_basis * Vector3.RIGHT * 10.0
	lab.props.append(blocked_prop)
	await physics_frame
	raid.prop_positions[blocked_prop] = Vector3(2.0, 1.5, 0.0)
	var blocked_hp: float = raid.attackers[blocked_alien].hp
	raid.check_prop_impacts()
	check(is_equal_approx(blocked_alien.position.x, 4.5), "Wall prevents prop knockback from pushing an alien through it")
	check(float(raid.attackers[blocked_alien].hp) < blocked_hp, "Wall-blocked knockback still applies prop impact damage")
	lab.set_physics_process(true)
	lab.props.erase(blocked_prop)
	blocked_prop.queue_free()
	wall.queue_free()
	var alien_front := add_test_alien(raid, Vector3(0.0, 1.5, 15.5))
	pilot.global_position = Vector3(0.0, 0.02, 13.0)
	pilot.rotation = Vector3.ZERO
	lab.head.rotation = Vector3(0.0, PI, 0.0)
	await ticks(2)
	check(not lab.drill.counter.visible, "Drill banner stays hidden while breach crosses Dock 01")
	lab.head.look_at(alien_front.global_position)
	lab.cooldown = 0.0
	lab.fire()
	check(is_equal_approx(float(raid.attackers[alien_front].hp), 2.0), "Shots still resolve through breach after crossing Dock 01")

	lab.end_breach("Combat test complete")
	await physics_frame
	# East Wing breach rifts follow the player instead of staying in the plaza.
	pilot.global_position = lab.DOCK * Vector3(40.0, 0.02, 0.0)
	await ticks(2)
	lab.toggle_breach()
	var east_raid = lab.breach
	var east_origin: Vector3 = east_raid.to_local(pilot.global_position)
	check(east_raid.rift_positions.size() == 3, "East Wing breach creates three rifts")
	for rift in east_raid.rift_positions:
		check(rift.distance_to(east_origin) < 11.0, "Rift spawns near the current East Wing room")
	lab.end_breach("Combat test complete")
	print("COMBAT DESIGN failures ", failures)
	await finish_test(int(failures > 0))
