extends RefCounted
## Unified physical-body contract so cargo, dynamic robots, props, humans, and
## creatures respond to impulses, tools, and gravity on equal footing.

const KIND_CARGO := "cargo"
const KIND_ROBOT := "robot"
const KIND_HUMAN := "human"
const KIND_CREATURE := "creature"
const KIND_PROP := "prop"

const GROUP_RIGID := &"material_rigid"
const GROUP_ACTOR := &"material_actor"

const RIFLE_IMPULSE := 8.0
const PISTOL_IMPULSE := 4.0
const THROW_IMPULSE := 55.0
const PILOT_MASS_KG := 100.0
const EXO_PILOT_MASS_KG := 260.0

const LAYER_WORLD := 1
const LAYER_HOSTILE := 2
const LAYER_ACTOR_PROP := 4
const MASK_SOLID := 5
const MASK_ALL := 7

static func weapon_impulse(slot_idx: int) -> float:
	if slot_idx == 0:
		return RIFLE_IMPULSE
	if slot_idx == 1:
		return PISTOL_IMPULSE
	return 0.0

static var _prev_vel := {}
static var _pair_cooldown := {}
static var _body_gravity := {}

static func reset_coupling_state():
	_prev_vel.clear()
	_pair_cooldown.clear()
	_body_gravity.clear()

static func clear_body_gravity():
	_body_gravity.clear()

static func configure_rigid(body: RigidBody3D, kind: String, label: String, mass_kg: float, opts := {}) -> RigidBody3D:
	if body == null:
		return null
	body.mass = maxf(0.1, mass_kg)
	body.collision_layer = int(opts.get("layer", 1))
	body.collision_mask = int(opts.get("mask", 7))
	body.continuous_cd = bool(opts.get("ccd", true))
	body.contact_monitor = bool(opts.get("contact_monitor", true))
	body.max_contacts_reported = int(opts.get("max_contacts", 4))
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.set_meta("material_kind", kind)
	body.set_meta("body_label", label)
	body.set_meta("mass_kg", maxf(0.1, mass_kg))
	body.set_meta("weldable", bool(opts.get("weldable", kind != KIND_HUMAN and kind != KIND_CREATURE)))
	body.set_meta("manage_damp", bool(opts.get("manage_damp", true)))
	body.set_meta("no_zero_g_kick", bool(opts.get("no_zero_g_kick", false)))
	if not body.is_in_group(GROUP_RIGID):
		body.add_to_group(GROUP_RIGID)
	return body

static func sync_body_gravity(body: RigidBody3D, g_idx: int, G_arr: Array, held_body: RigidBody3D = null):
	if not is_instance_valid(body):
		return
	var idx := clampi(g_idx, 0, G_arr.size() - 1)
	var id := body.get_instance_id()
	var is_held_any: bool = (body == held_body)
	if not is_held_any and body.has_meta("active_humanoid"):
		var ah = body.get_meta("active_humanoid")
		if ah != null and is_instance_valid(ah) and bool(ah.get("is_held")):
			is_held_any = true
	if not _body_gravity.has(id):
		_body_gravity[id] = idx
	else:
		var prev := int(_body_gravity[id])
		if prev != idx:
			body.sleeping = false
			if prev != 3 and idx == 3 and not is_held_any and not bool(body.get_meta("no_zero_g_kick", false)):
				var angle := float(id % 997) * 0.017
				body.linear_velocity += Vector3(cos(angle) * 0.08, 0.20, sin(angle) * 0.08)
				body.angular_velocity += Vector3(sin(angle) * 0.20, cos(angle) * 0.16, cos(angle * 1.3) * 0.20)
			_body_gravity[id] = idx
	var default_g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	body.gravity_scale = float(G_arr[idx]) / maxf(default_g, 0.001)
	if bool(body.get_meta("manage_damp", true)):
		body.linear_damp = 0.08 if idx == 3 else 0.0
		body.angular_damp = 0.08 if idx == 3 else 0.0

static func sync_all_gravity(tree: SceneTree, gravity_fn: Callable, G_arr: Array, held_body: RigidBody3D = null):
	if tree == null or not gravity_fn.is_valid():
		return
	for node in tree.get_nodes_in_group(GROUP_RIGID):
		if is_instance_valid(node) and node is RigidBody3D:
			var rb := node as RigidBody3D
			var idx := int(gravity_fn.call(rb.global_position))
			sync_body_gravity(rb, idx, G_arr, held_body)

static func find_actor_for(tree: SceneTree, collider: Node) -> Dictionary:
	if tree == null or collider == null:
		return {}
	for handler in tree.get_nodes_in_group(GROUP_ACTOR):
		if not is_instance_valid(handler) or not handler.has_method("body_info_for"):
			continue
		var info: Dictionary = handler.body_info_for(collider)
		if not info.is_empty():
			var actor_node: Node3D = null
			if handler.has_method("actor_node_for"):
				actor_node = handler.actor_node_for(info)
			elif collider is Node3D:
				actor_node = collider as Node3D
			return {"handler": handler, "actor": actor_node, "info": info}
	return {}

