extends SceneTree
## Standalone Godot 4.8 verifier & Metal lineup renderer for the 22-model Spacecraft & Weaponry catalog.
## Does NOT modify or depend on any game/*.gd scripts.
##
## Verify headless:
##   /Users/deepak/Applications/Godot.app/Contents/MacOS/Godot --headless --path game -s ../tools/verify_fleet_armory.gd -- --verify
## Render Metal lineups:
##   /Users/deepak/Applications/Godot.app/Contents/MacOS/Godot --path game --resolution 1280x720 -s ../tools/verify_fleet_armory.gd -- --render

const CATALOG := [
	# Human spacecraft (4)
	{"id": "human_interceptor", "cat": "craft", "nodes": ["Hull", "Canopy", "WeaponPod_L", "WeaponPod_R", "LandingGear"]},
	{"id": "human_freighter", "cat": "craft", "nodes": ["Hull", "CargoPod_L", "CargoPod_R", "GrappleArm_L", "GrappleArm_R", "DockingCollar"]},
	{"id": "human_corvette", "cat": "craft", "nodes": ["Hull", "Bridge", "Turret_Dorsal", "Turret_Ventral", "RadiatorWings", "DockingBay"]},
	{"id": "human_recon_drone", "cat": "craft", "nodes": ["Hull", "SensorTurret", "SolarWing_L", "SolarWing_R", "CommDish"]},
	# Alien spacecraft (4)
	{"id": "alien_dart", "cat": "craft", "nodes": ["Hull", "CoreRing", "WingFin_L", "WingFin_R", "Mandible_L", "Mandible_R"]},
	{"id": "alien_weaver", "cat": "craft", "nodes": ["Hull", "CoreOrb", "CarapacePetal_L", "CarapacePetal_R", "Tendril_L", "Tendril_R"]},
	{"id": "alien_monolith", "cat": "craft", "nodes": ["Hull", "OuterRing", "InnerRing", "SingularityCore", "ProwSpire"]},
	{"id": "alien_sentinel_pod", "cat": "craft", "nodes": ["CoreBody", "PlasmaEye", "Petal_0", "Petal_1", "Petal_2", "Petal_3"]},
	# Human weapons (7)
	{"id": "human_shotgun", "cat": "weapon", "nodes": ["human_shotgun"]},
	{"id": "human_railgun", "cat": "weapon", "nodes": ["human_railgun"]},
	{"id": "human_smg", "cat": "weapon", "nodes": ["human_smg"]},
	{"id": "human_grenade", "cat": "weapon", "nodes": ["human_grenade"]},
	{"id": "ship_autocannon", "cat": "weapon", "nodes": ["MountBase", "YawTurret", "BarrelAssembly"]},
	{"id": "ship_rail_turret", "cat": "weapon", "nodes": ["MountBase", "YawTurret", "BarrelAssembly"]},
	{"id": "ship_missile_pod", "cat": "weapon", "nodes": ["MountPylon", "PodHousing"]},
	# Alien weapons (7)
	{"id": "alien_shard_carbine", "cat": "weapon", "nodes": ["alien_shard_carbine"]},
	{"id": "alien_plasma_pistol", "cat": "weapon", "nodes": ["alien_plasma_pistol"]},
	{"id": "alien_arc_lance", "cat": "weapon", "nodes": ["alien_arc_lance"]},
	{"id": "alien_void_blade", "cat": "weapon", "nodes": ["alien_void_blade"]},
	{"id": "alien_singularity_orb", "cat": "weapon", "nodes": ["alien_singularity_orb"]},
	{"id": "alien_beam_emitter", "cat": "weapon", "nodes": ["MountBase", "GimbalCore", "FocusPetals"]},
	{"id": "alien_plasma_mortar", "cat": "weapon", "nodes": ["MountBase", "BioTurret", "MandibleBarrel"]},
]

var _mode := "verify"
var _stage := 0
var _frames := 0
var _root_node: Node3D
var _craft_group: Node3D
var _weapon_group: Node3D
var _cam: Camera3D

func _art_path(id: String) -> String:
	return ProjectSettings.globalize_path("res://") + "../art/" + id + "/" + id + ".glb"

