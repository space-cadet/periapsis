extends Node3D
## Manages live Jolt RigidBody3D throwables: magnetic hull-latching human_grenade
## and gravity-well alien_singularity_orb (T28a).

const Art := preload("res://art_model.gd")
const MaterialBody := preload("res://material_body.gd")
const WeaponCatalog := preload("res://weapon_catalog.gd")

var game
var active: Array[Dictionary] = []

func _ready():
	game = get_parent()

func launch(weapon_id: String, origin: Vector3, direction: Vector3, launch_speed := 14.5) -> RigidBody3D:
	var wspec := WeaponCatalog.spec(weapon_id)
	var kind := str(wspec.get("kind", "grenade"))
	var rb := RigidBody3D.new()
	rb.name = "Ordnance_%s" % weapon_id
	MaterialBody.configure_rigid(rb, MaterialBody.KIND_PROP, str(wspec.get("label", weapon_id)), 0.85, {"layer": 4, "mask": 7, "weldable": false})
	add_child(rb)
	rb.global_position = origin
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.08
	col.shape = sphere
	rb.add_child(col)
	var model: Node3D = Art.load_scene(str(wspec.get("model_id", weapon_id)))
	if model != null:
		model.position = Vector3(0.0, -0.06, 0.0)
		rb.add_child(model)
	else:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.08
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		var tint: Color = wspec.get("vfx_color", Color("ff9e38"))
		mat.albedo_color = tint
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = 2.4
		mi.material_override = mat
		rb.add_child(mi)
	if game != null:
		var g_idx: int = game.gravity_index_at(origin) if game.has_method("gravity_index_at") else int(game.gravity_index)
		MaterialBody.sync_body_gravity(rb, g_idx, game.G, game.held)
		if game.get("pilot") is PhysicsBody3D:
			rb.add_collision_exception_with(game.pilot)
	var dir := direction.normalized()
	rb.linear_velocity = dir * launch_speed
	rb.angular_velocity = Vector3(4.2, 2.8, -3.5)
	var entry := {
		"body": rb,
		"weapon_id": weapon_id,
		"kind": kind,
		"spec": wspec,
		"age": 0.0,
		"fuse": float(wspec.get("fuse_s", 1.6)),
		"latched": false,
		"well_active": false,
		"pilot_released": false,
	}
	active.append(entry)
	if game != null and game.get("soundscape"):
		game.soundscape.cue("Objects", "lift", origin, -6.0, float(wspec.get("pitch", 1.0)) * 1.4)
	return rb

func _physics_process(dt: float):
	for i in range(active.size() - 1, -1, -1):
		var entry: Dictionary = active[i]
		var rb: RigidBody3D = entry.body
		if not is_instance_valid(rb):
			active.remove_at(i)
			continue
		entry.age = float(entry.age) + dt
		entry.fuse = float(entry.fuse) - dt
		if not bool(entry.pilot_released) and float(entry.age) >= 0.18:
			entry.pilot_released = true
			if game != null and game.get("pilot") is PhysicsBody3D:
				rb.remove_collision_exception_with(game.pilot)
		if entry.kind == "grenade":
			if not bool(entry.latched) and float(entry.age) >= 0.12 and rb.get_contact_count() > 0:
				entry.latched = true
				rb.freeze = true
				rb.linear_velocity = Vector3.ZERO
				rb.angular_velocity = Vector3.ZERO
				if game != null and game.get("soundscape"):
					game.soundscape.cue("Objects", "clank", rb.global_position, -7.0, 1.8)
		elif entry.kind == "singularity":
			if float(entry.age) >= 0.22:
				if not bool(entry.well_active):
					entry.well_active = true
					rb.gravity_scale = 0.0
					rb.linear_damp = 2.5
					rb.angular_damp = 0.6
					rb.angular_velocity = Vector3(1.5, 5.5, 2.2)
				_apply_gravity_well(entry, dt)
		if float(entry.fuse) <= 0.0:
			detonate(entry)

