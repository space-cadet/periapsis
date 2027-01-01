extends RefCounted

# Honest finite perception & independent decision engine for breach intruders.
# All coordinates use the residents' Atrium local frame (matching breach.gd).
const ARCHETYPES := {
	"flanker": {
		"speed": 3.4,
		"min_range": 8.5,
		"max_range": 12.5,
		"hover_y": 2.0,
		"flank_bias": 1.35,
		"cadence": 2.55,
		"hearing": 1.0,
	},
	"marksman": {
		"speed": 2.3,
		"min_range": 12.0,
		"max_range": 16.5,
		"hover_y": 2.8,
		"flank_bias": 0.7,
		"cadence": 2.85,
		"hearing": 0.95,
	},
	"prowler": {
		"speed": 3.1,
		"min_range": 7.5,
		"max_range": 11.0,
		"hover_y": 1.9,
		"flank_bias": 1.05,
		"cadence": 2.40,
		"hearing": 1.15,
	},
}

const PATROL_POINTS := {
	"flanker": [Vector3(0.0, 2.0, 1.0), Vector3(9.0, 2.1, -1.0), Vector3(-6.0, 2.0, 2.0)],
	"marksman": [Vector3(-4.0, 2.8, -4.5), Vector3(6.5, 3.0, -5.0), Vector3(1.5, 2.9, -8.0)],
	"prowler": [Vector3(4.0, 1.85, -2.0), Vector3(-1.5, 1.85, 3.5), Vector3(5.5, 1.9, 5.5)],
}

const SIGHT_RANGE := 18.0
const SIGHT_COS := 0.25
const SEEN_STALE := 7.0
const FLANK_WINDOW := 5.0
const HEARD_STALE := 6.0
const BOUNDS_MIN := Vector3(-18.8, 1.35, -13.8)
const BOUNDS_MAX := Vector3(65.2, 6.8, 41.8)

var archetype := "flanker"
var cfg: Dictionary = {}
var index := 0
var action := "patrol"
var target: Node3D
var target_label := ""
var target_pos := Vector3.ZERO
var target_vel := Vector3.ZERO
var last_seen_pos := Vector3.ZERO
var last_seen_vel := Vector3.ZERO
var seen_at := -100.0
var last_heard_pos := Vector3.ZERO
var heard_at := -100.0
var evade_until := -100.0
var hurt_dir := Vector3.ZERO
var goal := Vector3.ZERO
var patrol_idx := 0
var strafe_sign := 1.0
var next_scan := 0.0
var hover_wobble := 0.0
var phase := 0.0
var prev_target_pos := {}
var last_eval := -100.0
var evidence := {}
var nav_path: Array[Vector3] = []
var nav_goal := Vector3.INF
var nav_door_sig := -1
var nav_replan_cd := 0.0

func _init(kind := "flanker", idx := 0):
	archetype = kind if ARCHETYPES.has(kind) else "flanker"
	cfg = ARCHETYPES[archetype]
	index = idx
	strafe_sign = 1.0 if idx % 2 == 0 else -1.0
	phase = float(idx) * 2.1

func hear(local_pos: Vector3, radius: float, kind: String, now: float, my_pos: Vector3):
	var effective := radius * float(cfg.hearing)
	if my_pos.distance_to(local_pos) > effective:
		return
	if target == null or kind in ["shot", "pulse"]:
		last_heard_pos = local_pos
		heard_at = now
	if target == null:
		next_scan = 0.0

func on_damaged(incoming_dir: Vector3, now: float, my_pos: Vector3, g_idx := 0):
	var dir := incoming_dir
	if dir.length_squared() < 0.0001:
		dir = Vector3.FORWARD
	hurt_dir = -dir.normalized()
	evade_until = now + 1.35
	next_scan = 0.0
	if target == null:
		last_heard_pos = _clamp_room(my_pos + hurt_dir * 6.0, g_idx)
		heard_at = now

func _clamp_room(p: Vector3, g_idx: int) -> Vector3:
	var min_y := 1.2 if g_idx == 3 else 1.5
	var max_y := 5.5 if g_idx == 3 else (6.8 if p.y>=3.2 else 3.6)
	return Vector3(
		clampf(p.x, BOUNDS_MIN.x, BOUNDS_MAX.x),
		clampf(p.y, min_y, max_y),
		clampf(p.z, BOUNDS_MIN.z, BOUNDS_MAX.z)
	)

