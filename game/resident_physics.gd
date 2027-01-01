extends RefCounted

# Reusable natural gravity physics & self-righting recovery for residents and creatures.
# Handles grounded -> zero-G free float/tumble -> gravity-on fall -> bounce/landing -> self-righting -> grounded.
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

func init_pos(pos: Vector3, gravity_idx: int):
	prev_pos = pos
	last_gravity = gravity_idx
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
	prev_pos = pos
	last_gravity = gravity_idx
	initialized = true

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

func apply_impulse(local_impulse: Vector3, mass_kg: float, hit_offset := Vector3.ZERO):
	var dv := local_impulse / maxf(mass_kg, 1.0)
	var dv_mag := dv.length()
	if mode == Mode.FLOATING or last_gravity == 3:
		mode = Mode.FLOATING
		vel = (vel + dv).limit_length(6.5)
		var torque := hit_offset.cross(local_impulse) / maxf(mass_kg * 0.25, 1.0)
		ang_vel = (ang_vel + torque).limit_length(4.5)
	elif dv_mag >= 0.45:
		vel += Vector3(dv.x, maxf(0.28, minf(2.2, dv_mag * 0.55)), dv.z)
		vel = vel.limit_length(7.0)
		var torque := hit_offset.cross(local_impulse) / maxf(mass_kg * 0.35, 1.0)
		ang_vel = (ang_vel + torque).limit_length(3.5)
		mode = Mode.FALLING
		bounces = 0
		just_recovered = false
	elif dv_mag >= 0.05:
		vel += Vector3(dv.x, 0.0, dv.z)
		vel = vel.limit_length(4.5)

func on_gravity_changed(_actor: Node3D, _prev_g: int, next_g: int):
	if next_g == 3 and mode != Mode.FLOATING:
		mode = Mode.FLOATING
		bounces = 0
		just_recovered = false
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
	elif next_g != 3 and mode == Mode.FLOATING:
		mode = Mode.FALLING
		bounces = 0

func _clamp_and_bounce(actor: Node3D, reflect: float):
	var deck_y := actor.position.y - deck_offset
	if actor.position.x < bounds_min.x:
		actor.position.x = bounds_min.x
		vel.x = absf(vel.x) * reflect
	elif actor.position.x > bounds_max.x:
		actor.position.x = bounds_max.x
		vel.x = -absf(vel.x) * reflect
	if actor.position.z < bounds_min.z:
		actor.position.z = bounds_min.z
		vel.z = absf(vel.z) * reflect
	elif actor.position.z > bounds_max.z:
		actor.position.z = bounds_max.z
		vel.z = -absf(vel.z) * reflect
	if deck_y < bounds_min.y:
		actor.position.y = bounds_min.y + deck_offset
		vel.y = absf(vel.y) * reflect
	elif deck_y > bounds_max.y:
		actor.position.y = bounds_max.y + deck_offset
		vel.y = -absf(vel.y) * reflect

func _resolve_horizontal_ray(parent: Node3D, actor: Node3D, step_xz: Vector3, reflect: float):
	var len_xz := step_xz.length()
	if len_xz < 0.0001:
		return
	var space := parent.get_world_3d().direct_space_state
	var com_local := Vector3(actor.position.x, actor.position.y - deck_offset + com_height, actor.position.z)
	var dir := step_xz / len_xz
	var q := PhysicsRayQueryParameters3D.create(
		parent.to_global(com_local),
		parent.to_global(com_local + dir * (len_xz + radius + 0.04)),
		1
	)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var local_n: Vector3 = (parent.global_basis.inverse() * hit.normal).normalized()
		if absf(local_n.y) < 0.6:
			var flat_n := Vector3(local_n.x, 0.0, local_n.z).normalized()
			var dot_v := vel.x * flat_n.x + vel.z * flat_n.z
			if dot_v < 0.0:
				var refl_v := Vector3(vel.x, 0.0, vel.z).bounce(flat_n) * reflect
				vel.x = refl_v.x
				vel.z = refl_v.z
			var hit_local := parent.to_local(hit.position)
			actor.position.x = hit_local.x + flat_n.x * (radius + 0.04)
			actor.position.z = hit_local.z + flat_n.z * (radius + 0.04)