func _apply_gravity_well(entry: Dictionary, dt: float):
	var rb: RigidBody3D = entry.body
	if not is_instance_valid(rb):
		return
	var wspec: Dictionary = entry.spec
	var radius := float(wspec.get("blast_radius", 8.5))
	var pull_force := float(wspec.get("pull_force", 48.0))
	var center := rb.global_position
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(MaterialBody.GROUP_RIGID):
		if not is_instance_valid(node) or not (node is RigidBody3D):
			continue
		var other := node as RigidBody3D
		if other == rb or (game != null and other == game.held):
			continue
		var delta := center - other.global_position
		var dist := delta.length()
		if dist < 0.35 or dist > radius:
			continue
		var falloff := 1.0 - (dist / radius) * 0.65
		other.sleeping = false
		other.apply_central_force(delta.normalized() * (pull_force * falloff))
	if game != null and game.get("breach") != null:
		var raid = game.breach
		for al in raid.attackers.keys():
			if not is_instance_valid(al) or not (al is RigidBody3D):
				continue
			var arb := al as RigidBody3D
			var delta := center - arb.global_position
			var dist := delta.length()
			if dist < 0.35 or dist > radius:
				continue
			arb.sleeping = false
			arb.apply_central_impulse(delta.normalized() * (pull_force * dt * 0.8))

func detonate(entry: Dictionary):
	var idx := active.find(entry)
	if idx >= 0:
		active.remove_at(idx)
	var rb: RigidBody3D = entry.body
	if not is_instance_valid(rb):
		return
	var center := rb.global_position
	var wspec: Dictionary = entry.spec
	var radius := float(wspec.get("blast_radius", 6.5))
	var blast_imp := float(wspec.get("blast_impulse", 140.0))
	var dmg_alien := float(wspec.get("dmg_alien", 4.0))
	var dmg_res := float(wspec.get("dmg_resident", 20.0))
	var tint: Color = wspec.get("vfx_color", Color("ff9e38"))

	rb.collision_layer = 0
	rb.queue_free()

	var tree := get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group(MaterialBody.GROUP_RIGID):
			if not is_instance_valid(node) or not (node is RigidBody3D) or node == rb:
				continue
			var other := node as RigidBody3D
			var delta := other.global_position - center
			var dist := delta.length()
			if dist > radius:
				continue
			var falloff := clampf(1.0 - dist / maxf(radius, 0.1), 0.2, 1.0)
			var push_dir := delta.normalized() if dist > 0.05 else Vector3.UP
			var sign := 1.0 if entry.kind == "grenade" else 0.7
			MaterialBody.apply_world_impulse_any(tree, other, push_dir * (blast_imp * falloff * sign), other.global_position)

	if game != null:
		if game.get("breach") != null:
			var raid = game.breach
			for al in raid.attackers.keys().duplicate():
				if not is_instance_valid(al):
					continue
				var d: float = al.global_position.distance_to(center)
				if d <= radius:
					var falloff := clampf(1.0 - d / maxf(radius, 0.1), 0.25, 1.0)
					var push_dir: Vector3 = (al.global_position - center).normalized()
					raid.damage(al, dmg_alien * falloff, str(wspec.get("label", "ordnance")).to_lower())
					if is_instance_valid(al) and al is RigidBody3D:
						(al as RigidBody3D).apply_central_impulse(push_dir * (blast_imp * falloff * 0.5))
		if game.get("drill") != null:
			var dnode = game.drill
			if dnode.has_method("sparks"):
				dnode.sparks(center, Vector3.UP, 24, tint)
			if dnode.get("bots") is Array:
				for bot in dnode.bots.duplicate():
					if not is_instance_valid(bot):
						continue
					var bd: float = bot.global_position.distance_to(center)
					if bd <= radius:
						dnode.shoot({"collider": bot, "position": bot.global_position, "normal": Vector3.UP}, (bot.global_position - center).normalized(), true)
		if game.get("residents") != null and game.get("vitality") != null:
			var res = game.residents
			for actor in res.actors:
				if not is_instance_valid(actor):
					continue
				var rd: float = actor.global_position.distance_to(center)
				if rd <= radius:
					var falloff := clampf(1.0 - rd / maxf(radius, 0.1), 0.2, 1.0)
					game.vitality.damage(actor, dmg_res * falloff, str(wspec.get("label", "ordnance")).to_lower())
		if game.get("soundscape"):
			game.soundscape.cue("Objects", "clank", center, -2.0, 0.52 if entry.kind == "grenade" else 0.38)
		if game.get("breach") != null:
			game.breach.emit_sound(center, float(wspec.get("noise", 36.0)), "explosion")

func detonate_all():
	for entry in active.duplicate():
		detonate(entry)

func clear_all():
	for entry in active.duplicate():
		if is_instance_valid(entry.body):
			entry.body.queue_free()
	active.clear()