func _has_world_los(raid, from_pt: Vector3, to_pt: Vector3, actor: Node3D = null) -> bool:
	var hit: Dictionary = raid.ray(from_pt, to_pt, 1)
	return hit.is_empty() or (actor != null and hit.get("collider") == actor)

func _scan_targets(raid, alien: Node3D, now: float):
	var eye := alien.position
	var forward: Vector3 = -alien.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.BACK
	else:
		forward = forward.normalized()
	var best_score := -INF
	var best_target: Dictionary = {}
	var dt := maxf(now - last_eval, 0.05)
	last_eval = now
	for spec in raid.actor_targets(true):
		var actor: Node3D = spec.actor
		var center: Vector3 = spec.center
		var dist := eye.distance_to(center)
		if dist > SIGHT_RANGE:
			continue
		var flat_to := Vector3(center.x - eye.x, 0.0, center.z - eye.z)
		if flat_to.length_squared() > 0.0001 and forward.dot(flat_to.normalized()) < SIGHT_COS:
			continue
		if not _has_world_los(raid, eye, center, actor):
			continue
		var score := maxf(0.0, 1.0 - dist / SIGHT_RANGE) * 2.0
		if actor == raid.game.pilot:
			score += 4.0 if raid.game.slot < 2 else 1.5
		elif raid.residents and actor == raid.residents.actors[0] and not raid.actor_down(actor):
			score += 3.0
		if score > best_score:
			best_score = score
			best_target = spec
	target = null
	target_label = ""
	if best_target.is_empty():
		return
	target = best_target.actor
	target_label = str(best_target.label)
	target_pos = best_target.center
	var old_pos: Vector3 = prev_target_pos.get(target, target_pos)
	target_vel = ((target_pos - old_pos) / dt).limit_length(8.0)
	prev_target_pos[target] = target_pos
	last_seen_pos = target_pos
	last_seen_vel = target_vel
	seen_at = now

func _sibling_repulsion(raid, alien: Node3D, candidate: Vector3, min_dist := 3.2) -> float:
	var penalty := 0.0
	for other in raid.attackers:
		if other == alien or not is_instance_valid(other):
			continue
		var d: float = candidate.distance_to(other.position)
		if d < min_dist:
			penalty += (min_dist - d) * 1.4
	return penalty

func _pick_evade_goal(raid, alien: Node3D, threat_pos: Vector3, g_idx: int) -> Vector3:
	var away := alien.position - threat_pos
	away.y = 0.0
	if away.length_squared() < 0.001:
		away = Vector3.RIGHT
	away = away.normalized()
	var lateral := Vector3(-away.z, 0.0, away.x) * strafe_sign
	var best_pt := alien.position
	var best_score := -INF
	for dir_vec in [lateral, -lateral, (lateral + away).normalized(), (-lateral + away).normalized()]:
		var cand := _clamp_room(alien.position + dir_vec * 3.8, g_idx)
		if not raid.ray(alien.position, cand, 1).is_empty():
			continue
		var score := cand.distance_to(threat_pos) * 0.5 - _sibling_repulsion(raid, alien, cand)
		if score > best_score:
			best_score = score
			best_pt = cand
	return best_pt

func _pick_flank_goal(raid, alien: Node3D, g_idx: int) -> Dictionary:
	var best_pt := last_seen_pos
	var best_score := -INF
	var found_los := false
	for i in 12:
		var ang := float(i) * TAU / 12.0 + phase * 0.3
		var dist := 4.0 + 1.2 * float(i % 2)
		var cand := Vector3(
			alien.position.x + cos(ang) * dist,
			float(cfg.hover_y),
			alien.position.z + sin(ang) * dist
		)
		cand = _clamp_room(cand, g_idx)
		if not raid.ray(alien.position, cand, 1).is_empty():
			continue
		var restores_los: bool = raid.ray(cand, last_seen_pos, 1).is_empty()
		var to_target := cand.distance_to(last_seen_pos)
		var pref_mid := (float(cfg.min_range) + float(cfg.max_range)) * 0.5
		var score := (6.0 * float(cfg.flank_bias) if restores_los else 0.0) - absf(to_target - pref_mid) * 0.35 - _sibling_repulsion(raid, alien, cand)
		if score > best_score:
			best_score = score
			best_pt = cand
			found_los = restores_los
	return {"found": found_los, "goal": best_pt}

