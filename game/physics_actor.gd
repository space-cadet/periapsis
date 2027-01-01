extends RefCounted

# Native Jolt RigidBody3D actor controller for station residents, crew, creatures, and keepers.
# Replaces kinematic position integration with real ground-contact traction, thruster forces,
# stair step-up probing, Zero-G free flight, gravity-driven falls, momentum exchange, and self-righting.
const MaterialBody := preload("res://material_body.gd")

enum Mode { GROUNDED, FLOATING, FALLING, RECOVERING }

var deck_offset := 0.0
var com_height := 0.5
var radius := 0.3
var rest_radius := 0.22
var lift_impulse := 0.55
var spin_scale := 0.6
var bounds_min := Vector3(-15.5, 0.0, -13.0)
var bounds_max := Vector3(46.5, 12.0, 11.2)
var seed_id := 1
var allow_upper_deck := true

var mode := Mode.GROUNDED
var vel := Vector3.ZERO
var ang_vel := Vector3.ZERO
var tilt := Quaternion.IDENTITY
var recover_elapsed := 0.0
var recover_duration := 0.9
var recover_start_tilt := Quaternion.IDENTITY
var impact_speed := 0.0
var bounces := 0
var last_gravity := 0
var prev_pos := Vector3.ZERO
var est_vel := Vector3.ZERO
var just_recovered := false
var initialized := false

var body: RigidBody3D = null
var parent_node: Node3D = null
var mass_kg := 65.0
var kind := "human"
var label := "Actor"
var is_held := false
var on_impact_cb := Callable()

var _col_y_center := 0.0
var _col_half_h := 0.5
var _prev_lin_vel := Vector3.ZERO
var _drove_this_tick := false
var _allow_hover_active := false
var _knock_grace := 0.0
var _peak_fall_speed := 0.0
var _impact_cooldowns := {}

func create_body(
	parent: Node3D,
	node_name: String,
	start_pos: Vector3,
	kind_in: String,
	label_in: String,
	mass_in: float,
	col_radius: float,
	col_height: float,
	col_y_center: float
) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.name = node_name
	MaterialBody.configure_rigid(rb, kind_in, label_in, mass_in, {
		"layer": MaterialBody.LAYER_ACTOR_PROP,
		"mask": MaterialBody.MASK_ALL,
		"weldable": false,
		"manage_damp": false,
		"no_zero_g_kick": true,
		"max_contacts": 8,
	})
	rb.can_sleep = false
	rb.axis_lock_angular_x = true
	rb.axis_lock_angular_y = true
	rb.axis_lock_angular_z = true
	rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	rb.center_of_mass = Vector3(0.0, col_y_center, 0.0)
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.04
	pmat.bounce = 0.12
	rb.physics_material_override = pmat
	var col := CollisionShape3D.new()
	if col_height > col_radius * 2.0 + 0.01:
		var cap := CapsuleShape3D.new()
		cap.radius = col_radius
		cap.height = col_height
		col.shape = cap
	else:
		var sph := SphereShape3D.new()
		sph.radius = col_radius
		col.shape = sph
	col.position = Vector3(0.0, col_y_center, 0.0)
	rb.add_child(col)
	rb.set_meta("physics_actor", self)
	rb.set_meta("effective_grab_mass", mass_in)
	parent.add_child(rb)
	rb.position = start_pos

	body = rb
	parent_node = parent
	mass_kg = maxf(0.1, mass_in)
	kind = kind_in
	label = label_in
	_col_y_center = col_y_center
	_col_half_h = maxf(col_radius, col_height * 0.5)
	prev_pos = start_pos
	_prev_lin_vel = Vector3.ZERO
	initialized = true
	return rb

func init_pos(pos: Vector3, gravity_idx: int):
	prev_pos = pos
	last_gravity = gravity_idx
	if is_instance_valid(body):
		_prev_lin_vel = body.linear_velocity
	initialized = true

func reset_grounded(pos: Vector3, gravity_idx: int):
	mode = Mode.GROUNDED
	vel = Vector3.ZERO
	ang_vel = Vector3.ZERO
	tilt = Quaternion.IDENTITY
	recover_elapsed = 0.0
	recover_duration = 0.9
	recover_start_tilt = Quaternion.IDENTITY
	impact_speed = 0.0
	bounces = 0
	est_vel = Vector3.ZERO
	just_recovered = false
	_drove_this_tick = false
	_allow_hover_active = false
	_knock_grace = 0.0
	_peak_fall_speed = 0.0
	prev_pos = pos
	_prev_lin_vel = Vector3.ZERO
	last_gravity = gravity_idx
	initialized = true
	if is_instance_valid(body):
		body.sleeping = false
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO

func recover_progress() -> float:
	if mode != Mode.RECOVERING:
		return 0.0
	return clampf(recover_elapsed / maxf(recover_duration, 0.05), 0.0, 1.0)

func height_above_deck(actor_pos: Vector3) -> float:
	return maxf(0.0, actor_pos.y - deck_offset - bounds_min.y)

func mode_label(actor_pos: Vector3, gravity_name: String) -> String:
	match mode:
		Mode.FLOATING:
			return "floating freely in zero gravity (%.1f m off deck)" % height_above_deck(actor_pos)
		Mode.FALLING:
			return "falling under %s gravity (%.1f m off deck)" % [gravity_name, height_above_deck(actor_pos)]
		Mode.RECOVERING:
			return "pushing back upright on deck after landing"
		_:
			return "grounded on deck"

func _sync_vel_from_body():
	if is_instance_valid(body) and is_instance_valid(parent_node):
		vel = parent_node.global_basis.inverse() * body.linear_velocity

func _push_vel_to_body():
	if is_instance_valid(body) and is_instance_valid(parent_node):
		body.sleeping = false
		body.linear_velocity = parent_node.global_basis * vel

func apply_world_impulse(world_impulse: Vector3, hit_world_pos: Vector3):
	if not is_instance_valid(parent_node):
		return
	var local_imp := parent_node.global_basis.inverse() * world_impulse
	var ref_pos := body.global_position if is_instance_valid(body) else parent_node.global_position
	var local_off := parent_node.global_basis.inverse() * (hit_world_pos - ref_pos)
	apply_impulse(local_imp, mass_kg, local_off)

func apply_impulse(local_impulse: Vector3, mass_in: float, hit_offset := Vector3.ZERO):
	var m := maxf(mass_in, 0.1)
	var dv := local_impulse / m
	var dv_mag := dv.length()
	if is_instance_valid(body) and is_instance_valid(parent_node):
		_sync_vel_from_body()
	if mode == Mode.FLOATING or last_gravity == 3:
		mode = Mode.FLOATING
		vel = (vel + dv).limit_length(6.5)
		var torque := hit_offset.cross(local_impulse) / maxf(m * 0.25, 1.0)
		ang_vel = (ang_vel + torque).limit_length(4.5)
	elif dv_mag >= 0.45:
		vel += Vector3(dv.x, maxf(0.28, minf(2.2, dv_mag * 0.55)), dv.z)
		vel = vel.limit_length(7.0)
		var torque := hit_offset.cross(local_impulse) / maxf(m * 0.35, 1.0)
		ang_vel = (ang_vel + torque).limit_length(3.5)
		mode = Mode.FALLING
		bounces = 0
		_knock_grace = 0.14
		_peak_fall_speed = 0.0
		just_recovered = false
	elif dv_mag >= 0.05:
		vel += Vector3(dv.x, 0.0, dv.z)
		vel = vel.limit_length(4.5)
	_push_vel_to_body()
	if is_instance_valid(body):
		_prev_lin_vel = body.linear_velocity

func on_gravity_changed(_actor: Node3D, _prev_g: int, next_g: int):
	if next_g == 3 and mode != Mode.FLOATING:
		mode = Mode.FLOATING
		bounces = 0
		just_recovered = false
		_peak_fall_speed = 0.0
		vel = est_vel.limit_length(2.2) * 0.85
		var a := float(seed_id) * 2.13 + 0.45
		vel += Vector3(cos(a) * 0.28, lift_impulse, sin(a) * 0.28)
		if vel.y < lift_impulse * 0.85:
			vel.y = lift_impulse * 0.85
		var wx := sin(a * 1.7) * 0.70
		var wz := cos(a * 2.3) * 0.75
		if Vector2(wx, wz).length() < 0.48:
			wx = (1.0 if wx >= 0.0 else -1.0) * 0.45
			wz = (1.0 if wz >= 0.0 else -1.0) * 0.45
		ang_vel = Vector3(wx, cos(a * 1.1) * 0.45, wz) * spin_scale
		_push_vel_to_body()
		if is_instance_valid(body):
			_prev_lin_vel = body.linear_velocity
	elif next_g != 3 and mode == Mode.FLOATING:
		mode = Mode.FALLING
		bounces = 0
		_knock_grace = 0.04
		_peak_fall_speed = 0.0
		if is_instance_valid(body):
			body.sleeping = false

