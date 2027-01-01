extends "res://tests/game_test_tree.gd"

var failures := 0

func check(ok: bool, msg: String):
	if not ok:
		failures += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)
	else:
		print("OK: " + msg)

func ticks(n: int):
	for _i in n:
		await physics_frame

func _init():
	call_deferred("_run")

func _run():
	var engine := str(ProjectSettings.get_setting("physics/3d/physics_engine"))
	check(engine == "Jolt Physics", "physics_engine is Jolt Physics (got '%s')" % engine)

	var atrium = load("res://atrium.tscn").instantiate()
	root.add_child(atrium)
	await process_frame
	await ticks(15)

	check(atrium.cargo.size() == 7, "atrium.cargo.size() == 7 intact (got %d)" % atrium.cargo.size())

	var chamber = atrium.physics_chamber
	check(chamber != null and is_instance_valid(chamber), "physics_chamber mounted in atrium")
	if chamber == null:
		await finish_test(1)
		return

	var h = chamber.humanoid
	check(h != null and is_instance_valid(h), "ActiveHumanoid mounted in chamber")
	if h == null:
		await finish_test(1)
		return
	check(h.parts.size() == 16 and h.joints.size() == 15, "16 rigid bodies + 15 anatomical joints (got %d parts, %d joints)" % [h.parts.size(), h.joints.size()])
	check(h.rig != null and h.rig.get_bone_count() == 53, "53-bone MPFB2 Skeleton3D bound to active humanoid")
	var finite_ok := true
	if h.rig != null:
		for bi in h.rig.get_bone_count():
			var o: Vector3 = h.rig.get_bone_global_pose(bi).origin
			if not is_finite(o.x) or not is_finite(o.y) or not is_finite(o.z):
				finite_ok = false
				break
	check(finite_ok, "All 53 MPFB2 bone global poses are finite (no NaN/explosion)")

	# Verify chamber doorway has clear mask-1 LOS from Research Lab (x=46.5) into Chamber (x=52.0)
	var space: PhysicsDirectSpaceState3D = atrium.get_world_3d().direct_space_state
	var door_from: Vector3 = chamber.to_global(Vector3(46.5, 1.5, -5.5))
	var door_to: Vector3 = chamber.to_global(Vector3(52.0, 1.5, -5.5))
	var q_door := PhysicsRayQueryParameters3D.create(door_from, door_to, 1, [atrium.pilot.get_rid()])
	var hit_door := space.intersect_ray(q_door)
	check(hit_door.is_empty(), "Doorway LOS clear at x=48, z=-5.5, y=1.5 (hit=%s)" % str(hit_door.get("collider", "")))

	var Rooms := preload("res://station_rooms.gd")
	var chamber_pt: Vector3 = chamber.to_global(Vector3(55.0, 1.5, -2.0))
	var atrium_pt: Vector3 = atrium.DOCK * Vector3(0.0, 1.5, 0.0)
	check(Rooms.room_at(chamber_pt, atrium.DOCK) == "chamber", "room_at reports 'chamber' past x=48")

	# Test 1: Newton's 3rd law — launch 32 kg Heavy Locker into 100% active humanoid chest
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(0) # IDLE
	chamber.reset_chamber()
	await ticks(25)

	h = chamber.humanoid
	var locker: RigidBody3D = chamber.cargo_bodies[1]
	var torso: RigidBody3D = h.chest
	var launch_origin: Vector3 = torso.global_position - chamber.global_basis.x * 2.2
	var launch_dir: Vector3 = (torso.global_position - launch_origin).normalized()
	locker.global_position = launch_origin
	locker.linear_velocity = launch_dir * 7.5
	locker.angular_velocity = Vector3.ZERO
	var pre_speed := locker.linear_velocity.length()
	var max_torso_speed := 0.0
	var collided := false
	for _i in 65:
		await physics_frame
		var ts := torso.linear_velocity.length()
		if ts > max_torso_speed:
			max_torso_speed = ts
		if locker.linear_velocity.length() < pre_speed - 0.6 and ts > 0.3:
			collided = true
			break
	check(max_torso_speed > 0.3, "Active humanoid received momentum from 32kg locker (max chest speed=%.2f m/s)" % max_torso_speed)
	check(collided, "Locker slowed/deflected on impact with humanoid (post=%.2f vs pre=%.2f)" % [locker.linear_velocity.length(), pre_speed])

	# Test 2: Muscle authority 0% causes 16-body humanoid to collapse under Earth gravity
	chamber.chamber_gravity = 0
	chamber.set_humanoid_motion(0)
	chamber.reset_chamber()
	await ticks(30)
	h = chamber.humanoid
	var stand_chest_y := float(chamber.to_local(h.chest.global_position).y)
	var stand_pelvis_y := float(chamber.to_local(h.pelvis.global_position).y)
	chamber.set_muscle_authority(0.0)
	h.chest.apply_central_impulse(chamber.global_basis * Vector3(24.0, 0.0, 10.0))
	await ticks(180)
	var limp_chest_y := float(chamber.to_local(h.chest.global_position).y)
	check(stand_chest_y > 0.90 and limp_chest_y < 0.70, "Humanoid collapses when muscle=0%% (stand_y=%.2f -> limp_y=%.2f)" % [stand_chest_y, limp_chest_y])

	# Test 3: Motion modes (WALK, CROUCH, WAVE) driven by real forces & torques
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(1) # WALK
	chamber.reset_chamber()
	await ticks(15)
	h = chamber.humanoid
	var walk_start := Vector3(h.pelvis.global_position.x, 0.0, h.pelvis.global_position.z)
	await ticks(180)
	var walk_end := Vector3(h.pelvis.global_position.x, 0.0, h.pelvis.global_position.z)
	var walk_dist := walk_start.distance_to(walk_end)
	check(walk_dist > 0.35, "WALK mode physically propels humanoid (dist=%.2f m)" % walk_dist)

	chamber.set_humanoid_motion(3) # CROUCH
	await ticks(110)
	var crouch_pelvis_y := float(chamber.to_local(h.pelvis.global_position).y)
	check(crouch_pelvis_y < stand_pelvis_y - 0.15, "CROUCH lowers pelvis height (stand=%.2f -> crouch=%.2f)" % [stand_pelvis_y, crouch_pelvis_y])

	chamber.set_humanoid_motion(2) # WAVE
	chamber.reset_chamber()
	await ticks(120)
	h = chamber.humanoid
	var hand_r_y := float(chamber.to_local(h.hand_r.global_position).y)
	var wave_pelvis_y := float(chamber.to_local(h.pelvis.global_position).y)
	check(hand_r_y > wave_pelvis_y + 0.30, "WAVE raises right hand above pelvis (hand_r=%.2f vs pelvis=%.2f)" % [hand_r_y, wave_pelvis_y])

	# Test 4: Crate impact knocks and spins thruster drone, then RCS recovers toward hover height
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(0)
	chamber.drone_thrusters_on = true
	chamber.reset_chamber()
	await ticks(30)
	var drone: RigidBody3D = chamber.drone_body
	var crate: RigidBody3D = chamber.cargo_bodies[0]
	var drone_home_local: Vector3 = chamber.DRONE_HOME
	crate.global_position = drone.global_position - chamber.global_basis.x * 1.45 + Vector3(0.0, 0.28, 0.16)
	crate.linear_velocity = chamber.global_basis.x * 14.0
	crate.angular_velocity = Vector3.ZERO
	var max_drone_ang := 0.0
	var max_drone_disp := 0.0
	for _i in 65:
		await physics_frame
		max_drone_ang = maxf(max_drone_ang, drone.angular_velocity.length())
		max_drone_disp = maxf(max_drone_disp, chamber.to_local(drone.global_position).distance_to(drone_home_local))
	check(max_drone_ang > 0.2, "Drone spins from off-axis crate hit (max ang_vel=%.2f rad/s)" % max_drone_ang)
	check(max_drone_disp > 0.15, "Drone displaced from hover by crate hit (max disp=%.2f m)" % max_drone_disp)
	await ticks(240)
	var recovered_err := absf(chamber.to_local(drone.global_position).y - drone_home_local.y)
	check(recovered_err < 0.35, "Drone RCS recovers toward hover height (y err=%.2f m)" % recovered_err)

	# Test 5: Real player box throw (55 N·s on 8 kg crate = 6.875 m/s) knocks down/staggers 100% active humanoid
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(0)
	chamber.reset_chamber()
	await ticks(25)
	h = chamber.humanoid
	var box8: RigidBody3D = chamber.cargo_bodies[0]
	var chest_start: Vector3 = h.chest.global_position
	var box_dir: Vector3 = chamber.global_basis.x
	box8.global_position = chest_start - box_dir * 1.8
	box8.linear_velocity = box_dir * (55.0 / box8.mass)
	box8.angular_velocity = Vector3.ZERO
	var max_disp := 0.0
	var max_stun := 0.0
	var min_chest_y := 99.0
	for _i in 90:
		await physics_frame
		max_disp = maxf(max_disp, Vector2(h.chest.global_position.x - chest_start.x, h.chest.global_position.z - chest_start.z).length())
		max_stun = maxf(max_stun, h.stun_timer)
		min_chest_y = minf(min_chest_y, float(chamber.to_local(h.chest.global_position).y))
	check(max_stun > 0.0 or max_disp > 0.45 or min_chest_y < 1.05, "8kg box thrown at 55 N·s staggers/knocks down active humanoid (stun=%.2fs disp=%.2fm min_y=%.2fm)" % [max_stun, max_disp, min_chest_y])

	# Test 6: Grab, lift, and throw chamber humanoid by chest AND by upperarm_r
	for part_name in ["chest", "upperarm_r"]:
		chamber.chamber_gravity = 0
		chamber.set_muscle_authority(1.0)
		chamber.set_humanoid_motion(0)
		chamber.reset_chamber()
		await ticks(25)
		h = chamber.humanoid
		var grab_part: RigidBody3D = h.get(part_name)
		var pelvis_start_y := float(chamber.to_local(h.pelvis.global_position).y)
		# Place pilot 2.0 m in front of the target part looking directly at it
		var stand_pos: Vector3 = grab_part.global_position - chamber.global_basis.x * 2.0
		atrium.pilot.global_position = Vector3(stand_pos.x, atrium.pilot.global_position.y, stand_pos.z)
		atrium.pilot.look_at(Vector3(grab_part.global_position.x, atrium.pilot.global_position.y, grab_part.global_position.z), Vector3.UP)
		atrium.head.look_at(grab_part.global_position, Vector3.UP)
		atrium.held = null
		atrium.grab()
		var grabbed_ok: bool = (atrium.held != null and h.parts.has(atrium.held))
		# Raise aim upward to lift the entire 72.6 kg humanoid off the floor
		atrium.head.rotation.x = 0.55
		await ticks(60)
		var lifted_y := float(chamber.to_local(h.pelvis.global_position).y)
		check(grabbed_ok and h.is_held, "Grabbed chamber humanoid via %s (is_held=%s)" % [part_name, str(h.is_held)])
		check(lifted_y > pelvis_start_y + 0.35, "Lifting %s raises pelvis off floor (%.2f -> %.2f m)" % [part_name, pelvis_start_y, lifted_y])
		# Throw via fire()
		atrium.cooldown = 0.0
		atrium.fire()
		await ticks(3)
		var throw_spd: float = h.pelvis.linear_velocity.length()
		check(throw_spd > 2.0, "Throwing grabbed humanoid (%s) launches body (speed=%.2f m/s)" % [part_name, throw_spd])

	# Test 7: Whole-station solid collision (NO ghosting!) against Anya, Skitter, and Dew
	var res = atrium.residents
	var wg = atrium.get_node_or_null("WindowGarden")
	var keepers = wg.get("keepers") if wg != null else null
	var test_targets: Array = [
		{"name": "Anya", "actor": res.actors[1], "phys": res.phys[1], "y_off": 0.90, "crate": atrium.cargo[0], "dist": 1.6, "dir": Vector3(0.0, 0.0, 1.0)},
		{"name": "Skitter", "actor": res.actors[2], "phys": res.phys[2], "y_off": 0.35, "crate": atrium.props[2], "dist": 1.4, "dir": Vector3(0.0, 0.0, 1.0)},
	]
	if keepers != null and keepers.keepers.size() > 0:
		test_targets.append({"name": "Dew", "actor": keepers.keepers[0].actor, "phys": keepers.keepers[0].phys, "y_off": 0.32, "crate": atrium.props[4], "dist": 1.2, "dir": Vector3(0.0, 0.0, 1.0)})
	for t in test_targets:
		var actor: Node3D = t.actor
		var p = t.phys
		var c: RigidBody3D = t.crate
		p.reset_grounded(actor.position, 0)
		var start_pos: Vector3 = actor.global_position
		var hit_aim: Vector3 = start_pos + Vector3.UP * float(t.y_off)
		var from_pos: Vector3 = hit_aim + (t.dir as Vector3) * float(t.dist)
		c.sleeping = false
		c.global_position = from_pos
		c.linear_velocity = (hit_aim - from_pos).normalized() * 6.5
		c.angular_velocity = Vector3.ZERO
		var pre_v := c.linear_velocity.length()
		var hit_detected := false
		var post_v := pre_v
		for _i in 60:
			await physics_frame
			var cur_v := c.linear_velocity.length()
			if p.mode != 0:
				hit_detected = true
				post_v = cur_v
				break
		if not hit_detected:
			print("  MISS %s: actor=%s crate=%s cols=%s" % [t.name, str(actor.global_position), str(c.global_position), str(c.get_colliding_bodies())])
		check(hit_detected, "Station crate hits %s (mode=%d disp=%.2fm v=%.2f->%.2f)" % [t.name, p.mode, actor.global_position.distance_to(start_pos), pre_v, post_v])

	# Test 8: Grabbing Anya via unified held RigidBody3D yields AI steering, moves with pilot aim, and throws cleanly
	# Clear Test 7 crate out of the grab sightline now that Anya recoils cleanly away from it
	atrium.cargo[0].global_position = Vector3(0.0, 0.55, 6.0)
	atrium.cargo[0].linear_velocity = Vector3.ZERO
	atrium.cargo[0].angular_velocity = Vector3.ZERO
	var anya: Node3D = res.actors[1]
	res.phys[1].reset_grounded(anya.position, 0)
	atrium.held = null
	atrium.pilot.global_position = anya.global_position + Vector3(0.0, 0.0, 2.0)
	atrium.pilot.look_at(anya.global_position, Vector3.UP)
	atrium.head.look_at(anya.global_position + Vector3.UP * 0.9, Vector3.UP)
	await ticks(3)
	atrium.grab()
	check(atrium.held == anya, "Grabbed Anya via unified held RigidBody3D in Atrium")
	var anya_start := anya.global_position
	# Swing aim 90 deg right so held target moves far from AI patrol spot
	atrium.pilot.rotation.y += 1.2
	atrium.head.rotation.x = 0.25
	await ticks(40)
	var moved_dist := anya.global_position.distance_to(anya_start)
	check(moved_dist > 0.8, "Anya yields AI and follows grab target (moved=%.2f m)" % moved_dist)
	atrium.cooldown = 0.0
	atrium.fire()
	await ticks(4)
	check(atrium.held == null and res.phys[1].vel.length() > 1.2, "Throwing Anya launches her (vel=%.2f m/s)" % res.phys[1].vel.length())

	# Test 9: Local ZERO G isolates chamber gravity from atrium and lifts specimens
	chamber.chamber_gravity = 3
	await ticks(10)
	check(atrium.gravity_index_at(chamber_pt) == 3, "Chamber gravity_index_at == 3 in ZERO G")
	check(atrium.gravity_index_at(atrium_pt) == 0, "Atrium stays at gravity_index_at == 0 while chamber is ZERO G")
	var start_crate_y := float(chamber.to_local(chamber.cargo_bodies[0].global_position).y)
	await ticks(90)
	var float_crate_y := float(chamber.to_local(chamber.cargo_bodies[0].global_position).y)
	check(float_crate_y > start_crate_y + 0.05, "Chamber specimen lifts/floats in ZERO G (%.2f -> %.2f)" % [start_crate_y, float_crate_y])

	# Test 10: Sequential motion transitions WITHOUT reset_chamber() — verify rigidity & stability
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(0)
	chamber.reset_chamber()
	await ticks(30)
	h = chamber.humanoid
	var seq := [
		{"mode": 0, "name": "IDLE", "ticks": 60},
		{"mode": 1, "name": "WALK", "ticks": 90},
		{"mode": 2, "name": "WAVE", "ticks": 85},
		{"mode": 3, "name": "CROUCH", "ticks": 120},
		{"mode": 4, "name": "GUARD", "ticks": 80},
		{"mode": 0, "name": "IDLE2", "ticks": 80},
		{"mode": 3, "name": "CROUCH2", "ticks": 120},
		{"mode": 0, "name": "STAND_UP", "ticks": 90},
	]
	var max_stand_pelvis := 0.0
	var trans_ok := true
	for st in seq:
		chamber.set_humanoid_motion(int(st.mode))
		for _i in int(st.ticks):
			await physics_frame
			var py_step := float(chamber.to_local(h.pelvis.global_position).y)
			if str(st.name) == "STAND_UP":
				max_stand_pelvis = maxf(max_stand_pelvis, py_step)
		var p_up: float = h.pelvis.global_basis.y.dot(Vector3.UP)
		var c_up: float = h.chest.global_basis.y.dot(Vector3.UP)
		var py: float = float(chamber.to_local(h.pelvis.global_position).y)
		var hr_y: float = float(chamber.to_local(h.hand_r.global_position).y)
		var state_ok := (p_up > 0.78 and c_up > 0.70)
		if str(st.name).begins_with("CROUCH"):
			state_ok = state_ok and py >= 0.50 and py <= 0.76
		elif str(st.name) == "WAVE":
			state_ok = state_ok and hr_y > py + 0.30
		if not state_ok:
			trans_ok = false
		check(state_ok, "Transition -> %s stable (p_up=%.2f c_up=%.2f pelv_y=%.2f hand_r=%.2f)" % [st.name, p_up, c_up, py, hr_y])
	check(max_stand_pelvis < 1.20, "CROUCH->IDLE stand-up never rockets (max pelvis_y=%.2f m)" % max_stand_pelvis)

	# Test 11: Zero-G humanoid angular smoothness (no Nyquist buzz)
	chamber.chamber_gravity = 3
	var max_limb_w := 0.0
	for _i in 90:
		await physics_frame
		for b in h.parts:
			max_limb_w = maxf(max_limb_w, b.angular_velocity.length())
	check(max_limb_w < 3.5, "Zero-G humanoid limbs stay smooth (max ang_vel=%.2f rad/s)" % max_limb_w)

	# Test 12: Transparent MaterialBody group parity for a brand-new ad-hoc RigidBody3D
	var MatBody := preload("res://material_body.gd")
	var adhoc := RigidBody3D.new()
	var adhoc_col := CollisionShape3D.new()
	var adhoc_box := BoxShape3D.new()
	adhoc_box.size = Vector3(0.45, 0.45, 0.45)
	adhoc_col.shape = adhoc_box
	adhoc.add_child(adhoc_col)
	MatBody.configure_rigid(adhoc, MatBody.KIND_PROP, "Adhoc Cube", 5.0)
	atrium.add_child(adhoc)
	# First verify automatic Zero-G sync inside chamber without adding to any room array
	adhoc.global_position = chamber.to_global(Vector3(54.0, 2.0, -6.0))
	await ticks(5)
	check(is_zero_approx(adhoc.gravity_scale), "Ad-hoc MaterialBody auto-inherits chamber Zero G (gravity_scale=%.2f)" % adhoc.gravity_scale)
	# Then verify automatic collision + momentum exchange + local-frame direction against Anya in Atrium
	chamber.chamber_gravity = 0
	var anya_t: Node3D = res.actors[1]
	anya_t.position = Vector3(0.0, 0.0, 0.0)
	res.phys[1].reset_grounded(anya_t.position, 0)
	atrium.vitality.recover(anya_t)
	var anya_start_z: float = anya_t.global_position.z
	adhoc.sleeping = false
	adhoc.global_position = anya_t.global_position + Vector3(0.0, 0.90, 1.4)
	adhoc.linear_velocity = Vector3(0.0, 0.0, -6.5)
	adhoc.angular_velocity = Vector3.ZERO
	var adhoc_hit := false
	for _i in 60:
		await physics_frame
		if res.phys[1].mode != 0:
			adhoc_hit = true
			break
	if not adhoc_hit:
		print("  MISS adhoc: anya=%s adhoc=%s cols=%s" % [str(anya_t.global_position), str(adhoc.global_position), str(adhoc.get_colliding_bodies())])
	check(adhoc_hit, "Ad-hoc MaterialBody auto-collides & transfers momentum to Anya (mode=%d)" % res.phys[1].mode)
	await ticks(15)
	check(anya_t.global_position.z < anya_start_z - 0.05, "Ad-hoc world -Z impact moves Anya in world -Z under DOCK (%.2f -> %.2f)" % [anya_start_z, anya_t.global_position.z])
	check(atrium.vitality.health(anya_t) < 100.0, "High-speed crate impact damages Anya via vitality.damage() (hp=%.1f)" % atrium.vitality.health(anya_t))
	adhoc.queue_free()

	# Test 13: T27a parity checks (crew vitality/shots, Newton's 3rd law recoil, pilot mask & Pip HitProxy)
	var eng: Node3D = res.crew_actors[0]
	check(atrium.vitality.actor_key(eng) == "crew0", "crew_engineer vitality actor_key is 'crew0'")
	atrium.vitality.recover(eng)
	var eng_hp_before: float = atrium.vitality.health(eng)
	var eng_vel_before: Vector3 = res.crew_phys[0].vel
	atrium.slot = 0
	var eng_shot_ok: bool = atrium.apply_resident_shot(eng, eng.global_position + Vector3.UP * 1.2, Vector3.RIGHT)
	check(eng_shot_ok and atrium.vitality.health(eng) < eng_hp_before and res.crew_phys[0].vel.distance_to(eng_vel_before) > 0.08, "crew_engineer takes shot damage & J/m impulse")

	chamber.chamber_gravity = 3
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(0)
	chamber.reset_chamber()
	await ticks(15)
	h = chamber.humanoid
	var stand_r: Vector3 = h.chest.global_position - chamber.global_basis.x * 2.0
	atrium.boots = false
	atrium.pilot.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	atrium.pilot.global_position = Vector3(stand_r.x, 0.05, stand_r.z)
	atrium.pilot.velocity = Vector3.ZERO
	atrium.pilot.look_at(Vector3(h.chest.global_position.x, atrium.pilot.global_position.y, h.chest.global_position.z), Vector3.UP)
	atrium.held = null
	await ticks(2)
	atrium.head.look_at(h.chest.global_position, Vector3.UP)
	atrium.grab()
	check(atrium.held != null and h.parts.has(atrium.held), "Test 13 grabbed ActiveHumanoid before throw recoil check")
	var v_pre_throw: Vector3 = atrium.pilot.velocity
	atrium.cooldown = 0.0
	atrium.fire()
	var dv_pilot: float = (atrium.pilot.velocity - v_pre_throw).length()
	check(absf(dv_pilot - 3.2) < 0.25, "Throwing ActiveHumanoid recoils free pilot by 320/100=3.2 m/s (got %.2f)" % dv_pilot)

	check(atrium.pilot.collision_mask == 5, "Pilot collision_mask is 5 (world + actor/prop Layer 4)")
	var pip_node: Node3D = res.actors[0]
	var pip_col_y := -999.0
	for ch in pip_node.get_children():
		if ch is CollisionShape3D:
			pip_col_y = (ch as Node3D).global_position.y
			break
	check(pip_node is RigidBody3D and pip_col_y >= 0.2 and pip_col_y <= 1.35, "Pip native RigidBody3D collider center Y sits inside chassis (got %.2f m)" % pip_col_y)

	# Test 14: T27b Dynamics Chamber v2 (implicit Jolt motors, CC0 mocap, clavicles, GRF, Capture-Point, ActiveSkitter)
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(0) # IDLE
	chamber.reset_chamber()
	await ticks(30)
	h = chamber.humanoid
	check(h.pelvis.angular_damp < 1.0, "ActiveHumanoid v2 uses low realistic angular_damp (got %.2f)" % h.pelvis.angular_damp)
	check(h._ref_anim != null and h._ref_anim.is_playing() and h.active_ref_clip == "Idle", "ActiveHumanoid v2 drives Idle CC0 mocap ref (clip=%s)" % h.active_ref_clip)

	var sk = chamber.skitter
	check(sk != null and sk.legs.size() == 6 and is_equal_approx(chamber.creature_body.mass, 18.0), "ActiveSkitter mounted with 6 articulated legs & 18 kg mass")
	check(sk.grounded_legs >= 3, "ActiveSkitter stands on >=3 GRF stance legs at rest (got %d)" % sk.grounded_legs)
	var sk_start := Vector3(chamber.creature_body.global_position.x, 0.0, chamber.creature_body.global_position.z)
	await ticks(180)
	var sk_end := Vector3(chamber.creature_body.global_position.x, 0.0, chamber.creature_body.global_position.z)
	var sk_dist := sk_start.distance_to(sk_end)
	check(sk_dist > 0.30, "ActiveSkitter walks physically via 6-leg GRF forces (dist=%.2f m)" % sk_dist)

	# WALK switches CC0 mocap clip
	chamber.set_humanoid_motion(1)
	await ticks(25)
	check(h.active_ref_clip == "Walk", "WALK mode switches CC0 mocap ref to 'Walk' (got %s)" % h.active_ref_clip)

	# WAVE activates clavicle_r relative to rest
	var cr_idx: int = h.rig.find_bone("clavicle_r") if h.rig != null else -1
	var cr_rest_q: Quaternion = h.rig.get_bone_global_rest(cr_idx).basis.get_rotation_quaternion() if cr_idx >= 0 else Quaternion.IDENTITY
	chamber.set_humanoid_motion(2)
	await ticks(85)
	var cr_wave_q: Quaternion = h.rig.get_bone_global_pose(cr_idx).basis.get_rotation_quaternion() if cr_idx >= 0 else Quaternion.IDENTITY
	var cr_ang := cr_rest_q.angle_to(cr_wave_q)
	check(cr_idx >= 0 and cr_ang > 0.10, "Active clavicle_r rotates during WAVE (angle=%.2f rad)" % cr_ang)

	# Moderate 18 N·s push triggers Capture-Point balance recovery without hard stun
	chamber.set_humanoid_motion(0)
	chamber.reset_chamber()
	await ticks(30)
	h = chamber.humanoid
	h.chest.apply_central_impulse(chamber.global_basis * Vector3(18.0, 0.0, 0.0))
	var max_cp_err := 0.0
	var tripped_stun := false
	for _i in 120:
		await physics_frame
		max_cp_err = maxf(max_cp_err, h.capture_point_err)
		if h.stun_timer > 0.0:
			tripped_stun = true
	var recovered_up: float = h.pelvis.global_basis.y.dot(Vector3.UP)
	check(not tripped_stun and recovered_up > 0.85, "Moderate 18 N·s push recovers via Capture-Point without hard stun (stun=%s up=%.2f cp_err=%.2f)" % [str(tripped_stun), recovered_up, max_cp_err])

	# Lift both soles clear of the floor but inside the old 22 cm probe.
	for part in h.parts:
		part.global_position += Vector3.UP * 0.12
		part.linear_velocity = Vector3.ZERO
		part.angular_velocity = Vector3.ZERO
	var airborne_ticks := 0
	var unsupported_force := false
	var landed := false
	for _tick in 90:
		# Sample after the chamber controller has processed this contact frame.
		await process_frame
		if not h.foot_l.get_colliding_bodies().is_empty() or not h.foot_r.get_colliding_bodies().is_empty():
			if airborne_ticks > 0:
				landed = true
				break
			continue
		airborne_ticks += 1
		unsupported_force = unsupported_force or not is_zero_approx(h.foot_support_frac)
	check(landed and airborne_ticks > 1 and not unsupported_force, "12 cm lift has zero support through %d airborne ticks before landing" % airborne_ticks)
	await ticks(90)

	# Airborne/held humanoid has zero foot_support_frac (no skyhook!)
	h.is_held = true
	h.step(1.0 / 90.0, 0, 9.81, 1.0, Vector3.ZERO, [], h.chest)
	check(is_zero_approx(h.foot_support_frac), "Held humanoid reports foot_support_frac == 0.0 (no skyhook)")
	h.is_held = false

	# Solid 8 kg crate impact on ActiveSkitter transfers momentum
	chamber.reset_chamber()
	await ticks(25)
	sk = chamber.skitter
	var sk_crate: RigidBody3D = chamber.cargo_bodies[0]
	var sk_pos: Vector3 = chamber.creature_body.global_position
	sk_crate.global_position = sk_pos - chamber.global_basis.x * 1.4
	sk_crate.linear_velocity = chamber.global_basis.x * 7.5
	sk_crate.angular_velocity = Vector3.ZERO
	var sk_pre_v := sk_crate.linear_velocity.length()
	var sk_max_spd := 0.0
	var sk_slowed := false
	for _i in 55:
		await physics_frame
		sk_max_spd = maxf(sk_max_spd, chamber.creature_body.linear_velocity.length())
		if sk_crate.linear_velocity.length() < sk_pre_v - 0.5:
			sk_slowed = true
	check(sk_max_spd > 0.5 and sk_slowed, "8 kg crate transfers momentum to ActiveSkitter (max_spd=%.2f slowed=%s)" % [sk_max_spd, str(sk_slowed)])

	# Zero G switches humanoid ref clip to Float and drops skitter grounded_legs to 0
	chamber.chamber_gravity = 3
	await ticks(15)
	check(chamber.humanoid.active_ref_clip == "Float", "Zero G switches ActiveHumanoid mocap ref to 'Float' (got %s)" % chamber.humanoid.active_ref_clip)
	check(chamber.skitter.grounded_legs == 0, "Zero G zeroes ActiveSkitter grounded_legs (got %d)" % chamber.skitter.grounded_legs)

	# 0% muscle authority on Earth also zeroes skitter grounded_legs
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(0.0)
	await ticks(10)
	check(chamber.skitter.grounded_legs == 0, "0%% muscle zeroes ActiveSkitter grounded_legs (got %d)" % chamber.skitter.grounded_legs)

	# Test 15: T27c native RigidBody3D station actors, anti-clipping, dynamic crate block & knee flexion check
	var all_native := true
	var no_proxy := true
	var all_station_actors: Array = []
	all_station_actors.append_array(res.actors)
	all_station_actors.append_array(res.crew_actors)
	if keepers != null:
		for k in keepers.keepers:
			all_station_actors.append(k.actor)
	for act in all_station_actors:
		if not (act is RigidBody3D):
			all_native = false
			print("  NON-RIGID actor: ", act.name)
		if act.find_child("HitProxy", true, false) != null:
			no_proxy = false
			print("  STILL HAS HitProxy: ", act.name)
	var drill_all_rb: bool = atrium.drill.bots.size() == 6
	for bot in atrium.drill.bots:
		if not (bot is RigidBody3D):
			drill_all_rb = false
	check(all_native and all_station_actors.size() == 8 and no_proxy, "All 8 station actors are native RigidBody3D with zero HitProxy children")
	check(drill_all_rb, "All 6 drill drones are native RigidBody3D bodies")

	# Verify breach attackers spawn as native RigidBody3D bodies
	atrium.set_gravity(0)
	atrium.pilot.global_position = atrium.DOCK * Vector3(0.0, 0.05, 12.0)
	atrium.pilot.velocity = Vector3.ZERO
	await ticks(3)
	atrium.toggle_breach()
	await ticks(130)
	var attackers_rb: bool = atrium.breach != null and atrium.breach.attackers.size() == 3
	if atrium.breach != null:
		for al in atrium.breach.attackers:
			if not (al is RigidBody3D):
				attackers_rb = false
	check(attackers_rb, "All 3 spawned breach attackers are native RigidBody3D bodies (got %d/%d)" % [
		atrium.breach.attackers.size() if atrium.breach != null else -1,
		atrium.breach.rift_positions.size() if atrium.breach != null else -1
	])
	atrium.end_breach("Test 15 check complete")
	await ticks(3)

	# Solid furniture anti-clipping: drive Anya directly toward holo_starmap_table at (3.6, 0, -2.5)
	var saved_res_proc: bool = res.is_physics_processing()
	res.set_physics_process(false)
	var anya_clip: RigidBody3D = res.actors[1]
	anya_clip.global_position = res.to_global(Vector3(1.5, 0.0, -2.5))
	anya_clip.linear_velocity = Vector3.ZERO
	res.phys[1].reset_grounded(anya_clip.position, 0)
	for _i in 90:
		res.phys[1].drive_grounded(Vector3(1.8, 0.0, 0.0), 1.0 / 90.0, 9.81)
		res.phys[1].step(res, anya_clip, 1.0 / 90.0, 0, atrium.G, Vector3(0.0, 0.0, 12.0), Vector3.ZERO)
		await physics_frame
	var dist_table := Vector2(anya_clip.position.x - 3.6, anya_clip.position.z - (-2.5)).length()
	check(dist_table >= 1.15, "Anya is physically blocked by holo_starmap_table (dist=%.2f m >= 1.15)" % dist_table)

	# Dynamic crate anti-clipping: drive Tarek directly into 32 kg locker
	var tarek: RigidBody3D = res.crew_actors[0]
	var blk_crate: RigidBody3D = atrium.cargo[0]
	tarek.global_position = res.to_global(Vector3(-2.6, 0.0, 8.6))
	tarek.linear_velocity = Vector3.ZERO
	res.crew_phys[0].reset_grounded(tarek.position, 0)
	blk_crate.sleeping = false
	blk_crate.global_position = res.to_global(Vector3(-1.2, 0.45, 8.6))
	blk_crate.linear_velocity = Vector3.ZERO
	blk_crate.angular_velocity = Vector3.ZERO
	var crate_start_x: float = res.to_local(blk_crate.global_position).x
	var tarek_hit_crate := false
	for _i in 90:
		res.crew_phys[0].drive_grounded(Vector3(1.2, 0.0, 0.0), 1.0 / 90.0, 9.81)
		res.crew_phys[0].step(res, tarek, 1.0 / 90.0, 0, atrium.G, Vector3(0.0, 0.0, 12.0), Vector3.ZERO)
		if tarek.get_colliding_bodies().has(blk_crate) or res.to_local(blk_crate.global_position).x > crate_start_x + 0.04:
			tarek_hit_crate = true
		await physics_frame
	var tarek_x: float = tarek.position.x
	var crate_x: float = res.to_local(blk_crate.global_position).x
	check(tarek_hit_crate and tarek_x < crate_x + 0.05, "Tarek physically collides with 32 kg locker instead of walking through (hit=%s tx=%.2f cx=%.2f)" % [str(tarek_hit_crate), tarek_x, crate_x])
	res.set_physics_process(saved_res_proc)

	# ActiveHumanoid WALK knee flexion check (guards against inverted Jolt angular limits)
	chamber.chamber_gravity = 0
	chamber.set_muscle_authority(1.0)
	chamber.set_humanoid_motion(1)
	chamber.reset_chamber()
	h = chamber.humanoid
	var max_knee_deg := 0.0
	for i in 110:
		await physics_frame
		if i >= 15:
			var rql: Quaternion = h._rest_rel_q.get(h.shin_l, Quaternion.IDENTITY)
			var ql: Quaternion = rql.inverse() * h.thigh_l.global_basis.get_rotation_quaternion().inverse() * h.shin_l.global_basis.get_rotation_quaternion()
			var rqr: Quaternion = h._rest_rel_q.get(h.shin_r, Quaternion.IDENTITY)
			var qr: Quaternion = rqr.inverse() * h.thigh_r.global_basis.get_rotation_quaternion().inverse() * h.shin_r.global_basis.get_rotation_quaternion()
			max_knee_deg = maxf(max_knee_deg, maxf(rad_to_deg(ql.get_euler().x), rad_to_deg(qr.get_euler().x)))
	check(max_knee_deg > 18.0, "ActiveHumanoid WALK achieves real knee flexion > 18 deg (got %.1f deg)" % max_knee_deg)

	# Test 16: Whole-station autonomous navigability (StationNav 3-floor bake, doors, detours, cross-room & cross-floor return)
	atrium.set_gravity(0)
	var snav = atrium.station_nav
	snav.baked = false
	var baked_ok: bool = snav.ensure_baked(atrium, atrium.doors, atrium.pilot)
	check(baked_ok and snav.grids.size() == 3 and snav.bake_ms < 80.0, "StationNav bakes 3 floors under 80 ms (ok=%s grids=%d ms=%.1f)" % [str(baked_ok), snav.grids.size(), snav.bake_ms])
	print("STATION_NAV bake_ms=%.2f" % snav.bake_ms)

	# Ensure doors unsealed and passable for reachability checks
	for did in ["dock_door", "corridor_door", "lab_door", "gallery_door"]:
		atrium.doors.doors[did].manual_seal = false
	var p_chamber: Array[Vector3] = snav.plan_path(Vector3(0.0, 0.0, 0.0), Vector3(54.0, 0.0, -5.5), atrium.doors, atrium.pilot)
	var p_cargo: Array[Vector3] = snav.plan_path(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 26.0), atrium.doors, atrium.pilot)
	var p_cargo_mezz: Array[Vector3] = snav.plan_path(Vector3(0.0, 0.0, 0.0), Vector3(5.0, 2.0, 37.0), atrium.doors, atrium.pilot)
	check(not p_chamber.is_empty(), "StationNav routes Atrium -> Dynamics Chamber 05 (len=%d)" % p_chamber.size())
	check(not p_cargo.is_empty(), "StationNav routes Atrium -> Cargo Bay (len=%d)" % p_cargo.size())
	check(not p_cargo_mezz.is_empty(), "StationNav routes Atrium -> Cargo Mezzanine (len=%d)" % p_cargo_mezz.size())

	# Sealed corridor + sealed gallery blocks Lab; sealed corridor + open gallery reroutes via Upper Passage
	atrium.doors.doors["corridor_door"].manual_seal = true
	atrium.doors.doors["gallery_door"].manual_seal = true
	var p_sealed: Array[Vector3] = snav.plan_path(Vector3(0.0, 0.0, 0.0), Vector3(38.0, 0.0, 0.0), atrium.doors, atrium.pilot)
	check(p_sealed.is_empty(), "StationNav blocks Atrium -> Lab when corridor and gallery doors are sealed")
	atrium.doors.doors["gallery_door"].manual_seal = false
	var p_upper: Array[Vector3] = snav.plan_path(Vector3(0.0, 0.0, 0.0), Vector3(38.0, 0.0, 0.0), atrium.doors, atrium.pilot)
	var used_upper := p_upper.any(func(pt): return pt.y > 3.5)
	check(not p_upper.is_empty() and used_upper, "StationNav reroutes Atrium -> Lab via Upper Passage when corridor_door is sealed (len=%d upper=%s)" % [p_upper.size(), str(used_upper)])
	atrium.doors.doors["corridor_door"].manual_seal = false

	# Breach attackers inherit autonomous_actor group contract
	atrium.pilot.global_position = atrium.DOCK * Vector3(0.0, 0.05, 12.0)
	atrium.pilot.velocity = Vector3.ZERO
	await ticks(3)
	atrium.toggle_breach()
	await ticks(130)
	var attackers_grouped: bool = atrium.breach != null and atrium.breach.attackers.size() > 0
	if atrium.breach != null:
		for al in atrium.breach.attackers:
			if not al.is_in_group(&"autonomous_actor"):
				attackers_grouped = false
	check(attackers_grouped, "Spawned breach attackers belong to autonomous_actor group")
	atrium.end_breach("Test 16 group check complete")
	await ticks(3)

	# Anya placed behind Arrivals counter (-7, 0, 8.6) routes cleanly around it to z < 6.2 without clipping inside
	atrium.pilot.global_position = atrium.DOCK * Vector3(0.0, 0.05, 13.5)
	atrium.pilot.velocity = Vector3.ZERO
	res.anya_guiding = false
	res.anya_returning = false
	res.anya_route.clear()
	res.anya_stop_time = 0.0
	res.nearby = -1
	res.talking = -1
	var anya_nav: RigidBody3D = res.actors[1]
	anya_nav.global_position = res.to_global(Vector3(-7.0, 0.0, 8.6))
	anya_nav.linear_velocity = Vector3.ZERO
	res.phys[1].reset_grounded(anya_nav.position, 0)
	var anya_clipped_counter := false
	var anya_cleared_counter := false
	for _i in 630:
		await physics_frame
		var ap := anya_nav.position
		if ap.x > -9.1 and ap.x < -4.9 and ap.z > 6.55 and ap.z < 7.45:
			anya_clipped_counter = true
		if ap.z < 6.2:
			anya_cleared_counter = true
			break
	check(anya_cleared_counter and not anya_clipped_counter, "Anya behind Arrivals counter routes around to z < 6.2 without entering counter (cleared=%s clipped=%s pos=%s)" % [str(anya_cleared_counter), str(anya_clipped_counter), str(anya_nav.position)])

	# Tarek detours cleanly around holo_starmap_table (3.6, 0, -2.5)
	var saved_res_proc2: bool = res.is_physics_processing()
	res.set_physics_process(false)
	var tarek_nav: RigidBody3D = res.crew_actors[0]
	tarek_nav.global_position = res.to_global(Vector3(1.2, 0.0, -2.5))
	tarek_nav.linear_velocity = Vector3.ZERO
	res.crew_phys[0].reset_grounded(tarek_nav.position, 0)
	var min_table_d := INF
	var tarek_reached := false
	for _i in 540:
		var r_t: Dictionary = res.crew_phys[0].follow_goal(snav, res, Vector3(6.2, 0.0, -2.5), 1.35, 1.0 / 90.0, 9.81, atrium.doors, atrium.pilot, [], Vector3(0.0, 0.0, 13.5), false, 0.0, 0.35)
		res.crew_phys[0].step(res, tarek_nav, 1.0 / 90.0, 0, atrium.G, Vector3(0.0, 0.0, 13.5), Vector3.ZERO)
		await physics_frame
		min_table_d = minf(min_table_d, Vector2(tarek_nav.position.x - 3.6, tarek_nav.position.z - (-2.5)).length())
		if tarek_nav.position.x > 5.0 or r_t.arrived:
			tarek_reached = true
			break
	check(tarek_reached and min_table_d >= 1.10, "Tarek detours cleanly around holo_starmap_table (reached=%s min_d=%.2f m x=%.2f)" % [str(tarek_reached), min_table_d, tarek_nav.position.x])
	res.set_physics_process(saved_res_proc2)

	# Skitter dropped in Research Lab opens unsealed lab_door and navigates autonomously toward Atrium
	for did in ["corridor_door", "lab_door"]:
		var dd: Dictionary = atrium.doors.doors[did]
		dd.manual_seal = false
		dd.stay_open = false
		dd.target_open = false
		dd.open_amount = 0.0
		dd.close_delay = 0.0
		atrium.doors._apply_door_visuals(did)
	var skit_nav: RigidBody3D = res.actors[2]
	if res.animal:
		res.animal.alarm = 0.0
		res.animal.quiet = 0.0
		res.animal.attention = 10.0
		res.animal.state = "forage"
		res.animal.target = res.animal.HOME
	skit_nav.global_position = res.to_global(Vector3(37.5, 0.35, 6.0))
	skit_nav.linear_velocity = Vector3.ZERO
	res.phys[2].reset_grounded(skit_nav.position, 0)
	await ticks(2)
	check(skit_nav.position.x > 35.0, "Skitter dropped in Research Lab does not snap/clamp back (x=%.2f)" % skit_nav.position.x)
	var lab_door_opened := false
	for _i in 1600:
		await physics_frame
		if float(atrium.doors.doors["lab_door"].open_amount) > 0.5:
			lab_door_opened = true
		if skit_nav.position.x < 28.0:
			break
	check(lab_door_opened and skit_nav.position.x < 28.0, "Skitter auto-opens lab_door and navigates westward from Lab (opened=%s x=%.2f)" % [str(lab_door_opened), skit_nav.position.x])

	# Skitter dropped on Upper Gallery descends Atrium stairs autonomously to ground floor
	if res.animal:
		res.animal.attention = 10.0
		res.animal.state = "forage"
		res.animal.target = res.animal.HOME
	skit_nav.global_position = res.to_global(Vector3(11.0, 4.35, -9.5))
	skit_nav.linear_velocity = Vector3.ZERO
	res.phys[2].reset_grounded(skit_nav.position, 0)
	var skit_descended := false
	for _i in 1100:
		await physics_frame
		if skit_nav.position.y < 0.8:
			skit_descended = true
			break
	check(skit_descended, "Skitter dropped on Upper Gallery descends Atrium stairs autonomously (y=%.2f)" % skit_nav.position.y)

	# Dew displaced to Cargo Bay does not clamp/snap; Dew displaced to Atrium Plaza routes around desk back to Window Garden
	var dew_k = keepers.keepers[0]
	dew_k.actor.global_position = atrium.DOCK * Vector3(0.0, 0.35, 22.0)
	dew_k.actor.linear_velocity = Vector3.ZERO
	dew_k.phys.reset_grounded(dew_k.actor.position, 0)
	await ticks(2)
	var dew_atrium_pos: Vector3 = snav.to_atrium(dew_k.actor.global_position)
	check(dew_atrium_pos.z > 18.0, "Dew displaced to Cargo Bay does not snap back to Window Garden (z=%.2f)" % dew_atrium_pos.z)

	dew_k.actor.global_position = atrium.DOCK * Vector3(0.0, 0.35, 2.0)
	dew_k.actor.linear_velocity = Vector3.ZERO
	dew_k.phys.reset_grounded(dew_k.actor.position, 0)
	var dew_returned := false
	for _i in 1300:
		await physics_frame
		var dp: Vector3 = dew_k.actor.position
		if dp.x >= -3.9 and dp.x <= 0.2 and dp.z >= 0.2 and dp.z <= 5.4:
			dew_returned = true
			break
	check(dew_returned, "Dew displaced to Atrium Plaza routes around desk back into Window Garden (pos=%s)" % str(dew_k.actor.position))

	if failures == 0:
		print("PHYSICS CHAMBER TEST PASS")
	else:
		print("PHYSICS CHAMBER TEST FAILED: %d" % failures)
	await finish_test(failures)