func decide(raid, alien: Node3D, now: float):
	if now < next_scan:
		return
	next_scan = now + 0.16
	var g_idx: int = clampi(raid.game.gravity_index, 0, 3)
	_scan_targets(raid, alien, now)
	if now < evade_until:
		action = "evade"
		var threat := target_pos if target != null else (alien.position + hurt_dir * 6.0)
		goal = _pick_evade_goal(raid, alien, threat, g_idx)
	elif target != null:
		action = "engage"
		var to_me := alien.position - target_pos
		to_me.y = 0.0
		var dist := to_me.length()
		var radial := to_me.normalized() if dist > 0.01 else Vector3.FORWARD
		var tangent := Vector3(-radial.z, 0.0, radial.x)
		var weave := sin(now * 0.95 + phase) * 1.45 * float(cfg.flank_bias)
		var desired_dist := clampf(dist, float(cfg.min_range), float(cfg.max_range))
		var desired := target_pos + radial * desired_dist + tangent * weave
		desired.y = float(cfg.hover_y) + 0.25 * sin(now * 1.4 + phase)
		goal = _clamp_room(desired, g_idx)
		if not raid.ray(alien.position, goal, 1).is_empty() or not _has_world_los(raid, goal, target_pos, target):
			var hold := target_pos + radial * desired_dist
			hold.y = float(cfg.hover_y)
			hold = _clamp_room(hold, g_idx)
			if raid.ray(alien.position, hold, 1).is_empty() and _has_world_los(raid, hold, target_pos, target):
				goal = hold
			else:
				goal = alien.position
	elif now - seen_at <= FLANK_WINDOW:
		var flank := _pick_flank_goal(raid, alien, g_idx)
		if flank.found:
			action = "flank"
			goal = flank.goal
		else:
			action = "search"
			goal = _clamp_room(Vector3(last_seen_pos.x, float(cfg.hover_y), last_seen_pos.z), g_idx)
	elif now - seen_at <= SEEN_STALE:
		action = "search"
		goal = _clamp_room(Vector3(last_seen_pos.x, float(cfg.hover_y), last_seen_pos.z), g_idx)
	elif now - heard_at <= HEARD_STALE:
		if alien.position.distance_to(Vector3(last_heard_pos.x, alien.position.y, last_heard_pos.z)) > 1.8:
			action = "investigate"
			goal = _clamp_room(Vector3(last_heard_pos.x, float(cfg.hover_y), last_heard_pos.z), g_idx)
		else:
			action = "search"
			goal = alien.position
	else:
		action = "patrol"
		var pts: Array = PATROL_POINTS[archetype]
		var wp: Vector3 = pts[patrol_idx % pts.size()]
		if alien.position.distance_to(wp) < 1.2:
			patrol_idx = (patrol_idx + 1) % pts.size()
			wp = pts[patrol_idx % pts.size()]
		goal = _clamp_room(wp, g_idx)
	evidence = {
		"archetype": archetype,
		"action": action,
		"seen": target != null,
		"heard": now - heard_at <= HEARD_STALE,
		"target_label": target_label,
	}