func _load_glb(id: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var p := _art_path(id)
	if not FileAccess.file_exists(p):
		push_error("Missing GLB: " + p)
		return null
	if doc.append_from_file(p, state) != OK:
		push_error("GLTF append failed: " + p)
		return null
	return doc.generate_scene(state)

func _relative_xform(node: Node3D, stop_at: Node3D) -> Transform3D:
	var rel := Transform3D.IDENTITY
	var cur: Node = node
	while cur and cur != stop_at:
		if cur is Node3D:
			rel = (cur as Node3D).transform * rel
		cur = cur.get_parent()
	return rel

func _compute_aabb(node: Node3D) -> Dictionary:
	var merged := AABB()
	var has_box := false
	var meshes := 0
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi and mi.mesh:
			meshes += 1
			var box: AABB = _relative_xform(mi, node) * mi.get_aabb()
			if not has_box:
				merged = box
				has_box = true
			else:
				merged = merged.merge(box)
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var mi := node as MeshInstance3D
		meshes += 1
		var box: AABB = mi.get_aabb()
		if not has_box:
			merged = box
			has_box = true
		else:
			merged = merged.merge(box)
	return {"aabb": merged, "has_box": has_box, "meshes": meshes}

func _run_verify():
	var tmp := Node3D.new()
	root.add_child(tmp)
	var passed := 0
	var fails := 0
	for item in CATALOG:
		var id: String = item.id
		var scene := _load_glb(id)
		if scene == null:
			print("FAIL %s: null scene" % id)
			fails += 1
			continue
		tmp.add_child(scene)
		var info := _compute_aabb(scene)
		var ok := true
		var errs := []
		if info.meshes <= 0 or not info.has_box:
			ok = false
			errs.append("no_meshes")
		var sz: Vector3 = info.aabb.size
		if not (is_finite(sz.x) and is_finite(sz.y) and is_finite(sz.z) and sz.x > 0.01 and sz.y > 0.01 and sz.z > 0.01):
			ok = false
			errs.append("bad_aabb=%s" % str(sz))
		for n_name in item.nodes:
			var found: bool = String(scene.name) == String(n_name) or scene.find_child(n_name, true, false) != null
			if not found:
				ok = false
				errs.append("missing_node=%s" % n_name)
		if ok:
			passed += 1
			print("PASS %-22s meshes=%d size=(%.2f, %.2f, %.2f)m nodes=%d" % [id, info.meshes, sz.x, sz.y, sz.z, item.nodes.size()])
		else:
			fails += 1
			print("FAIL %-22s %s" % [id, ", ".join(errs)])
		tmp.remove_child(scene)
		scene.free()
	print("FLEET_ARMORY_VERIFY total=%d passed=%d fails=%d" % [CATALOG.size(), passed, fails])
	tmp.free()
	quit(0 if fails == 0 else 1)

func _build_lineup_group(cat: String, cols: int, cell_x: float, cell_z: float, target_span: float) -> Node3D:
	var grp := Node3D.new()
	_root_node.add_child(grp)
	var items := []
	for item in CATALOG:
		if item.cat == cat:
			items.append(item)
	var rows := ceili(float(items.size()) / float(cols))
	for i in items.size():
		var r := i / cols
		var c := i % cols
		var pos := Vector3((c - (cols - 1) * 0.5) * cell_x, 0.0, (r - (rows - 1) * 0.5) * cell_z)
		var scene := _load_glb(items[i].id)
		if scene == null:
			continue
		var ped := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = target_span * 0.58
		cyl.bottom_radius = target_span * 0.62
		cyl.height = 0.08
		var pmat := StandardMaterial3D.new()
		var is_alien: bool = items[i].id.begins_with("alien_")
		pmat.albedo_color = Color(0.11, 0.10, 0.15) if is_alien else Color(0.10, 0.13, 0.17)
		pmat.metallic = 0.08
		pmat.roughness = 0.86
		pmat.metallic_specular = 0.22
		cyl.material = pmat
		ped.mesh = cyl
		ped.position = pos + Vector3(0.0, -0.04, 0.0)
		grp.add_child(ped)

		var holder := Node3D.new()
		holder.position = pos
		grp.add_child(holder)
		holder.add_child(scene)
		var info := _compute_aabb(scene)
		if info.has_box:
			var aabb: AABB = info.aabb
			var max_dim := maxf(maxf(aabb.size.x, aabb.size.y), aabb.size.z)
			var s := target_span / maxf(max_dim, 0.01)
			scene.scale = Vector3.ONE * s
			var center := aabb.get_center() * s
			scene.position = Vector3(-center.x, -aabb.position.y * s + 0.04, -center.z)
			scene.rotation.y = 0.56
	return grp

func _setup_render_scene():
	_root_node = Node3D.new()
	root.add_child(_root_node)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.12, 0.17)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.86, 0.96)
	env.ambient_light_energy = 0.56
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.92
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.45
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	we.environment = env
	_root_node.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 34, 0)
	key.light_energy = 1.15
	_root_node.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, -135, 0)
	fill.light_energy = 0.55
	fill.light_color = Color(0.76, 0.88, 1.0)
	_root_node.add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 175, 0)
	rim.light_energy = 0.90
	rim.light_color = Color(0.84, 0.94, 1.0)
	_root_node.add_child(rim)

	_craft_group = _build_lineup_group("craft", 4, 4.4, 5.2, 2.55)
	_weapon_group = _build_lineup_group("weapon", 5, 3.2, 3.8, 1.65)
	_weapon_group.visible = false

	_cam = Camera3D.new()
	_cam.fov = 40.0
	_root_node.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.0, 10.6, 15.8), Vector3(0.0, 0.5, 0.2), Vector3.UP)

func _initialize():
	var args := OS.get_cmdline_user_args()
	if "--render" in args:
		_mode = "render"
		_setup_render_scene()
	else:
		_mode = "verify"
		_run_verify()

func _process(_dt: float) -> bool:
	if _mode != "render":
		return false
	_frames += 1
	var out_base := ProjectSettings.globalize_path("res://") + "../art/"
	if _stage == 0 and _frames >= 6:
		root.get_texture().get_image().save_png(out_base + "godot_spacecraft_lineup.png")
		print("SAVED godot_spacecraft_lineup.png")
		_craft_group.visible = false
		_weapon_group.visible = true
		_cam.look_at_from_position(Vector3(0.0, 11.4, 16.4), Vector3(0.0, 0.3, 0.3), Vector3.UP)
		_stage = 1
		_frames = 0
		return false
	if _stage == 1 and _frames >= 6:
		root.get_texture().get_image().save_png(out_base + "godot_weapons_lineup.png")
		print("SAVED godot_weapons_lineup.png")
		quit(0)
		return true
	return false