func step(
	parent: Node3D,
	actor: Node3D,
	dt: float,
	gravity_idx: int,
	G_arr: Array,
	visitor_local: Vector3,
	visitor_vel_local: Vector3
) -> bool:
	just_recovered = false
	if not initialized:
		init_pos(actor.position, gravity_idx)
	if gravity_idx != last_gravity:
		on_gravity_changed(actor, last_gravity, gravity_idx)
		last_gravity = gravity_idx
	if mode == Mode.GROUNDED:
		if Vector2(vel.x, vel.z).length_squared() > 0.0004:
			var slide := Vector3(vel.x, 0.0, vel.z) * dt
			_resolve_horizontal_ray(parent, actor, slide, 0.0)
			actor.position.x = clampf(actor.position.x + slide.x, bounds_min.x, bounds_max.x)
			actor.position.z = clampf(actor.position.z + slide.z, bounds_min.z, bounds_max.z)
			vel.x *= exp(-dt * 10.0)
			vel.z *= exp(-dt * 10.0)
			if Vector2(vel.x, vel.z).length() < 0.02:
				vel = Vector3.ZERO
		var inst_vel := (actor.position - prev_pos) / maxf(dt, 0.001)
		est_vel = est_vel.lerp(inst_vel, minf(1.0, dt * 10.0))
		prev_pos = actor.position
		return false

	var space := parent.get_world_3d().direct_space_state
	if mode == Mode.FLOATING:
		vel *= exp(-dt * 0.14)
		ang_vel *= exp(-dt * 0.18)
		# Gentle player nudge when bumping a floating resident or creature
		var delta_v := actor.position - visitor_local
		var dist := delta_v.length()
		var min_dist := radius + 0.55
		if dist > 0.001 and dist < min_dist:
			var push_dir := delta_v / dist
			var rel_spd := maxf(0.35, visitor_vel_local.length() * 0.55)
			vel += push_dir * rel_spd * dt * 4.5
			ang_vel += push_dir.cross(Vector3.UP).normalized() * 0.65 * dt * spin_scale
		vel = vel.limit_length(3.5)
		var speed := vel.length()
		var com_local := Vector3(actor.position.x, actor.position.y - deck_offset + com_height, actor.position.z)
		if speed > 0.001:
			var dir := vel / speed
			var q := PhysicsRayQueryParameters3D.create(
				parent.to_global(com_local),
				parent.to_global(com_local + dir * (speed * dt + radius + 0.05)),
				1
			)
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var local_n: Vector3 = (parent.global_basis.inverse() * hit.normal).normalized()
				var hit_local := parent.to_local(hit.position)
				vel = vel.bounce(local_n) * 0.52
				var new_com := hit_local + local_n * (radius + 0.05)
				actor.position = Vector3(new_com.x, new_com.y - com_height + deck_offset, new_com.z)
				ang_vel += local_n.cross(vel).limit_length(1.2) * 0.30
			else:
				actor.position += vel * dt
		_clamp_and_bounce(actor, 0.52)
		var w := ang_vel.length()
		if w > 0.001:
			tilt = (Quaternion(ang_vel / w, w * dt) * tilt).normalized()
	elif mode == Mode.FALLING:
		vel.y -= float(G_arr[clampi(gravity_idx, 0, 3)]) * dt
		vel.x *= exp(-dt * 0.35)
		vel.z *= exp(-dt * 0.35)
		ang_vel *= exp(-dt * 0.45)
		var w := ang_vel.length()
		if w > 0.001:
			tilt = (Quaternion(ang_vel / w, w * dt) * tilt).normalized()
		_resolve_horizontal_ray(parent, actor, Vector3(vel.x, 0.0, vel.z) * dt, 0.35)
		var com_local := Vector3(actor.position.x, actor.position.y - deck_offset + com_height, actor.position.z)
		var down_len := maxf(absf(vel.y * dt), 0.1) + com_height + 0.35
		var q_down := PhysicsRayQueryParameters3D.create(
			parent.to_global(com_local + Vector3.UP * 0.15),
			parent.to_global(com_local - Vector3.UP * down_len),
			1
		)
		var hit_down := space.intersect_ray(q_down)
		var support_y := bounds_min.y
		if not hit_down.is_empty():
			var n_down: Vector3 = (parent.global_basis.inverse() * hit_down.normal).normalized()
			if n_down.y > 0.55:
				support_y = maxf(bounds_min.y, parent.to_local(hit_down.position).y)
		var walkable := (support_y <= bounds_min.y + 0.15) or (allow_upper_deck and actor.position.x > 7.2 and support_y >= 0.15)
		actor.position += vel * dt
		if actor.position.x < bounds_min.x:
			actor.position.x = bounds_min.x
			vel.x = absf(vel.x) * 0.35
		elif actor.position.x > bounds_max.x:
			actor.position.x = bounds_max.x
			vel.x = -absf(vel.x) * 0.35
		if actor.position.z < bounds_min.z:
			actor.position.z = bounds_min.z
			vel.z = absf(vel.z) * 0.35
		elif actor.position.z > bounds_max.z:
			actor.position.z = bounds_max.z
			vel.z = -absf(vel.z) * 0.35
		if actor.position.y - deck_offset <= support_y + 0.005 and vel.y <= 0.0:
			actor.position.y = support_y + deck_offset
			if not walkable:
				var a := float(seed_id) * 1.7 + 0.9
				vel.x += cos(a) * 1.45
				vel.z += sin(a) * 1.45
				vel.y = 0.28
				bounces = 0
			elif absf(vel.y) > 2.6 and bounces == 0:
				bounces = 1
				impact_speed = absf(vel.y)
				vel.y = impact_speed * 0.18
				vel.x *= 0.60
				vel.z *= 0.60
				ang_vel *= 0.50
			else:
				mode = Mode.RECOVERING
				impact_speed = maxf(impact_speed, absf(vel.y))
				vel.y = 0.0
				vel.x *= 0.40
				vel.z *= 0.40
				ang_vel = Vector3.ZERO
				bounces = 0
				recover_start_tilt = tilt
				var off_angle := acos(clampf((Basis(tilt) * Vector3.UP).dot(Vector3.UP), -1.0, 1.0))
				recover_elapsed = 0.0
				recover_duration = clampf(0.50 + off_angle * 0.32 + impact_speed * 0.05, 0.55, 1.50)
	elif mode == Mode.RECOVERING:
		vel.x *= exp(-dt * 9.0)
		vel.z *= exp(-dt * 9.0)
		var slide := Vector3(vel.x, 0.0, vel.z) * dt
		_resolve_horizontal_ray(parent, actor, slide, 0.0)
		actor.position.x = clampf(actor.position.x + slide.x, bounds_min.x, bounds_max.x)
		actor.position.z = clampf(actor.position.z + slide.z, bounds_min.z, bounds_max.z)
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
	prev_pos = actor.position
	return true