func step(raid, alien: Node3D, dt: float, g_idx: int, authority := 1.0):
	phase += dt
	hover_wobble = maxf(0.0, hover_wobble - dt)
	nav_replan_cd = maxf(0.0, nav_replan_cd - dt)
	var spd := float(cfg.speed) * (1.2 if action == "evade" else (0.65 if action == "patrol" else 1.0))
	if g_idx == 3:
		spd *= 0.85
	var move_target := goal
	var snav = raid.game.get("station_nav") if raid.get("game") != null else null
	if action in ["search", "investigate", "flank", "patrol"] and snav != null and (not raid.ray(alien.position, goal, 1).is_empty() or absf(goal.y - alien.position.y) > 2.2):
		var cur_sig: int = snav.door_signature(raid.game.doors)
		var need_replan: bool = nav_path.is_empty() or goal.distance_to(nav_goal) > 0.9 or cur_sig != nav_door_sig
		if need_replan and nav_replan_cd <= 0.0:
			var from_f := Vector3(alien.position.x, maxf(0.0, alien.position.y - 1.5), alien.position.z)
			var to_f := Vector3(goal.x, maxf(0.0, goal.y - 1.5), goal.z)
			nav_path = snav.plan_path(from_f, to_f, raid.game.doors, raid.game.pilot)
			nav_goal = goal
			nav_door_sig = cur_sig
			nav_replan_cd = 0.55
		while nav_path.size() > 1:
			var wp := nav_path[0]
			var wp_flat := Vector2(wp.x - alien.position.x, wp.z - alien.position.z).length()
			var wp_dy := absf(wp.y - maxf(0.0, alien.position.y - 1.5))
			if wp_flat <= 0.85 and wp_dy <= 1.2:
				nav_path.pop_front()
			else:
				break
		if not nav_path.is_empty():
			move_target = Vector3(nav_path[0].x, nav_path[0].y + minf(float(cfg.hover_y), 1.55), nav_path[0].z)
		elif nav_goal != Vector3.INF:
			move_target = alien.position
	else:
		nav_path.clear()
		nav_goal = Vector3.INF
	var sep := Vector3.ZERO
	for other in raid.attackers:
		if other == alien or not is_instance_valid(other):
			continue
		var diff: Vector3 = alien.position - other.position
		var d := diff.length()
		if d > 0.001 and d < 2.8:
			sep += (diff / d) * (2.8 - d) * 1.6
	var delta := move_target - alien.position + sep * 0.4
	if hover_wobble > 0.0:
		delta.y += sin(phase * 14.0) * 1.8 * hover_wobble
	if alien is RigidBody3D:
		var rb := alien as RigidBody3D
		var g_val: float = float(raid.game.G[clampi(g_idx, 0, 3)])
		var default_g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
		rb.gravity_scale = g_val / maxf(default_g, 0.001)
		var des_local := delta.limit_length(spd)
		# Soft restoring velocity near room bounds so RCS keeps attackers inside station
		var clamped := _clamp_room(alien.position, g_idx)
		if clamped.distance_squared_to(alien.position) > 0.0001:
			des_local += (clamped - alien.position) * 4.0
		var des_w: Vector3 = raid.global_basis * des_local
		var f_hover := Vector3.UP * (rb.mass * g_val * authority)
		var f_nav := (rb.mass * ((des_w - rb.linear_velocity) * 7.5) * authority).limit_length(rb.mass * 24.0 * authority)
		rb.sleeping = false
		rb.apply_central_force(f_hover + f_nav)
		if rb.get_contact_count() > 0:
			strafe_sign *= -1.0
	else:
		var move_step := delta.limit_length(spd * dt)
		if move_step.length_squared() > 0.00001:
			var probe_dir := move_step.normalized()
			if raid.ray(alien.position, alien.position + probe_dir * (move_step.length() + 0.85), 1).is_empty():
				alien.position += move_step
			else:
				strafe_sign *= -1.0
		alien.position = _clamp_room(alien.position, g_idx)
	var focus := alien.position - alien.basis.z * 4.0
	var sweep := 0.0
	if target != null and is_instance_valid(target):
		focus = target_pos
	elif action == "evade" and hurt_dir.length_squared() > 0.01:
		focus = alien.position + hurt_dir * 6.0
	elif action in ["flank", "search"] and raid.elapsed - seen_at <= SEEN_STALE:
		focus = last_seen_pos
		if action == "search":
			sweep = sin(phase * 2.2) * 0.96
	elif action == "investigate":
		focus = last_heard_pos
	elif action == "patrol":
		focus = goal
		sweep = sin(phase * 1.1) * 0.61
	var flat_dir := focus - alien.position
	flat_dir.y = 0.0
	if flat_dir.length_squared() > 0.01:
		var desired_yaw := atan2(-flat_dir.x, -flat_dir.z) + sweep
		alien.rotation.y = lerp_angle(alien.rotation.y, desired_yaw, clampf(dt * 4.8, 0.0, 1.0))
