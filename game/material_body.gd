extends RefCounted
## Unified physical-body contract so cargo, dynamic robots, props, humans, and
## creatures respond to impulses, tools, and gravity on equal footing.

const KIND_CARGO := "cargo"
const KIND_ROBOT := "robot"
const KIND_HUMAN := "human"
const KIND_CREATURE := "creature"
const KIND_PROP := "prop"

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