static func apply_world_impulse_any(tree: SceneTree, collider: Node, world_impulse: Vector3, world_pos: Vector3) -> Dictionary:
	if collider == null:
		return {"applied": false}
	if collider is RigidBody3D:
		var rb := collider as RigidBody3D
		rb.sleeping = false
		rb.apply_impulse(world_impulse, world_pos - rb.global_position)
		return {
			"applied": true,
			"kind": kind_of(rb),
			"mass_kg": float(rb.get_meta("effective_grab_mass", rb.mass)),
			"label": str(rb.get_meta("body_label", rb.name)),
		}
	var match_info := find_actor_for(tree, collider)
	if not match_info.is_empty():
		var handler: Node = match_info.handler
		if handler.has_method("apply_world_impulse"):
			var res: Dictionary = handler.apply_world_impulse(collider, world_impulse, world_pos)
			if bool(res.get("applied", false)):
				return res
	return {"applied": false}

static func step_world_coupling(tree: SceneTree, dt: float, vitality: Node = null):
	if tree == null:
		return
	for key in _pair_cooldown.keys():
		var left := float(_pair_cooldown[key]) - dt
		if left <= 0.0:
			_pair_cooldown.erase(key)
		else:
			_pair_cooldown[key] = left
	for item in tree.get_nodes_in_group(GROUP_RIGID):
		if not is_instance_valid(item) or not (item is RigidBody3D):
			continue
		var rb := item as RigidBody3D
		var rid := rb.get_instance_id()
		var v_pre: Vector3 = _prev_vel.get(rid, rb.linear_velocity)
		if rb.contact_monitor:
			for col in rb.get_colliding_bodies():
				if col == null or col is RigidBody3D or not (col is Node3D):
					continue
				var pair_key := "%d:%d" % [rid, col.get_instance_id()]
				if _pair_cooldown.has(pair_key):
					continue
				var speed_pre := v_pre.length()
				if speed_pre < 0.75:
					continue
				var match_info := find_actor_for(tree, col)
				if match_info.is_empty():
					continue
				var handler: Node = match_info.handler
				if not handler.has_method("apply_world_impulse"):
					continue
				var target_mass := float(match_info.info.get("mass_kg", 65.0))
				var target_actor: Node3D = match_info.actor
				var target_pos: Vector3 = target_actor.global_position if is_instance_valid(target_actor) else (col as Node3D).global_position
				if target_mass <= 0.0:
					continue
				var delta := target_pos - rb.global_position
				delta.y *= 0.35
				var n := delta.normalized() if delta.length_squared() > 0.001 else v_pre.normalized()
				var v_close := maxf(v_pre.dot(n), speed_pre * 0.65)
				if v_close < 0.75:
					continue
				var reduced_mass := (rb.mass * target_mass) / (rb.mass + target_mass)
				var j_mag := 1.35 * reduced_mass * v_close
				handler.apply_world_impulse(col, n * j_mag, rb.global_position)
				rb.linear_velocity = v_pre - n * (j_mag / maxf(rb.mass, 0.1))
				if vitality != null and target_actor != null and v_close >= 4.5 and vitality.has_method("damage"):
					vitality.damage(target_actor, clampf(rb.mass * v_close * 0.08, 2.0, 28.0), "impact")
				_pair_cooldown[pair_key] = 0.18
				break
		_prev_vel[rid] = rb.linear_velocity

static func kind_of(node: Node) -> String:
	if node == null:
		return KIND_PROP
	if node.has_meta("material_kind"):
		return str(node.get_meta("material_kind"))
	if node is RigidBody3D:
		return KIND_CARGO
	return KIND_PROP

static func mass_of(node: Node, residents: Node = null) -> float:
	if node == null:
		return 0.0
	if node.has_meta("mass_kg"):
		return maxf(0.1, float(node.get_meta("mass_kg")))
	if node is RigidBody3D:
		return maxf(0.1, (node as RigidBody3D).mass)
	if residents != null and residents.has_method("body_info_for"):
		var info: Dictionary = residents.body_info_for(node)
		if not info.is_empty():
			return maxf(0.1, float(info.get("mass_kg", 65.0)))
	return 0.0

static func can_weld(node: Node) -> bool:
	if node == null:
		return false
	if node.has_meta("weldable"):
		return bool(node.get_meta("weldable"))
	return node is RigidBody3D

static func apply_impulse(node: Node, world_impulse: Vector3, world_pos: Vector3, residents: Node = null) -> Dictionary:
	## Applies a world-space impulse to any material body (RigidBody3D or resident actor).
	## Returns { "applied": bool, "kind": String, "mass_kg": float, "label": String }.
	if node == null:
		return {"applied": false}
	if node is RigidBody3D:
		var rb := node as RigidBody3D
		rb.apply_impulse(world_impulse, world_pos - rb.global_position)
		return {
			"applied": true,
			"kind": kind_of(rb),
			"mass_kg": rb.mass,
			"label": str(rb.get_meta("body_label", rb.name)),
		}
	if residents != null and residents.has_method("apply_world_impulse"):
		var res: Dictionary = residents.apply_world_impulse(node, world_impulse, world_pos)
		if bool(res.get("applied", false)):
			return res
	return {"applied": false}

static func step_contact_coupling(
	bodies: Array,
	dt: float,
	residents: Node,
	keepers: Node,
	breach: Node,
	vitality: Node = null
):
	if residents != null and residents.is_inside_tree():
		step_world_coupling(residents.get_tree(), dt, vitality)
		return
	if keepers != null and keepers.is_inside_tree():
		step_world_coupling(keepers.get_tree(), dt, vitality)
		return
	if breach != null and breach.is_inside_tree():
		step_world_coupling(breach.get_tree(), dt, vitality)
		return
	if not bodies.is_empty() and is_instance_valid(bodies[0]) and bodies[0].is_inside_tree():
		step_world_coupling(bodies[0].get_tree(), dt, vitality)