func _clamp_and_bounce(actor: Node3D, reflect: float):
	var changed := false
	if is_instance_valid(body) and actor == body:
		_sync_vel_from_body()
	var deck_y := actor.position.y - deck_offset
	if actor.position.x < bounds_min.x:
		actor.position.x = bounds_min.x
		vel.x = absf(vel.x) * reflect
		changed = true
	elif actor.position.x > bounds_max.x:
		actor.position.x = bounds_max.x
		vel.x = -absf(vel.x) * reflect
		changed = true
	if actor.position.z < bounds_min.z:
		actor.position.z = bounds_min.z
		vel.z = absf(vel.z) * reflect
		changed = true
	elif actor.position.z > bounds_max.z:
		actor.position.z = bounds_max.z
		vel.z = -absf(vel.z) * reflect
		changed = true
	if deck_y < bounds_min.y:
		actor.position.y = bounds_min.y + deck_offset
		vel.y = absf(vel.y) * reflect
		changed = true
	elif deck_y > bounds_max.y:
		actor.position.y = bounds_max.y + deck_offset
		vel.y = -absf(vel.y) * reflect
		changed = true
	if changed and is_instance_valid(body) and actor == body:
		_push_vel_to_body()

func drive_grounded(
	desired_local_vel: Vector3,
	_dt: float,
	g: float,
	allow_hover_y := false,
	desired_local_y := 0.0
):
	if not is_instance_valid(body) or not is_instance_valid(parent_node):
		return
	if mode != Mode.GROUNDED or is_held:
		return
	_drove_this_tick = true
	_allow_hover_active = allow_hover_y
	body.sleeping = false
	var des_w := parent_node.global_basis * Vector3(desired_local_vel.x, 0.0, desired_local_vel.z)
	var cur_h := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)
	var f_h := (des_w - cur_h) * (body.mass * 16.0)
	var max_accel := 18.0 if allow_hover_y else maxf(g * 1.35, 7.5)
	body.apply_central_force(f_h.limit_length(body.mass * max_accel))

	if allow_hover_y:
		var hover_target := maxf(desired_local_y, bounds_min.y + deck_offset)
		if hover_target > bounds_min.y + deck_offset + 0.03 or body.position.y > bounds_min.y + deck_offset + 0.06:
			var err_y := hover_target - body.position.y
			var f_y := body.mass * (g + err_y * 34.0 - body.linear_velocity.y * 11.0)
			f_y = clampf(f_y, -body.mass * 14.0, body.mass * (g + 26.0))
			body.apply_central_force(Vector3.UP * f_y)
		return

	# Stair step-up probe: clears 0.20 m stair risers while remaining blocked by benches/tables/desks/walls.
	var des_h_len := Vector2(des_w.x, des_w.z).length()
	if des_h_len > 0.08:
		var des_dir := des_w / des_h_len
		var deck_w_y := body.global_position.y + _col_y_center - _col_half_h
		var space := parent_node.get_world_3d().direct_space_state
		var excl: Array[RID] = [body.get_rid()]
		var low_origin := Vector3(body.global_position.x, deck_w_y + 0.09, body.global_position.z)
		var q_low := PhysicsRayQueryParameters3D.create(low_origin, low_origin + des_dir * (radius + 0.24), 1, excl)
		var hit_low := space.intersect_ray(q_low)
		if not hit_low.is_empty() and float(hit_low.normal.y) < 0.5:
			var high_origin := Vector3(body.global_position.x, deck_w_y + 0.29, body.global_position.z)
			var q_high := PhysicsRayQueryParameters3D.create(high_origin, high_origin + des_dir * (radius + 0.28), 1, excl)
			if space.intersect_ray(q_high).is_empty():
				var step_top_probe: Vector3 = hit_low.position + des_dir * 0.08
				step_top_probe.y = deck_w_y + 0.28
				var q_down := PhysicsRayQueryParameters3D.create(step_top_probe, step_top_probe + Vector3.DOWN * 0.36, 1, excl)
				var hit_down := space.intersect_ray(q_down)
				if not hit_down.is_empty() and float(hit_down.normal.y) > 0.7:
					var rise := float(hit_down.position.y) - deck_w_y
					if rise > 0.02 and rise <= 0.26 and body.linear_velocity.y < 2.2:
						body.apply_central_force(Vector3.UP * body.mass * (g + 26.0))

