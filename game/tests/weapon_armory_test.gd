extends "res://tests/terminal_test.gd"

const WeaponCatalog := preload("res://weapon_catalog.gd")

func _cleanup_slot(slot: String):
	var abs_slot := ProjectSettings.globalize_path(slot)
	for name in ["station-auto.save", "atrium-v1.save", "hold-v1.save", "station-auto.save.tmp", "atrium-v1.save.tmp"]:
		var f := abs_slot.path_join(name)
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(abs_slot)

func run():
	preload("res://api_settings.gd").loaded = true
	var slot := "user://armory-test-" + str(Time.get_ticks_usec())
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(slot))
	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = slot
	root.add_child(lab)
	pilot = lab.pilot
	var t = lab.terminal
	var s = lab.supplies
	await ticks(8)

	# 1. Default baseline invariants intact
	check(lab.loadout == ["rifle", "pistol", "mag_tool"], "Default starter loadout preserved")
	check(lab.ammo == [12, 8] and lab.reserve == [36, 24], "Default ammo & reserves preserved")
	check(is_equal_approx(float(lab.active_weapon_spec(0).impulse_ns), 8.0), "Rifle impulse remains 8.0 N·s")
	check(is_equal_approx(float(lab.active_weapon_spec(1).impulse_ns), 4.0), "Pistol impulse remains 4.0 N·s")

	# 2. All 12 handheld/utility GLBs load >= 1 MeshInstance3D cleanly
	for wid in WeaponCatalog.all_ids():
		lab.unlock_weapon(wid)
		var slot_idx := int(WeaponCatalog.spec(wid).slot_group)
		var ok: bool = lab.set_slot_weapon(slot_idx, wid, true)
		check(ok, "Equipped %s into slot %d" % [wid, slot_idx])
		var meshes: Array = lab._load_weapon_meshes(slot_idx)
		check(not meshes.is_empty(), "Loaded meshes for %s (%d)" % [wid, meshes.size()])

	# Reset unlocked weapons to starter set and verify Armory terminal tab UI
	lab.unlocked_weapons = WeaponCatalog.starter_unlocked()
	lab.set_slot_weapon(0, "rifle", true)
	lab.set_slot_weapon(1, "pistol", true)
	lab.set_slot_weapon(2, "mag_tool", true)
	t.open("Armory")
	await ticks(2)
	check(t.page == "Armory", "Armory tab opens cleanly")
	press(t, "Breacher Shotgun")
	await ticks(2)
	check(lab.active_weapon_id(0) == "human_shotgun", "Armory equips Breacher Shotgun into slot 0")
	press(t, "Unlock all alien salvage")
	await ticks(2)
	for aid in WeaponCatalog.alien_ids():
		check(aid in lab.unlocked_weapons, "Unlock-all grants %s" % aid)
	press(t, "Void Blade *")
	await ticks(2)
	check(lab.active_weapon_id(1) == "alien_void_blade", "Armory equips Void Blade into slot 1")
	t.close()

	# 3. Zero-G recoil comparison (T11b): railgun > shotgun > rifle > smg
	await start_at(lab.DOCK * Vector3(0.0, 0.0, 0.0), PI)
	lab.set_gravity(3)
	lab.boots = false
	pilot.velocity = Vector3.ZERO
	var speeds := {}
	for wid in ["human_railgun", "human_shotgun", "rifle", "human_smg"]:
		lab.set_slot_weapon(0, wid, true)
		lab.equip(0)
		lab.cooldown = 0.0
		pilot.velocity = Vector3.ZERO
		lab.fire()
		speeds[wid] = pilot.velocity.length()
	check(speeds["human_railgun"] > speeds["human_shotgun"] and speeds["human_shotgun"] > speeds["rifle"] and speeds["rifle"] > speeds["human_smg"],
		"Zero-G recoil ordering rail(%.3f) > shot(%.3f) > rifle(%.3f) > smg(%.3f)" % [speeds["human_railgun"], speeds["human_shotgun"], speeds["rifle"], speeds["human_smg"]])

	# 4. Shotgun pellet spread, railgun pierce, and Void Blade zero-ammo melee
	lab.set_gravity(0)
	lab.boots = true
	lab.set_slot_weapon(0, "human_shotgun", true)
	lab.equip(0)
	lab.cooldown = 0.0
	lab.fire()
	check(lab.ammo[0] == 5, "Shotgun spends 1 round per blast")

	lab.set_slot_weapon(0, "human_railgun", true)
	lab.equip(0)
	lab.cooldown = 0.0
	lab.fire()
	check(lab.ammo[0] == 3, "Railgun spends 1 round per pierce shot")

	lab.set_slot_weapon(1, "alien_void_blade", true)
	lab.equip(1)
	lab.cooldown = 0.0
	lab.fire()
	check(lab.ammo[1] == 0 and not lab.reload(), "Void Blade uses zero ammo and skips reload")

	# 5. Mag-Lock Grenade: spawns Jolt RigidBody3D, spends ammo, applies radial blast impulse
	var crate: RigidBody3D = lab.cargo[0]
	var saved_crate_pos: Vector3 = crate.global_position
	crate.global_position = lab.head.global_position + Vector3(0.0, 0.2, -2.5)
	crate.linear_velocity = Vector3.ZERO
	crate.sleeping = false
	lab.set_slot_weapon(2, "human_grenade", true)
	lab.equip(2)
	var before_g: int = int(lab.utility_ammo.get("human_grenade", 0))
	lab.cooldown = 0.0
	lab.fire()
	check(int(lab.utility_ammo.get("human_grenade", 0)) == before_g - 1, "Grenade decrements utility_ammo")
	check(lab.ordnance.active.size() == 1, "Grenade spawned in ThrowableOrdnance")
	var gren_rb: RigidBody3D = lab.ordnance.active[0].body
	gren_rb.global_position = crate.global_position + Vector3(0.0, 0.0, 1.5)
	await ticks(2)
	var pre_blast_v: float = crate.linear_velocity.length()
	lab.ordnance.detonate_all()
	await ticks(4)
	check(lab.ordnance.active.is_empty(), "Grenade cleaned up after detonation")
	check(crate.linear_velocity.length() > pre_blast_v + 0.5, "Grenade blast imparts radial impulse to crate (dv=%.2f)" % (crate.linear_velocity.length() - pre_blast_v))

	# 6. Alien Singularity Orb: pulls nearby loose crate INWARD during well phase
	crate.global_position = lab.head.global_position + Vector3(0.0, 0.4, -4.5)
	crate.linear_velocity = Vector3.ZERO
	crate.sleeping = false
	lab.set_slot_weapon(2, "alien_singularity_orb", true)
	lab.equip(2)
	lab.cooldown = 0.0
	lab.fire()
	check(lab.ordnance.active.size() == 1, "Singularity orb spawned in ThrowableOrdnance")
	var orb_entry: Dictionary = lab.ordnance.active[0]
	var orb_rb: RigidBody3D = orb_entry.body
	orb_rb.global_position = crate.global_position + Vector3(2.8, 0.0, 0.0)
	orb_rb.linear_velocity = Vector3.ZERO
	var start_dist: float = crate.global_position.distance_to(orb_rb.global_position)
	orb_entry.age = 0.25
	orb_entry.fuse = 2.0
	await ticks(30)
	var after_dist: float = crate.global_position.distance_to(orb_rb.global_position)
	check(after_dist < start_dist - 0.05, "Singularity orb pulls crate inward (%.2f -> %.2f)" % [start_dist, after_dist])
	lab.ordnance.detonate_all()
	await ticks(2)
	crate.global_position = saved_crate_pos
	crate.linear_velocity = Vector3.ZERO

	# 7. Alien defeat salvage unlocks next locked alien weapon
	lab.unlocked_weapons = WeaponCatalog.starter_unlocked()
	s.set_seed(3)
	s.on_alien_defeated(lab.DOCK * Vector3(0.0, 1.0, 0.0))
	var alien_unlocked := 0
	for aid in WeaponCatalog.alien_ids():
		if aid in lab.unlocked_weapons:
			alien_unlocked += 1
	check(alien_unlocked == 1, "Alien defeat salvages 1 locked alien weapon (%d)" % alien_unlocked)

	# 8. Checkpoint saves & restores custom loadout, unlocked_weapons, and utility_ammo
	lab.set_slot_weapon(0, "alien_shard_carbine", true)
	lab.unlock_weapon("alien_plasma_pistol")
	lab.set_slot_weapon(1, "alien_plasma_pistol", true)
	lab.set_slot_weapon(2, "human_grenade", true)
	lab.utility_ammo["human_grenade"] = 1
	lab.ammo = [11, 7]
	lab.reserve = [30, 20]
	check(lab.checkpoint.save_game(lab, false), "Custom armory checkpoint saves")
	lab.set_slot_weapon(0, "rifle", true)
	lab.set_slot_weapon(1, "pistol", true)
	lab.set_slot_weapon(2, "mag_tool", true)
	lab.utility_ammo["human_grenade"] = 3
	check(lab.checkpoint.restore_game(lab, false), "Custom armory checkpoint restores")
	check(lab.loadout == ["alien_shard_carbine", "alien_plasma_pistol", "human_grenade"], "Loadout restored accurately")
	check(lab.ammo == [11, 7] and lab.reserve == [30, 20], "Custom weapon ammo & reserves restored")
	check(int(lab.utility_ammo.get("human_grenade", -1)) == 1, "Utility ordnance ammo restored")

	lab.queue_free()
	await ticks(2)
	_cleanup_slot(slot)
	print("WEAPON_ARMORY failures ", failures)
	await finish_test(int(failures > 0))