func steer_around(
	desired_local_dir: Vector3,
	exclude_rids: Array,
	actors_to_avoid: Array,
	visitor_local: Vector3,
	check_obstacles := true
) -> Vector3:
	var dir_flat := Vector3(desired_local_dir.x, 0.0, desired_local_dir.z)
	if dir_flat.length_squared() < 0.0001:
		return Vector3.ZERO
	dir_flat = dir_flat.normalized()
	if not is_instance_valid(body) or not is_instance_valid(parent_node):
		return dir_flat

	var excl: Array[RID] = []
	for r in exclude_rids:
		excl.append(r)
	excl.append(body.get_rid())
	var steer := dir_flat

	if check_obstacles:
		var space := parent_node.get_world_3d().direct_space_state
		var deck_y := body.position.y - deck_offset
		var probe_len := maxf(0.85, radius + 0.62)
		var heights := [0.35, 0.95] if _col_half_h > 0.45 else [maxf(0.18, _col_half_h * 0.85)]
		var angles := [0.0, 0.55, -0.55, 1.05, -1.05, 1.50, -1.50]
		var found := false
		for ang in angles:
			var cand := dir_flat.rotated(Vector3.UP, ang)
			var clear := true
			for hy in heights:
				var o := parent_node.to_global(Vector3(body.position.x, deck_y + hy, body.position.z))
				var e := parent_node.to_global(Vector3(body.position.x, deck_y + hy, body.position.z) + cand * probe_len)
				var q := PhysicsRayQueryParameters3D.create(o, e, MaterialBody.MASK_SOLID, excl)
				if not space.intersect_ray(q).is_empty():
					clear = false
					break
			if clear:
				steer = cand
				found = true
				break
		if not found:
			return Vector3.ZERO

	var push := Vector3.ZERO
	var to_v := Vector3(body.position.x - visitor_local.x, 0.0, body.position.z - visitor_local.z)
	var dv_len := to_v.length()
	if dv_len > 0.01 and dv_len < radius + 0.80:
		push += (to_v / dv_len) * ((radius + 0.80 - dv_len) * 0.85)
	for other in actors_to_avoid:
		if other == null or not is_instance_valid(other) or other == body:
			continue
		var to_o := Vector3(body.position.x - other.position.x, 0.0, body.position.z - other.position.z)
		var do_len := to_o.length()
		var sep_r := radius + 0.60
		if do_len > 0.01 and do_len < sep_r:
			push += (to_o / do_len) * ((sep_r - do_len) * 0.70)
	var out := steer + push
	out.y = 0.0
	return out.normalized() if out.length_squared() > 0.01 else Vector3.ZERO

func step(
	parent: Node3D,
	actor: Node3D,
	dt: float,
	gravity_idx: int,
	G_arr: Array,
	visitor_local: Vector3,
	visitor_vel_local: Vector3,
	vitality: Node = null
) -> bool:
	just_recovered = false
	if not is_instance_valid(parent):
		return false
	if parent_node == null:
		parent_node = parent
	if body == null and actor is RigidBody3D:
		body = actor as RigidBody3D
	if not initialized:
		init_pos(actor.position, gravity_idx)

	var g_idx := clampi(gravity_idx, 0, G_arr.size() - 1)
	var g := float(G_arr[g_idx])
	var default_g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	if is_instance_valid(body):
		body.gravity_scale = g / maxf(default_g, 0.001)

	if g_idx != last_gravity:
		on_gravity_changed(actor, last_gravity, g_idx)
		last_gravity = g_idx

	for key in _impact_cooldowns.keys():
		var left := float(_impact_cooldowns[key]) - dt
		if left <= 0.0:
			_impact_cooldowns.erase(key)
		else:
			_impact_cooldowns[key] = left
	_knock_grace = maxf(0.0, _knock_grace - dt)

	if is_held or not is_instance_valid(body):
		_drove_this_tick = false
		_sync_vel_from_body()
		prev_pos = actor.position
		if is_instance_valid(body):
			_prev_lin_vel = body.linear_velocity
		return mode != Mode.GROUNDED

	# Teleport guard (for saves, test resets, and scene repositioning)
	var jumped := (body.position - prev_pos).length() > maxf(1.5, vel.length() * dt * 4.0 + 0.9)
	if jumped:
		prev_pos = body.position
		_prev_lin_vel = body.linear_velocity
		_sync_vel_from_body()
		_drove_this_tick = false
		return mode != Mode.GROUNDED

	# Detect real Jolt RigidBody3D collisions and trigger knockdown / damage / reactions
	var dv_world := body.linear_velocity - _prev_lin_vel
	var dv_mag := dv_world.length()
	if body.contact_monitor and dv_mag >= 0.35:
		for col in body.get_colliding_bodies():
			if not (col is RigidBody3D):
				continue
			var rb_col := col as RigidBody3D
			var cid := rb_col.get_instance_id()
			if _impact_cooldowns.has(cid):
				continue
			var col_is_actor := rb_col.has_meta("physics_actor")
			var col_mass := maxf(0.1, rb_col.mass)
			var v_close_est := dv_mag * (body.mass + col_mass) / maxf(1.12 * col_mass, 0.01)
			if col_is_actor:
				var other_pa = rb_col.get_meta("physics_actor")
				var other_air: bool = other_pa != null and int(other_pa.mode) != Mode.GROUNDED
				if not other_air and v_close_est < 2.8:
					continue
			var hit_threshold := 1.0 if col_is_actor else 0.38
			if dv_mag >= hit_threshold:
				_impact_cooldowns[cid] = 0.25
				var local_dv := parent.global_basis.inverse() * dv_world
				var spin_axis := Vector3.UP.cross(Vector3(local_dv.x, 0.0, local_dv.z))
				if spin_axis.length_squared() > 0.001:
					ang_vel = (ang_vel + spin_axis.normalized() * clampf(dv_mag * 2.2, 0.8, 3.2)).limit_length(4.2)
				if mode == Mode.FLOATING or g_idx == 3:
					mode = Mode.FLOATING
				else:
					var was_grounded := (mode == Mode.GROUNDED)
					mode = Mode.FALLING
					bounces = 0
					_knock_grace = 0.14
					_peak_fall_speed = 0.0
					just_recovered = false
					if was_grounded and body.linear_velocity.y < 0.28:
						body.linear_velocity.y = 0.28
				if vitality != null and not col_is_actor and v_close_est >= 4.5 and vitality.has_method("damage"):
					vitality.damage(body, clampf(col_mass * v_close_est * 0.08, 2.0, 28.0), "impact")
				if on_impact_cb.is_valid():
					on_impact_cb.call(rb_col.global_position, dv_mag)
				break

	_sync_vel_from_body()

	if mode == Mode.GROUNDED:
		body.linear_damp = 0.0
		if not _drove_this_tick:
			var horiz_v := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)
			if horiz_v.length_squared() > 0.0004:
				var f_fric := (-horiz_v * body.mass * 9.0).limit_length(body.mass * maxf(g, 1.62) * 1.15)
				body.apply_central_force(f_fric)
		var hover_now := _allow_hover_active
		_drove_this_tick = false
		_allow_hover_active = false
		# Detect walking off a ledge into free fall
		if not hover_now and body.linear_velocity.y < -1.5:
			var deck_w_y := body.global_position.y + _col_y_center - _col_half_h
			var space := parent.get_world_3d().direct_space_state
			var q_ledge := PhysicsRayQueryParameters3D.create(
				Vector3(body.global_position.x, deck_w_y + 0.12, body.global_position.z),
				Vector3(body.global_position.x, deck_w_y - 0.35, body.global_position.z),
				1,
				[body.get_rid()]
			)
			if space.intersect_ray(q_ledge).is_empty():
				mode = Mode.FALLING
				bounces = 0
				_peak_fall_speed = maxf(0.0, -body.linear_velocity.y)
		var inst_vel := (body.position - prev_pos) / maxf(dt, 0.001)
		est_vel = est_vel.lerp(inst_vel, minf(1.0, dt * 10.0))
		prev_pos = body.position
		_prev_lin_vel = body.linear_velocity
		return mode != Mode.GROUNDED

	_drove_this_tick = false
	_allow_hover_active = false

	if mode == Mode.FLOATING:
		body.linear_damp = 0.14
		ang_vel *= exp(-dt * 0.18)
		var delta_v := body.position - visitor_local
		var dist := delta_v.length()
		var min_dist := radius + 0.55
		if dist > 0.001 and dist < min_dist:
			var push_dir := parent.global_basis * (delta_v / dist)
			var rel_spd := maxf(0.35, visitor_vel_local.length() * 0.55)
			body.apply_central_force(push_dir * (body.mass * rel_spd * 4.5))
			ang_vel += (delta_v / dist).cross(Vector3.UP).normalized() * 0.65 * dt * spin_scale
		if body.linear_velocity.length() > 3.5:
			body.linear_velocity = body.linear_velocity.limit_length(3.5)
		if dv_mag > 0.25 and body.get_contact_count() > 0:
			var local_dv := parent.global_basis.inverse() * dv_world
			ang_vel += local_dv.cross(vel).limit_length(1.2) * 0.25
		_clamp_and_bounce(body, 0.52)
		var w := ang_vel.length()
		if w > 0.001:
			tilt = (Quaternion(ang_vel / w, w * dt) * tilt).normalized()
	elif mode == Mode.FALLING:
		body.linear_damp = 0.0
		var horiz_v := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)
		body.apply_central_force(-horiz_v * (body.mass * 0.35))
		ang_vel *= exp(-dt * 0.45)
		var w := ang_vel.length()
		if w > 0.001:
			tilt = (Quaternion(ang_vel / w, w * dt) * tilt).normalized()
		_peak_fall_speed = maxf(_peak_fall_speed, maxf(0.0, -body.linear_velocity.y))
		_clamp_and_bounce(body, 0.35)
		if _knock_grace <= 0.0 and body.linear_velocity.y >= -0.85 and _prev_lin_vel.y <= 0.35:
			var deck_w_y := body.global_position.y + _col_y_center - _col_half_h
			var space := parent.get_world_3d().direct_space_state
			var q_down := PhysicsRayQueryParameters3D.create(
				Vector3(body.global_position.x, deck_w_y + 0.14, body.global_position.z),
				Vector3(body.global_position.x, deck_w_y - 0.18, body.global_position.z),
				1,
				[body.get_rid()]
			)
			var hit_down := space.intersect_ray(q_down)
			if not hit_down.is_empty():
				var n_down: Vector3 = (parent.global_basis.inverse() * hit_down.normal).normalized()
				if n_down.y > 0.55:
					var support_y := maxf(bounds_min.y, parent.to_local(hit_down.position).y)
					var walkable := (support_y <= bounds_min.y + 0.15) or (allow_upper_deck and body.position.x > 7.2 and support_y >= 0.15)
					if not walkable:
						var a := float(seed_id) * 1.7 + 0.9
						body.linear_velocity += parent.global_basis * Vector3(cos(a) * 1.45, 0.30, sin(a) * 1.45)
						_knock_grace = 0.14
					elif _peak_fall_speed > 2.6 and bounces == 0:
						bounces = 1
						impact_speed = _peak_fall_speed
						body.linear_velocity.y = maxf(body.linear_velocity.y, impact_speed * 0.18)
						_peak_fall_speed = 0.0
						_knock_grace = 0.10
					else:
						mode = Mode.RECOVERING
						impact_speed = maxf(impact_speed, _peak_fall_speed)
						_peak_fall_speed = 0.0
						ang_vel = Vector3.ZERO
						bounces = 0
						recover_start_tilt = tilt
						var off_angle := acos(clampf((Basis(tilt) * Vector3.UP).dot(Vector3.UP), -1.0, 1.0))
						recover_elapsed = 0.0
						recover_duration = clampf(0.50 + off_angle * 0.32 + impact_speed * 0.05, 0.55, 1.50)
	elif mode == Mode.RECOVERING:
		body.linear_damp = 0.0
		var horiz_v := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)
		body.apply_central_force(-horiz_v * (body.mass * 9.0))
		_clamp_and_bounce(body, 0.0)
		recover_elapsed += dt
		var t := clampf(recover_elapsed / maxf(recover_duration, 0.05), 0.0, 1.0)
		var u := smoothstep(0.16, 1.0, t)
		tilt = recover_start_tilt.slerp(Quaternion.IDENTITY, u).normalized()
		if t >= 1.0:
			tilt = Quaternion.IDENTITY
			vel = Vector3.ZERO
			ang_vel = Vector3.ZERO
			impact_speed = 0.0
			mode = Mode.GROUNDED
			just_recovered = true
			if is_instance_valid(body):
				body.linear_velocity = Vector3(0.0, body.linear_velocity.y, 0.0)

	_sync_vel_from_body()
	prev_pos = body.position
	_prev_lin_vel = body.linear_velocity
	return true
